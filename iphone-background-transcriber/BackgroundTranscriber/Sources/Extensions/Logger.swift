import Foundation
import os.log

/// Centralized logging for debugging and monitoring
final class Logger {
    private static let subsystem = "com.backgroundtranscriber"
    private static let osLog = OSLog(subsystem: subsystem, category: "Transcription")

    private static let logQueue = DispatchQueue(label: "com.transcriber.logger", qos: .utility)
    private static var logEntries: [LogEntry] = []
    private static let maxLogEntries = 500

    static func log(_ message: String, level: LogLevel = .info, file: String = #file, function: String = #function, line: Int = #line) {
        let filename = (file as NSString).lastPathComponent
        let timestamp = Date()
        let formattedMessage = "[\(filename):\(line)] \(function) - \(message)"

        // OS Log
        os_log("%{public}@", log: osLog, type: level.osLogType, formattedMessage)

        // Store internally
        logQueue.async {
            let entry = LogEntry(timestamp: timestamp, level: level, message: message, source: "\(filename):\(line)")
            logEntries.append(entry)

            // Trim old entries
            if logEntries.count > maxLogEntries {
                logEntries.removeFirst(logEntries.count - maxLogEntries)
            }
        }

        #if DEBUG
        print("[\(level.rawValue.uppercased())] \(formattedMessage)")
        #endif
    }

    static func error(_ message: String, error: Error? = nil, file: String = #file, function: String = #function, line: Int = #line) {
        var fullMessage = message
        if let error = error {
            fullMessage += " | Error: \(error.localizedDescription)"
        }
        log(fullMessage, level: .error, file: file, function: function, line: line)
    }

    static func getRecentLogs(count: Int = 100) -> [LogEntry] {
        logQueue.sync {
            return Array(logEntries.suffix(count))
        }
    }

    static func exportLogs() -> String {
        let entries = getRecentLogs(count: maxLogEntries)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"

        var output = "=== Transcription Logs ===\n"
        output += "Exported: \(formatter.string(from: Date()))\n\n"

        for entry in entries {
            output += "[\(formatter.string(from: entry.timestamp))] [\(entry.level.rawValue.uppercased())] \(entry.source) - \(entry.message)\n"
        }

        return output
    }
}

// MARK: - Supporting Types

struct LogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let level: LogLevel
    let message: String
    let source: String
}

enum LogLevel: String {
    case debug
    case info
    case warning
    case error
    case critical

    var osLogType: OSLogType {
        switch self {
        case .debug: return .debug
        case .info: return .info
        case .warning: return .default
        case .error: return .error
        case .critical: return .fault
        }
    }
}
