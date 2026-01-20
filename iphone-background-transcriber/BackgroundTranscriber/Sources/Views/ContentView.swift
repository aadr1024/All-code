import SwiftUI

struct ContentView: View {
    @EnvironmentObject var state: TranscriptionState
    @State private var isInitialized = false
    @State private var showingSettings = false
    @State private var showingHistory = false
    @State private var showingDiagnostics = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Status Header
                StatusHeaderView()

                // Main Content
                ScrollView {
                    VStack(spacing: 20) {
                        // Current Transcription
                        CurrentTranscriptionView()

                        // Quick Stats
                        StatsView()

                        // Recent History Preview
                        RecentHistoryPreview(showingHistory: $showingHistory)
                    }
                    .padding()
                }

                // Control Bar
                ControlBarView(isInitialized: $isInitialized)
            }
            .navigationTitle("Transcriber")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { showingDiagnostics = true }) {
                        Image(systemName: "waveform.path.ecg")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingSettings = true }) {
                        Image(systemName: "gear")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingHistory) {
                HistoryView()
            }
            .sheet(isPresented: $showingDiagnostics) {
                DiagnosticsView()
            }
            .onAppear {
                initializeIfNeeded()
            }
        }
    }

    private func initializeIfNeeded() {
        guard !isInitialized else { return }

        TranscriptionCoordinator.shared.initialize { success in
            isInitialized = success
            if !success {
                state.status = "Permission Required"
            }
        }
    }
}

// MARK: - Status Header

struct StatusHeaderView: View {
    @EnvironmentObject var state: TranscriptionState

    var body: some View {
        HStack {
            // Status Indicator
            Circle()
                .fill(statusColor)
                .frame(width: 12, height: 12)
                .overlay(
                    Circle()
                        .stroke(statusColor.opacity(0.3), lineWidth: 3)
                        .scaleEffect(state.isRecording ? 1.5 : 1.0)
                        .opacity(state.isRecording ? 0 : 1)
                        .animation(
                            state.isRecording ?
                            Animation.easeOut(duration: 1).repeatForever(autoreverses: false) :
                            .default,
                            value: state.isRecording
                        )
                )

            Text(state.status)
                .font(.subheadline)
                .fontWeight(.medium)

            Spacer()

            // Health Badge
            HStack(spacing: 4) {
                Circle()
                    .fill(healthColor)
                    .frame(width: 8, height: 8)
                Text(state.healthStatus.rawValue)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }

    private var statusColor: Color {
        if state.isRecording {
            return .red
        } else {
            return .gray
        }
    }

    private var healthColor: Color {
        switch state.healthStatus {
        case .good: return .green
        case .warning: return .yellow
        case .critical: return .red
        }
    }
}

// MARK: - Current Transcription

struct CurrentTranscriptionView: View {
    @EnvironmentObject var state: TranscriptionState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Live Transcription")
                    .font(.headline)
                Spacer()
                if state.isRecording {
                    Text("LIVE")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red)
                        .cornerRadius(4)
                }
            }

            if state.currentText.isEmpty {
                Text(state.isRecording ? "Listening..." : "Press Start to begin")
                    .foregroundColor(.secondary)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(12)
            } else {
                Text(state.currentText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(12)
            }

            if let updateTime = state.lastUpdateTime {
                Text("Last updated: \(updateTime, formatter: timeFormatter)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
    }

    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        return formatter
    }
}

// MARK: - Stats View

struct StatsView: View {
    @EnvironmentObject var state: TranscriptionState

    var body: some View {
        HStack(spacing: 16) {
            StatCard(title: "Duration", value: formatDuration(state.sessionDuration), icon: "clock")
            StatCard(title: "Words", value: "\(state.wordCount)", icon: "text.word.spacing")
            StatCard(title: "Entries", value: "\(state.entryCount)", icon: "list.bullet")
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = Int(seconds) / 60 % 60
        let secs = Int(seconds) % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        } else {
            return String(format: "%d:%02d", minutes, secs)
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.accentColor)

            Text(value)
                .font(.title3)
                .fontWeight(.semibold)

            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.05), radius: 3, x: 0, y: 1)
    }
}

// MARK: - Recent History Preview

struct RecentHistoryPreview: View {
    @EnvironmentObject var state: TranscriptionState
    @Binding var showingHistory: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent")
                    .font(.headline)
                Spacer()
                Button("See All") {
                    showingHistory = true
                }
                .font(.subheadline)
            }

            if state.recentEntries.isEmpty {
                Text("No transcriptions yet")
                    .foregroundColor(.secondary)
                    .italic()
                    .padding()
            } else {
                ForEach(state.recentEntries.prefix(3)) { entry in
                    TranscriptionEntryRow(entry: entry)
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

struct TranscriptionEntryRow: View {
    let entry: TranscriptionEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.text)
                .lineLimit(2)
                .font(.subheadline)

            Text(entry.timestamp, formatter: dateFormatter)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 8)
    }

    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }
}

// MARK: - Control Bar

struct ControlBarView: View {
    @EnvironmentObject var state: TranscriptionState
    @Binding var isInitialized: Bool

    var body: some View {
        HStack(spacing: 24) {
            // Export Button
            Button(action: exportTranscription) {
                VStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title2)
                    Text("Export")
                        .font(.caption)
                }
            }
            .disabled(state.entryCount == 0)

            // Main Record Button
            Button(action: toggleRecording) {
                ZStack {
                    Circle()
                        .fill(state.isRecording ? Color.red : Color.accentColor)
                        .frame(width: 72, height: 72)
                        .shadow(color: (state.isRecording ? Color.red : Color.accentColor).opacity(0.4), radius: 8, x: 0, y: 4)

                    Image(systemName: state.isRecording ? "stop.fill" : "mic.fill")
                        .font(.title)
                        .foregroundColor(.white)
                }
            }
            .disabled(!isInitialized)

            // New Session Button
            Button(action: startNewSession) {
                VStack(spacing: 4) {
                    Image(systemName: "plus.circle")
                        .font(.title2)
                    Text("New")
                        .font(.caption)
                }
            }
            .disabled(state.isRecording)
        }
        .padding()
        .background(Color(.systemBackground))
    }

    private func toggleRecording() {
        if state.isRecording {
            TranscriptionCoordinator.shared.stopTranscription()
        } else {
            TranscriptionCoordinator.shared.startTranscription()
        }
    }

    private func exportTranscription() {
        if let url = PersistenceManager.shared.createExportFile() {
            let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.present(activityVC, animated: true)
            }
        }
    }

    private func startNewSession() {
        PersistenceManager.shared.startNewSession()
        state.loadRecentTranscriptions()
        state.wordCount = 0
        state.entryCount = 0
        state.sessionDuration = 0
    }
}

#Preview {
    ContentView()
        .environmentObject(TranscriptionState.shared)
}
