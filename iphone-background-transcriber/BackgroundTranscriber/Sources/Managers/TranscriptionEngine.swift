import Speech
import AVFoundation

/// Core transcription engine with automatic session management
/// Handles the 1-minute iOS speech recognition limit by auto-restarting
final class TranscriptionEngine: NSObject {
    static let shared = TranscriptionEngine()

    // MARK: - Properties

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    private var isRunning = false
    private var isPaused = false
    private var sessionStartTime: Date?
    private var consecutiveErrors = 0
    private let maxConsecutiveErrors = 5

    // Session restart timer (iOS limits recognition to ~1 minute)
    private var sessionTimer: Timer?
    private let maxSessionDuration: TimeInterval = 55 // Restart before 60s limit

    // Callbacks
    var onTranscriptionUpdate: ((String, Bool) -> Void)?
    var onError: ((Error) -> Void)?
    var onStatusChange: ((TranscriptionStatus) -> Void)?

    // MARK: - Initialization

    private override init() {
        super.init()
        setupSpeechRecognizer()
    }

    private func setupSpeechRecognizer() {
        // Use device locale or default to English
        let locale = Locale.current
        speechRecognizer = SFSpeechRecognizer(locale: locale)

        // Fallback to English if locale not supported
        if speechRecognizer == nil || !speechRecognizer!.isAvailable {
            speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        }

        speechRecognizer?.delegate = self
    }

    // MARK: - Authorization

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                switch status {
                case .authorized:
                    Logger.log("Speech recognition authorized")
                    completion(true)
                case .denied, .restricted, .notDetermined:
                    Logger.log("Speech recognition not authorized: \(status.rawValue)")
                    completion(false)
                @unknown default:
                    completion(false)
                }
            }
        }
    }

    // MARK: - Start/Stop

    func startTranscribing() {
        guard !isRunning else {
            Logger.log("Already transcribing")
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            Logger.log("Speech recognizer not available")
            onStatusChange?(.unavailable)
            return
        }

        do {
            try startRecognitionSession()
            isRunning = true
            isPaused = false
            consecutiveErrors = 0
            onStatusChange?(.running)
            Logger.log("Transcription started")
        } catch {
            Logger.log("Failed to start transcription: \(error)")
            onError?(error)
            handleStartError(error)
        }
    }

    func stopTranscribing() {
        isRunning = false
        isPaused = false
        cleanupCurrentSession()
        onStatusChange?(.stopped)
        Logger.log("Transcription stopped")
    }

    func pause() {
        guard isRunning && !isPaused else { return }
        isPaused = true
        cleanupCurrentSession()
        onStatusChange?(.paused)
        Logger.log("Transcription paused")
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        startTranscribing()
    }

    // MARK: - Session Management

    private func startRecognitionSession() throws {
        // Cleanup any existing session
        cleanupCurrentSession()

        // Create new request
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let request = recognitionRequest else {
            throw TranscriptionError.requestCreationFailed
        }

        // Configure request for continuous recognition
        request.shouldReportPartialResults = true

        // Enable on-device recognition if available (iOS 13+)
        if #available(iOS 13, *) {
            request.requiresOnDeviceRecognition = false // Allow cloud for better accuracy
            // But prefer on-device for reliability
            if speechRecognizer?.supportsOnDeviceRecognition == true {
                request.requiresOnDeviceRecognition = true
            }
        }

        // Configure audio engine
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        // Install tap on input
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        // Start audio engine
        audioEngine.prepare()
        try audioEngine.start()

        sessionStartTime = Date()

        // Start recognition task
        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            self?.handleRecognitionResult(result: result, error: error)
        }

        // Schedule session restart timer
        scheduleSessionRestart()
    }

    private func handleRecognitionResult(result: SFSpeechRecognitionResult?, error: Error?) {
        if let error = error {
            handleRecognitionError(error)
            return
        }

        guard let result = result else { return }

        let transcription = result.bestTranscription.formattedString
        let isFinal = result.isFinal

        // Reset error count on success
        consecutiveErrors = 0

        // Save transcription
        DispatchQueue.main.async { [weak self] in
            self?.onTranscriptionUpdate?(transcription, isFinal)

            if isFinal {
                // Final result received - save and prepare for next segment
                PersistenceManager.shared.appendTranscription(transcription, timestamp: Date())
            }
        }
    }

    private func handleRecognitionError(_ error: Error) {
        let nsError = error as NSError

        Logger.log("Recognition error: \(error.localizedDescription) (code: \(nsError.code))")

        // Check for specific error types
        switch nsError.code {
        case 203: // "Retry" - temporary issue
            scheduleRestart(delay: 0.5)
        case 216: // Request was canceled
            if isRunning && !isPaused {
                scheduleRestart(delay: 0.3)
            }
        case 1: // Unknown error
            consecutiveErrors += 1
            if consecutiveErrors < maxConsecutiveErrors {
                scheduleRestart(delay: 1.0)
            } else {
                onStatusChange?(.error)
                onError?(error)
            }
        case 1110: // No speech detected
            // Normal - just restart
            if isRunning && !isPaused {
                scheduleRestart(delay: 0.1)
            }
        default:
            consecutiveErrors += 1
            if consecutiveErrors < maxConsecutiveErrors && isRunning {
                scheduleRestart(delay: Double(consecutiveErrors))
            } else {
                onStatusChange?(.error)
                onError?(error)
            }
        }
    }

    private func handleStartError(_ error: Error) {
        consecutiveErrors += 1

        if consecutiveErrors < maxConsecutiveErrors {
            // Exponential backoff retry
            let delay = pow(2.0, Double(consecutiveErrors))
            Logger.log("Will retry starting in \(delay) seconds")
            scheduleRestart(delay: delay)
        } else {
            onStatusChange?(.error)
        }
    }

    // MARK: - Session Restart

    private func scheduleSessionRestart() {
        sessionTimer?.invalidate()
        sessionTimer = Timer.scheduledTimer(withTimeInterval: maxSessionDuration, repeats: false) { [weak self] _ in
            self?.restartSession()
        }
    }

    private func scheduleRestart(delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.isRunning, !self.isPaused else { return }
            self.restartSession()
        }
    }

    private func restartSession() {
        guard isRunning && !isPaused else { return }

        Logger.log("Restarting recognition session")

        // Save any pending transcription first
        if let currentText = recognitionTask?.description {
            // Task still has pending content
        }

        // Clean and restart
        cleanupCurrentSession()

        // Small delay before restarting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self, self.isRunning, !self.isPaused else { return }
            do {
                try self.startRecognitionSession()
                self.onStatusChange?(.running)
            } catch {
                self.handleStartError(error)
            }
        }
    }

    private func cleanupCurrentSession() {
        sessionTimer?.invalidate()
        sessionTimer = nil

        recognitionTask?.cancel()
        recognitionTask = nil

        recognitionRequest?.endAudio()
        recognitionRequest = nil

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
    }

    // MARK: - Status

    var status: TranscriptionStatus {
        if !isRunning { return .stopped }
        if isPaused { return .paused }
        if consecutiveErrors >= maxConsecutiveErrors { return .error }
        return .running
    }

    var sessionDuration: TimeInterval {
        guard let start = sessionStartTime else { return 0 }
        return Date().timeIntervalSince(start)
    }

    deinit {
        cleanupCurrentSession()
    }
}

// MARK: - SFSpeechRecognizerDelegate

extension TranscriptionEngine: SFSpeechRecognizerDelegate {
    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        Logger.log("Speech recognizer availability changed: \(available)")

        if available && isRunning && isPaused {
            // Recognizer became available again - resume
            resume()
        } else if !available && isRunning {
            // Recognizer became unavailable - pause
            pause()
            onStatusChange?(.unavailable)
        }
    }
}

// MARK: - Supporting Types

enum TranscriptionStatus: String {
    case stopped = "Stopped"
    case running = "Running"
    case paused = "Paused"
    case error = "Error"
    case unavailable = "Unavailable"
}

enum TranscriptionError: Error {
    case requestCreationFailed
    case recognizerUnavailable
    case audioEngineError
}
