import Foundation
import UIKit

/// Monitors transcription health and triggers recovery when needed
final class HealthMonitor {
    static let shared = HealthMonitor()

    private var monitorTimer: Timer?
    private var lastTranscriptionUpdate: Date?
    private var consecutiveFailures = 0

    // Thresholds
    private let maxSilenceDuration: TimeInterval = 30 // Seconds without updates
    private let maxConsecutiveFailures = 3
    private let checkInterval: TimeInterval = 5.0

    private init() {}

    // MARK: - Monitoring

    func startMonitoring() {
        stopMonitoring()

        monitorTimer = Timer.scheduledTimer(withTimeInterval: checkInterval, repeats: true) { [weak self] _ in
            self?.performHealthCheck()
        }

        Logger.log("Health monitoring started")
    }

    func stopMonitoring() {
        monitorTimer?.invalidate()
        monitorTimer = nil
    }

    func recordTranscriptionUpdate() {
        lastTranscriptionUpdate = Date()
        consecutiveFailures = 0
        updateHealthStatus(.good)
    }

    func recordFailure() {
        consecutiveFailures += 1

        if consecutiveFailures >= maxConsecutiveFailures {
            updateHealthStatus(.critical)
            triggerRecovery()
        } else {
            updateHealthStatus(.warning)
        }
    }

    // MARK: - Health Check

    private func performHealthCheck() {
        guard TranscriptionState.shared.isRecording else { return }

        // Check for prolonged silence
        if let lastUpdate = lastTranscriptionUpdate {
            let silenceDuration = Date().timeIntervalSince(lastUpdate)

            if silenceDuration > maxSilenceDuration {
                Logger.log("Prolonged silence detected: \(silenceDuration)s", level: .warning)
                updateHealthStatus(.warning)

                // Check if engine is still running
                let engineStatus = TranscriptionEngine.shared.status
                if engineStatus != .running {
                    Logger.log("Engine not running - triggering recovery", level: .warning)
                    triggerRecovery()
                }
            }
        }

        // Check audio session
        if !AudioSessionManager.shared.isActive {
            Logger.log("Audio session inactive", level: .warning)
            updateHealthStatus(.warning)
            AudioSessionManager.shared.configureForBackgroundRecording()
        }

        // Check memory pressure
        checkMemoryPressure()
    }

    private func checkMemoryPressure() {
        // Get memory info
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size)/4

        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }

        if result == KERN_SUCCESS {
            let usedMB = Double(info.resident_size) / 1024 / 1024
            if usedMB > 200 { // Warning at 200MB
                Logger.log("High memory usage: \(usedMB)MB", level: .warning)
            }
        }
    }

    // MARK: - Recovery

    private func triggerRecovery() {
        Logger.log("Triggering automatic recovery", level: .warning)

        DispatchQueue.main.async {
            TranscriptionCoordinator.shared.fullRestart()
        }

        // Reset failure count after recovery attempt
        consecutiveFailures = 0
    }

    private func updateHealthStatus(_ status: HealthStatus) {
        DispatchQueue.main.async {
            TranscriptionState.shared.healthStatus = status
        }
    }

    // MARK: - Diagnostics

    func generateDiagnosticReport() -> String {
        var report = "=== Diagnostic Report ===\n"
        report += "Generated: \(Date())\n\n"

        // App State
        report += "--- App State ---\n"
        report += "Recording: \(TranscriptionState.shared.isRecording)\n"
        report += "Status: \(TranscriptionState.shared.status)\n"
        report += "Health: \(TranscriptionState.shared.healthStatus.rawValue)\n"
        report += "Consecutive Failures: \(consecutiveFailures)\n\n"

        // Audio Session
        report += "--- Audio Session ---\n"
        report += "Active: \(AudioSessionManager.shared.isActive)\n"
        report += "Input Device: \(AudioSessionManager.shared.currentInputDevice)\n"
        report += "Sample Rate: \(AudioSessionManager.shared.sampleRate)\n\n"

        // Transcription Engine
        report += "--- Transcription Engine ---\n"
        report += "Status: \(TranscriptionEngine.shared.status.rawValue)\n"
        report += "Session Duration: \(TranscriptionEngine.shared.sessionDuration)s\n\n"

        // Persistence
        report += "--- Storage ---\n"
        report += "Entries: \(PersistenceManager.shared.totalEntriesCount)\n"
        report += "Words: \(PersistenceManager.shared.totalWordCount)\n\n"

        // Last Update
        if let lastUpdate = lastTranscriptionUpdate {
            report += "Last Update: \(lastUpdate)\n"
            report += "Time Since: \(Date().timeIntervalSince(lastUpdate))s\n"
        }

        // Recent Logs
        report += "\n--- Recent Logs ---\n"
        report += Logger.exportLogs()

        return report
    }
}
