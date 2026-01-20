import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("keepAliveEnabled") private var keepAliveEnabled = true
    @AppStorage("autoRestart") private var autoRestart = true
    @AppStorage("saveInterval") private var saveInterval = 30.0
    @AppStorage("notificationsEnabled") private var notificationsEnabled = true

    var body: some View {
        NavigationView {
            List {
                // Background Settings
                Section {
                    Toggle("Keep Alive Audio", isOn: $keepAliveEnabled)

                    Toggle("Auto-Restart on Failure", isOn: $autoRestart)

                    VStack(alignment: .leading) {
                        Text("Auto-Save Interval")
                        Picker("Save Interval", selection: $saveInterval) {
                            Text("15 seconds").tag(15.0)
                            Text("30 seconds").tag(30.0)
                            Text("1 minute").tag(60.0)
                            Text("2 minutes").tag(120.0)
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                } header: {
                    Text("Background Operation")
                } footer: {
                    Text("Keep Alive Audio plays silent audio to prevent iOS from suspending the app. Recommended for reliable operation.")
                }

                // Notifications
                Section {
                    Toggle("Error Notifications", isOn: $notificationsEnabled)
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Get notified if transcription stops unexpectedly.")
                }

                // Storage
                Section {
                    HStack {
                        Text("Total Entries")
                        Spacer()
                        Text("\(PersistenceManager.shared.totalEntriesCount)")
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Text("Total Words")
                        Spacer()
                        Text("\(PersistenceManager.shared.totalWordCount)")
                            .foregroundColor(.secondary)
                    }

                    Button("Clear All Data", role: .destructive) {
                        clearAllData()
                    }
                } header: {
                    Text("Storage")
                }

                // Permissions
                Section {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                } header: {
                    Text("Permissions")
                } footer: {
                    Text("Manage microphone and speech recognition permissions in Settings.")
                }

                // About
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Text("iOS")
                        Spacer()
                        Text(UIDevice.current.systemVersion)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .onChange(of: keepAliveEnabled) { _, newValue in
            if newValue {
                KeepAliveManager.shared.startSilentAudio()
            } else {
                KeepAliveManager.shared.stopSilentAudio()
            }
        }
    }

    private func clearAllData() {
        PersistenceManager.shared.startNewSession()
        TranscriptionState.shared.loadRecentTranscriptions()
    }
}

#Preview {
    SettingsView()
}
