import RomCore
import SwiftUI

extension FrontendProfile {
    var titleKey: LocalizedStringKey { dynamicKey("profile.\(rawValue)") }
}

extension OutputFormat {
    var titleKey: LocalizedStringKey { dynamicKey("format.\(rawValue)") }
}

extension PlannedStatus {
    var titleKey: LocalizedStringKey { dynamicKey("plannedStatus.\(rawValue)") }
    var symbolName: String {
        switch self {
        case .new: "plus.circle.fill"
        case .exists: "checkmark.circle"
        case .conflict: "exclamationmark.triangle.fill"
        }
    }
    var color: Color {
        switch self {
        case .new: .green
        case .exists: .secondary
        case .conflict: .orange
        }
    }
}

extension PlannedAction {
    var titleKey: LocalizedStringKey { dynamicKey("plannedAction.\(rawValue)") }
}

extension PlannedNote {
    var titleKey: LocalizedStringKey { dynamicKey("plannedNote.\(rawValue)") }
}

extension FolderComponent {
    var titleKey: LocalizedStringKey { dynamicKey("folder.\(rawValue)") }
}

extension ArcadeSetLayout {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeLayoutChoice.\(rawValue)") }
    var hintKey: LocalizedStringKey { dynamicKey("arcadeLayoutChoice.\(rawValue).hint") }
}

/// Ce dont dépend le plan de sortie : s'il change, la simulation est refaite (avenant 1.4, P-18).
private struct PlanKey: Equatable {
    var output: OutputSettings
    var selection: SelectionSettings
    var reportDate: Date?
}

/// Étape 5 : réglages de sortie à gauche, simulation (F-30) à droite. Rien n'est écrit ici.
struct OutputStepView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @State private var showTargetPicker = false
    @State private var filter = ""
    @State private var statusFilter: StatusFilter = .all

    private enum StatusFilter: Hashable, CaseIterable {
        case all, new, exists, conflict, bios, media
    }

    private var session: OutputSession? { model.outputSession(for: project.id) }
    private var report: AnalysisReport? { model.scanSession(for: project.id)?.report }
    private var settings: OutputSettings { project.output }
    private var isArcade: Bool { report?.isArcade ?? false }
    /// Le projet contient des jeux sur disque (.cue, .gdi, .ccd, .iso regroupés, ou .chd).
    private var hasDiscGames: Bool { report?.roms.contains { $0.rom.groupID != nil || $0.rom.container == .chd } ?? false }
    private var availableFormats: [OutputFormat] { settings.profile.supportedFormats.filter { $0 != .chd || hasDiscGames } }
    private var hasFoundBios: Bool { report?.bios?.contains { $0.state == .present || $0.state == .presentUnverified } ?? false }
    private var datSource: DatSource { project.datID.flatMap { model.datRecord($0) }?.source ?? .mame }

    var body: some View {
        HStack(spacing: 0) {
            settingsForm
                .frame(width: 360)
            Divider()
            simulationPane
        }
        // Le plan se recalcule seul dès qu'un réglage, la sélection ou le rapport change (P-18).
        .task(id: PlanKey(output: project.output, selection: project.selection, reportDate: report?.date)) {
            await model.loadStoredReport(for: project.id)
            guard project.output.targetPath != nil, !model.isPlanCurrent(for: project.id) else { return }
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
            await model.simulate(for: project.id)
        }
    }

    // MARK: - Réglages

    private var settingsForm: some View {
        VStack(spacing: 0) {
            Form {
                Section("output.target") {
                    if let path = settings.targetPath {
                        Text((path as NSString).abbreviatingWithTildeInPath)
                            .truncationMode(.middle)
                            .lineLimit(2)
                            .help(path)
                    } else {
                        Text("output.target.none").foregroundStyle(.secondary)
                    }
                    FlowLayout(spacing: 8) {
                        Button("output.target.choose") { showTargetPicker = true }
                        if let path = settings.targetPath {
                            Button {
                                model.revealInFinder(path: path, bookmark: settings.targetBookmark)
                            } label: {
                                Label("finder.open", systemImage: "folder")
                            }
                            .help("finder.open")
                        }
                        if let free = session?.freeSpace {
                            Text("output.freeSpace \(Text(free, format: .byteCount(style: .file)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("output.target.hint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Picker("output.profile", selection: binding(\.profile)) {
                        ForEach(FrontendProfile.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                    }
                    .labelsHidden()
                    if let folder = gamesFolder {
                        Text("output.systemFolder \(folder)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let hint = targetHint {
                        Text(hint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    GlossaryHeader(titleKey: "output.profile", term: "profile")
                }
                if isArcade {
                    Section {
                        Picker("output.arcade.layout", selection: arcadeBinding(\.layout)) {
                            ForEach(ArcadeSetLayout.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                        }
                        Text(settings.arcade.layout.hintKey)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Toggle("output.arcade.completeOnly", isOn: arcadeBinding(\.completeSetsOnly))
                        if !settings.profile.isDevice {
                        Text("output.arcade.auxiliary \(settings.profile.biosRoot + "/" + FrontendProfile.arcadeCoreFolder(for: datSource) + "/samples")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        } else if settings.profile.arcadeSystemFolder(for: datSource) != nil {
                            Text("output.arcade.auxiliary.mister")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } header: {
                        GlossaryHeader(titleKey: "output.arcade", term: "layout")
                    }
                } else {
                Section {
                    // Conversion .chd proposée seulement s'il y a des jeux sur disque (P-19).
                    Picker("output.format", selection: Binding(
                        get: { availableFormats.contains(settings.format) ? settings.format : .copy },
                        set: { value in var updated = project.output; updated.format = value; model.updateOutput(updated, for: project.id) }
                    )) {
                        ForEach(availableFormats, id: \.self) { Text($0.titleKey).tag($0) }
                    }
                    .labelsHidden()
                    if settings.format == .chd, availableFormats.contains(.chd) {
                        Text("output.format.chdHint")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    GlossaryHeader(titleKey: "output.format", term: "torrentzip")
                }
                Section("output.folders") {
                    Toggle("folder.letter", isOn: componentBinding(.letter))
                    Toggle("folder.region", isOn: componentBinding(.region))
                    Toggle("folder.publisher", isOn: componentBinding(.publisher))
                    Toggle("folder.year", isOn: componentBinding(.year))
                    if settings.folderComponents.count > 2 {
                        Text("output.folders.order.text \(settings.folderComponents.map { String(localized: String.LocalizationValue("folder." + $0.rawValue)) }.joined(separator: " / "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if settings.folderComponents.count == 2, Set(settings.folderComponents) == [.letter, .region] {
                        Picker("output.folders.order", selection: Binding(
                            get: { settings.folderComponents.first == .region },
                            set: { regionFirst in
                                var updated = settings
                                updated.folderComponents = regionFirst ? [.region, .letter] : [.letter, .region]
                                model.updateOutput(updated, for: project.id)
                            }
                        )) {
                            Text("output.folders.letterFirst").tag(false)
                            Text("output.folders.regionFirst").tag(true)
                        }
                    }
                }
                }
                // MiSTer et Analogue Pocket n'affichent pas d'images de jeux.
                if settings.profile.mediaLayout != .unsupported {
                Section("output.media") {
                    Toggle("output.media.copy", isOn: binding(\.copyMedia))
                    if settings.copyMedia {
                        // Grille qui passe à la ligne : la colonne des réglages est étroite (D-02).
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 6) {
                            ForEach([MediaKind.screenshot, .cover, .titleScreen, .marquee, .video], id: \.self) { kind in
                                Toggle(isOn: mediaKindBinding(kind)) { Text(kind.titleKey).lineLimit(1).fixedSize() }
                            }
                        }
                        .toggleStyle(.checkbox)
                        Text(mediaLayoutHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                }
                Section {
                    // Case BIOS seulement si des BIOS ont été trouvés (P-19).
                    if !isArcade, hasFoundBios {
                        Toggle(biosToggleKey, isOn: binding(\.copyBios))
                    }
                    Toggle("output.replace", isOn: binding(\.replaceExisting))
                    Text("output.replace.hint").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if session?.isPlanning == true {
                    ProgressView().controlSize(.small)
                    Text("output.simulating").foregroundStyle(.secondary)
                } else if session?.plan != nil {
                    Label("output.simulation.upToDate", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                Spacer()
                // La simulation part seule ; ce bouton relit seulement la cible (fichiers ajoutés entre-temps).
                Button {
                    Task {
                        model.outputSession(for: project.id)?.plan = nil
                        await model.simulate(for: project.id)
                    }
                } label: {
                    Label("output.simulation.refresh", systemImage: "arrow.clockwise")
                }
                .help("output.simulation.refresh.help")
                .disabled(settings.targetPath == nil || report == nil || session?.isPlanning == true)
            }
            .font(.callout)
            .padding(12)
        }
        .fileImporter(isPresented: $showTargetPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { model.chooseTarget(url, for: project.id) }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<OutputSettings, T>) -> Binding<T> {
        Binding(
            get: { project.output[keyPath: keyPath] },
            set: { value in var updated = project.output; updated[keyPath: keyPath] = value; model.updateOutput(updated, for: project.id) }
        )
    }

    /// Dossier des jeux sous la cible, d'après le profil et le DAT ; `nil` si le système n'a pas de place.
    private var gamesFolder: String? {
        let profile = settings.profile
        guard profile != .none else { return nil }
        if isArcade { return profile.arcadeSystemFolder(for: datSource).map { profile.gamesBase(systemFolder: $0) } }
        guard let datName = report?.datName ?? project.datID.flatMap({ model.datRecord($0) })?.name else { return nil }
        let folder = profile.systemFolder(forDatName: datName) ?? (profile.isDevice ? nil : FrontendProfile.fallbackSystemFolder(forDatName: datName))
        return folder.map { profile.gamesBase(systemFolder: $0) }
    }

    private var biosToggleKey: LocalizedStringKey { settings.profile.isDevice ? "output.bios.device" : "output.bios" }

    /// Dossier à choisir comme cible, pour les profils où ce n'est pas évident.
    private var targetHint: LocalizedStringKey? {
        switch settings.profile {
        case .retrodeck: "output.profile.hint.retrodeck"
        case .mister: "output.profile.hint.mister"
        case .pocket: "output.profile.hint.pocket"
        case .retrobat, .batocera, .esde, .none: nil
        }
    }

    private var mediaLayoutHint: LocalizedStringKey {
        switch settings.profile.mediaLayout {
        case .emulationStation: "output.media.hint.es"
        case .esde: "output.media.hint.esde"
        case .flat, .unsupported: "output.media.hint.flat"
        }
    }

    private func mediaKindBinding(_ kind: MediaKind) -> Binding<Bool> {
        Binding(
            get: { project.output.mediaKinds.contains(kind) },
            set: { on in
                var updated = project.output
                if on { updated.mediaKinds.insert(kind) } else { updated.mediaKinds.remove(kind) }
                model.updateOutput(updated, for: project.id)
            }
        )
    }

    private func arcadeBinding<T>(_ keyPath: WritableKeyPath<ArcadeOutputSettings, T>) -> Binding<T> {
        Binding(
            get: { project.output.arcade[keyPath: keyPath] },
            set: { value in var updated = project.output; updated.arcade[keyPath: keyPath] = value; model.updateOutput(updated, for: project.id) }
        )
    }

    private func componentBinding(_ component: FolderComponent) -> Binding<Bool> {
        Binding(
            get: { project.output.folderComponents.contains(component) },
            set: { on in
                var updated = project.output
                updated.folderComponents.removeAll { $0 == component }
                if on { updated.folderComponents.append(component) }
                model.updateOutput(updated, for: project.id)
            }
        )
    }

    // MARK: - Simulation

    @ViewBuilder
    private var simulationPane: some View {
        if report == nil {
            ContentUnavailableView {
                Label("output.noReport.title", systemImage: "waveform.path.ecg")
            } description: {
                Text("output.noReport.description")
            } actions: {
                Button("selection.noReport.action") { model.go(to: .analysis, in: project.id) }
            }
        } else if let session, let plan = session.plan {
            planView(plan, session: session)
        } else if settings.targetPath == nil {
            ContentUnavailableView {
                Label("output.noTarget.title", systemImage: "folder.badge.questionmark")
            } description: {
                Text("output.noTarget.description")
            } actions: {
                Button("output.target.choose") { showTargetPicker = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView("output.simulating")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func planView(_ plan: CopyPlan, session: OutputSession) -> some View {
        let rows = filteredItems(plan)
        return VStack(spacing: 0) {
            if let conflict = session.targetConflict {
                banner(Text(verbatim: model.describe(conflict)))
            }
            if session.targetAccessLost {
                banner("output.warning.targetLost")
            }
            if plan.warnings.contains(.unknownSystemFolder) {
                banner("output.warning.unknownSystem \(plan.systemFolder)")
            }
            if plan.warnings.contains(.formatNotYetAvailable) {
                banner("output.warning.format")
            }
            if plan.warnings.contains(.datUnavailable) {
                banner("output.warning.datUnavailable")
            }
            if plan.warnings.contains(.systemNotSupported) {
                banner("output.warning.systemNotSupported \(String(localized: String.LocalizationValue("profile." + plan.settings.profile.rawValue)))")
            }
            if !plan.unsupportedGames.isEmpty {
                banner("output.warning.unsupportedGames \(plan.unsupportedGames.count) \(plan.unsupportedGames.prefix(5).joined(separator: ", ") + (plan.unsupportedGames.count > 5 ? "…" : ""))")
            }
            if !plan.unplacedBios.isEmpty {
                banner("output.warning.unplacedBios \(plan.unplacedBios.joined(separator: ", "))")
            }
            if !plan.biosToReanalyze.isEmpty {
                banner("output.warning.biosToReanalyze \(plan.biosToReanalyze.joined(separator: ", "))")
            }
            if !plan.notCopied.isEmpty {
                banner("output.warning.notCopied \(plan.notCopied.count) \(plan.notCopied.prefix(5).joined(separator: ", ") + (plan.notCopied.count > 5 ? "…" : ""))")
            }
            if !plan.skippedSets.isEmpty {
                let names = plan.skippedSets.prefix(12).map { arcadeTitle($0) }.joined(separator: ", ") + (plan.skippedSets.count > 12 ? "…" : "")
                banner("output.warning.skippedSets \(plan.skippedSets.count) \(names)")
            }
            if let free = session.freeSpace, free < plan.bytesRequired {
                banner("output.warning.space")
            }
            HStack(spacing: 14) {
                Label("output.summary.games \(plan.gameCount)", systemImage: "gamecontroller")
                Label("output.summary.files \(plan.filesToWrite)", systemImage: "doc.badge.plus")
                let mediaCount = plan.items.filter { $0.notes.contains(.media) }.count
                if mediaCount > 0 {
                    Label("output.summary.media \(mediaCount)", systemImage: "photo")
                }
                Label {
                    Text(plan.bytesToWrite, format: .byteCount(style: .file))
                } icon: {
                    Image(systemName: "internaldrive")
                }
                if plan.skippedCount > 0 {
                    Label("output.summary.skipped \(plan.skippedCount)", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .font(.callout)
            .padding(12)
            Divider()
            HStack {
                TextField("output.filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                Picker("", selection: $statusFilter) {
                    Text("output.status.all").tag(StatusFilter.all)
                    Text("plannedStatus.new").tag(StatusFilter.new)
                    Text("plannedStatus.exists").tag(StatusFilter.exists)
                    Text("plannedStatus.conflict").tag(StatusFilter.conflict)
                    Text("output.status.bios").tag(StatusFilter.bios)
                    Text("output.status.media").tag(StatusFilter.media)
                }
                .labelsHidden()
                .fixedSize()
                Text("analysis.rowCount \(rows.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Table(rows) {
                TableColumn("output.column.status") { item in
                    Label(item.status.titleKey, systemImage: item.status.symbolName)
                        .foregroundStyle(plan.willWrite(item) ? item.status.color : Color.secondary)
                }
                .width(min: 90, ideal: 130)
                TableColumn("output.column.game") { item in
                    if isArcade, let name = item.gameName {
                        // Arcade : titre du set, puis son nom court (le nom de fichier reste le nom court).
                        Text(verbatim: arcadeTitle(name))
                            .foregroundStyle(item.isBios ? .secondary : .primary)
                            .help(name)
                    } else {
                        Text(item.isBios ? "BIOS" : (item.gameName ?? ""))
                    }
                }
                TableColumn("output.column.destination", value: \.destination)
                TableColumn("output.column.action") { item in Text(item.action.titleKey) }
                    .width(min: 70, ideal: 100)
                TableColumn("output.column.size") { item in
                    Text(item.size, format: .byteCount(style: .file)).monospacedDigit()
                }
                .width(min: 60, ideal: 80)
                TableColumn("output.column.source") { item in
                    Text((item.sourcePath as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(.secondary)
                        .truncationMode(.head)
                        .help(item.sourcePath)
                }
                TableColumn("output.column.notes") { item in
                    Text(item.notes.map { String(localized: String.LocalizationValue("plannedNote." + $0.rawValue)) }.joined(separator: ", "))
                        .foregroundStyle(.secondary)
                }
                .width(min: 80, ideal: 160)
            }
        }
    }

    /// Titre d'un set arcade (description du DAT), ou son nom court à défaut.
    private func arcadeTitle(_ name: String) -> String {
        guard let set = report?.arcade?.sets.first(where: { $0.name == name }), !set.description.isEmpty else { return name }
        return "\(set.description) (\(name))"
    }

    private func filteredItems(_ plan: CopyPlan) -> [PlannedItem] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        return plan.items.filter { item in
            switch statusFilter {
            case .all: break
            case .new: if item.status != .new { return false }
            case .exists: if item.status != .exists { return false }
            case .conflict: if item.status != .conflict { return false }
            case .bios: if !item.isBios { return false }
            case .media: if !item.notes.contains(.media) { return false }
            }
            guard !needle.isEmpty else { return true }
            return item.destination.localizedCaseInsensitiveContains(needle)
                || (item.gameName?.localizedCaseInsensitiveContains(needle) ?? false)
                || (isArcade && (item.gameName.map { arcadeTitle($0).localizedCaseInsensitiveContains(needle) } ?? false))
        }
    }

    private func banner(_ key: LocalizedStringKey) -> some View { banner(Text(key)) }

    private func banner(_ text: Text) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label { text } icon: { Image(systemName: "exclamationmark.triangle") }
                    .foregroundStyle(.orange)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.orange.opacity(0.12))
            Divider()
        }
    }
}
