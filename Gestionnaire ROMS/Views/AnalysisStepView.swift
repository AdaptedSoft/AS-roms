import RomCore
import SwiftUI
import UniformTypeIdentifiers

extension RomStatus {
    var titleKey: LocalizedStringKey { dynamicKey("romStatus.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .matched: "checkmark.circle.fill"
        case .misnamed: "pencil.circle.fill"
        case .unknown: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .matched: .green
        case .misnamed: .orange
        case .unknown: .secondary
        }
    }
}

/// Statut affiché d'une ligne : celui d'une rom, ou l'état d'ensemble d'un jeu disque.
enum RowStatus {
    case matched, misnamed, unknown, partial

    init(_ status: RomStatus) {
        switch status {
        case .matched: self = .matched
        case .misnamed: self = .misnamed
        case .unknown: self = .unknown
        }
    }

    /// État d'ensemble d'un groupe de fichiers.
    init(group statuses: [RomStatus]) {
        if statuses.allSatisfy({ $0 == .matched }) {
            self = .matched
        } else if statuses.allSatisfy({ $0 == .unknown }) {
            self = .unknown
        } else if statuses.contains(.unknown) {
            self = .partial
        } else {
            self = .misnamed
        }
    }

    var titleKey: LocalizedStringKey {
        switch self {
        case .matched: "romStatus.matched"
        case .misnamed: "romStatus.misnamed"
        case .unknown: "romStatus.unknown"
        case .partial: "romStatus.partial"
        }
    }

    var symbolName: String {
        switch self {
        case .matched: RomStatus.matched.symbolName
        case .misnamed: RomStatus.misnamed.symbolName
        case .unknown: RomStatus.unknown.symbolName
        case .partial: "circle.lefthalf.filled"
        }
    }

    var color: Color {
        switch self {
        case .matched: .green
        case .misnamed, .partial: .orange
        case .unknown: .secondary
        }
    }
}

/// Une ligne du tableau : une rom, ou un jeu disque avec ses fichiers en enfants.
struct AnalysisRow: Identifiable {
    let id: String
    let title: String
    let status: RowStatus
    let datName: String?
    let gameName: String?
    let path: String
    let sourceID: UUID?
    let copies: Int
    let size: Int64
    let crc: String
    let header: RomHeaderKind?
    let matchedWithoutHeader: Bool
    let discKind: DiscKind?
    let children: [AnalysisRow]?

    init(rom entry: AnalyzedRom) {
        id = entry.id.uuidString
        title = entry.rom.displayName
        status = RowStatus(entry.status)
        datName = entry.datRomName
        gameName = entry.gameName
        path = entry.rom.relativePath
        sourceID = entry.rom.sourceID
        copies = entry.copies
        size = entry.rom.size
        crc = entry.rom.hashes.crc32Hex
        header = entry.rom.header
        matchedWithoutHeader = entry.matchedWithoutHeader
        discKind = nil
        children = nil
    }

    init(group id: UUID, name: String, kind: DiscKind?, entries: [AnalyzedRom]) {
        self.id = id.uuidString
        title = name
        status = RowStatus(group: entries.map(\.status))
        datName = nil
        gameName = entries.compactMap(\.gameName).first
        path = (entries.first?.rom.relativePath as NSString?)?.deletingLastPathComponent ?? ""
        sourceID = entries.first?.rom.sourceID
        copies = entries.map(\.copies).min() ?? 1
        size = entries.reduce(0) { $0 + $1.rom.size }
        crc = ""
        header = nil
        matchedWithoutHeader = false
        discKind = kind
        children = entries.map(AnalysisRow.init(rom:))
    }

    /// Lignes du rapport : jeux disques regroupés, autres roms seules, le tout trié par nom.
    static func rows(from roms: [AnalyzedRom]) -> [AnalysisRow] {
        var groups: [UUID: [AnalyzedRom]] = [:]
        var order: [UUID] = []
        var rows: [AnalysisRow] = []
        for entry in roms {
            if let groupID = entry.rom.groupID {
                if groups[groupID] == nil { order.append(groupID) }
                groups[groupID, default: []].append(entry)
            } else {
                rows.append(AnalysisRow(rom: entry))
            }
        }
        for groupID in order {
            let entries = groups[groupID] ?? []
            rows.append(AnalysisRow(group: groupID, name: entries.first?.rom.groupName ?? "", kind: entries.first?.rom.groupKind, entries: entries))
        }
        return rows.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}

extension ArcadeSetState {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeSetState.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .complete: "checkmark.circle.fill"
        case .partial: "circle.lefthalf.filled"
        case .missing: "circle.dashed"
        }
    }

    var color: Color {
        switch self {
        case .complete: .green
        case .partial: .orange
        case .missing: .secondary
        }
    }
}

extension ArcadeSetKind {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeSetKind.\(rawValue)") }
}

extension ArcadeLayout {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeLayout.\(rawValue)") }
}

extension BiosState {
    var titleKey: LocalizedStringKey { dynamicKey("biosState.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .present: "checkmark.circle.fill"
        case .invalid: "xmark.circle.fill"
        case .missing: "circle.dashed"
        case .presentUnverified: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .present: .green
        case .invalid: .red
        case .missing: .orange
        case .presentUnverified: .secondary
        }
    }
}

/// Document CSV pour l'enregistrement par le panneau système.
struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// Étape 3 : analyse des sources et comparaison au DAT (statuts, manquants, doublons, export CSV).
struct AnalysisStepView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @State private var level: ScanLevel = .quick
    @State private var filter = ""
    @State private var tab: Tab = .roms
    @State private var statusFilter: StatusFilter = .all
    @State private var romGeneration = TableGeneration()
    @State private var setGeneration = TableGeneration()
    @State private var exportDocument: CSVDocument?
    @State private var pdfDocument: DataDocument?
    @State private var pdfName = ""
    @State private var exportName = ""

    private enum Tab: Hashable {
        case roms
        case sets
        case missing
        case bios
        case issues
    }

    private enum StatusFilter: Hashable, CaseIterable {
        case all, matched, misnamed, unknown, duplicates
    }

    private enum SetStateFilter: Hashable, CaseIterable {
        case all, complete, partial, missing
    }

    private enum SetKindFilter: Hashable, CaseIterable {
        case games, bios, devices, all
    }

    @State private var setStateFilter: SetStateFilter = .all
    @State private var setKindFilter: SetKindFilter = .games

    private var session: ScanSession? { model.scanSession(for: project.id) }
    private var datRecord: DatRecord? { project.datID.flatMap { model.datRecord($0) } }

    var body: some View {
        VStack(spacing: 0) {
            if datRecord == nil {
                banner("analysis.noDat", action: "analysis.noDat.action") {
                    model.go(to: .reference, in: project.id)
                }
            } else if let report = session?.report, let datRecord, !(session?.isRunning ?? false) {
                if report.wasCancelled {
                    banner("analysis.cancelledPartial \(report.filesScanned)", action: nil) {}
                } else if !report.hasDat {
                    banner("analysis.reportNoDat \(datRecord.name)", action: nil) {}
                } else if report.datID != datRecord.id || report.datVersion != datRecord.version {
                    banner("analysis.datChanged \(report.datName ?? "") \(report.datVersion ?? "") \(datRecord.name) \(datRecord.version)", action: nil) {}
                }
            }
            if let report = session?.report, !(session?.isRunning ?? false), !report.wasCancelled {
                // Sources sans aucun fichier analysable : dossier vide, mal choisi, ou ne contenant que des fichiers ignorés.
                let scanned = Set(report.roms.map(\.rom.sourceID))
                let empty = project.sources.filter { !scanned.contains($0.id) }
                if !empty.isEmpty, empty.count == project.sources.count {
                    banner("analysis.emptyAllSources", action: "analysis.emptySources.action") {
                        model.go(to: .sources, in: project.id)
                    }
                } else if !empty.isEmpty {
                    // La source vide peut être retirée du projet d'ici (D-06) ; le dossier lui-même n'est pas touché.
                    banner("analysis.emptySources \(empty.map { project.sourceName($0.id) }.joined(separator: ", "))", action: "analysis.emptySources.action", secondary: "analysis.emptySources.remove", performSecondary: {
                        for folder in empty { model.removeSource(folder.id, from: project.id) }
                    }) {
                        model.go(to: .sources, in: project.id)
                    }
                }
            }
            controls
            Divider()
            if let session, session.isRunning {
                progressView(session)
            } else if session?.isLoadingReport == true {
                ProgressView("selection.building")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report = session?.report {
                summary(report)
                Divider()
                content(report)
            } else if project.sources.isEmpty {
                ContentUnavailableView("analysis.noSources.title", systemImage: "folder.badge.questionmark", description: Text("analysis.noSources.description"))
            } else {
                ContentUnavailableView("analysis.empty.title", systemImage: "waveform.path.ecg", description: Text("analysis.empty.description"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Analyse relancée sans clic quand le DAT ou les dossiers ont changé (P-10).
        .task(id: [project.id.uuidString, project.datID?.uuidString ?? "", datRecord?.version ?? "", project.scanSignature]) {
            await model.loadStoredReport(for: project.id)
            if let session { level = session.level }
            model.autoScanIfNeeded(projectID: project.id)
        }
        .fileExporter(
            isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
            document: exportDocument,
            contentType: .commaSeparatedText,
            defaultFilename: exportName
        ) { result in
            switch result {
            case .success(let url):
                model.log(.reportExported, details: project.name, files: [url.path], projectID: project.id)
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .fileExporter(
            isPresented: Binding(get: { pdfDocument != nil }, set: { if !$0 { pdfDocument = nil } }),
            document: pdfDocument,
            contentType: .pdf,
            defaultFilename: pdfName
        ) { result in
            switch result {
            case .success(let url):
                model.log(.reportExported, details: project.name, files: [url.path], projectID: project.id)
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Bandeaux et commandes

    private func banner(_ text: LocalizedStringKey, action: LocalizedStringKey?, secondary: LocalizedStringKey? = nil, performSecondary: (() -> Void)? = nil, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label(text, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Spacer()
                if let secondary, let performSecondary {
                    Button(secondary, action: performSecondary)
                }
                if let action {
                    Button(action, action: perform)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.orange.opacity(0.12))
            Divider()
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            controlRow
            Text(level == .quick ? "analysis.level.quick.hint" : "analysis.level.full.hint")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(12)
    }

    private var controlRow: some View {
        HStack(spacing: 12) {
            Picker("analysis.level", selection: $level) {
                Text("analysis.level.quick").tag(ScanLevel.quick)
                Text("analysis.level.full").tag(ScanLevel.full)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)
            .disabled(session?.isRunning ?? false)
            GlossaryButton(term: "hash")
            Spacer()
            if let report = session?.report, !(session?.isRunning ?? false) {
                exportMenu(report)
            }
            if session?.isRunning ?? false {
                Button("analysis.cancel", role: .cancel) {
                    model.cancelScan(projectID: project.id)
                }
            } else {
                Button {
                    model.startScan(projectID: project.id, level: level)
                } label: {
                    Label(session?.report == nil ? "analysis.start" : "analysis.restart", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(project.sources.isEmpty)
            }
        }
    }

    private func exportMenu(_ report: AnalysisReport) -> some View {
        Menu {
            Button("analysis.export.full") { export(.full, report) }
            Button("analysis.export.missing") { export(.missing, report) }
                .disabled(!report.hasDat)
            Button("analysis.export.unknown") { export(.unknown, report) }
            if report.isArcade {
                Button("analysis.export.sets") { export(.sets, report) }
            }
            Divider()
            Button("analysis.export.pdf.full") { exportPdf(.full, report) }
            Button("analysis.export.pdf.missing") { exportPdf(.missing, report) }
                .disabled(!report.hasDat)
            Button("analysis.export.pdf.unknown") { exportPdf(.unknown, report) }
            if report.isArcade {
                Button("analysis.export.pdf.sets") { exportPdf(.sets, report) }
            }
        } label: {
            Label("analysis.export", systemImage: "square.and.arrow.up")
        }
        .fixedSize()
    }

    private enum ExportKind { case full, missing, unknown, sets }

    private var setsCsvHeaders: [String] {
        [
            String(localized: "csv.set"), String(localized: "csv.description"), String(localized: "csv.kind"), String(localized: "csv.status"),
            String(localized: "csv.romsPresent"), String(localized: "csv.romsRequired"), String(localized: "csv.disksPresent"), String(localized: "csv.disksRequired"),
            String(localized: "csv.parent"), String(localized: "csv.dependencies"), String(localized: "csv.missingDependencies"),
            String(localized: "csv.year"), String(localized: "csv.manufacturer"), String(localized: "csv.players"), String(localized: "csv.buttons"), String(localized: "csv.orientation"), String(localized: "csv.locations"),
        ]
    }

    private func kindLabel(_ kind: ArcadeSetKind) -> String { String(localized: String.LocalizationValue("arcadeSetKind." + kind.rawValue)) }
    private func stateLabel(_ state: ArcadeSetState) -> String { String(localized: String.LocalizationValue("arcadeSetState." + state.rawValue)) }

    private func export(_ kind: ExportKind, _ report: AnalysisReport) {
        let sourceName: (UUID) -> String = { model.sourceName($0, in: project) }
        let text: String
        let suffix: String
        switch kind {
        case .full:
            text = CsvExport.fullReport(report, headers: [
                String(localized: "csv.status"), String(localized: "csv.game"), String(localized: "csv.datRom"),
                String(localized: "csv.file"), String(localized: "csv.entry"), String(localized: "csv.source"),
                String(localized: "csv.size"), "CRC32", "MD5", "SHA-1", String(localized: "csv.header"), String(localized: "csv.copies"), String(localized: "csv.group"),
            ], sourceName: sourceName, statusLabel: { String(localized: String.LocalizationValue("romStatus." + $0.rawValue)) })
            suffix = String(localized: "csv.suffix.full")
        case .missing:
            text = CsvExport.missingReport(report, headers: [String(localized: "csv.game"), String(localized: "csv.datRom"), String(localized: "csv.size"), "CRC32", "SHA-1"])
            suffix = String(localized: "csv.suffix.missing")
        case .unknown:
            text = CsvExport.unknownReport(report, headers: [String(localized: "csv.file"), String(localized: "csv.entry"), String(localized: "csv.source"), String(localized: "csv.size"), "CRC32", "SHA-1"], sourceName: sourceName)
            suffix = String(localized: "csv.suffix.unknown")
        case .sets:
            text = CsvExport.arcadeSetsReport(report.arcade?.sets ?? [], headers: setsCsvHeaders, kindLabel: kindLabel, stateLabel: stateLabel)
            suffix = String(localized: "csv.suffix.sets")
        }
        exportName = "\(project.name) - \(suffix).csv"
        exportDocument = CSVDocument(text: text)
    }

    /// État de la collection en PDF (F-09) : résumé puis tableau du type choisi.
    private func exportPdf(_ kind: ExportKind, _ report: AnalysisReport) {
        let sourceName: (UUID) -> String = { model.sourceName($0, in: project) }
        let status: (RomStatus) -> String = { String(localized: String.LocalizationValue("romStatus." + $0.rawValue)) }
        let date = report.date.formatted(.dateTime.day().month().year().hour().minute())
        let summary = report.summary
        var blocks: [PdfReport.Block] = [
            .heading(String(localized: "pdf.summary")),
            .keyValues([
                (String(localized: "pdf.summary.level"), String(localized: String.LocalizationValue("analysis.level." + report.level.rawValue))),
                (String(localized: "pdf.summary.files"), String(report.filesScanned)),
                (String(localized: "pdf.summary.matched"), String(summary.matched)),
                (String(localized: "pdf.summary.misnamed"), String(summary.misnamed)),
                (String(localized: "pdf.summary.unknown"), String(summary.unknown)),
                (String(localized: "pdf.summary.missing"), String(summary.missing)),
                (String(localized: "pdf.summary.duplicates"), String(summary.duplicates)),
                (String(localized: "pdf.summary.games"), "\(summary.gamesComplete) / \(summary.gamesTotal)"),
            ]),
        ]
        if let arcade = report.arcade {
            blocks.append(.keyValues([
                (String(localized: "pdf.summary.layout"), String(localized: String.LocalizationValue("arcadeLayout." + arcade.summary.layout.rawValue))),
                (String(localized: "pdf.summary.bios"), "\(arcade.summary.biosComplete) / \(arcade.summary.biosTotal)"),
                (String(localized: "pdf.summary.devices"), "\(arcade.summary.devicesComplete) / \(arcade.summary.devicesTotal)"),
            ]))
        }
        let suffix: String
        switch kind {
        case .full:
            suffix = String(localized: "csv.suffix.full")
            blocks.append(.heading(String(localized: "pdf.section.roms")))
            blocks.append(.table(
                headers: [String(localized: "csv.status"), String(localized: "csv.game"), String(localized: "csv.datRom"), String(localized: "csv.file"), String(localized: "csv.source"), String(localized: "csv.size"), "CRC32"],
                rows: report.roms.map { [status($0.status), $0.gameName ?? "", $0.datRomName ?? "", $0.rom.relativePath + ($0.rom.entryName.map { " › " + $0 } ?? ""), sourceName($0.rom.sourceID), String($0.rom.size), $0.rom.hashes.crc32Hex] },
                weights: [1.1, 2.6, 2.6, 2.8, 1.4, 0.9, 0.9]
            ))
        case .missing:
            suffix = String(localized: "csv.suffix.missing")
            blocks.append(.heading(String(localized: "pdf.section.missing")))
            blocks.append(.table(
                headers: [String(localized: "csv.game"), String(localized: "csv.datRom"), String(localized: "csv.size"), "CRC32", "SHA-1"],
                rows: report.missing.map { [$0.gameName, $0.romName, $0.size.map(String.init) ?? "", $0.crc32 ?? "", $0.sha1 ?? ""] },
                weights: [3, 3, 0.8, 1, 2.5]
            ))
        case .unknown:
            suffix = String(localized: "csv.suffix.unknown")
            blocks.append(.heading(String(localized: "pdf.section.unknown")))
            blocks.append(.table(
                headers: [String(localized: "csv.file"), String(localized: "csv.entry"), String(localized: "csv.source"), String(localized: "csv.size"), "CRC32"],
                rows: report.roms.filter { $0.status == .unknown }.map { [$0.rom.relativePath, $0.rom.entryName ?? "", sourceName($0.rom.sourceID), String($0.rom.size), $0.rom.hashes.crc32Hex] },
                weights: [3.5, 2, 1.5, 0.8, 1]
            ))
        case .sets:
            suffix = String(localized: "csv.suffix.sets")
            blocks.append(.heading(String(localized: "pdf.section.sets")))
            blocks.append(.table(
                headers: [String(localized: "csv.status"), String(localized: "csv.set"), String(localized: "csv.description"), String(localized: "csv.kind"), String(localized: "csv.roms"), String(localized: "csv.parent"), String(localized: "csv.missingDependencies"), String(localized: "csv.year")],
                rows: (report.arcade?.sets ?? []).map { [stateLabel($0.state), $0.name, $0.description, kindLabel($0.kind), "\($0.romsPresent)/\($0.romsRequired)", $0.cloneOf ?? "", $0.missingDependencies.joined(separator: " "), $0.year ?? ""] },
                weights: [1, 1.2, 3.2, 0.9, 0.8, 1.1, 1.4, 0.6]
            ))
        }
        let pdf = PdfReport(
            title: project.name,
            subtitle: String(localized: "pdf.subtitle.analysis \(report.datName ?? "—") \(report.datVersion ?? "—") \(date)"),
            blocks: blocks,
            pageLabel: { String(localized: "pdf.page \($0)") }
        )
        pdfName = "\(project.name) - \(suffix).pdf"
        pdfDocument = DataDocument(data: pdf.render())
    }

    // MARK: - Progression

    private func progressView(_ session: ScanSession) -> some View {
        VStack(spacing: 12) {
            if session.phase == .matching {
                ProgressView()
                Text("analysis.matching")
                    .font(.headline)
            } else {
                ProgressView(value: session.progress.fraction)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 480)
                Text("analysis.progress \(session.progress.filesDone) \(session.progress.filesTotal)")
                    .font(.headline)
                Text(session.progress.currentPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
                    .lineLimit(1)
                    .frame(maxWidth: 480)
                HStack(spacing: 16) {
                    Label("analysis.summary.roms \(session.progress.romsFound)", systemImage: "gamecontroller")
                    Label("analysis.summary.issues \(session.progress.issueCount)", systemImage: "exclamationmark.triangle")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // MARK: - Résumé

    private func summary(_ report: AnalysisReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if report.hasDat {
                FlowLayout {
                    stat("analysis.summary.matched \(report.summary.matched)", systemImage: RomStatus.matched.symbolName, color: .green)
                    stat("analysis.summary.misnamed \(report.summary.misnamed)", systemImage: RomStatus.misnamed.symbolName, color: .orange)
                    stat("analysis.summary.unknown \(report.summary.unknown)", systemImage: RomStatus.unknown.symbolName, color: .secondary)
                    stat("analysis.summary.missing \(report.summary.missing)", systemImage: "xmark.circle", color: report.summary.missing == 0 ? .secondary : .red)
                    stat("analysis.summary.duplicates \(report.summary.duplicates)", systemImage: "doc.on.doc", color: report.summary.duplicates == 0 ? .secondary : .purple)
                    stat("analysis.summary.games \(report.summary.gamesComplete) \(report.summary.gamesTotal)", systemImage: "gamecontroller", color: .primary)
                    if let bios = report.bios {
                        let problems = bios.filter { $0.entry.required && ($0.state == .missing || $0.state == .invalid) }.count
                        stat("analysis.summary.bios \(problems)", systemImage: "cpu", color: problems == 0 ? .secondary : .red)
                    }
                }
                .font(.body)
            }
            if let arcade = report.arcade {
                FlowLayout {
                    HStack(spacing: 5) {
                        stat("analysis.summary.layout \(Text(arcade.summary.layout.titleKey))", systemImage: "square.stack.3d.up", color: .primary)
                        GlossaryButton(term: "layout")
                    }
                    stat("analysis.summary.arcadeBios \(arcade.summary.biosComplete) \(arcade.summary.biosTotal)", systemImage: "memorychip", color: arcade.summary.biosComplete == arcade.summary.biosTotal ? .secondary : .orange)
                    stat("analysis.summary.devices \(arcade.summary.devicesComplete) \(arcade.summary.devicesTotal)", systemImage: "cpu", color: arcade.summary.devicesComplete == arcade.summary.devicesTotal ? .secondary : .orange)
                    stat("analysis.summary.partialGames \(arcade.summary.gamesPartial)", systemImage: "circle.lefthalf.filled", color: arcade.summary.gamesPartial == 0 ? .secondary : .orange)
                }
                .font(.body)
            }
            FlowLayout {
                stat("analysis.summary.files \(report.filesScanned)", systemImage: "doc", color: .secondary)
                stat("analysis.summary.roms \(report.roms.count)", systemImage: "gamecontroller", color: .secondary)
                stat("analysis.summary.cacheHits \(report.cacheHits)", systemImage: "bolt", color: .secondary)
                stat("analysis.summary.issues \(report.issues.count)", systemImage: "exclamationmark.triangle", color: report.issues.isEmpty ? .secondary : .orange)
                Label {
                    Text(Duration.seconds(report.duration), format: .units(allowed: [.minutes, .seconds, .milliseconds], width: .abbreviated, maximumUnitCount: 2))
                } icon: {
                    Image(systemName: "clock")
                }
                .foregroundStyle(.secondary)
                Label {
                    Text(report.date, format: .dateTime.day().month().hour().minute())
                } icon: {
                    Image(systemName: "calendar")
                }
                .foregroundStyle(.secondary)
                if report.wasCancelled {
                    Label("analysis.cancelled", systemImage: "stop.circle")
                        .foregroundStyle(.orange)
                }
            }
            .font(.callout)
            HStack {
                Picker("analysis.tab", selection: $tab) {
                    Text("analysis.tab.roms").tag(Tab.roms)
                    if report.isArcade {
                        Text("analysis.tab.sets").tag(Tab.sets)
                    }
                    if report.hasDat {
                        Text("analysis.tab.missing").tag(Tab.missing)
                    }
                    if report.bios != nil {
                        Text("analysis.tab.bios").tag(Tab.bios)
                    }
                    Text("analysis.tab.issues").tag(Tab.issues)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .labelsHidden()
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func stat(_ key: LocalizedStringKey, systemImage: String, color: Color) -> some View {
        Label(key, systemImage: systemImage)
            .foregroundStyle(color)
    }

    // MARK: - Contenu

    @ViewBuilder
    private func content(_ report: AnalysisReport) -> some View {
        switch tab {
        case .roms:
            romTable(report)
        case .sets:
            setsTable(report.arcade?.sets ?? [])
        case .missing:
            missingTable(report.missing)
        case .bios:
            biosTable(report.bios ?? [])
        case .issues:
            issueTable(report.issues)
        }
    }

    private func matchesFilters(_ entry: AnalyzedRom, needle: String) -> Bool {
        switch statusFilter {
        case .all: break
        case .matched where entry.status != .matched: return false
        case .misnamed where entry.status != .misnamed: return false
        case .unknown where entry.status != .unknown: return false
        case .duplicates where !entry.isDuplicate: return false
        default: break
        }
        guard !needle.isEmpty else { return true }
        return entry.rom.displayName.localizedCaseInsensitiveContains(needle)
            || entry.rom.relativePath.localizedCaseInsensitiveContains(needle)
            || (entry.rom.groupName?.localizedCaseInsensitiveContains(needle) ?? false)
            || (entry.gameName?.localizedCaseInsensitiveContains(needle) ?? false)
            || entry.rom.hashes.crc32Hex.localizedCaseInsensitiveContains(needle)
            || (entry.rom.hashes.sha1?.localizedCaseInsensitiveContains(needle) ?? false)
    }

    private func filteredRows(_ report: AnalysisReport) -> [AnalysisRow] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        let kept = report.roms.filter { matchesFilters($0, needle: needle) }
        // Un jeu disque garde tous ses fichiers dès qu'un seul passe le filtre.
        // (Ensembles : avec 10 000 roms, une recherche linéaire par rom bloquait l'interface.)
        let keptGroups = Set(kept.compactMap(\.rom.groupID))
        let keptIDs = Set(kept.map(\.id))
        let withGroups = report.roms.filter { entry in
            if let groupID = entry.rom.groupID { return keptGroups.contains(groupID) }
            return keptIDs.contains(entry.id)
        }
        return AnalysisRow.rows(from: withGroups)
    }

    private func romTable(_ report: AnalysisReport) -> some View {
        let rows = filteredRows(report)
        return VStack(spacing: 0) {
            HStack {
                Picker("analysis.statusFilter", selection: $statusFilter) {
                    Text("analysis.statusFilter.all").tag(StatusFilter.all)
                    if report.hasDat {
                        Text("romStatus.matched").tag(StatusFilter.matched)
                        Text("romStatus.misnamed").tag(StatusFilter.misnamed)
                        Text("romStatus.unknown").tag(StatusFilter.unknown)
                        Text("analysis.statusFilter.duplicates").tag(StatusFilter.duplicates)
                    }
                }
                .frame(maxWidth: 260)
                TextField("analysis.filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                Text("analysis.rowCount \(rows.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Table(of: AnalysisRow.self) {
                TableColumn("analysis.column.status") { row in
                    Label(row.status.titleKey, systemImage: row.status.symbolName)
                        .foregroundStyle(row.status.color)
                }
                .width(min: 110, ideal: 130)
                TableColumn("analysis.column.name") { row in
                    HStack(spacing: 6) {
                        if let kind = row.discKind {
                            Image(systemName: "opticaldisc")
                                .foregroundStyle(.secondary)
                                .help(Text(dynamicKey("discKind.\(kind.rawValue)")))
                                .accessibilityLabel(Text(dynamicKey("discKind.\(kind.rawValue)")))
                        }
                        Text(row.title)
                            .fontWeight(row.children == nil ? .regular : .semibold)
                            .help(row.title)
                    }
                }
                TableColumn("analysis.column.datName") { row in
                    if row.status == .misnamed, let name = row.datName {
                        Text(name).help(name)
                    } else if let game = row.gameName, row.status == .matched || row.children != nil {
                        Text(game)
                            .foregroundStyle(.secondary)
                            .help(game)
                    }
                }
                TableColumn("analysis.column.container") { row in
                    Text(row.path)
                        .truncationMode(.middle)
                        .help(row.path)
                }
                TableColumn("analysis.column.source") { row in
                    if let sourceID = row.sourceID {
                        Text(model.sourceName(sourceID, in: project))
                    }
                }
                .width(min: 70, ideal: 110)
                TableColumn("analysis.column.copies") { row in
                    if row.copies > 1 {
                        Label("\(row.copies)", systemImage: "doc.on.doc")
                            .foregroundStyle(.purple)
                    }
                }
                .width(min: 50, ideal: 60)
                TableColumn("analysis.column.size") { row in
                    Text(row.size, format: .byteCount(style: .file))
                }
                .width(min: 70, ideal: 80)
                TableColumn("analysis.column.crc") { row in
                    Text(row.crc)
                        .monospaced()
                }
                .width(min: 80, ideal: 90)
                TableColumn("analysis.column.header") { row in
                    if let header = row.header {
                        Text(dynamicKey("header.\(header.rawValue)"))
                            .foregroundStyle(row.matchedWithoutHeader ? .primary : .secondary)
                    }
                }
                .width(min: 60, ideal: 80)
            } rows: {
                ForEach(rows) { row in
                    if let children = row.children {
                        DisclosureTableRow(row) {
                            ForEach(children) { child in
                                TableRow(child)
                            }
                        }
                    } else {
                        TableRow(row)
                    }
                }
            }
            .id(romGeneration.id(for: rows.map(\.id)))
        }
    }

    private func filteredSets(_ sets: [ArcadeSet]) -> [ArcadeSet] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        return sets.filter { set in
            switch setKindFilter {
            case .games where set.kind != .game || !set.isPlayable: return false
            case .bios where set.kind != .bios: return false
            case .devices where set.kind != .device: return false
            default: break
            }
            switch setStateFilter {
            case .complete where set.state != .complete: return false
            case .partial where set.state != .partial: return false
            case .missing where set.state != .missing: return false
            default: break
            }
            guard !needle.isEmpty else { return true }
            return set.name.localizedCaseInsensitiveContains(needle)
                || set.description.localizedCaseInsensitiveContains(needle)
                || (set.manufacturer?.localizedCaseInsensitiveContains(needle) ?? false)
                || (set.cloneOf?.localizedCaseInsensitiveContains(needle) ?? false)
        }
        // Ordre alphabétique des titres, et non celui du DAT (D-05).
        .sorted { lhs, rhs in
            let order = lhs.description.localizedCaseInsensitiveCompare(rhs.description)
            return order == .orderedSame ? lhs.name < rhs.name : order == .orderedAscending
        }
    }

    /// Sets arcade (lot 5) : état de chaque set, roms présentes sur exigées, dépendances manquantes.
    private func setsTable(_ sets: [ArcadeSet]) -> some View {
        let rows = filteredSets(sets)
        return VStack(spacing: 0) {
            HStack {
                Picker("analysis.setKind", selection: $setKindFilter) {
                    Text("analysis.setKind.games").tag(SetKindFilter.games)
                    Text("analysis.setKind.bios").tag(SetKindFilter.bios)
                    Text("analysis.setKind.devices").tag(SetKindFilter.devices)
                    Text("analysis.setKind.all").tag(SetKindFilter.all)
                }
                .frame(maxWidth: 200)
                Picker("analysis.setState", selection: $setStateFilter) {
                    Text("analysis.statusFilter.all").tag(SetStateFilter.all)
                    Text("arcadeSetState.complete").tag(SetStateFilter.complete)
                    Text("arcadeSetState.partial").tag(SetStateFilter.partial)
                    Text("arcadeSetState.missing").tag(SetStateFilter.missing)
                }
                .frame(maxWidth: 200)
                TextField("analysis.filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                Text("analysis.rowCount \(rows.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Table(rows) {
                TableColumn("analysis.column.status") { set in
                    Label(set.state.titleKey, systemImage: set.state.symbolName)
                        .foregroundStyle(set.state.color)
                }
                .width(min: 100, ideal: 110)
                TableColumn("analysis.column.set", value: \.name)
                    .width(min: 80, ideal: 100)
                TableColumn("analysis.column.description") { set in Text(set.description).help(set.description) }
                // Le type n'est une colonne que si tous les types sont affichés (D-05).
                if setKindFilter == .all {
                    TableColumn("analysis.column.kind") { set in
                        Text(set.kind.titleKey)
                            .foregroundStyle(set.kind == .game ? .primary : .secondary)
                    }
                    .width(min: 70, ideal: 90)
                }
                TableColumn("analysis.column.roms") { set in
                    Text(verbatim: set.disksRequired > 0 ? "\(set.romsPresent)/\(set.romsRequired) + \(set.disksPresent)/\(set.disksRequired)" : "\(set.romsPresent)/\(set.romsRequired)")
                        .monospacedDigit()
                        .foregroundStyle(set.romsPresent < set.romsRequired || set.disksPresent < set.disksRequired ? .orange : .secondary)
                }
                .width(min: 70, ideal: 90)
                TableColumn("analysis.column.parent") { set in
                    Text(set.cloneOf ?? "")
                        .foregroundStyle(.secondary)
                }
                .width(min: 70, ideal: 90)
                TableColumn("analysis.column.missingDependencies") { set in
                    Text(set.missingDependencies.joined(separator: ", "))
                        .foregroundStyle(.orange)
                }
                .width(min: 90, ideal: 120)
                TableColumn("analysis.column.year") { set in
                    Text(set.year ?? "")
                        .foregroundStyle(.secondary)
                }
                .width(min: 50, ideal: 55)
                TableColumn("analysis.column.manufacturer") { set in
                    Text(set.manufacturer ?? "")
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 130)
                TableColumn("analysis.column.location") { set in
                    Text(set.locations.first ?? "")
                        .truncationMode(.middle)
                        .help(set.locations.joined(separator: "\n"))
                }
                .width(min: 100, ideal: 160)
            }
            .id(setGeneration.id(for: rows.map(\.id)))
        }
    }

    private func missingTable(_ missing: [MissingRom]) -> some View {
        Group {
            if missing.isEmpty {
                ContentUnavailableView("analysis.missing.none", systemImage: "checkmark.seal")
            } else {
                Table(missing) {
                    TableColumn("analysis.column.game", value: \.gameName)
                    TableColumn("analysis.column.datName", value: \.romName)
                    TableColumn("analysis.column.size") { rom in
                        if let size = rom.size {
                            Text(size, format: .byteCount(style: .file))
                        }
                    }
                    .width(min: 70, ideal: 80)
                    TableColumn("analysis.column.crc") { rom in
                        Text(rom.crc32 ?? "")
                            .monospaced()
                    }
                    .width(min: 80, ideal: 90)
                }
            }
        }
    }

    private func biosTable(_ statuses: [BiosStatus]) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("analysis.bios.hint")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                if project.biosFolders.isEmpty {
                    Button("analysis.bios.addFolder") {
                        model.go(to: .sources, in: project.id)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Table(statuses) {
                TableColumn("analysis.bios.column.state") { status in
                    Label(status.state.titleKey, systemImage: status.state.symbolName)
                        .foregroundStyle(status.state.color)
                }
                .width(min: 130, ideal: 150)
                TableColumn("analysis.bios.column.file", value: \.entry.fileName)
                    .width(min: 120, ideal: 160)
                TableColumn("analysis.bios.column.description") { status in
                    Text(status.entry.localizedDescription)
                }
                TableColumn("analysis.bios.column.required") { status in
                    Text(status.entry.required ? "analysis.bios.required" : "analysis.bios.optional")
                        .foregroundStyle(status.entry.required ? .primary : .secondary)
                }
                .width(min: 80, ideal: 90)
                TableColumn("analysis.bios.column.found") { status in
                    Text(status.foundPath ?? "")
                        .truncationMode(.middle)
                        .help(status.foundPath ?? "")
                }
            }
        }
    }

    private func issueTable(_ issues: [ScanIssue]) -> some View {
        Group {
            if issues.isEmpty {
                ContentUnavailableView("analysis.issues.none", systemImage: "checkmark.circle")
            } else {
                Table(issues) {
                    TableColumn("analysis.column.file") { issue in
                        Text(issue.containerPath)
                            .truncationMode(.middle)
                            .help(issue.containerPath)
                    }
                    TableColumn("analysis.column.entry") { issue in
                        Text(issue.entryName ?? "")
                    }
                    TableColumn("analysis.column.message", value: \.message)
                }
            }
        }
    }
}
