import Foundation

/// Manages persistent storage of transcriptions
/// Uses atomic writes and double-buffering for reliability
final class PersistenceManager {
    static let shared = PersistenceManager()

    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "com.transcriber.persistence", qos: .userInitiated)

    // Storage paths
    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var transcriptionsDirectory: URL {
        documentsDirectory.appendingPathComponent("Transcriptions", isDirectory: true)
    }

    private var currentSessionFile: URL {
        transcriptionsDirectory.appendingPathComponent("current_session.json")
    }

    private var emergencyBackupFile: URL {
        transcriptionsDirectory.appendingPathComponent("emergency_backup.json")
    }

    private init() {
        setupDirectories()
    }

    // MARK: - Setup

    private func setupDirectories() {
        do {
            try fileManager.createDirectory(at: transcriptionsDirectory, withIntermediateDirectories: true)
            Logger.log("Persistence directories ready")
        } catch {
            Logger.log("Failed to create directories: \(error)")
        }
    }

    // MARK: - Transcription Storage

    /// Append a transcription segment with timestamp
    func appendTranscription(_ text: String, timestamp: Date) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let entry = TranscriptionEntry(
            id: UUID().uuidString,
            text: text,
            timestamp: timestamp,
            duration: nil
        )

        queue.async { [weak self] in
            self?.appendEntry(entry)
        }
    }

    private func appendEntry(_ entry: TranscriptionEntry) {
        // Load current entries
        var entries = loadCurrentSessionEntries()

        // Append new entry
        entries.append(entry)

        // Save atomically
        saveCurrentSession(entries)

        Logger.log("Saved transcription entry: \(entry.text.prefix(50))...")
    }

    private func loadCurrentSessionEntries() -> [TranscriptionEntry] {
        guard fileManager.fileExists(atPath: currentSessionFile.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: currentSessionFile)
            let session = try JSONDecoder().decode(TranscriptionSession.self, from: data)
            return session.entries
        } catch {
            Logger.log("Failed to load session: \(error)")
            return []
        }
    }

    private func saveCurrentSession(_ entries: [TranscriptionEntry]) {
        let session = TranscriptionSession(
            id: getCurrentSessionID(),
            startTime: entries.first?.timestamp ?? Date(),
            entries: entries
        )

        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(session)

            // Atomic write for safety
            try data.write(to: currentSessionFile, options: .atomic)

        } catch {
            Logger.log("Failed to save session: \(error)")
            // Try emergency backup
            saveEmergencyBackup(entries)
        }
    }

    // MARK: - Session Management

    private func getCurrentSessionID() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "session_\(formatter.string(from: Date()))"
    }

    /// Start a new transcription session
    func startNewSession() {
        // Archive current session if exists
        archiveCurrentSession()

        // Create fresh session
        let session = TranscriptionSession(
            id: getCurrentSessionID(),
            startTime: Date(),
            entries: []
        )

        do {
            let data = try JSONEncoder().encode(session)
            try data.write(to: currentSessionFile, options: .atomic)
        } catch {
            Logger.log("Failed to start new session: \(error)")
        }
    }

    /// Archive current session with timestamp
    func archiveCurrentSession() {
        guard fileManager.fileExists(atPath: currentSessionFile.path) else { return }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let archiveName = "session_\(formatter.string(from: Date())).json"
        let archiveURL = transcriptionsDirectory.appendingPathComponent(archiveName)

        do {
            try fileManager.moveItem(at: currentSessionFile, to: archiveURL)
            Logger.log("Session archived: \(archiveName)")
        } catch {
            Logger.log("Failed to archive session: \(error)")
        }
    }

    // MARK: - Retrieval

    /// Get recent transcription entries
    func getRecentEntries(limit: Int = 50) -> [TranscriptionEntry] {
        let entries = loadCurrentSessionEntries()
        return Array(entries.suffix(limit))
    }

    /// Get all entries for current session
    func getAllCurrentSessionEntries() -> [TranscriptionEntry] {
        return loadCurrentSessionEntries()
    }

    /// Get combined text for current session
    func getCurrentSessionText() -> String {
        let entries = loadCurrentSessionEntries()
        return entries.map { $0.text }.joined(separator: "\n\n")
    }

    /// Get all archived sessions
    func getArchivedSessions() -> [TranscriptionSession] {
        var sessions: [TranscriptionSession] = []

        do {
            let files = try fileManager.contentsOfDirectory(at: transcriptionsDirectory, includingPropertiesForKeys: [.creationDateKey])

            for file in files where file.pathExtension == "json" && file != currentSessionFile {
                if let data = try? Data(contentsOf: file),
                   let session = try? JSONDecoder().decode(TranscriptionSession.self, from: data) {
                    sessions.append(session)
                }
            }
        } catch {
            Logger.log("Failed to list sessions: \(error)")
        }

        return sessions.sorted { $0.startTime > $1.startTime }
    }

    // MARK: - Emergency Backup

    /// Save emergency state when app is being terminated
    func saveEmergencyState() {
        queue.sync {
            let entries = loadCurrentSessionEntries()
            saveEmergencyBackup(entries)
        }
        Logger.log("Emergency state saved")
    }

    private func saveEmergencyBackup(_ entries: [TranscriptionEntry]) {
        let backup = TranscriptionSession(
            id: "emergency_\(Date().timeIntervalSince1970)",
            startTime: Date(),
            entries: entries
        )

        do {
            let data = try JSONEncoder().encode(backup)
            try data.write(to: emergencyBackupFile, options: .atomic)
        } catch {
            Logger.log("CRITICAL: Failed to save emergency backup: \(error)")
        }
    }

    /// Check and recover from emergency backup
    func recoverFromEmergencyBackup() {
        guard fileManager.fileExists(atPath: emergencyBackupFile.path) else { return }

        do {
            let data = try Data(contentsOf: emergencyBackupFile)
            let backup = try JSONDecoder().decode(TranscriptionSession.self, from: data)

            // Merge with current session
            var current = loadCurrentSessionEntries()
            current.append(contentsOf: backup.entries)
            saveCurrentSession(current)

            // Remove backup
            try fileManager.removeItem(at: emergencyBackupFile)

            Logger.log("Recovered \(backup.entries.count) entries from emergency backup")
        } catch {
            Logger.log("Failed to recover from backup: \(error)")
        }
    }

    // MARK: - Export

    /// Export current session as plain text
    func exportAsText() -> String {
        let entries = loadCurrentSessionEntries()
        var text = "Transcription Export\n"
        text += "Generated: \(Date())\n"
        text += "---\n\n"

        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium

        for entry in entries {
            text += "[\(formatter.string(from: entry.timestamp))]\n"
            text += entry.text
            text += "\n\n"
        }

        return text
    }

    /// Get export file URL
    func createExportFile() -> URL? {
        let text = exportAsText()
        let exportURL = documentsDirectory.appendingPathComponent("transcription_export.txt")

        do {
            try text.write(to: exportURL, atomically: true, encoding: .utf8)
            return exportURL
        } catch {
            Logger.log("Failed to create export: \(error)")
            return nil
        }
    }

    // MARK: - Statistics

    var totalEntriesCount: Int {
        return loadCurrentSessionEntries().count
    }

    var totalWordCount: Int {
        let text = getCurrentSessionText()
        return text.split(separator: " ").count
    }

    var sessionDuration: TimeInterval? {
        let entries = loadCurrentSessionEntries()
        guard let first = entries.first, let last = entries.last else { return nil }
        return last.timestamp.timeIntervalSince(first.timestamp)
    }
}

// MARK: - Data Models

struct TranscriptionSession: Codable {
    let id: String
    let startTime: Date
    var entries: [TranscriptionEntry]
}

struct TranscriptionEntry: Codable, Identifiable {
    let id: String
    let text: String
    let timestamp: Date
    let duration: TimeInterval?
}
