import BackgroundTasks
import UIKit

/// Manages iOS background task scheduling and execution
/// Uses BGTaskScheduler for iOS 13+ background execution
final class BackgroundTaskManager {
    static let shared = BackgroundTaskManager()

    private let appRefreshIdentifier = "com.transcriber.refresh"
    private let processingIdentifier = "com.transcriber.processing"

    private init() {}

    // MARK: - Registration

    /// Register background tasks - must be called during app launch
    func registerBackgroundTasks() {
        // App refresh task - for checking/restarting transcription
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: appRefreshIdentifier,
            using: nil
        ) { [weak self] task in
            self?.handleAppRefresh(task: task as! BGAppRefreshTask)
        }

        // Processing task - for longer operations
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: processingIdentifier,
            using: nil
        ) { [weak self] task in
            self?.handleProcessingTask(task: task as! BGProcessingTask)
        }

        Logger.log("Background tasks registered")
    }

    // MARK: - Scheduling

    /// Schedule an app refresh task
    func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: appRefreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
            Logger.log("App refresh scheduled")
        } catch {
            Logger.log("Failed to schedule app refresh: \(error)")
        }
    }

    /// Schedule a processing task for longer background work
    func scheduleProcessingTask() {
        let request = BGProcessingTaskRequest(identifier: processingIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60) // 1 hour
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false

        do {
            try BGTaskScheduler.shared.submit(request)
            Logger.log("Processing task scheduled")
        } catch {
            Logger.log("Failed to schedule processing: \(error)")
        }
    }

    // MARK: - Task Handlers

    private func handleAppRefresh(task: BGAppRefreshTask) {
        Logger.log("App refresh task executing")

        // Schedule next refresh immediately
        scheduleAppRefresh()

        task.expirationHandler = {
            Logger.log("App refresh task expired")
        }

        // Check transcription status
        DispatchQueue.main.async {
            if TranscriptionState.shared.isRecording {
                // Ensure transcription is still running
                TranscriptionCoordinator.shared.verifyAndRecover()
            }

            // Save any pending data
            PersistenceManager.shared.saveEmergencyState()

            task.setTaskCompleted(success: true)
        }
    }

    private func handleProcessingTask(task: BGProcessingTask) {
        Logger.log("Processing task executing")

        // Schedule next processing
        scheduleProcessingTask()

        task.expirationHandler = {
            Logger.log("Processing task expired")
        }

        // Perform maintenance
        DispatchQueue.main.async {
            // Archive old sessions
            // Cleanup temp files
            // Verify data integrity

            task.setTaskCompleted(success: true)
        }
    }

    // MARK: - Debug

    /// For testing - trigger background task execution
    func triggerBackgroundTasksForDebug() {
        #if DEBUG
        // Use this in debugger: e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"com.transcriber.refresh"]
        Logger.log("Use debugger to simulate background tasks")
        #endif
    }
}

// MARK: - Keep-Alive Strategies

/// Additional strategies to keep the app alive in background
final class KeepAliveManager {
    static let shared = KeepAliveManager()

    private var silentAudioPlayer: SilentAudioPlayer?
    private var locationManager: BackgroundLocationManager?

    private init() {}

    /// Start silent audio to keep app alive
    /// This is the most reliable method for continuous background operation
    func startSilentAudio() {
        silentAudioPlayer = SilentAudioPlayer()
        silentAudioPlayer?.start()
        Logger.log("Silent audio keep-alive started")
    }

    func stopSilentAudio() {
        silentAudioPlayer?.stop()
        silentAudioPlayer = nil
    }

    /// Enable location updates for background execution
    /// Requires location permission - use sparingly
    func enableLocationKeepAlive() {
        locationManager = BackgroundLocationManager()
        locationManager?.startMonitoring()
        Logger.log("Location keep-alive started")
    }

    func disableLocationKeepAlive() {
        locationManager?.stopMonitoring()
        locationManager = nil
    }
}

// MARK: - Silent Audio Player

import AVFoundation

/// Plays inaudible audio to keep audio session active
final class SilentAudioPlayer {
    private var audioPlayer: AVAudioPlayer?

    func start() {
        // Create silent audio data (minimal PCM)
        let sampleRate = 44100.0
        let duration = 1.0 // 1 second of silence
        let numSamples = Int(sampleRate * duration)

        var audioData = Data()

        // WAV header
        let headerSize = 44
        let dataSize = numSamples * 2 // 16-bit samples
        let fileSize = headerSize + dataSize - 8

        // RIFF header
        audioData.append(contentsOf: "RIFF".utf8)
        audioData.append(contentsOf: withUnsafeBytes(of: UInt32(fileSize).littleEndian) { Array($0) })
        audioData.append(contentsOf: "WAVE".utf8)

        // fmt chunk
        audioData.append(contentsOf: "fmt ".utf8)
        audioData.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) })
        audioData.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) }) // PCM
        audioData.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) }) // Mono
        audioData.append(contentsOf: withUnsafeBytes(of: UInt32(44100).littleEndian) { Array($0) })
        audioData.append(contentsOf: withUnsafeBytes(of: UInt32(88200).littleEndian) { Array($0) })
        audioData.append(contentsOf: withUnsafeBytes(of: UInt16(2).littleEndian) { Array($0) })
        audioData.append(contentsOf: withUnsafeBytes(of: UInt16(16).littleEndian) { Array($0) })

        // data chunk
        audioData.append(contentsOf: "data".utf8)
        audioData.append(contentsOf: withUnsafeBytes(of: UInt32(dataSize).littleEndian) { Array($0) })

        // Silent samples (all zeros)
        audioData.append(Data(count: dataSize))

        do {
            audioPlayer = try AVAudioPlayer(data: audioData)
            audioPlayer?.numberOfLoops = -1 // Infinite loop
            audioPlayer?.volume = 0.01 // Nearly silent
            audioPlayer?.play()
        } catch {
            Logger.log("Failed to create silent audio: \(error)")
        }
    }

    func stop() {
        audioPlayer?.stop()
        audioPlayer = nil
    }
}

// MARK: - Background Location Manager

import CoreLocation

/// Minimal location updates to maintain background execution
final class BackgroundLocationManager: NSObject, CLLocationManagerDelegate {
    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        locationManager.distanceFilter = 1000 // Update only on significant movement
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
    }

    func startMonitoring() {
        locationManager.requestAlwaysAuthorization()
        locationManager.startUpdatingLocation()
    }

    func stopMonitoring() {
        locationManager.stopUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // We don't actually need the location - just keeping the app alive
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Logger.log("Location error: \(error)")
    }
}
