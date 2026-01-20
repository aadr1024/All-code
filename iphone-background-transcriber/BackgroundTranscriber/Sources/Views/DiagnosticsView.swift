import SwiftUI

struct DiagnosticsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: TranscriptionState
    @State private var logs: [LogEntry] = []
    @State private var diagnosticReport = ""

    var body: some View {
        NavigationView {
            List {
                // Status Section
                Section("Current Status") {
                    StatusRow(label: "Recording", value: state.isRecording ? "Yes" : "No", color: state.isRecording ? .green : .gray)
                    StatusRow(label: "Status", value: state.status, color: .primary)
                    StatusRow(label: "Health", value: state.healthStatus.rawValue, color: healthColor)
                    StatusRow(label: "Engine", value: TranscriptionEngine.shared.status.rawValue, color: engineColor)
                }

                // Audio Section
                Section("Audio Session") {
                    StatusRow(label: "Active", value: AudioSessionManager.shared.isActive ? "Yes" : "No", color: AudioSessionManager.shared.isActive ? .green : .red)
                    StatusRow(label: "Input", value: AudioSessionManager.shared.currentInputDevice, color: .primary)
                    StatusRow(label: "Sample Rate", value: String(format: "%.0f Hz", AudioSessionManager.shared.sampleRate), color: .primary)
                }

                // Statistics
                Section("Session Stats") {
                    StatusRow(label: "Entries", value: "\(state.entryCount)", color: .primary)
                    StatusRow(label: "Words", value: "\(state.wordCount)", color: .primary)
                    StatusRow(label: "Duration", value: formatDuration(state.sessionDuration), color: .primary)
                }

                // Recent Logs
                Section("Recent Logs") {
                    if logs.isEmpty {
                        Text("No logs available")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(logs.prefix(20)) { log in
                            LogRow(entry: log)
                        }
                    }
                }

                // Actions
                Section("Actions") {
                    Button("Refresh") {
                        refreshData()
                    }

                    Button("Force Recovery") {
                        TranscriptionCoordinator.shared.fullRestart()
                    }

                    Button("Export Diagnostics") {
                        exportDiagnostics()
                    }

                    Button("Copy Logs") {
                        UIPasteboard.general.string = Logger.exportLogs()
                    }
                }
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                refreshData()
            }
        }
    }

    private var healthColor: Color {
        switch state.healthStatus {
        case .good: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    private var engineColor: Color {
        switch TranscriptionEngine.shared.status {
        case .running: return .green
        case .paused: return .orange
        case .stopped: return .gray
        case .error, .unavailable: return .red
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = Int(seconds) / 60 % 60
        let secs = Int(seconds) % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    private func refreshData() {
        logs = Logger.getRecentLogs(count: 50)
        diagnosticReport = HealthMonitor.shared.generateDiagnosticReport()
    }

    private func exportDiagnostics() {
        let report = HealthMonitor.shared.generateDiagnosticReport()
        let activityVC = UIActivityViewController(activityItems: [report], applicationActivities: nil)
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
}

// MARK: - Status Row

struct StatusRow: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundColor(color)
                .fontWeight(.medium)
        }
    }
}

// MARK: - Log Row

struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.level.rawValue.uppercased())
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(levelColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(levelColor.opacity(0.2))
                    .cornerRadius(4)

                Spacer()

                Text(entry.timestamp, formatter: timeFormatter)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Text(entry.message)
                .font(.caption)
                .lineLimit(2)

            Text(entry.source)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var levelColor: Color {
        switch entry.level {
        case .debug: return .gray
        case .info: return .blue
        case .warning: return .orange
        case .error: return .red
        case .critical: return .purple
        }
    }

    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        return formatter
    }
}

#Preview {
    DiagnosticsView()
        .environmentObject(TranscriptionState.shared)
}
