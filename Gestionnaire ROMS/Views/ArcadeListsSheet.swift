import RomCore
import SwiftUI
import UniformTypeIdentifiers

extension ArcadeGameList.Kind {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeList.\(rawValue)") }
}

extension ArcadeListImport.Resolution.Outcome {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeList.outcome.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .inCollection: "checkmark.circle.fill"
        case .notInCollection: "circle.dashed"
        case .unknown: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .inCollection: .green
        case .notInCollection: .orange
        case .unknown: .red
        }
    }
}

/// Assistant des listes arcade (F-20) : listes thématiques (critères), classiques (noms), import CSV,
/// et rapport des jeux absents de la collection, affiché avant toute copie.
struct ArcadeListsSheet: View {
    let projectID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ArcadeSelection()
    @State private var datNames: Set<String>?
    @State private var dat: DatFile?
    @State private var showImporter = false
    @State private var resolutions: [ArcadeListImport.Resolution] = []
    @State private var importedFileName = ""
    @State private var importError: String?
    @State private var exportDocument: CSVDocument?
    @State private var exportName = ""

    private var project: Project? { model.project(projectID) }
    private var entries: [GameEntry] { model.selectionSession(for: projectID)?.entries ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("arcadeList.title")
                .font(.title2)
                .bold()
            Text("arcadeList.description")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 24) {
                criteriaColumn
                namedListsColumn
            }
            Divider()
            reportSection
            HStack {
                Button("arcadeList.exportAbsent") { exportAbsent() }
                    .disabled(currentReport?.absent.isEmpty ?? true)
                Spacer()
                Button("newProject.cancel", role: .cancel) { dismiss() }
                Button("arcadeList.apply") { apply() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 820, height: 680)
        .onAppear {
            draft = project?.selection.arcade ?? ArcadeSelection()
        }
        .task {
            let loaded = await model.loadDat(for: projectID)
            dat = loaded
            datNames = loaded.map { Set($0.games.map { $0.name.lowercased() }) }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .text], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { importList(from: url) }
        }
        .fileExporter(
            isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
            document: exportDocument,
            contentType: .commaSeparatedText,
            defaultFilename: exportName
        ) { result in
            if case .failure(let error) = result { model.errorMessage = error.localizedDescription }
        }
    }

    // MARK: - Critères

    private var criteriaColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("arcadeList.criteria").font(.headline)
            Toggle("arcadeList.vertical", isOn: Binding(
                get: { draft.excludedOrientations == [.horizontal] },
                set: { draft.excludedOrientations = $0 ? [.horizontal] : [] }
            ))
            Text("arcadeList.vertical.count \(count { $0.arcade?.orientation == .vertical })")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("arcadeList.fourButtons", isOn: Binding(
                get: { draft.minButtons >= 4 },
                set: { draft.minButtons = $0 ? 4 : 0 }
            ))
            Text("arcadeList.fourButtons.count \(count { ($0.arcade?.buttons ?? 0) >= 4 })")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("arcadeList.multiplayer", isOn: Binding(
                get: { draft.minPlayers >= 2 },
                set: { draft.minPlayers = $0 ? 2 : 0 }
            ))
            Text("arcadeList.multiplayer.count \(count { ($0.arcade?.players ?? 1) >= 2 })")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("arcadeList.goodDriver", isOn: $draft.requireGoodDriver)
            Text("arcadeList.goodDriver.count \(count { $0.arcade?.isDriverGood ?? true })")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .toggleStyle(.checkbox)
        .frame(width: 300, alignment: .leading)
    }

    private func count(_ predicate: (GameEntry) -> Bool) -> Int {
        entries.filter { $0.arcade != nil && predicate($0) }.count
    }

    // MARK: - Listes nommées

    private var namedListsColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("arcadeList.named").font(.headline)
            Picker("arcadeList.named", selection: Binding(
                get: { draft.list?.kind.rawValue ?? "none" },
                set: { value in
                    if let kind = ArcadeGameList.Kind(rawValue: value), kind != .custom {
                        draft.list = ArcadeGameList(kind: kind, title: String(localized: String.LocalizationValue("arcadeList." + kind.rawValue)))
                    } else if value == "custom", !resolutions.isEmpty {
                        draft.list = ArcadeListImport.list(title: importedFileName, from: resolutions)
                    } else if value == "custom", let existing = project?.selection.arcade.list, existing.kind == .custom {
                        draft.list = existing
                    } else {
                        draft.list = nil
                    }
                }
            )) {
                Text("arcadeList.none").tag("none")
                ForEach([ArcadeGameList.Kind.top50, .top200, .eighties, .nineties], id: \.self) { kind in
                    Text(kind.titleKey).tag(kind.rawValue)
                }
                if !resolutions.isEmpty || project?.selection.arcade.list?.kind == .custom {
                    Text("arcadeList.custom \(draft.list?.kind == .custom ? draft.list?.title ?? "" : (importedFileName.isEmpty ? project?.selection.arcade.list?.title ?? "" : importedFileName))").tag("custom")
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text("arcadeList.named.hint")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button {
                    showImporter = true
                } label: {
                    Label("arcadeList.importCsv", systemImage: "square.and.arrow.down")
                }
                if let importError {
                    Text(importError).foregroundStyle(.red).font(.caption)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Rapport

    private var currentReport: ArcadeListReport? {
        guard let list = draft.list else { return nil }
        return ArcadeListReport.make(list: list, collection: entries, datNames: datNames)
    }

    @ViewBuilder
    private var reportSection: some View {
        if !resolutions.isEmpty, draft.list?.kind == .custom {
            let inCollection = resolutions.filter { $0.outcome == .inCollection }.count
            let absent = resolutions.filter { $0.outcome == .notInCollection }.count
            let unknown = resolutions.filter { $0.outcome == .unknown }.count
            Text("arcadeList.import.summary \(importedFileName) \(resolutions.count) \(inCollection) \(absent) \(unknown)")
                .font(.callout)
            Table(resolutions) {
                TableColumn("arcadeList.column.query", value: \.query)
                TableColumn("arcadeList.column.set") { Text($0.setName ?? "") }
                    .width(min: 80, ideal: 100)
                TableColumn("arcadeList.column.title") { Text($0.title ?? "") }
                TableColumn("arcadeList.column.outcome") { resolution in
                    Label(resolution.outcome.titleKey, systemImage: resolution.outcome.symbolName)
                        .foregroundStyle(resolution.outcome.color)
                }
                .width(min: 150, ideal: 190)
            }
        } else if let report = currentReport {
            Text("arcadeList.report.summary \(report.total) \(report.present.count) \(report.absent.count)")
                .font(.callout)
            if report.absent.isEmpty {
                ContentUnavailableView("arcadeList.report.none", systemImage: "checkmark.seal")
            } else {
                Table(report.absent) {
                    TableColumn("arcadeList.column.set", value: \.name)
                        .width(min: 80, ideal: 100)
                    TableColumn("arcadeList.column.title", value: \.title)
                    TableColumn("arcadeList.column.outcome") { item in
                        if item.inDat == false {
                            Label("arcadeList.absent.notInDat", systemImage: "questionmark.circle").foregroundStyle(.red)
                        } else {
                            Label("arcadeList.absent.inDat", systemImage: "circle.dashed").foregroundStyle(.orange)
                        }
                    }
                    .width(min: 170, ideal: 220)
                }
            }
        } else {
            Text("arcadeList.report.noList")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Actions

    private func importList(from url: URL) {
        importError = nil
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            importError = String(localized: "arcadeList.import.unreadable")
            return
        }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let names = ArcadeListImport.names(from: text)
        guard !names.isEmpty else {
            importError = String(localized: "arcadeList.import.empty")
            return
        }
        guard let dat else {
            importError = String(localized: "arcadeList.import.noDat")
            return
        }
        importedFileName = url.lastPathComponent
        resolutions = ArcadeListImport.resolve(names, dat: dat, collection: entries)
        draft.list = ArcadeListImport.list(title: importedFileName, from: resolutions)
        model.log(.gameListApplied, details: String(localized: "log.detail.gameList \(project?.name ?? "") \(importedFileName) \(names.count)"), files: [url.path], projectID: projectID)
    }

    private func apply() {
        guard var settings = project?.selection else { return }
        settings.arcade = draft
        model.updateSelection(settings, for: projectID)
        dismiss()
    }

    private func exportAbsent() {
        guard let report = currentReport else { return }
        let rows = report.absent.map { [$0.name, $0.title, $0.inDat == false ? String(localized: "arcadeList.absent.notInDat") : String(localized: "arcadeList.absent.inDat")] }
        let text = CsvExport.document(headers: [String(localized: "csv.set"), String(localized: "csv.title"), String(localized: "csv.status")], rows: rows)
        exportName = "\(project?.name ?? "") - \(String(localized: "arcadeList.exportAbsent.suffix")).csv"
        exportDocument = CSVDocument(text: text)
    }
}
