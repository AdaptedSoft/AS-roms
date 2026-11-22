import RomCore
import SwiftUI

/// Journal des opérations (F-09) : filtrable par action et par texte.
struct JournalView: View {
    @Environment(AppModel.self) private var model
    @State private var searchText = ""
    @State private var actionFilter: LogAction?

    private var entries: [LogEntry] {
        LogStore.filter(model.journalEntries, action: actionFilter, text: searchText).reversed()
    }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView("journal.empty", systemImage: "list.bullet.rectangle")
                } else {
                    Table(entries) {
                        TableColumn("journal.column.date") { entry in
                            Text(entry.date, format: .dateTime.day().month().year().hour().minute().second())
                        }
                        .width(min: 140, ideal: 160)
                        TableColumn("journal.column.action") { entry in
                            Text(entry.action.titleKey)
                        }
                        .width(min: 140, ideal: 180)
                        TableColumn("journal.column.details", value: \.details)
                        TableColumn("journal.column.files") { entry in
                            Text(entry.files.joined(separator: ", "))
                                .truncationMode(.middle)
                                .help(entry.files.joined(separator: "\n"))
                        }
                    }
                }
            }
            .navigationTitle("journal.windowTitle")
            .onAppear { model.isJournalWindowOpen = true }
            .onDisappear { model.isJournalWindowOpen = false }
            .searchable(text: $searchText, prompt: Text("journal.search"))
            .toolbar {
                ToolbarItem {
                    Picker("journal.filter.action", selection: $actionFilter) {
                        Text("journal.filter.all").tag(LogAction?.none)
                        Divider()
                        ForEach(LogAction.allCases, id: \.self) { action in
                            Text(action.titleKey).tag(LogAction?.some(action))
                        }
                    }
                }
                ToolbarItem {
                    Button {
                        model.reloadJournal()
                    } label: {
                        Label("journal.refresh", systemImage: "arrow.clockwise")
                    }
                }
            }
        }
    }
}
