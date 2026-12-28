import RomCore
import SwiftUI

/// Accueil (zone centrale sans projet ouvert) : projets récents avec état et date.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    private var selection: UUID? { model.homeSelection }

    var body: some View {
        @Bindable var model = model
        if model.projects.isEmpty {
            WelcomeView()
        } else {
            VStack(spacing: 0) {
                Table(model.orderedProjects, selection: $model.homeSelection) {
                    TableColumn("home.column.name") { project in
                        HStack(spacing: 6) {
                            Text(project.name)
                            if let group = project.group {
                                Text(group)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    TableColumn("home.column.step") { project in
                        HStack(spacing: 6) {
                            StepStateBadge(state: project.state(of: project.currentStep))
                            Text(project.currentStep.titleKey)
                            if let session = model.scanSession(for: project.id), session.isRunning {
                                ScanActivityBadge(session: session)
                            }
                        }
                    }
                    TableColumn("home.column.updated") { project in
                        Text(project.updatedAt, format: .dateTime.day().month().year().hour().minute())
                    }
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let id = ids.first, let project = model.project(id) {
                        Button("home.open") { open(id) }
                        Divider()
                        ProjectActionsMenu(project: project)
                    }
                } primaryAction: { ids in
                    if let id = ids.first { open(id) }
                }
                Divider()
                HStack {
                    Text("home.hint")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("home.open") {
                        if let selection { open(selection) }
                    }
                    .disabled(selection == nil)
                    Button("project.import") { ProjectPanels.import(model: model) }
                    Button("home.newProject") { model.isCreatingProject = true }
                        .buttonStyle(.borderedProminent)
                }
                .padding(12)
            }
        }
    }

    private func open(_ id: UUID) {
        model.openProjectID = id
    }
}

/// Accueil de premier lancement (F-35) : affiché tant qu'aucun projet n'existe. Présente le parcours,
/// rappelle les trois principes et mène à la création du premier projet.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 44))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("welcome.title")
                        .font(.largeTitle)
                        .bold()
                    Text("welcome.subtitle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(ProjectStep.allCases) { step in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: step.symbolName)
                                    .foregroundStyle(.tint)
                                    .frame(width: 22)
                                    .accessibilityHidden(true)
                                Text(step.titleKey)
                                    .bold()
                                    .frame(width: 170, alignment: .leading)
                                Text(dynamicKey("welcome.step.\(step.rawValue)"))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(8)
                } label: {
                    Text("welcome.steps.title")
                }
                VStack(alignment: .leading, spacing: 8) {
                    principle("welcome.principle.readOnly", systemImage: "lock")
                    principle("welcome.principle.simulation", systemImage: "eye")
                    principle("welcome.principle.noDeletion", systemImage: "trash.slash")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 12) {
                    Button("welcome.gettingStarted") {
                        model.helpTarget = HelpLibrary.resolve(HelpTarget(page: .gettingStarted))
                        openWindow(id: WindowID.help)
                    }
                    Button("project.import") { ProjectPanels.import(model: model) }
                    Button("welcome.create") { model.isCreatingProject = true }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
                .controlSize(.large)
            }
            .padding(32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private func principle(_ key: LocalizedStringKey, systemImage: String) -> some View {
        Label(key, systemImage: systemImage)
            .foregroundStyle(.secondary)
    }
}

/// Feuille de création d'un projet : un nom suffit, le système est choisi à l'étape Référence.
struct NewProjectSheet: View {
    let onCreate: (String) -> Void

    var body: some View {
        ProjectNameSheet(titleKey: "newProject.title", actionKey: "newProject.create", hintKey: "newProject.hint", initialName: "", onSubmit: onCreate)
    }
}

/// Feuille de renommage d'un projet.
struct RenameProjectSheet: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        ProjectNameSheet(titleKey: "renameProject.title", actionKey: "renameProject.action", hintKey: nil, initialName: project.name) { name in
            model.renameProject(project.id, to: name)
        }
    }
}

/// Saisie du nom d'un projet, champ actif dès l'ouverture.
struct ProjectNameSheet: View {
    let titleKey: LocalizedStringKey
    let actionKey: LocalizedStringKey
    let hintKey: LocalizedStringKey?
    let initialName: String
    let onSubmit: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isNameFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(titleKey)
                .font(.title2)
                .bold()
            TextField("newProject.name", text: $name, prompt: Text("newProject.namePrompt"))
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)
                .onSubmit(submit)
            if let hintKey {
                Text(hintKey)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("newProject.cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(actionKey, action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            name = initialName
            isNameFocused = true
        }
    }

    private func submit() {
        guard !trimmedName.isEmpty else { return }
        dismiss()
        onSubmit(trimmedName)
    }
}
