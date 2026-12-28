import RomCore
import SwiftUI
import UniformTypeIdentifiers

/// Ligne sélectionnée dans la barre latérale : une étape d'un projet.
struct StepSelection: Hashable {
    let projectID: UUID
    let step: ProjectStep
}

/// Fenêtre principale unique : barre latérale des projets et de leurs étapes (masquable),
/// zone centrale (accueil ou étape en cours du projet ouvert), inspecteur.
struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    /// Inspecteur fermé par défaut (P-03) : il s'ouvre quand un jeu est sélectionné à l'étape Sélection.
    @State private var showInspector = false
    @State private var collapsedGroups: Set<String> = []


    @State private var access: [SourceFolder.ID: SourceAccess] = [:]
    /// Accès des sources du projet sélectionné à l'accueil (inspecteur sans projet ouvert).
    @State private var homeAccess: [SourceFolder.ID: SourceAccess] = [:]

    private var openProject: Project? {
        model.openProjectID.flatMap { model.project($0) }
    }

    /// Projet montré dans l'inspecteur : le projet ouvert, sinon celui sélectionné à l'accueil.
    private var inspectedProject: Project? {
        openProject ?? model.homeSelection.flatMap { model.project($0) }
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
        } detail: {
            if let project = openProject {
                VStack(spacing: 0) {
                    stepContent(for: project)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    continueBar(for: project)
                }
                    .navigationTitle(project.name)
                    .navigationSubtitle(Text(project.currentStep.titleKey))
            } else {
                HomeView()
                    .navigationTitle("home.windowTitle")
            }
        }
        .inspector(isPresented: Binding(
            get: { showInspector && inspectedProject != nil },
            set: { showInspector = $0 }
        )) {
            if let project = inspectedProject {
                Group {
                    if project.currentStep == .selection,
                       let session = model.selectionSession(for: project.id),
                       let name = session.selectedGame,
                       let entry = session.entries.first(where: { $0.name == name }) {
                        GameInspectorView(
                            project: project,
                            entry: entry,
                            decision: session.result?.decision(for: name),
                            roms: model.scanSession(for: project.id)?.roms(withIDs: entry.romIDs) ?? []
                        )
                    } else {
                        ProjectInspectorView(project: project, access: openProject == nil ? homeAccess : access)
                    }
                }
                .inspectorColumnWidth(min: 240, ideal: 300, max: 420)
            }
        }
        .toolbar { toolbar }
        .task(id: model.openProjectID) {
            guard let id = model.openProjectID else { return }
            model.didOpenProject(id)
            access = model.checkAccess(of: id)
        }
        .onChange(of: openProject.map { $0.sources + $0.biosFolders + $0.mediaFolders }) {
            if let id = model.openProjectID {
                access = model.checkAccess(of: id)
            }
        }
        .task(id: model.homeSelection) {
            guard model.openProjectID == nil, let id = model.homeSelection else { return }
            homeAccess = model.checkAccess(of: id)
        }
        .sheet(item: Binding(
            get: { model.projectToRename.flatMap { model.project($0) } },
            set: { if $0 == nil { model.projectToRename = nil } }
        )) { project in
            RenameProjectSheet(project: project)
        }
        .sheet(item: Binding(
            get: { model.projectForNewGroup.flatMap { model.project($0) } },
            set: { if $0 == nil { model.projectForNewGroup = nil } }
        )) { project in
            ProjectNameSheet(titleKey: "project.group.new.title", actionKey: "project.group.new.action", hintKey: "project.group.new.hint", initialName: "") { name in
                model.setGroup(name, for: project.id)
            }
        }
        .sheet(item: Binding(
            get: { model.groupToRename.map { GroupName(name: $0) } },
            set: { if $0 == nil { model.groupToRename = nil } }
        )) { group in
            ProjectNameSheet(titleKey: "project.group.rename", actionKey: "renameProject.action", hintKey: nil, initialName: group.name) { name in
                model.renameGroup(group.name, to: name)
            }
        }
        .confirmationDialog("project.delete.confirm.title", isPresented: Binding(
            get: { model.projectToDelete != nil },
            set: { if !$0 { model.projectToDelete = nil } }
        ), presenting: model.projectToDelete.flatMap { model.project($0) }) { project in
            Button("project.delete.confirm.action", role: .destructive) {
                model.deleteProject(project.id)
            }
        } message: { project in
            Text("project.delete.confirm.message \(project.name)")
        }
        .sheet(isPresented: $model.isCreatingProject) {
            NewProjectSheet { name in
                if let project = model.createProject(named: name) {
                    model.openProjectID = project.id
                }
            }
        }
        .sheet(item: Binding(
            get: { model.groupToDelete.map { GroupName(name: $0) } },
            set: { if $0 == nil { model.groupToDelete = nil } }
        )) { DeleteGroupSheet(group: $0.name) }
        .alert("project.import.done.title", isPresented: Binding(
            get: { model.importNotice != nil },
            set: { if !$0 { model.importNotice = nil } }
        ), presenting: model.importNotice) { _ in
            Button("error.ok") {}
        } message: { Text($0.message) }
        .alert("error.title", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("error.ok", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    // MARK: - Barre latérale

    private var sidebar: some View {
        let ordered = model.orderedProjects
        let groups = model.groups
        return List(selection: stepSelection) {
            ungroupedSection(ordered.filter { $0.group == nil }, hasGroups: !groups.isEmpty)
            if !groups.isEmpty {
                Section("project.group.groups") {
                    // Un groupe est une ligne dépliable : ses projets sont des sous-éléments, décalés par la liste.
                    ForEach(groups, id: \.self) { group in
                        DisclosureGroup(isExpanded: groupExpansion(for: group)) {
                            projectRows(ordered.filter { $0.group == group }, group: group)
                        } label: {
                            HStack {
                                Label(group, systemImage: "folder")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        withAnimation { groupExpansion(for: group).wrappedValue.toggle() }
                                    }
                                Menu {
                                    Button("project.group.rename") { model.groupToRename = group }
                                    Button("project.group.dissolve", role: .destructive) { model.dissolveGroup(group) }
                                    Button("project.group.delete", role: .destructive) { model.groupToDelete = group }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                                .accessibilityLabel(Text("a11y.group.actions \(group)"))
                            }
                        }
                    }
                }
            }
        }
        .toolbar(removing: .sidebarToggle)
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        .onChange(of: openProject.flatMap { model.selectionSession(for: $0.id)?.selectedGame }) { old, new in
            if old == nil, new != nil { showInspector = true }
        }
        .overlay {
            if model.projects.isEmpty {
                ContentUnavailableView {
                    Label("home.empty.title", systemImage: "folder.badge.plus")
                } actions: {
                    Button("home.newProject") { model.isCreatingProject = true }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button {
                    model.isCreatingProject = true
                } label: {
                    Label("home.newProject", systemImage: "plus")
                }
                .help("home.newProject.help")
                Spacer()
                Menu {
                    Picker("project.sort", selection: Binding(get: { model.sortOrder }, set: { model.sortOrder = $0 })) {
                        Text("project.sort.manual").tag(ProjectSortOrder.manual)
                        Text("project.sort.createdAt").tag(ProjectSortOrder.createdAt)
                        Text("project.sort.alphabetical").tag(ProjectSortOrder.alphabetical)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("project.sort", systemImage: "arrow.up.arrow.down")
                        .labelStyle(.iconOnly)
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .help("project.sort.help")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    /// Projets hors groupe ; la section (et son en-tête) disparaît quand il n'y en a aucun (P-01).
    @ViewBuilder
    private func ungroupedSection(_ ungrouped: [Project], hasGroups: Bool) -> some View {
        if !ungrouped.isEmpty {
            Section {
                projectRows(ungrouped, group: nil)
            } header: {
                if hasGroups {
                    Text("project.group.ungrouped")
                }
            }
        }
    }

    /// Lignes de projets d'un groupe : dépliables sur leurs étapes, réordonnables par glisser
    /// (`onMove` dans le groupe, `onInsert` depuis un autre groupe).
    private func projectRows(_ projects: [Project], group: String?) -> some View {
        // Glisser natif pour réordonner dans une liste (ordre manuel). Le changement de groupe passe par
        // le menu « … » : un glisser entre deux listes capturait le clic et empêchait la sélection.
        // Dans un groupe, pas de ligne dépliable imbriquée (affichage défaillant sur deux niveaux) :
        // le projet est une ligne simple avec son propre chevron, ses étapes suivent en lignes décalées.
        ForEach(projects) { project in
            if group == nil {
                DisclosureGroup(isExpanded: expansion(for: project.id)) {
                    stepRows(for: project)
                } label: {
                    projectHeader(project)
                }
            } else {
                HStack(spacing: 4) {
                    Button {
                        withAnimation { expansion(for: project.id).wrappedValue.toggle() }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expansion(for: project.id).wrappedValue ? 90 : 0))
                            .frame(width: 14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(expansion(for: project.id).wrappedValue ? "a11y.project.collapse \(project.name)" : "a11y.project.expand \(project.name)"))
                    projectHeader(project)
                }
                if expansion(for: project.id).wrappedValue {
                    stepRows(for: project)
                        .padding(.leading, 18)
                }
            }
        }
        .onMove { offsets, destination in
            model.reorderProjects(inGroup: group, from: offsets, to: destination)
        }
    }

    @ViewBuilder
    private func stepRows(for project: Project) -> some View {
        // Identifiant projet + étape : dans un groupe, les étapes de plusieurs projets partagent le même
        // niveau de liste, et des identifiants égaux (l'étape seule) feraient surligner toutes les
        // lignes « Sources » à la fois.
        ForEach(ProjectStep.allCases.map { StepSelection(projectID: project.id, step: $0) }, id: \.self) { selection in
            let step = selection.step
            Label {
                HStack {
                    Text(step.titleKey)
                    Spacer()
                    if step == .analysis, let session = model.scanSession(for: project.id), session.isRunning {
                        ScanActivityBadge(session: session)
                    } else {
                        StepStateBadge(state: project.state(of: step))
                    }
                }
            } icon: {
                Image(systemName: step.symbolName)
            }
            .tag(selection)
            .selectionDisabled(!project.canGo(to: step))
            .foregroundStyle(project.canGo(to: step) ? .primary : .secondary)
        }
    }

    private func projectHeader(_ project: Project) -> some View {
        HStack {
            Text(project.name)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation { expansion(for: project.id).wrappedValue.toggle() }
                }
            if let session = model.scanSession(for: project.id), session.isRunning {
                ScanActivityBadge(session: session)
            } else if model.openProjectID != project.id {
                // Projet replié : pastille de son étape en cours (P-01).
                StepStateBadge(state: project.state(of: project.currentStep))
                    .help(Text("project.currentStep \(Text(project.currentStep.titleKey))"))
            }
            Menu {
                ProjectActionsMenu(project: project)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("project.actions.help")
            .accessibilityLabel(Text("a11y.project.actions \(project.name)"))
        }
        .contextMenu {
            ProjectActionsMenu(project: project)
        }
    }

    private func groupExpansion(for group: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedGroups.contains(group) },
            set: { expanded in
                if expanded { collapsedGroups.remove(group) } else { collapsedGroups.insert(group) }
            }
        )
    }

    /// La sélection suit toujours le projet ouvert et son étape en cours.
    private var stepSelection: Binding<StepSelection?> {
        Binding(
            get: {
                guard let project = openProject else { return nil }
                return StepSelection(projectID: project.id, step: project.currentStep)
            },
            set: { selection in
                guard let selection else { return }
                if model.openProjectID != selection.projectID {
                    model.openProjectID = selection.projectID
                }
                model.go(to: selection.step, in: selection.projectID)
            }
        )
    }

    /// Seul le projet ouvert déplie ses étapes (P-01) : déplier un projet l'ouvre, le replier revient à l'accueil.
    private func expansion(for projectID: UUID) -> Binding<Bool> {
        Binding(
            get: { model.openProjectID == projectID },
            set: { expanded in
                if expanded {
                    model.openProjectID = projectID
                } else if model.openProjectID == projectID {
                    model.openProjectID = nil
                }
            }
        )
    }

    // MARK: - Zone centrale

    @ViewBuilder
    private func stepContent(for project: Project) -> some View {
        switch project.currentStep {
        case .sources:
            SourcesStepView(project: project, access: access)
        case .reference:
            ReferenceStepView(project: project)
        case .analysis:
            AnalysisStepView(project: project)
        case .selection:
            SelectionStepView(project: project)
        case .output:
            OutputStepView(project: project)
        case .execution:
            ExecutionStepView(project: project)
        }
    }

    /// Bouton principal unique (P-02), en bas à droite : même place à chaque étape, nommé d'après l'étape
    /// suivante. La dernière étape n'en a pas.
    @ViewBuilder
    private func continueBar(for project: Project) -> some View {
        let next = project.currentStep.next
        let previous = project.currentStep.previous
        if next != nil || previous != nil {
            Divider()
            HStack {
                if project.currentStep == .sources {
                    Text("sources.dropHint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                // Demandé par l'utilisateur : « Retour » juste à gauche de « Continuer ».
                if let previous {
                    Button("project.back") { model.go(to: previous, in: project.id) }
                        .controlSize(.large)
                        .help("project.previousStep.help")
                        .keyboardShortcut("[", modifiers: .command)
                }
                if let next {
                    let ready = canCompleteCurrentStep(project)
                    Button {
                        model.completeCurrentStep(in: project.id)
                    } label: {
                        Text("project.continue \(Text(next.titleKey))")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!ready)
                    .help(ready ? "project.continue.help" : dynamicKey("project.continue.blocked.\(project.currentStep.rawValue)"))
                    .keyboardShortcut("]", modifiers: .command)
                }
            }
            .padding(12)
        }
    }

    // MARK: - Barre d'outils

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                withAnimation {
                    columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
                }
            } label: {
                Label("project.sidebar", systemImage: "sidebar.leading")
            }
            .help("project.sidebar.help")
        }
        ToolbarItem {
            Toggle(isOn: Binding(
                get: { model.isDatLibraryWindowOpen },
                set: { open in
                    if open { openWindow(id: WindowID.datLibrary) } else { dismissWindow(id: WindowID.datLibrary) }
                }
            )) {
                Label("datLibrary.windowTitle", systemImage: "books.vertical")
            }
            .help("project.datLibrary.help")
        }
        ToolbarItem {
            Toggle(isOn: Binding(
                get: { model.isJournalWindowOpen },
                set: { open in
                    if open { openWindow(id: WindowID.journal) } else { dismissWindow(id: WindowID.journal) }
                }
            )) {
                Label("journal.windowTitle", systemImage: "list.bullet.rectangle")
            }
            .help("project.journal.help")
        }
        // Bouton d'aide (F-35) : ouvre l'aide à la page de l'étape affichée.
        ToolbarItem {
            Button {
                model.helpTarget = HelpLibrary.resolve(HelpTarget(page: model.contextualHelpPage))
                openWindow(id: WindowID.help)
            } label: {
                Label("help.button", systemImage: "questionmark.circle")
            }
            .help("help.button.help")
        }
        ToolbarItem {
            Button {
                showInspector.toggle()
            } label: {
                Label("project.inspector", systemImage: "sidebar.trailing")
            }
            .help("project.inspector.help")
            .disabled(inspectedProject == nil)
        }
    }

    /// L'étape en cours peut-elle être marquée terminée ?
    private func canCompleteCurrentStep(_ project: Project) -> Bool {
        switch project.currentStep {
        case .sources: !project.sources.isEmpty
        case .reference: project.datID.flatMap { model.datRecord($0) } != nil
        case .analysis: model.scanSession(for: project.id)?.report != nil && !(model.scanSession(for: project.id)?.isRunning ?? false)
        case .selection: model.selectionSession(for: project.id)?.result != nil
        case .output: model.outputSession(for: project.id)?.plan != nil
        case .execution:
            if let manifest = model.executionSession(for: project.id).manifest { manifest.isFinished && !manifest.isUndone && manifest.failedCount == 0 } else { false }
        }
    }
}


/// Nom de groupe présenté dans une feuille.
private struct GroupName: Identifiable {
    let name: String
    var id: String { name }
}


/// Actions d'un projet (avenant 1.2) : renommer, monter, descendre, groupe. Utilisé dans la barre
/// latérale (bouton « … » et menu contextuel), l'inspecteur et l'accueil.
struct ProjectActionsMenu: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("renameProject.title") { model.projectToRename = project.id }
        Divider()
        Button("project.moveUp") { model.moveProject(project.id, up: true) }
        Button("project.moveDown") { model.moveProject(project.id, up: false) }
        Divider()
        Menu("project.group") {
            Button("project.group.none") { model.setGroup(nil, for: project.id) }
                .disabled(project.group == nil)
            ForEach(model.groups, id: \.self) { group in
                Button(group) { model.setGroup(group, for: project.id) }
                    .disabled(project.group == group)
            }
            Divider()
            Button("project.group.new") { model.projectForNewGroup = project.id }
        }
        Divider()
        Button("project.export") { ProjectPanels.export(project.id, model: model) }
        Divider()
        Button("project.delete", role: .destructive) { model.projectToDelete = project.id }
    }
}
