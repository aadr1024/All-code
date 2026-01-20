import Foundation
import Combine

/// Observable state for the transcription UI
final class TranscriptionState: ObservableObject {
    static let shared = TranscriptionState()

    // Recording state
    @Published var isRecording = false
    @Published var status = "Ready"
    @Published var currentText = ""
    @Published var lastUpdateTime: Date?
    @Published var lastError: String?

    // Statistics
    @Published var sessionDuration: TimeInterval = 0
    @Published var wordCount = 0
    @Published var entryCount = 0

    // History
    @Published var recentEntries: [TranscriptionEntry] = []

    // Health
    @Published var healthStatus: HealthStatus = .good

    private var timer: Timer?

    private init() {
        startStatsTimer()
        loadRecentTranscriptions()
    }

    private func startStatsTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateStats()
        }
    }

    private func updateStats() {
        guard isRecording else { return }

        let persistence = PersistenceManager.shared

        DispatchQueue.main.async { [weak self] in
            self?.wordCount = persistence.totalWordCount
            self?.entryCount = persistence.totalEntriesCount

            if let duration = persistence.sessionDuration {
                self?.sessionDuration = duration
            }
        }
    }

    func loadRecentTranscriptions() {
        let entries = PersistenceManager.shared.getRecentEntries(limit: 20)
        DispatchQueue.main.async { [weak self] in
            self?.recentEntries = entries
        }
    }

    func clearError() {
        lastError = nil
    }

    deinit {
        timer?.invalidate()
    }
}

// MARK: - Health Status

enum HealthStatus: String {
    case good = "Good"
    case warning = "Warning"
    case critical = "Critical"

    var color: String {
        switch self {
        case .good: return "green"
        case .warning: return "yellow"
        case .critical: return "red"
        }
    }
}
