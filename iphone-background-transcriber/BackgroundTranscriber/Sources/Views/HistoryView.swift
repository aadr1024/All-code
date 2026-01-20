import SwiftUI

struct HistoryView: View {
    @Environment(\.dismiss) var dismiss
    @State private var entries: [TranscriptionEntry] = []
    @State private var searchText = ""
    @State private var selectedEntry: TranscriptionEntry?

    var body: some View {
        NavigationView {
            VStack {
                // Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Search transcriptions...", text: $searchText)
                }
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .cornerRadius(10)
                .padding(.horizontal)

                // Entries List
                if filteredEntries.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        Text(searchText.isEmpty ? "No transcriptions yet" : "No results found")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(groupedEntries.keys.sorted(by: >), id: \.self) { date in
                            Section(header: Text(formatSectionDate(date))) {
                                ForEach(groupedEntries[date] ?? []) { entry in
                                    HistoryEntryRow(entry: entry)
                                        .onTapGesture {
                                            selectedEntry = entry
                                        }
                                }
                            }
                        }
                    }
                    .listStyle(InsetGroupedListStyle())
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button(action: exportAll) {
                            Label("Export All", systemImage: "square.and.arrow.up")
                        }
                        Button(action: copyAll) {
                            Label("Copy All", systemImage: "doc.on.doc")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(item: $selectedEntry) { entry in
                EntryDetailView(entry: entry)
            }
            .onAppear {
                loadEntries()
            }
        }
    }

    private var filteredEntries: [TranscriptionEntry] {
        if searchText.isEmpty {
            return entries
        }
        return entries.filter { $0.text.localizedCaseInsensitiveContains(searchText) }
    }

    private var groupedEntries: [Date: [TranscriptionEntry]] {
        Dictionary(grouping: filteredEntries) { entry in
            Calendar.current.startOfDay(for: entry.timestamp)
        }
    }

    private func formatSectionDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            return "Today"
        } else if Calendar.current.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            formatter.dateStyle = .medium
            return formatter.string(from: date)
        }
    }

    private func loadEntries() {
        entries = PersistenceManager.shared.getAllCurrentSessionEntries()
    }

    private func exportAll() {
        if let url = PersistenceManager.shared.createExportFile() {
            let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.present(activityVC, animated: true)
            }
        }
    }

    private func copyAll() {
        let text = PersistenceManager.shared.getCurrentSessionText()
        UIPasteboard.general.string = text
    }
}

// MARK: - History Entry Row

struct HistoryEntryRow: View {
    let entry: TranscriptionEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.text)
                .lineLimit(3)
                .font(.body)

            HStack {
                Image(systemName: "clock")
                    .font(.caption2)
                Text(entry.timestamp, formatter: timeFormatter)
                    .font(.caption)

                Spacer()

                Text("\(wordCount) words")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var wordCount: Int {
        entry.text.split(separator: " ").count
    }

    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter
    }
}

// MARK: - Entry Detail View

struct EntryDetailView: View {
    @Environment(\.dismiss) var dismiss
    let entry: TranscriptionEntry

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Timestamp
                    HStack {
                        Image(systemName: "clock")
                        Text(entry.timestamp, formatter: fullDateFormatter)
                    }
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                    Divider()

                    // Full Text
                    Text(entry.text)
                        .font(.body)
                        .textSelection(.enabled)

                    Divider()

                    // Stats
                    HStack(spacing: 20) {
                        VStack {
                            Text("\(wordCount)")
                                .font(.title2)
                                .fontWeight(.semibold)
                            Text("Words")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        VStack {
                            Text("\(characterCount)")
                                .font(.title2)
                                .fontWeight(.semibold)
                            Text("Characters")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding()
            }
            .navigationTitle("Transcription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: copyText) {
                        Image(systemName: "doc.on.doc")
                    }
                }
            }
        }
    }

    private var wordCount: Int {
        entry.text.split(separator: " ").count
    }

    private var characterCount: Int {
        entry.text.count
    }

    private func copyText() {
        UIPasteboard.general.string = entry.text
    }

    private var fullDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .medium
        return formatter
    }
}

#Preview {
    HistoryView()
}
