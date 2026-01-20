import AVFoundation
import UIKit

/// Manages iOS audio session for reliable background recording
/// Handles all iOS quirks: interruptions, route changes, category changes
final class AudioSessionManager {
    static let shared = AudioSessionManager()

    private let audioSession = AVAudioSession.sharedInstance()
    private var isConfigured = false
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var mediaResetObserver: NSObjectProtocol?

    private init() {
        setupNotifications()
    }

    // MARK: - Configuration

    /// Configure audio session for continuous background recording
    /// This is THE critical function for background operation
    func configureForBackgroundRecording() {
        do {
            // Use playAndRecord to keep audio session alive in background
            // mixWithOthers allows other audio without interrupting us
            // defaultToSpeaker ensures good audio quality
            // allowBluetooth for flexibility
            try audioSession.setCategory(
                .playAndRecord,
                mode: .measurement,  // Best for speech recognition
                options: [
                    .mixWithOthers,
                    .allowBluetooth,
                    .allowBluetoothA2DP,
                    .defaultToSpeaker,
                    .duckOthers  // Reduce other audio volume
                ]
            )

            // Set preferred sample rate for speech (16kHz is optimal)
            try audioSession.setPreferredSampleRate(16000)

            // Set buffer duration (shorter = more responsive, longer = more stable)
            try audioSession.setPreferredIOBufferDuration(0.02) // 20ms

            // Activate the session
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            isConfigured = true
            Logger.log("Audio session configured for background recording")

        } catch {
            Logger.log("Failed to configure audio session: \(error.localizedDescription)")
            // Retry with simpler configuration
            configureSimplified()
        }
    }

    /// Fallback simplified configuration
    private func configureSimplified() {
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)
            isConfigured = true
            Logger.log("Audio session configured with simplified settings")
        } catch {
            Logger.log("CRITICAL: Cannot configure audio session: \(error)")
        }
    }

    // MARK: - Background Handling

    /// Ensure audio session stays active when entering background
    func prepareForBackground() {
        guard isConfigured else {
            configureForBackgroundRecording()
            return
        }

        // Re-activate session to ensure it persists
        do {
            try audioSession.setActive(true, options: [])
            Logger.log("Audio session prepared for background")
        } catch {
            Logger.log("Warning: Could not reactivate for background: \(error)")
        }
    }

    /// Handle returning to foreground
    func handleForegroundReturn() {
        // Check if session is still active
        if !audioSession.isOtherAudioPlaying {
            do {
                try audioSession.setActive(true)
            } catch {
                Logger.log("Reactivating audio session: \(error)")
                configureForBackgroundRecording()
            }
        }
    }

    // MARK: - Interruption Handling

    private func setupNotifications() {
        // Handle interruptions (phone calls, Siri, alarms, etc.)
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        }

        // Handle route changes (headphones plugged/unplugged, Bluetooth changes)
        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleRouteChange(notification)
        }

        // Handle media server reset (rare but critical)
        mediaResetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleMediaReset()
        }
    }

    private func handleInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        switch type {
        case .began:
            Logger.log("Audio interruption began")
            TranscriptionCoordinator.shared.pauseForInterruption()

        case .ended:
            Logger.log("Audio interruption ended")
            // Check if we should resume
            if let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                if options.contains(.shouldResume) {
                    // Small delay to let system settle
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        self.recoverFromInterruption()
                    }
                }
            } else {
                // No options means we should try to resume anyway
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.recoverFromInterruption()
                }
            }

        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }

        Logger.log("Audio route changed: \(reason.rawValue)")

        switch reason {
        case .oldDeviceUnavailable, .categoryChange:
            // Device removed or category changed - need to reconfigure
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.recoverFromRouteChange()
            }
        case .newDeviceAvailable:
            // New device connected - might want to switch to it
            Logger.log("New audio device available")
        default:
            break
        }
    }

    private func handleMediaReset() {
        Logger.log("CRITICAL: Media services were reset - reconfiguring")
        isConfigured = false

        // Full reconfiguration needed
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.configureForBackgroundRecording()
            TranscriptionCoordinator.shared.fullRestart()
        }
    }

    // MARK: - Recovery

    private func recoverFromInterruption() {
        do {
            try audioSession.setActive(true)
            TranscriptionCoordinator.shared.resumeAfterInterruption()
            Logger.log("Recovered from audio interruption")
        } catch {
            Logger.log("Failed to recover from interruption: \(error)")
            // Full reconfigure as last resort
            configureForBackgroundRecording()
            TranscriptionCoordinator.shared.fullRestart()
        }
    }

    private func recoverFromRouteChange() {
        // Just ensure session is still active
        do {
            try audioSession.setActive(true)
            Logger.log("Audio route change handled")
        } catch {
            configureForBackgroundRecording()
        }
    }

    // MARK: - Status

    var isActive: Bool {
        return isConfigured && audioSession.isInputAvailable
    }

    var currentInputDevice: String {
        return audioSession.currentRoute.inputs.first?.portName ?? "Unknown"
    }

    var sampleRate: Double {
        return audioSession.sampleRate
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = routeChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = mediaResetObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}
