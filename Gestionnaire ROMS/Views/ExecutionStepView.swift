import RomCore
import SwiftUI
import UniformTypeIdentifiers

/// Étape 6 : récapitulatif avant lancement, copie avec progression et arrêt, résultat, reprise et annulation.
/// Le rapport exportable arrive au sous-lot 4d.
struct ExecutionStepView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @State private var confirmReplace = false
    @State private var confirmUndo = false
    /// Une simulation automatique a déjà été tentée ici (évite d'attendre sans fin si elle ne peut aboutir).
    @State private var simulationTried = false
    @State private var exportDocument: DataDocument?
    @State private var exportName = ""
    @State private var exportType: UTType = .pdf

    private var plan: CopyPlan? { model.outputSession(for: project.id)?.plan }
    private var session: ExecutionSession { model.executionSession(for: project.id) }

    var body: some View {
        Group {
            if let plan {
                content(plan: plan)
            } else if project.output.targetPath != nil, !simulationTried || model.outputSession(for: project.id)?.isPlanning == true {
                // Pas de plan en mémoire (application relancée, consolidation terminée) : il est recalculé
                // ici, sans repasser par l'étape Sortie (P-21). Rien n'est écrit par la simulation (F-30).
                VStack(spacing: 12) {
                    ProgressView("output.simulating")
                    if let manifest = session.manifest {
                        resultCard(manifest).frame(maxWidth: 760)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else if let manifest = session.manifest {
                ScrollView { resultCard(manifest).padding(20) }
            } else {
                ContentUnavailableView {
                    Label("execution.noPlan.title", systemImage: "list.bullet.clipboard")
                } description: {
                    Text("execution.noPlan.description")
                } actions: {
                    Button("execution.noPlan.action") { model.go(to: .output, in: project.id) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: plan == nil) {
            guard plan == nil, project.output.targetPath != nil, !session.isBusy else { return }
            await model.simulate(for: project.id)
            simulationTried = true
        }
        .fileExporter(
            isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
            document: exportDocument,
            contentType: exportType,
            defaultFilename: exportName
        ) { result in
            switch result {
            case .success(let url):
                model.log(.reportExported, details: project.name, files: [url.path], projectID: project.id)
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Export du rapport (F-09)

    private func stateLabel(_ state: ConsolidationState) -> String {
        String(localized: String.LocalizationValue("consolidationState." + state.rawValue))
    }

    private func exportCsv(_ manifest: ConsolidationManifest) {
        let text = CsvExport.consolidationReport(
            manifest,
            headers: [String(localized: "csv.state"), String(localized: "csv.destination"), String(localized: "csv.source"), String(localized: "csv.size"), "CRC32", "SHA-1", String(localized: "csv.cloned"), String(localized: "csv.replaced"), String(localized: "csv.bios"), String(localized: "csv.error")],
            stateLabel: stateLabel, yes: String(localized: "csv.yes"), no: String(localized: "csv.no")
        )
        exportType = .commaSeparatedText
        exportName = "\(project.name) - \(String(localized: "csv.suffix.consolidation")).csv"
        exportDocument = DataDocument(data: Data(text.utf8))
    }

    private func exportPdf(_ manifest: ConsolidationManifest) {
        let date = manifest.startedAt.formatted(.dateTime.day().month().year().hour().minute())
        let status: String = manifest.isUndone ? String(localized: "pdf.status.undone")
            : manifest.isFinished ? String(localized: "pdf.status.finished")
            : String(localized: "pdf.status.interrupted")
        var blocks: [PdfReport.Block] = [
            .heading(String(localized: "pdf.summary")),
            .keyValues([
                (String(localized: "pdf.consolidation.status"), status),
                (String(localized: "pdf.consolidation.done"), String(manifest.doneCount)),
                (String(localized: "pdf.consolidation.failed"), String(manifest.failedCount)),
                (String(localized: "pdf.consolidation.pending"), String(manifest.pendingCount)),
                (String(localized: "pdf.consolidation.skipped"), String(manifest.skippedExisting)),
                (String(localized: "pdf.consolidation.bytes"), ByteCountFormatter.string(fromByteCount: manifest.bytesDone, countStyle: .file)),
                (String(localized: "pdf.consolidation.cloned"), String(manifest.clonedCount)),
            ]),
            .heading(String(localized: "pdf.section.files")),
            .table(
                headers: [String(localized: "csv.state"), String(localized: "csv.destination"), String(localized: "csv.source"), String(localized: "csv.size"), "CRC32", String(localized: "csv.error")],
                rows: manifest.records.map { [stateLabel($0.state), $0.destination, ($0.sourcePath as NSString).abbreviatingWithTildeInPath, String($0.size), $0.crc32 ?? "", $0.error ?? ""] },
                weights: [1.2, 3, 3, 0.8, 0.9, 2]
            ),
        ]
        if let names = manifest.notCopied, !names.isEmpty {
            blocks.append(.heading(String(localized: "pdf.section.notCopied")))
            blocks.append(.table(headers: [String(localized: "pdf.section.notCopied")], rows: names.map { [$0] }, weights: [1]))
        }
        if !manifest.conversionFallbacks.isEmpty {
            blocks.append(.heading(String(localized: "pdf.section.fallback")))
            blocks.append(.table(headers: [String(localized: "csv.destination"), String(localized: "csv.error")], rows: manifest.conversionFallbacks.map { [$0.destination, $0.reason] }, weights: [1, 1]))
        }
        if !manifest.undoLeftovers.isEmpty {
            blocks.append(.heading(String(localized: "execution.undo.leftovers")))
            blocks.append(.table(headers: [String(localized: "csv.destination"), String(localized: "csv.error")], rows: manifest.undoLeftovers.map { [$0.destination, undoDetail($0)] }, weights: [1, 1]))
        }
        let pdf = PdfReport(
            title: project.name,
            subtitle: String(localized: "pdf.subtitle.consolidation \((manifest.targetPath as NSString).abbreviatingWithTildeInPath) \(date)"),
            blocks: blocks,
            pageLabel: { String(localized: "pdf.page \($0)") }
        )
        exportType = .pdf
        exportName = "\(project.name) - \(String(localized: "csv.suffix.consolidation")).pdf"
        exportDocument = DataDocument(data: pdf.render())
    }

    private func content(plan: CopyPlan) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = session.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                if session.isRunning {
                    runningCard
                } else if let undo = session.undoProgress {
                    GroupBox("execution.undo.running") {
                        ProgressView(value: Double(undo.done), total: Double(max(1, undo.total)))
                            .padding(8)
                    }
                } else {
                    recapCard(plan)
                }
                if let manifest = session.manifest, !session.isBusy {
                    resultCard(manifest)
                }
            }
            .padding(20)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .confirmationDialog("execution.confirm.title", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("execution.confirm.replace") { model.startConsolidation(for: project.id, resume: false) }
            Button("execution.cancel", role: .cancel) {}
        } message: {
            Text("execution.confirm.message \(replacedCount(plan))")
        }
        .confirmationDialog("execution.undo.title", isPresented: $confirmUndo, titleVisibility: .visible) {
            Button("execution.undo.confirm", role: .destructive) { model.undoLastConsolidation(for: project.id) }
            Button("execution.cancel", role: .cancel) {}
        } message: {
            Text("execution.undo.message")
        }
    }

    private func finderButton(path: String) -> some View {
        Button {
            model.revealInFinder(path: path, bookmark: project.output.targetBookmark)
        } label: {
            Label("finder.open", systemImage: "folder")
        }
        .buttonStyle(.link)
        .help("finder.open")
    }

    private func start(_ plan: CopyPlan) -> () -> Void {
        {
            if replacedCount(plan) > 0 { confirmReplace = true } else { model.startConsolidation(for: project.id, resume: false) }
        }
    }

    private func replacedCount(_ plan: CopyPlan) -> Int {
        guard plan.settings.replaceExisting else { return 0 }
        return plan.items.filter { $0.status != .new }.count
    }

    // MARK: - Récapitulatif

    private func recapCard(_ plan: CopyPlan) -> some View {
        GroupBox("execution.recap") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("execution.target") {
                    HStack {
                        Text((plan.targetPath as NSString).abbreviatingWithTildeInPath).truncationMode(.middle).lineLimit(1)
                        finderButton(path: plan.targetPath)
                    }
                }
                LabeledContent("output.summary.games \(plan.gameCount)") { EmptyView() }
                Label("execution.files \(plan.filesToWrite)", systemImage: "doc.badge.plus")
                Label {
                    Text(plan.bytesToWrite, format: .byteCount(style: .file))
                } icon: {
                    Image(systemName: "internaldrive")
                }
                if let free = model.outputSession(for: project.id)?.freeSpace {
                    Label {
                        Text("output.freeSpace \(Text(free, format: .byteCount(style: .file)))")
                    } icon: {
                        Image(systemName: free < plan.bytesRequired ? "exclamationmark.triangle.fill" : "checkmark.circle")
                            .accessibilityLabel(Text(free < plan.bytesRequired ? "a11y.space.short" : "a11y.space.enough"))
                    }
                    .foregroundStyle(free < plan.bytesRequired ? .orange : .primary)
                }
                if replacedCount(plan) > 0 {
                    Label("execution.replacing \(replacedCount(plan))", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(.orange)
                } else if plan.skippedCount > 0 {
                    Label("execution.skipped \(plan.skippedCount)", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                if plan.warnings.contains(.formatNotYetAvailable) {
                    Label("output.warning.format", systemImage: "info.circle").foregroundStyle(.secondary)
                }
                HStack {
                    if session.canResume, let manifest = session.manifest {
                        Label("execution.interrupted \(manifest.pendingCount)", systemImage: "pause.circle")
                            .foregroundStyle(.orange)
                        Button("execution.resume") { model.startConsolidation(for: project.id, resume: true) }
                            .buttonStyle(.borderedProminent)
                    }
                    Spacer()
                    if session.canResume {
                        Button("execution.start", action: start(plan))
                            .buttonStyle(.bordered)
                            .disabled(plan.filesToWrite == 0)
                    } else {
                        Button("execution.start", action: start(plan))
                            .buttonStyle(.borderedProminent)
                            .disabled(plan.filesToWrite == 0)
                    }
                }
                .padding(.top, 4)
                if session.isInterrupted {
                    Text(session.canResume ? "execution.resume.hint" : "execution.resume.unavailable")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(8)
        }
    }

    // MARK: - En cours

    private var runningCard: some View {
        GroupBox("execution.running") {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: Double(session.progress.bytesDone), total: Double(max(1, session.progress.bytesTotal)))
                HStack {
                    Text("execution.progress \(session.progress.filesDone) \(session.progress.filesTotal)")
                    Spacer()
                    Text(session.progress.bytesDone, format: .byteCount(style: .file)) + Text(" / ") + Text(session.progress.bytesTotal, format: .byteCount(style: .file))
                }
                .font(.callout)
                .monospacedDigit()
                if let current = session.progress.currentDestination {
                    Text("execution.current \(current)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .truncationMode(.middle)
                        .lineLimit(1)
                }
                HStack {
                    if let remaining = session.remaining {
                        Text("execution.remaining \(Duration.seconds(max(60, remaining)).formatted(.units(allowed: [.hours, .minutes], width: .wide)))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("execution.stop", role: .cancel) { model.cancelConsolidation(for: project.id) }
                }
            }
            .padding(8)
        }
    }

    // MARK: - Résultat

    private func recordLine(_ destination: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(destination).lineLimit(1).truncationMode(.middle).help(destination)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func undoDetail(_ record: ConsolidationRecord) -> String {
        guard let outcome = record.undo else { return "" }
        let label = String(localized: String.LocalizationValue("undoOutcome." + outcome.rawValue))
        return record.undoError.map { label + " : " + $0 } ?? label
    }

    private func resultCard(_ manifest: ConsolidationManifest) -> some View {
        GroupBox("execution.result") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("execution.target") {
                    HStack {
                        Text((manifest.targetPath as NSString).abbreviatingWithTildeInPath).truncationMode(.middle).lineLimit(1)
                        finderButton(path: manifest.targetPath)
                    }
                }
                LabeledContent("execution.date") {
                    Text(manifest.startedAt, format: .dateTime.day().month().year().hour().minute())
                }
                Label("execution.result.done \(manifest.doneCount)", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                if manifest.clonedCount > 0 {
                    Label("execution.result.cloned \(manifest.clonedCount)", systemImage: "doc.on.doc").foregroundStyle(.secondary)
                }
                Label {
                    Text(manifest.bytesDone, format: .byteCount(style: .file))
                } icon: {
                    Image(systemName: "internaldrive")
                }
                if let names = manifest.notCopied, !names.isEmpty {
                    Label("execution.result.notCopied \(names.count) \(names.prefix(12).joined(separator: ", ") + (names.count > 12 ? "…" : ""))", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if manifest.failedCount > 0 {
                    Label("execution.result.failed \(manifest.failedCount)", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                }
                if let message = manifest.interruption {
                    Label("execution.result.journal \(message)", systemImage: "exclamationmark.octagon.fill").foregroundStyle(.red)
                } else if manifest.wasCancelled, !manifest.isUndoStarted {
                    Label("execution.result.cancelled", systemImage: "pause.circle").foregroundStyle(.orange)
                }
                if !manifest.conversionFallbacks.isEmpty {
                    Label("execution.result.fallback \(manifest.conversionFallbacks.count)", systemImage: "info.circle").foregroundStyle(.orange)
                    ForEach(manifest.conversionFallbacks.prefix(50), id: \.destination) { fallback in
                        recordLine(fallback.destination, detail: fallback.reason)
                    }
                }
                if manifest.isUndoStarted, !manifest.isUndone {
                    Label("execution.undo.incomplete", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                if !manifest.undoLeftovers.isEmpty {
                    Text("execution.undo.leftovers").font(.headline).padding(.top, 4)
                    ForEach(manifest.undoLeftovers.prefix(50)) { record in
                        recordLine(record.destination, detail: undoDetail(record))
                    }
                    if manifest.undoLeftovers.count > 50 {
                        Text("execution.listCut").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if manifest.isUndone || manifest.records.contains(where: { $0.replacedBackup != nil }) {
                    HStack {
                        Label("execution.result.undone \(manifest.undoFolder)", systemImage: "arrow.uturn.backward.circle").foregroundStyle(.secondary)
                        finderButton(path: (manifest.targetPath as NSString).appendingPathComponent(manifest.undoFolder))
                    }
                }
                let failures = manifest.records.filter { $0.state == .failed }
                if !failures.isEmpty {
                    Text("execution.errors").font(.headline).padding(.top, 4)
                    ForEach(failures.prefix(50)) { record in
                        recordLine(record.destination, detail: record.error ?? "")
                    }
                    if failures.count > 50 {
                        Text("execution.listCut").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Menu {
                        Button("execution.export.csv") { exportCsv(manifest) }
                        Button("execution.export.pdf") { exportPdf(manifest) }
                    } label: {
                        Label("execution.export", systemImage: "square.and.arrow.up")
                    }
                    .fixedSize()
                    Spacer()
                    if !manifest.isUndone, manifest.doneCount > 0, !session.isBusy {
                        Button(manifest.isUndoStarted ? "execution.undo.retry" : "execution.undo") { confirmUndo = true }
                    }
                }
                .padding(.top, 4)
            }
            .padding(8)
        }
    }
}
