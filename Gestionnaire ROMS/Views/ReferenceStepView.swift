import RomCore
import SwiftUI

/// Étape 2 : choix du DAT de référence dans la bibliothèque.
struct ReferenceStepView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var filter = ""
    @State private var showImporter = false
    @State private var packURL: URL?
    @State private var isImporting = false
    @State private var isDropTargeted = false
    @State private var showGuide = false
    @State private var showRedump = false
    @State private var showArcade = false

    private var filteredRecords: [DatRecord] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return model.datRecords }
        return model.datRecords.filter { $0.name.localizedCaseInsensitiveContains(needle) }
    }

    private var selectedRecord: DatRecord? {
        project.datID.flatMap { model.datRecord($0) }
    }

    private var selection: Binding<UUID?> {
        Binding(
            get: { project.datID },
            set: { model.selectDat($0, for: project.id) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Projet importé (F-37) : son DAT n'est pas dans la bibliothèque.
            if project.datID == nil, let expected = project.expectedDat {
                Label("reference.expected \(expected.label)", systemImage: "info.circle")
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                Divider()
            }
            if model.datRecords.isEmpty {
                ContentUnavailableView {
                    Label("reference.empty.title", systemImage: "books.vertical")
                } description: {
                    Text("reference.empty.description")
                } actions: {
                    Button("reference.import") { showImporter = true }
                        .buttonStyle(.borderedProminent)
                    DatDownloadMenu(showGuide: { showGuide = true }, showRedump: { showRedump = true }, showArcade: { showArcade = true })
                    Button("reference.openLibrary") { openWindow(id: WindowID.datLibrary) }
                }
            } else {
                TextField("reference.filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                    .padding(12)
                Table(filteredRecords, selection: selection) {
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
                }
                Divider()
                detail
            }
            Divider()
            HStack {
                Button {
                    showImporter = true
                } label: {
                    Label("reference.import", systemImage: "square.and.arrow.down")
                }
                .disabled(isImporting)
                Button {
                    openWindow(id: WindowID.datLibrary)
                } label: {
                    Label("reference.openLibrary", systemImage: "books.vertical")
                }
                DatDownloadMenu(showGuide: { showGuide = true }, showRedump: { showRedump = true }, showArcade: { showArcade = true })
                if isImporting {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                if selectedRecord == nil {
                    Text("reference.nextHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding([.horizontal, .top], 12)
            // Formats acceptés, toujours visibles : rien d'autre ne disait qu'un .zip ou un .7z convient.
            Text("datLibrary.dropHint")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 12)
        }
        .onAppear(perform: autoSelect)
        .onChange(of: model.datRecords) { autoSelect() }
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
    }

    /// Un fichier choisi ou déposé : pack à inventorier, ou DAT importé et choisi pour le projet.
    private func handle(_ url: URL) {
        if DatFileTypes.isPack(url) {
            packURL = url
        } else {
            isImporting = true
            Task {
                if let record = await model.importDat(from: url) {
                    model.selectDat(record.id, for: project.id)
                }
                isImporting = false
            }
        }
    }

    /// Sans DAT choisi, le seul DAT de la bibliothèque est pris d'office.
    private func autoSelect() {
        guard project.datID == nil, project.expectedDat == nil, model.datRecords.count == 1, let only = model.datRecords.first else { return }
        model.selectDat(only.id, for: project.id)
    }

    @ViewBuilder
    private var detail: some View {
        if let record = selectedRecord {
            VStack(alignment: .leading, spacing: 6) {
                Text(record.name)
                    .font(.headline)
                HStack(spacing: 16) {
                    Label(record.source.titleKey, systemImage: "tag")
                    Label(record.version, systemImage: "number")
                    Label("datLibrary.games \(record.gameCount)", systemImage: "gamecontroller")
                    Label("datLibrary.roms \(record.romCount)", systemImage: "doc")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                if record.source == .mame || record.source == .mame2003Plus || record.source == .fbneo {
                    Label("reference.arcadeHint \(Text(record.source.titleKey))", systemImage: "cpu")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if record.source == .noIntro, !record.hasParentClone {
                    Label("reference.pcloneWarning", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                if let skipper = record.headerSkipper {
                    Label("reference.headerSkipper \(skipper)", systemImage: "scissors")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } else if project.datID != nil {
            Label("reference.missing", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .padding(12)
        } else {
            HStack(spacing: 6) {
                Text("reference.select")
                    .foregroundStyle(.secondary)
                GlossaryButton(term: "dat")
            }
            .padding(12)
        }
    }
}
