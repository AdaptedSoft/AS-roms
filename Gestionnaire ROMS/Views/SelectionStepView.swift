import RomCore
import SwiftUI

extension NameFlag {
    var titleKey: LocalizedStringKey { dynamicKey("nameFlag.\(rawValue)") }
}

extension GameGenre {
    var titleKey: LocalizedStringKey { dynamicKey("gameGenre.\(rawValue)") }
}

extension ScreenOrientation {
    var titleKey: LocalizedStringKey { dynamicKey("orientation.\(rawValue)") }
}

extension ExclusionReason {
    var text: Text {
        switch self {
        case .category(let flag): Text("exclusion.category \(Text(flag.titleKey))")
        case .genre(let genre): Text("exclusion.genre \(Text(genre.titleKey))")
        case .incomplete: Text("exclusion.incomplete")
        case .unknown: Text("exclusion.unknown")
        case .notVerified: Text("exclusion.notVerified")
        case .region(let region): Text("exclusion.region \(region)")
        case .notPreferredVersion(let winner): Text("exclusion.notPreferred \(winner)")
        case .alwaysExcluded: Text("exclusion.alwaysExcluded")
        case .orientation(let orientation): Text("exclusion.orientation \(Text(orientation.titleKey))")
        case .players(let players): Text("exclusion.players \(players)")
        case .buttons(let buttons): Text("exclusion.buttons \(buttons)")
        case .imperfectDriver(let status): Text("exclusion.imperfectDriver \(status)")
        case .notInList(let title): Text("exclusion.notInList \(title)")
        case .year(let year): Text("exclusion.year \(String(year))")
        }
    }
}

/// Lignes affichées dans la table de sélection.
enum SelectionVisibility: String {
    case all, included, excluded
}

/// Étape 4 : sélection des jeux. Lot 3a : liste, colonnes configurables, exclusions par catégorie et genre.
struct SelectionStepView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @AppStorage("selectionColumns") private var columns = TableColumnCustomization<GameEntry>()
    @State private var filter = ""
    /// Lignes affichées : toutes, retenues seulement ou exclues seulement (mémorisé).
    @AppStorage("selectionVisibility") private var visibility = SelectionVisibility.all
    @State private var showExclusions = false
    @State private var showRules = false
    @State private var showArcadeLists = false
    @State private var showOnlineMedia = false
    @State private var isSavingFilter = false
    /// Région affichée (filtre de vue, sans effet sur la sélection) ; vide = toutes.
    @State private var regionFilter = ""
    /// Fichiers inconnus du DAT montrés dans la liste ; masqués par défaut (P-15).
    @State private var showUnknown = false

    private var session: SelectionSession? { model.selectionSession(for: project.id) }
    private var report: AnalysisReport? { model.scanSession(for: project.id)?.report }
    /// Collection arcade : jeux issus d'un DAT MAME / FBNeo (lot 5).
    private var isArcade: Bool { report?.isArcade ?? false }

    var body: some View {
        Group {
            if report == nil {
                ContentUnavailableView {
                    Label("selection.noReport.title", systemImage: "waveform.path.ecg")
                } description: {
                    Text("selection.noReport.description")
                } actions: {
                    Button("selection.noReport.action") { model.go(to: .analysis, in: project.id) }
                }
            } else if let session, !session.isBuilding, let result = session.result {
                content(session: session, result: result)
            } else {
                ProgressView("selection.building")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: report?.date) {
            await model.buildSelection(for: project.id)
        }
        .task(id: project.sources.map(\.path) + project.mediaFolders.map(\.path)) {
            await model.buildMedia(for: project.id)
        }
    }

    // MARK: - Contenu

    private func content(session: SelectionSession, result: SelectionResult) -> some View {
        let decisions = Dictionary(result.decisions.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = filteredEntries(session.entries, decisions: decisions)
        return VStack(spacing: 0) {
            controls(result: result, total: session.entries.count)
            Divider()
            HStack {
                TextField("selection.filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                Picker("selection.region.filter", selection: $regionFilter) {
                    Text("selection.region.all").tag("")
                    ForEach(regions(in: session.entries), id: \.self) { region in
                        Text(region).tag(region)
                    }
                }
                .labelsHidden()
                .fixedSize()
                Picker("", selection: $visibility) {
                    Text("selection.show.all").tag(SelectionVisibility.all)
                    Text("selection.show.included").tag(SelectionVisibility.included)
                    Text("selection.show.excluded").tag(SelectionVisibility.excluded)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Text("analysis.rowCount \(rows.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            unknownLine(session.entries)
            GameTable(
                rows: rows,
                decisions: decisions,
                project: project,
                isArcade: isArcade,
                selection: Binding(get: { session.selectedGames }, set: { session.selectedGames = $0 }),
                columns: $columns
            )
        }
    }

    private func filteredEntries(_ entries: [GameEntry], decisions: [String: SelectionDecision]) -> [GameEntry] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            switch visibility {
            case .all: break
            case .included: if decisions[entry.name]?.included != true { return false }
            case .excluded: if decisions[entry.name]?.included != false { return false }
            }
            // Inconnus masqués par défaut, sauf si la sélection les inclut (ils seraient copiés sans être vus).
            if entry.isUnknown, !showUnknown, !project.selection.includeUnknown { return false }
            if !regionFilter.isEmpty, !entry.parsed.regions.contains(regionFilter) { return false }
            guard !needle.isEmpty else { return true }
            return entry.name.localizedCaseInsensitiveContains(needle)
                || entry.parsed.title.localizedCaseInsensitiveContains(needle)
                || entry.parsed.regions.contains { $0.localizedCaseInsensitiveContains(needle) }
                || (entry.cloneOf?.localizedCaseInsensitiveContains(needle) ?? false)
                || (entry.publisher?.localizedCaseInsensitiveContains(needle) ?? false)
                || (entry.year?.localizedCaseInsensitiveContains(needle) ?? false)
        }
    }

    /// Ligne « n fichiers inconnus » avec son bouton Afficher / Masquer (P-15).
    @ViewBuilder
    private func unknownLine(_ entries: [GameEntry]) -> some View {
        let count = entries.filter(\.isUnknown).count
        if count > 0, !project.selection.includeUnknown {
            HStack(spacing: 8) {
                Label(showUnknown ? "selection.unknown.shown \(count)" : "selection.unknown.hidden \(count)", systemImage: "questionmark.circle")
                    .foregroundStyle(.secondary)
                // Vrai bouton, et non un lien discret : l'utilisateur ne le trouvait pas (15 novembre 2026).
                Button {
                    showUnknown.toggle()
                } label: {
                    Label(showUnknown ? "selection.unknown.hide" : "selection.unknown.show", systemImage: showUnknown ? "eye.slash" : "eye")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer()
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }

    /// Régions présentes dans la collection, triées, les plus fréquentes d'abord.
    private func regions(in entries: [GameEntry]) -> [String] {
        var counts: [String: Int] = [:]
        for entry in entries { for region in entry.parsed.regions { counts[region, default: 0] += 1 } }
        return counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
    }

    // MARK: - Réglages

    /// Titre d'une colonne du panneau avec les boutons « Tout » et « Aucun ».
    private func panelHeader(_ title: LocalizedStringKey, set: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            Spacer(minLength: 12)
            Button("selection.exclude.all") { set(true) }
            Button("selection.exclude.none") { set(false) }
        }
        .buttonStyle(.link)
        .font(.callout)
        .padding(.bottom, 2)
    }

    /// Cases à cocher des catégories et genres exclus, en deux colonnes.
    private var exclusionsPanel: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                panelHeader("selection.exclude.categories") { all in
                    var updated = project.selection
                    updated.excludedFlags = all ? Set(NameFlag.allCases) : []
                    model.updateSelection(updated, for: project.id)
                }
                ForEach(NameFlag.allCases, id: \.self) { flag in
                    Toggle(isOn: binding(for: flag)) { Text(flag.titleKey) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                panelHeader("selection.exclude.genres") { all in
                    var updated = project.selection
                    updated.excludedGenres = all ? Set(GameGenre.allCases) : []
                    model.updateSelection(updated, for: project.id)
                }
                ForEach(GameGenre.allCases, id: \.self) { genre in
                    Toggle(isOn: binding(for: genre)) { Text(genre.titleKey) }
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 6) {
                let present = regions(in: session?.entries ?? [])
                panelHeader("selection.exclude.regions") { all in
                    var updated = project.selection
                    updated.excludedRegions = all ? Set(present) : []
                    model.updateSelection(updated, for: project.id)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(present, id: \.self) { region in
                            Toggle(isOn: regionBinding(region)) { Text(region) }
                        }
                    }
                }
                .frame(maxHeight: 420)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("selection.exclude.other").font(.headline).padding(.bottom, 2)
                Toggle("selection.requireComplete", isOn: settingBinding(\.requireComplete))
                if !isArcade {
                    Toggle("selection.requireVerified", isOn: settingBinding(\.requireVerified))
                }
                Toggle("selection.excludeUnknown", isOn: Binding(
                    get: { !project.selection.includeUnknown },
                    set: { value in var updated = project.selection; updated.includeUnknown = !value; model.updateSelection(updated, for: project.id) }
                ))
                Text("selection.years").font(.headline).padding(.top, 10).padding(.bottom, 2)
                HStack(spacing: 6) {
                    TextField("selection.years.from", value: yearBinding(\.minYear), format: .number.grouping(.never), prompt: Text("selection.years.from"))
                        .frame(width: 64)
                    Text("selection.years.to")
                    TextField("selection.years.to", value: yearBinding(\.maxYear), format: .number.grouping(.never), prompt: Text("selection.years.to"))
                        .frame(width: 64)
                }
                .textFieldStyle(.roundedBorder)
                Text("selection.years.hint").font(.caption).foregroundStyle(.secondary)
                if isArcade {
                    Text("selection.exclude.arcade").font(.headline).padding(.top, 10).padding(.bottom, 2)
                    Toggle("selection.exclude.horizontal", isOn: orientationBinding(.horizontal))
                    Toggle("selection.exclude.vertical", isOn: orientationBinding(.vertical))
                    Toggle("arcadeList.goodDriver", isOn: arcadeBinding(\.requireGoodDriver))
                    Picker("selection.minPlayers", selection: arcadeBinding(\.minPlayers)) {
                        Text("selection.min.any").tag(0)
                        Text("selection.minPlayers.2").tag(2)
                        Text("selection.minPlayers.3").tag(3)
                        Text("selection.minPlayers.4").tag(4)
                    }
                    Picker("selection.minButtons", selection: arcadeBinding(\.minButtons)) {
                        Text("selection.min.any").tag(0)
                        Text("selection.minButtons.2").tag(2)
                        Text("selection.minButtons.3").tag(3)
                        Text("selection.minButtons.4").tag(4)
                        Text("selection.minButtons.6").tag(6)
                    }
                }
                Spacer()
            }
        }
        .toggleStyle(.checkbox)
        .padding(16)
    }

    private func yearBinding(_ keyPath: WritableKeyPath<SelectionSettings, Int>) -> Binding<Int?> {
        Binding(
            get: { project.selection[keyPath: keyPath] == 0 ? nil : project.selection[keyPath: keyPath] },
            set: { value in var updated = project.selection; updated[keyPath: keyPath] = value ?? 0; model.updateSelection(updated, for: project.id) }
        )
    }

    private func orientationBinding(_ orientation: ScreenOrientation) -> Binding<Bool> {
        Binding(
            get: { project.selection.arcade.excludedOrientations.contains(orientation) },
            set: { excluded in
                var updated = project.selection
                if excluded { updated.arcade.excludedOrientations.insert(orientation) } else { updated.arcade.excludedOrientations.remove(orientation) }
                model.updateSelection(updated, for: project.id)
            }
        )
    }

    private func arcadeBinding<Value: Equatable>(_ keyPath: WritableKeyPath<ArcadeSelection, Value>) -> Binding<Value> {
        Binding(
            get: { project.selection.arcade[keyPath: keyPath] },
            set: { value in var updated = project.selection; updated.arcade[keyPath: keyPath] = value; model.updateSelection(updated, for: project.id) }
        )
    }

    private func regionBinding(_ region: String) -> Binding<Bool> {
        Binding(
            get: { project.selection.excludedRegions.contains(region) },
            set: { excluded in
                var updated = project.selection
                if excluded { updated.excludedRegions.insert(region) } else { updated.excludedRegions.remove(region) }
                model.updateSelection(updated, for: project.id)
            }
        )
    }

    private func settingBinding(_ keyPath: WritableKeyPath<SelectionSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { project.selection[keyPath: keyPath] },
            set: { value in var updated = project.selection; updated[keyPath: keyPath] = value; model.updateSelection(updated, for: project.id) }
        )
    }

    /// Nombre de règles d'exclusion actives, affiché sur le bouton.
    private var activeExclusionCount: Int {
        let settings = project.selection
        return settings.excludedFlags.count + settings.excludedGenres.count + settings.excludedRegions.count
            + (settings.requireComplete ? 1 : 0) + (settings.requireVerified && !isArcade ? 1 : 0) + (settings.includeUnknown ? 0 : 1)
            + (isArcade ? settings.arcade.activeCount : 0) + (settings.minYear > 0 || settings.maxYear > 0 ? 1 : 0)
    }

    /// Menu des filtres enregistrés (F-23) : appliquer, enregistrer, supprimer.
    private var filtersMenu: some View {
        Menu {
            if model.savedFilters.isEmpty {
                Text("filters.empty")
            }
            ForEach(model.savedFilters) { filter in
                Button {
                    model.applyFilter(filter, to: project.id)
                } label: {
                    if filter.settings == project.selection.portable {
                        Label(filter.name, systemImage: "checkmark")
                    } else {
                        Text(filter.name)
                    }
                }
            }
            Divider()
            Button("filters.saveCurrent") { isSavingFilter = true }
            if !model.savedFilters.isEmpty {
                Menu("filters.delete") {
                    ForEach(model.savedFilters) { filter in
                        Button(filter.name, role: .destructive) { model.deleteFilter(filter.id) }
                    }
                }
            }
        } label: {
            Label("filters.menu", systemImage: "slider.horizontal.3")
        }
        .fixedSize()
        .sheet(isPresented: $isSavingFilter) {
            ProjectNameSheet(titleKey: "filters.name.title", actionKey: "filters.save", hintKey: "filters.name.hint", initialName: "") { name in
                model.saveFilter(named: name, from: project.id)
            }
        }
    }

    /// Commandes et compteurs : sur une ligne si la place le permet, sinon les compteurs passent dessous (D-03).
    private func controls(result: SelectionResult, total: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                commandControls
                Spacer(minLength: 12)
                summaryLabels(result: result, total: total)
            }
            VStack(alignment: .leading, spacing: 8) {
                // Fenêtre étroite ou inspecteur ouvert : les commandes passent à la ligne, aucun bouton n'est coupé.
                FlowLayout(spacing: 12) {
                    commandControls
                }
                summaryLabels(result: result, total: total)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
    }

    private func summaryLabels(result: SelectionResult, total: Int) -> some View {
        HStack(spacing: 14) {
                Label("selection.summary.games \(result.includedCount) \(total)", systemImage: "gamecontroller")
                Label("selection.summary.files \(result.includedRomCount)", systemImage: "doc")
                Label {
                    Text(result.includedSize, format: .byteCount(style: .file))
                } icon: {
                    Image(systemName: "internaldrive")
                }
        }
        .font(.callout)
        .lineLimit(1)
        .fixedSize()
    }

    @ViewBuilder
    private var commandControls: some View {
        let settings = project.selection
            // Panneau (et non menu) : il reste ouvert pour cocher plusieurs cases d'affilée.
            Button {
                showExclusions.toggle()
            } label: {
                Label("selection.exclude \(activeExclusionCount)", systemImage: "line.3.horizontal.decrease.circle")
            }
            .popover(isPresented: $showExclusions, arrowEdge: .bottom) {
                exclusionsPanel
            }
            Rectangle().fill(.separator).frame(width: 1, height: 16)
            Toggle("oneGame.enabled", isOn: Binding(
                get: { settings.oneGame.enabled },
                set: { value in var updated = settings; updated.oneGame.enabled = value; model.updateSelection(updated, for: project.id) }
            ))
            .toggleStyle(.checkbox)
            .fixedSize()
            GlossaryButton(term: "1g1r")
            Picker("oneGame.preset", selection: Binding(
                get: { settings.oneGame.preset?.rawValue ?? "custom" },
                set: { value in
                    guard let preset = SelectionPreset(rawValue: value) else { return }
                    var updated = settings
                    updated.oneGame.apply(preset)
                    model.updateSelection(updated, for: project.id)
                }
            )) {
                ForEach(SelectionPreset.allCases, id: \.self) { preset in
                    Text(preset.titleKey).tag(preset.rawValue)
                }
                if settings.oneGame.preset == nil {
                    Text("preset.custom").tag("custom")
                }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!settings.oneGame.enabled)
            Button("oneGame.rules") { showRules = true }
                .disabled(!settings.oneGame.enabled)
                .sheet(isPresented: $showRules) {
                    OneGameRulesSheet(projectID: project.id)
                        .environment(model)
                }
            Rectangle().fill(.separator).frame(width: 1, height: 16)
            filtersMenu
            Button {
                showOnlineMedia = true
            } label: {
                if model.onlineMediaSession(for: project.id)?.isRunning == true {
                    Label("selection.onlineMedia.running", systemImage: "arrow.down.circle.dotted")
                } else {
                    Label("selection.onlineMedia", systemImage: "arrow.down.circle")
                }
            }
            .sheet(isPresented: $showOnlineMedia) {
                OnlineMediaSheet(projectID: project.id)
                    .environment(model)
            }
            if isArcade {
                Button {
                    showArcadeLists = true
                } label: {
                    if let list = settings.arcade.list {
                        Label("selection.arcadeLists.active \(list.title)", systemImage: "list.star")
                    } else {
                        Label("selection.arcadeLists", systemImage: "list.star")
                    }
                }
                .sheet(isPresented: $showArcadeLists) {
                    ArcadeListsSheet(projectID: project.id)
                        .environment(model)
                }
            }
    }

    private func binding(for flag: NameFlag) -> Binding<Bool> {
        Binding(
            get: { project.selection.excludedFlags.contains(flag) },
            set: { excluded in
                var updated = project.selection
                if excluded { updated.excludedFlags.insert(flag) } else { updated.excludedFlags.remove(flag) }
                model.updateSelection(updated, for: project.id)
            }
        )
    }

    private func binding(for genre: GameGenre) -> Binding<Bool> {
        Binding(
            get: { project.selection.excludedGenres.contains(genre) },
            set: { excluded in
                var updated = project.selection
                if excluded { updated.excludedGenres.insert(genre) } else { updated.excludedGenres.remove(genre) }
                model.updateSelection(updated, for: project.id)
            }
        )
    }
}

/// Inspecteur d'un jeu sélectionné dans la liste (SPEC point 6 : image au lot 6, métadonnées, statut, sources, fichiers).
struct GameInspectorView: View {
    let project: Project
    let entry: GameEntry
    let decision: SelectionDecision?
    let roms: [AnalyzedRom]
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("inspector.game") {
                LabeledContent("selection.column.title", value: entry.parsed.title)
                LabeledContent(entry.arcade != nil ? "analysis.column.set" : "selection.column.name") {
                    Text(entry.name)
                        .multilineTextAlignment(.trailing)
                }
                if !entry.parsed.regions.isEmpty {
                    LabeledContent("selection.column.region", value: entry.parsed.regions.joined(separator: ", "))
                }
                if !entry.parsed.languages.isEmpty {
                    LabeledContent("selection.column.languages", value: entry.parsed.languages.joined(separator: ", "))
                }
                if let revision = entry.parsed.revision {
                    LabeledContent("selection.column.revision", value: revision)
                }
                if let disc = entry.parsed.discNumber {
                    LabeledContent("inspector.game.disc", value: String(disc))
                }
                if !entry.parsed.flags.isEmpty {
                    LabeledContent("selection.column.categories") {
                        Text(NameFlag.allCases.filter { entry.parsed.flags.contains($0) }.map { String(localized: String.LocalizationValue("nameFlag." + $0.rawValue)) }.joined(separator: ", "))
                    }
                }
                if !entry.parsed.genres.isEmpty {
                    LabeledContent("inspector.game.genre") {
                        Text(GameGenre.allCases.filter { entry.parsed.genres.contains($0) }.map { String(localized: String.LocalizationValue("gameGenre." + $0.rawValue)) }.joined(separator: ", "))
                    }
                }
                if !entry.parsed.tags.isEmpty {
                    LabeledContent("selection.column.tags", value: entry.parsed.tags.joined(separator: ", "))
                }
                if let parent = entry.cloneOf {
                    LabeledContent("selection.column.parent") {
                        Text(parent)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            if let metadata = entry.metadata {
                Section("inspector.game.metadata") {
                    if let year = metadata.year { LabeledContent("selection.column.year", value: year) }
                    if let publisher = metadata.publisher { LabeledContent("selection.column.publisher", value: publisher) }
                    if let developer = metadata.developer { LabeledContent("inspector.game.developer", value: developer) }
                    if let genre = metadata.genre { LabeledContent("inspector.game.genre", value: genre) }
                    if let players = metadata.players { LabeledContent("selection.column.players", value: players) }
                    if let synopsis = metadata.synopsis {
                        Text(synopsis).font(.callout).foregroundStyle(.secondary).lineLimit(8)
                    }
                    Text("inspector.game.metadata.source \(metadata.source) \(metadata.fetchedAt.formatted(.dateTime.day().month().year()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let info = entry.arcade {
                Section("inspector.game.arcade") {
                    if let year = info.year { LabeledContent("selection.column.year", value: year) }
                    if let manufacturer = info.manufacturer { LabeledContent("selection.column.manufacturer", value: manufacturer) }
                    if let players = info.players { LabeledContent("selection.column.players", value: String(players)) }
                    if let buttons = info.buttons { LabeledContent("selection.column.buttons", value: String(buttons)) }
                    if let orientation = info.orientation {
                        LabeledContent("selection.column.orientation") { Text(orientation.titleKey) }
                    }
                    if let status = info.driverStatus {
                        LabeledContent("selection.column.driver") {
                            Text(dynamicKey("driverStatus.\(status)")).foregroundStyle(info.isDriverGood ? Color.primary : Color.orange)
                        }
                    }
                    if !info.missingDependencies.isEmpty {
                        LabeledContent("analysis.column.missingDependencies") {
                            Text(info.missingDependencies.joined(separator: ", ")).foregroundStyle(.orange)
                        }
                    }
                    if let samples = info.sampleOf {
                        LabeledContent("inspector.game.samples", value: samples)
                    }
                }
            }
            Section("inspector.game.decision") {
                LabeledContent("selection.column.status") {
                    if entry.isUnknown {
                        Text("romStatus.unknown")
                    } else if entry.isComplete {
                        Text("selection.status.complete")
                    } else {
                        Text("selection.status.partial \(entry.presentRomCount) \(entry.romCount)")
                    }
                }
                LabeledContent("selection.column.included") {
                    if let decision {
                        if decision.keptByException {
                            Label("selection.keptByException", systemImage: "pin.circle.fill").foregroundStyle(.green)
                        } else if decision.included {
                            Label("selection.included", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            VStack(alignment: .trailing) {
                                ForEach(Array(decision.reasons.enumerated()), id: \.offset) { _, reason in
                                    reason.text
                                }
                            }
                            .foregroundStyle(.orange)
                        }
                    }
                }
                LabeledContent("selection.column.size") {
                    Text(entry.size, format: .byteCount(style: .file))
                }
            }
            if !entry.isUnknown {
                Section("oneGame.exceptions") {
                    Picker("oneGame.exception", selection: exceptionBinding) {
                        ForEach(GameException.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if exceptionKey != entry.name {
                        Text("oneGame.exception.hint \(exceptionKey)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            mediaSection
            Section("inspector.game.files \(roms.count)") {
                ForEach(roms) { rom in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Label(rom.status.titleKey, systemImage: rom.status.symbolName)
                                .foregroundStyle(rom.status.color)
                                .labelStyle(.iconOnly)
                            Text(rom.rom.displayName)
                            Spacer()
                            Text(rom.rom.size, format: .byteCount(style: .file))
                                .foregroundStyle(.secondary)
                        }
                        Text("\(model.sourceName(rom.rom.sourceID, in: project)) · \(rom.rom.relativePath)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .truncationMode(.middle)
                            .lineLimit(1)
                        Text("CRC32 \(rom.rom.hashes.crc32Hex)" + (rom.rom.hashes.sha1.map { " · SHA-1 \($0)" } ?? ""))
                            .font(.caption2)
                            .monospaced()
                            .foregroundStyle(.secondary)
                            .truncationMode(.middle)
                            .lineLimit(1)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Images du jeu (F-02, F-11) : une vignette par type affiché, emplacement vide explicite sinon.
    @ViewBuilder
    private var mediaSection: some View {
        let files = model.media(for: entry, in: project.id)
        let shownKinds = MediaPreferences.shownKinds
        let shown = files.filter { shownKinds.contains($0.kind) }
        let hiddenCount = files.count - shown.count
        Section("inspector.game.media \(files.count)") {
            if model.mediaSession(for: project.id)?.isBuilding == true, files.isEmpty {
                ProgressView("inspector.game.media.loading").controlSize(.small)
            } else if shown.isEmpty {
                HStack(spacing: 10) {
                    MediaThumbnailView(file: nil, maxPixelSize: 96)
                        .frame(width: 72, height: 72)
                    Text(files.isEmpty ? "inspector.game.media.none" : "inspector.game.media.noneShown \(files.count)")
                        .foregroundStyle(.secondary)
                }
            } else {
                let kinds = MediaKind.allCases.filter { kind in shown.contains { $0.kind == kind } }
                ForEach(kinds, id: \.self) { kind in
                    let ofKind = shown.filter { $0.kind == kind }
                    VStack(alignment: .leading, spacing: 4) {
                        Label {
                            Text(kind.titleKey) + Text(ofKind.count > 1 ? " (\(ofKind.count))" : "")
                        } icon: {
                            Image(systemName: kind.symbolName)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        ForEach(ofKind.prefix(3)) { file in
                            MediaThumbnailView(file: file, maxPixelSize: 512)
                                .frame(maxWidth: .infinity, maxHeight: kind == .marquee ? 80 : 220)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)]) }
                                .help(Text(verbatim: file.entryName.map { file.path + " › " + $0 } ?? file.path))
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text("a11y.media \(Text(kind.titleKey)) \(file.fileName)"))
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
                if hiddenCount > 0 {
                    Text("inspector.game.media.hidden \(hiddenCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Nom du jeu sans numéro de disque : l'exception vaut pour tous ses disques.
    private var exceptionKey: String { GameFamilies.versionKey(entry.name) }

    private var exceptionBinding: Binding<GameException> {
        Binding(
            get: { model.exception(forGame: entry.name, in: project.id) },
            set: { value in model.setException(value, forGames: [entry.name], in: project.id) }
        )
    }
}


/// Table des jeux, colonnes configurables (F-04). Découpée en petites fonctions pour le compilateur.
struct GameTable: View {
    let rows: [GameEntry]
    let decisions: [String: SelectionDecision]
    let project: Project
    var isArcade = false
    @Binding var selection: Set<String>
    @Binding var columns: TableColumnCustomization<GameEntry>
    @State private var generation = TableGeneration()
    @Environment(AppModel.self) private var model
    @AppStorage(MediaPreferences.thumbnailKindKey) private var thumbnailKindRaw = MediaKind.screenshot.rawValue
    @AppStorage(MediaPreferences.thumbnailSizeKey) private var thumbnailSizeRaw = ThumbnailSize.medium.rawValue

    private var thumbnailKind: MediaKind { MediaKind(rawValue: thumbnailKindRaw) ?? .screenshot }
    private var thumbnailSize: CGFloat { (ThumbnailSize(rawValue: thumbnailSizeRaw) ?? .medium).pixels }

    var body: some View {
        Table(rows, selection: $selection, columnCustomization: $columns) {
            identityColumns
            if isArcade {
                arcadeColumns
            }
            detailColumns
        }
        .id(generation.id(for: rows.map(\.id)))
        .contextMenu(forSelectionType: String.self) { names in
            // Sélection manuelle (F-05) sur les lignes visées : exception par nom, prioritaire sur les filtres.
            let targets = names.isEmpty ? selection : names
            let known = targets.filter { name in rows.first { $0.name == name }?.isUnknown == false }
            if !known.isEmpty {
                ForEach(GameException.allCases, id: \.self) { exception in
                    Button {
                        model.setException(exception, forGames: known, in: project.id)
                    } label: {
                        Label(exception.titleKey, systemImage: exception.symbolName)
                    }
                }
            }
        }
    }

    @TableColumnBuilder<GameEntry, Never>
    private var identityColumns: some TableColumnContent<GameEntry, Never> {
        TableColumn("selection.column.includedShort") { entry in includedCell(entry) }
            .width(28)
            .customizationID("included")
            .disabledCustomizationBehavior(.visibility)
        TableColumn("selection.column.thumbnail") { entry in thumbnailCell(entry) }
            .width(min: thumbnailSize + 8, ideal: thumbnailSize * 1.5 + 8, max: 320)
            .customizationID("thumbnail")
            .defaultVisibility(.hidden)
        TableColumn("selection.column.title") { entry in titleCell(entry) }
            .width(min: 140, ideal: 240)
            .customizationID("title")
        TableColumn(LocalizedStringKey(isArcade ? "analysis.column.set" : "selection.column.name"), content: { (entry: GameEntry) in Text(entry.name).help(entry.name) })
            .width(min: 140, ideal: 300)
            .customizationID("name")
        TableColumn("selection.column.region") { entry in Text(entry.parsed.regions.joined(separator: ", ")) }
            .width(min: 70, ideal: 110)
            .customizationID("region")
        TableColumn("selection.column.languages") { entry in Text(entry.parsed.languages.joined(separator: ",")) }
            .width(min: 60, ideal: 90)
            .customizationID("languages")
        TableColumn("selection.column.revision") { entry in Text(entry.parsed.revision ?? "") }
            .width(min: 50, ideal: 70)
            .customizationID("revision")
        TableColumn("selection.column.categories") { entry in categoriesCell(entry) }
            .width(min: 80, ideal: 140)
            .customizationID("categories")
        TableColumn("selection.column.year") { entry in Text(entry.year ?? "").foregroundStyle(.secondary) }
            .width(min: 45, ideal: 55)
            .customizationID("year")
        TableColumn("selection.column.publisher") { entry in Text(entry.publisher ?? "").foregroundStyle(.secondary) }
            .width(min: 80, ideal: 130)
            .customizationID("publisher")
    }

    @TableColumnBuilder<GameEntry, Never>
    private var arcadeColumns: some TableColumnContent<GameEntry, Never> {
        TableColumn("selection.column.players") { entry in Text(entry.arcade?.players.map(String.init) ?? "").monospacedDigit() }
            .width(min: 40, ideal: 55)
            .customizationID("players")
        TableColumn("selection.column.buttons") { entry in Text(entry.arcade?.buttons.map(String.init) ?? "").monospacedDigit() }
            .width(min: 40, ideal: 55)
            .customizationID("buttons")
        TableColumn("selection.column.orientation") { entry in orientationCell(entry) }
            .width(min: 50, ideal: 70)
            .customizationID("orientation")
    }

    @ViewBuilder
    private func orientationCell(_ entry: GameEntry) -> some View {
        if let orientation = entry.arcade?.orientation {
            Label(orientation.titleKey, systemImage: orientation == .vertical ? "rectangle.portrait" : "rectangle")
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
                .help(Text(orientation.titleKey))
        }
    }

    @TableColumnBuilder<GameEntry, Never>
    private var detailColumns: some TableColumnContent<GameEntry, Never> {
        TableColumn("selection.column.tags") { entry in Text(entry.parsed.tags.joined(separator: ", ")).foregroundStyle(.secondary) }
            .width(min: 80, ideal: 120)
            .customizationID("tags")
        TableColumn("selection.column.parent") { entry in Text(entry.cloneOf ?? "").foregroundStyle(.secondary) }
            .width(min: 80, ideal: 160)
            .customizationID("parent")
        TableColumn("selection.column.status") { entry in statusCell(entry) }
            .width(min: 90, ideal: 120)
            .customizationID("status")
        TableColumn("selection.column.verified") { entry in verifiedCell(entry) }
            .width(min: 40, ideal: 60)
            .customizationID("verified")
        TableColumn("selection.column.size") { entry in Text(entry.size, format: .byteCount(style: .file)) }
            .width(min: 70, ideal: 80)
            .customizationID("size")
        TableColumn("selection.column.sources") { entry in sourcesCell(entry) }
            .width(min: 70, ideal: 110)
            .customizationID("sources")
        TableColumn("selection.column.reason") { entry in reasonCell(entry) }
            .width(min: 100, ideal: 180)
            .customizationID("reason")
    }

    /// Pastille d'état ; un clic bascule la sélection manuelle (F-05) : retenu → toujours exclure,
    /// exclu → toujours garder, et une exception → retour aux règles.
    private func includedCell(_ entry: GameEntry) -> some View {
        let included = decisions[entry.name]?.included == true
        let exception = model.exception(forGame: entry.name, in: project.id)
        let state = exception == .keep ? Text("selection.keptByException") : exception == .exclude ? Text("exclusion.alwaysExcluded") : (included ? Text("selection.included") : Text("selection.excluded"))
        return Toggle("a11y.selection.keep \(entry.parsed.title)", isOn: Binding(
            get: { included },
            set: { value in model.setIncluded(value, forGames: checkTargets(entry), in: project.id) }
        ))
        .toggleStyle(.checkbox)
        .labelsHidden()
        .disabled(entry.isUnknown)
        .help(state)
        .accessibilityHint(state)
    }

    /// Jeux visés par une case : toutes les lignes sélectionnées si la ligne en fait partie, sinon la ligne seule.
    /// Une ligne sélectionnée mais masquée par un filtre n'est pas touchée.
    private func checkTargets(_ entry: GameEntry) -> Set<String> {
        guard selection.count > 1, selection.contains(entry.name) else { return [entry.name] }
        return selection.intersection(rows.map(\.name))
    }

    private func titleCell(_ entry: GameEntry) -> some View {
        Text(entry.parsed.title)
            .fontWeight(entry.isClone ? .regular : .semibold)
            .help(entry.parsed.title)
    }

    /// Vignette facultative, masquée par défaut : le type choisi dans les Réglages (capture en jeu par
    /// défaut), sinon la première image ; sa hauteur suit la taille choisie, sa largeur la colonne.
    private func thumbnailCell(_ entry: GameEntry) -> some View {
        let files = model.media(for: entry, in: project.id)
        let file = files.first { $0.kind == thumbnailKind } ?? files.first { !$0.isVideo && $0.kind != .fanart }
        return MediaThumbnailView(file: file, maxPixelSize: Int(thumbnailSize * 3), cornerRadius: 3)
            .frame(maxWidth: .infinity)
            .frame(height: thumbnailSize)
            .padding(.vertical, 2)
    }

    private func categoriesCell(_ entry: GameEntry) -> some View {
        let flags = NameFlag.allCases.filter { entry.parsed.flags.contains($0) }
        let genres = GameGenre.allCases.filter { entry.parsed.genres.contains($0) }
        return HStack(spacing: 4) {
            ForEach(flags, id: \.self) { flag in
                CategoryChip(key: flag.titleKey, tint: .secondary)
            }
            ForEach(genres, id: \.self) { genre in
                CategoryChip(key: genre.titleKey, tint: .purple)
            }
        }
    }

    @ViewBuilder
    private func statusCell(_ entry: GameEntry) -> some View {
        if entry.isUnknown {
            Label("romStatus.unknown", systemImage: "questionmark.circle").foregroundStyle(.secondary)
        } else if entry.isComplete {
            Label("selection.status.complete", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else {
            Label("selection.status.partial \(entry.presentRomCount) \(entry.romCount)", systemImage: "circle.lefthalf.filled").foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private func verifiedCell(_ entry: GameEntry) -> some View {
        if entry.isVerified {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.blue)
                .help("a11y.selection.verified")
                .accessibilityLabel(Text("a11y.selection.verified"))
        }
    }

    private func sourcesCell(_ entry: GameEntry) -> some View {
        Text(entry.sourceIDs.map { model.sourceName($0, in: project) }.joined(separator: ", "))
    }

    @ViewBuilder
    private func reasonCell(_ entry: GameEntry) -> some View {
        if let decision = decisions[entry.name], !decision.included {
            HStack(spacing: 4) {
                ForEach(Array(decision.reasons.enumerated()), id: \.offset) { _, reason in
                    reason.text
                }
            }
            .foregroundStyle(.secondary)
        }
    }
}

/// Petite pastille de catégorie ou de genre.
struct CategoryChip: View {
    let key: LocalizedStringKey
    let tint: Color

    var body: some View {
        Text(key)
            .font(.caption)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(tint.opacity(0.15), in: Capsule())
    }
}
