import Foundation
import UIKit

/// Central coordinator managing all transcription components
/// Ensures continuous operation through all iOS lifecycle events
final class TranscriptionCoordinator {
    static let shared = TranscriptionCoordinator()

    private let engine = TranscriptionEngine.shared
    private let audioManager = AudioSessionManager.shared
    private let persistence = PersistenceManager.shared

    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var isInitialized = false

    // Current transcription segment being built
    private var currentSegment = ""
    private var segmentStartTime: Date?

    private init() {
        setupEngineCallbacks()
    }

    // MARK: - Setup

    private func setupEngineCallbacks() {
        engine.onTranscriptionUpdate = { [weak self] text, isFinal in
            self?.handleTranscriptionUpdate(text: text, isFinal: isFinal)
        }

        engine.onError = { [weak self] error in
            self?.handleError(error)
        }

        engine.onStatusChange = { [weak self] status in
            self?.handleStatusChange(status)
        }
    }

    // MARK: - Public API

    /// Initialize and request necessary permissions
    func initialize(completion: @escaping (Bool) -> Void) {
        guard !isInitialized else {
            completion(true)
            return
        }

        // Request speech recognition permission
        engine.requestAuthorization { [weak self] authorized in
            guard authorized else {
                Logger.log("Speech recognition not authorized")
                completion(false)
                return
            }

            // Configure audio
            self?.audioManager.configureForBackgroundRecording()

            self?.isInitialized = true
            Logger.log("Coordinator initialized")
            completion(true)
        }
    }

    /// Start continuous transcription
    func startTranscription() {
        guard isInitialized else {
            Logger.log("Coordinator not initialized")
            return
        }

        segmentStartTime = Date()
        engine.startTranscribing()

        // Notify state
        TranscriptionState.shared.isRecording = true
        TranscriptionState.shared.status = "Recording..."
    }

    /// Stop transcription
    func stopTranscription() {
        engine.stopTranscribing()

        // Save any remaining content
        if !currentSegment.isEmpty {
            persistence.appendTranscription(currentSegment, timestamp: segmentStartTime ?? Date())
            currentSegment = ""
        }

        TranscriptionState.shared.isRecording = false
        TranscriptionState.shared.status = "Stopped"
    }

    // MARK: - Background Handling

    /// Called when app is about to enter background
    func handleBackgroundTransition() {
        Logger.log("Handling background transition")

        // Start background task to prevent immediate suspension
        beginBackgroundTask()

        // Prepare audio for background
        audioManager.prepareForBackground()

        // Ensure engine continues
        if TranscriptionState.shared.isRecording {
            // Engine should continue automatically
            TranscriptionState.shared.status = "Recording (Background)"
        }
    }

    /// Ensure transcription continues when entering background
    func ensureBackgroundContinuation() {
        guard TranscriptionState.shared.isRecording else { return }

        Logger.log("Ensuring background continuation")

        beginBackgroundTask()

        // Verify audio session is still active
        if !audioManager.isActive {
            audioManager.configureForBackgroundRecording()
        }

        // Verify engine is still running
        if engine.status != .running {
            Logger.log("Engine not running in background - restarting")
            engine.startTranscribing()
        }
    }

    /// Verify and recover when returning to foreground
    func verifyAndRecover() {
        Logger.log("Verifying state on foreground return")

        endBackgroundTask()
        audioManager.handleForegroundReturn()

        // Check if we should be recording
        guard TranscriptionState.shared.isRecording else { return }

        // Verify engine state
        if engine.status != .running {
            Logger.log("Recovering transcription on foreground return")
            engine.startTranscribing()
        }

        TranscriptionState.shared.status = "Recording..."
    }

    // MARK: - Interruption Handling

    /// Pause for audio interruption (phone call, etc)
    func pauseForInterruption() {
        Logger.log("Pausing for interruption")
        engine.pause()
        TranscriptionState.shared.status = "Paused (Interruption)"
    }

    /// Resume after interruption ends
    func resumeAfterInterruption() {
        Logger.log("Resuming after interruption")

        guard TranscriptionState.shared.isRecording else { return }

        engine.resume()
        TranscriptionState.shared.status = "Recording..."
    }

    /// Full restart after critical failure
    func fullRestart() {
        Logger.log("Performing full restart")

        // Save state
        if !currentSegment.isEmpty {
            persistence.appendTranscription(currentSegment, timestamp: segmentStartTime ?? Date())
            currentSegment = ""
        }

        // Stop everything
        engine.stopTranscribing()

        // Reconfigure
        audioManager.configureForBackgroundRecording()

        // Restart if we should be recording
        if TranscriptionState.shared.isRecording {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.segmentStartTime = Date()
                self?.engine.startTranscribing()
            }
        }
    }

    // MARK: - Background Task Management

    private func beginBackgroundTask() {
        guard backgroundTaskID == .invalid else { return }

        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "TranscriptionContinuation") { [weak self] in
            // Task about to expire - clean up
            Logger.log("Background task expiring")
            self?.endBackgroundTask()
        }

        Logger.log("Background task started: \(backgroundTaskID)")
    }

    private func endBackgroundTask() {
        guard backgroundTaskID != .invalid else { return }

        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
        Logger.log("Background task ended")
    }

    // MARK: - Transcription Handling

    private func handleTranscriptionUpdate(text: String, isFinal: Bool) {
        // Update current segment
        currentSegment = text

        // Update UI state
        DispatchQueue.main.async {
            TranscriptionState.shared.currentText = text
            TranscriptionState.shared.lastUpdateTime = Date()
        }

        if isFinal {
            // Save finalized segment
            persistence.appendTranscription(text, timestamp: segmentStartTime ?? Date())

            // Reset for next segment
            currentSegment = ""
            segmentStartTime = Date()

            // Update history
            DispatchQueue.main.async {
                TranscriptionState.shared.loadRecentTranscriptions()
            }
        }
    }

    private func handleError(_ error: Error) {
        Logger.log("Transcription error: \(error.localizedDescription)")

        DispatchQueue.main.async {
            TranscriptionState.shared.lastError = error.localizedDescription
        }
    }

    private func handleStatusChange(_ status: TranscriptionStatus) {
        Logger.log("Status changed: \(status.rawValue)")

        DispatchQueue.main.async {
            switch status {
            case .running:
                TranscriptionState.shared.status = "Recording..."
            case .paused:
                TranscriptionState.shared.status = "Paused"
            case .stopped:
                TranscriptionState.shared.status = "Stopped"
            case .error:
                TranscriptionState.shared.status = "Error - Recovering..."
            case .unavailable:
                TranscriptionState.shared.status = "Unavailable"
            }
        }
    }
}
