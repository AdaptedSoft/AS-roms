import RomCore
import SwiftUI

/// Bibliothèque DAT : DAT importés, import guidé d'un fichier ou d'un pack, retrait.
struct DatLibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: UUID?
    @State private var showImporter = false
    @State private var showGuide = false
    @State private var packURL: URL?
    @State private var confirmRemoval = false
    @State private var isImporting = false
    @State private var isDropTargeted = false
    @State private var showRedump = false
    @State private var showArcade = false

    private var selectedRecord: DatRecord? {
        selection.flatMap { model.datRecord($0) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.datRecords.isEmpty {
                    ContentUnavailableView {
                        Label("datLibrary.empty.title", systemImage: "books.vertical")
                    } description: {
                        Text("datLibrary.empty.description")
                    } actions: {
                        Button("datLibrary.import") { showImporter = true }
                            .buttonStyle(.borderedProminent)
                        DatDownloadMenu(showGuide: { showGuide = true }, showRedump: { showRedump = true }, showArcade: { showArcade = true })
                    }
                } else {
                    Table(model.datRecords, selection: $selection) {
                        TableColumn("datLibrary.column.name") { record in Text(record.name).help(record.name) }
                        .width(min: 220, ideal: 360)
                        TableColumn("datLibrary.column.source") { record in
                            Text(record.source.titleKey)
                        }
                        .width(min: 80, ideal: 110)
                        TableColumn("datLibrary.column.version", value: \.version)
                            .width(min: 100, ideal: 150)
                        TableColumn("datLibrary.column.games") { record in
                            Text(record.gameCount, format: .number)
                        }
                        .width(min: 60, ideal: 70)
                        TableColumn("datLibrary.column.parentClone") { record in
                            if record.hasParentClone {
                                Image(systemName: "checkmark")
                                    .accessibilityLabel(Text("datLibrary.parentClone.yes"))
                            }
                        }
                        .width(min: 60, ideal: 80)
                        TableColumn("datLibrary.column.imported") { record in
                            Text(record.importedAt, format: .dateTime.day().month().year().hour().minute())
                        }
                        .width(min: 120, ideal: 150)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !model.datRecords.isEmpty {
                    Text("datLibrary.footerHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.bar)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    Text("datLibrary.dropHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(.bar)
            }
            .navigationTitle("datLibrary.windowTitle")
            .onAppear { model.isDatLibraryWindowOpen = true }
            .onDisappear { model.isDatLibraryWindowOpen = false }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("datLibrary.import", systemImage: "square.and.arrow.down")
                    }
                    .disabled(isImporting)
                }
                ToolbarItem {
                    DatDownloadMenu(showGuide: { showGuide = true }, showRedump: { showRedump = true }, showArcade: { showArcade = true })
                        .help("datLibrary.download.help")
                }
                ToolbarItem {
                    Button(role: .destructive) {
                        confirmRemoval = true
                    } label: {
                        Label("datLibrary.remove", systemImage: "minus.circle")
                    }
                    .disabled(selectedRecord == nil)
                }
            }
            .overlay(alignment: .bottom) {
                if isImporting {
                    ProgressView("datLibrary.importing")
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .padding()
                }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: DatFileTypes.all, allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { handle(url) }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let accepted = urls.filter(DatFileTypes.isAccepted)
            if let url = accepted.first { handle(url) }
            // Le Finder reste sinon au premier plan, et les boutons de l'application paraissent grisés.
            NSApp.activate()
            return !accepted.isEmpty
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .sheet(item: $packURL) { url in
            DatPackImportSheet(packURL: url)
        }
        .sheet(isPresented: $showGuide) {
            DatImportGuideSheet()
        }
        .sheet(isPresented: $showRedump) {
            RedumpSheet()
        }
        .sheet(isPresented: $showArcade) {
            ArcadeDatSheet()
        }
        .confirmationDialog("datLibrary.remove.confirm.title", isPresented: $confirmRemoval, presenting: selectedRecord) { record in
            Button("datLibrary.remove.confirm.action", role: .destructive) {
                model.removeDat(record)
                selection = nil
            }
        } message: { record in
            Text("datLibrary.remove.confirm.message \(record.name)")
        }
        .alert("error.title", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("error.ok", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

extension DatLibraryView {
    /// Un fichier choisi ou déposé : pack à inventorier, ou DAT à importer directement.
    private func handle(_ url: URL) {
        if DatFileTypes.isPack(url) {
            packURL = url
        } else {
            isImporting = true
            Task {
                await model.importDat(from: url)
                isImporting = false
            }
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// Pages de téléchargement des DAT (sources listées au point 3 de SPEC.md), ouvertes dans le navigateur.
enum DatSites {
    static let noIntro = URL(string: "https://datomatic.no-intro.org/index.php?page=download")!
    static let tosec = URL(string: "https://www.tosecdev.org/downloads")!
}

/// Menu « Télécharger des DAT… » : la bonne source selon le type de machine émulée (SPEC point 1).
struct DatDownloadMenu: View {
    let showGuide: () -> Void
    let showRedump: () -> Void
    let showArcade: () -> Void

    var body: some View {
        Menu {
            Section("datSites.cartridges") {
                Link("datSites.noIntro", destination: DatSites.noIntro)
            }
            Section("datSites.discs") {
                Button("datSites.redump", action: showRedump)
            }
            Section("datSites.arcade") {
                Button("datSites.arcadeCores", action: showArcade)
            }
            Section("datSites.computers") {
                Link("datSites.tosec", destination: DatSites.tosec)
            }
            Divider()
            Button("datLibrary.guide", action: showGuide)
        } label: {
            Label("datLibrary.download", systemImage: "safari")
        }
        .fixedSize()
    }
}

/// Guide d'import : où télécharger les DAT No-Intro et TOSEC, puis comment les importer.
struct DatImportGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("datGuide.title")
                .font(.title2)
                .bold()
            Text("datGuide.families")
                .font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow { Text("datSites.cartridges"); Text("datSites.noIntro").bold() }
                GridRow { Text("datSites.discs"); Text("datSites.redump").bold() }
                GridRow { Text("datSites.arcade"); Text("datSites.arcadeCores").bold() }
                GridRow { Text("datSites.computers"); Text("datSites.tosec").bold() }
            }
            .font(.callout)
            Text("datGuide.howTo")
                .font(.headline)
            VStack(alignment: .leading, spacing: 10) {
                Label("datGuide.step1", systemImage: "1.circle")
                Label("datGuide.step2", systemImage: "2.circle")
                Label("datGuide.step3", systemImage: "3.circle")
                Label("datGuide.step4", systemImage: "4.circle")
            }
            Text("datGuide.pclone")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                Link("datGuide.openNoIntro", destination: DatSites.noIntro)
                Link("datGuide.openTosec", destination: DatSites.tosec)
                Spacer()
                Button("datGuide.close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

/// Inventaire d'un pack et import des DAT choisis.
struct DatPackImportSheet: View {
    let packURL: URL
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [DatPackEntry] = []
    @State private var statuses: [String: DatCandidateStatus] = [:]
    @State private var selected: Set<String> = []
    @State private var entryGeneration = TableGeneration()
    @State private var filter = ""
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var importingName: String?
    @State private var importedCount = 0
    @State private var summary: PackImportSummary?

    private var filteredEntries: [DatPackEntry] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return entries }
        return entries.filter {
            $0.entryName.localizedCaseInsensitiveContains(needle)
                || ($0.header?.name.localizedCaseInsensitiveContains(needle) ?? false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("datPack.title")
                .font(.title2)
                .bold()
            Text(packURL.lastPathComponent)
                .font(.callout)
                .foregroundStyle(.secondary)
            if isLoading {
                ProgressView("datPack.loading")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let loadError {
                ContentUnavailableView("datPack.error", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if let summary {
                summaryView(summary)
            } else if let importingName {
                VStack(spacing: 8) {
                    ProgressView(value: Double(importedCount), total: Double(selected.count))
                        .frame(maxWidth: 400)
                    Text("datPack.importing \(importedCount) \(selected.count)")
                    Text(importingName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                entryTable
            }
            HStack {
                if !isLoading, summary == nil, importingName == nil {
                    Text("datPack.selectedCount \(selected.count) \(entries.count)")
                        .foregroundStyle(.secondary)
                    Button("datPack.selectNewer") { selectDefaults() }
                    Button("datPack.selectNone") { selected = [] }
                }
                Spacer()
                if summary != nil {
                    Button("datGuide.close") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("newProject.cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(importingName != nil)
                    Button("datPack.import") { startImport() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(isLoading || selected.isEmpty || importingName != nil)
                }
            }
        }
        .padding(20)
        .frame(width: 760, height: 520)
        .task { await load() }
    }

    private var entryTable: some View {
        VStack(spacing: 8) {
            TextField("datPack.filter", text: $filter)
                .textFieldStyle(.roundedBorder)
            Table(filteredEntries) {
                TableColumn("") { entry in
                    Toggle("", isOn: Binding(
                        get: { selected.contains(entry.entryName) },
                        set: { isOn in
                            if isOn { selected.insert(entry.entryName) } else { selected.remove(entry.entryName) }
                        }
                    ))
                    .labelsHidden()
                    .disabled(entry.header == nil)
                }
                .width(28)
                TableColumn("datPack.column.name") { entry in
                    Text(entry.header?.name ?? entry.entryName)
                }
                TableColumn("datPack.column.version") { entry in
                    Text(entry.header?.version ?? "")
                }
                .width(min: 100, ideal: 150)
                TableColumn("datPack.column.status") { entry in
                    if let error = entry.error {
                        Label("datStatus.unreadable", systemImage: "xmark.circle")
                            .foregroundStyle(.red)
                            .help(error)
                    } else if let status = statuses[entry.entryName] {
                        Label(status.titleKey, systemImage: status.symbolName)
                            .foregroundStyle(status.color)
                    }
                }
                .width(min: 140, ideal: 180)
            }
            .id(entryGeneration.id(for: filteredEntries.map(\.id)))
        }
    }

    private func summaryView(_ summary: PackImportSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("datPack.summary.imported \(summary.imported)", systemImage: "plus.circle")
            Label("datPack.summary.replaced \(summary.replaced)", systemImage: "arrow.up.circle")
            if !summary.failed.isEmpty {
                Label("datPack.summary.failed \(summary.failed.count)", systemImage: "xmark.circle")
                    .foregroundStyle(.red)
                List(summary.failed, id: \.self) { Text($0) }
                    .frame(maxHeight: 160)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func load() async {
        do {
            let found = try await model.listDatPack(at: packURL)
            let records = model.datRecords
            var statuses: [String: DatCandidateStatus] = [:]
            for entry in found {
                if let header = entry.header {
                    statuses[entry.entryName] = model.datLibrary.status(of: header, in: records)
                }
            }
            self.entries = found
            self.statuses = statuses
            selectDefaults()
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func selectDefaults() {
        selected = Set(entries.compactMap { entry in
            guard entry.header != nil, let status = statuses[entry.entryName], status.isSelectedByDefault else { return nil }
            return entry.entryName
        })
    }

    private func startImport() {
        let names = selected
        importingName = ""
        importedCount = 0
        Task {
            let result = await model.importDatPack(at: packURL, entryNames: names) { name in
                Task { @MainActor in
                    importingName = name
                    importedCount += 1
                }
            }
            importingName = nil
            if result.failed.isEmpty {
                dismiss()
            } else {
                summary = result
            }
        }
    }
}


/// Téléchargement des DAT Redump par système, avec la version déjà importée.
struct RedumpSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var filter = ""
    @State private var busy: Set<String> = []
    @State private var messages: [String: DatDownloadResult] = [:]
    @State private var selection: String?

    private var selectedSystem: RedumpSystem? {
        selection.flatMap { slug in RedumpCatalog.systems.first { $0.slug == slug } }
    }

    private var systems: [RedumpSystem] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        let all = RedumpCatalog.systems
        guard !needle.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(needle) }
    }

    private var importedSystems: [RedumpSystem] {
        RedumpCatalog.systems.filter { model.redumpRecord(for: $0) != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("redump.title")
                .font(.title2)
                .bold()
            Text("redump.description")
                .font(.callout)
                .foregroundStyle(.secondary)
            TextField("datPack.filter", text: $filter)
                .textFieldStyle(.roundedBorder)
            Table(systems, selection: $selection) {
                TableColumn("redump.column.system") { system in Text(system.name).help(system.name) }
                TableColumn("redump.column.imported") { system in
                    if let record = model.redumpRecord(for: system) {
                        Text(record.version)
                    } else {
                        Text("redump.notImported")
                            .foregroundStyle(.secondary)
                    }
                }
                .width(min: 150, ideal: 170)
                TableColumn("redump.column.action") { system in
                    HStack {
                        if busy.contains(system.slug) {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Button {
                                download(system)
                            } label: {
                                Label(model.redumpRecord(for: system) == nil ? "redump.download" : "redump.update", systemImage: "arrow.down.circle")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        if let message = messages[system.slug] {
                            resultLabel(message)
                        }
                    }
                }
                .width(min: 220, ideal: 320)
            }
            .contextMenu(forSelectionType: String.self) { slugs in
                if let slug = slugs.first, let system = RedumpCatalog.systems.first(where: { $0.slug == slug }) {
                    Button("redump.download") { download(system) }
                }
            } primaryAction: { slugs in
                if let slug = slugs.first, let system = RedumpCatalog.systems.first(where: { $0.slug == slug }) {
                    download(system)
                }
            }
            Text("redump.hint")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button {
                    if let system = selectedSystem { download(system) }
                } label: {
                    Label(selectedSystem.map { model.redumpRecord(for: $0) == nil } ?? true ? "redump.downloadSelected" : "redump.updateSelected", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedSystem == nil || busy.contains(selection ?? ""))
                Button("redump.updateAll") {
                    for system in importedSystems { download(system) }
                }
                .disabled(importedSystems.isEmpty || !busy.isEmpty)
                Spacer()
                Button("datGuide.close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 760, height: 520)
    }

    @ViewBuilder
    private func resultLabel(_ result: DatDownloadResult) -> some View {
        switch result {
        case .added(let record):
            Label("redump.result.added \(record.gameCount)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .updated(let old, let new):
            Label("redump.result.updated \(old.version) \(new.version)", systemImage: "arrow.up.circle.fill").foregroundStyle(.green)
        case .upToDate:
            Label("redump.result.upToDate", systemImage: "checkmark.circle").foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "xmark.circle").foregroundStyle(.red)
        }
    }

    private func download(_ system: RedumpSystem) {
        guard !busy.contains(system.slug) else { return }
        busy.insert(system.slug)
        messages[system.slug] = nil
        Task {
            let result = await model.downloadRedump(system)
            messages[system.slug] = result
            busy.remove(system.slug)
        }
    }
}
