import RomCore
import SwiftUI

@main
struct GestionnaireROMSApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("home.windowTitle", id: WindowID.home) {
            MainWindowView()
                .environment(model)
                .onAppear { appDelegate.model = model }
        }
        .defaultSize(width: 1_000, height: 640)
        // Les fenêtres uniques sont listées par macOS dans le menu Fenêtre : le raccourci est porté
        // par la fenêtre elle-même, sans commande ajoutée (sinon chaque fenêtre y figure deux fois).
        .keyboardShortcut("0", modifiers: [.command, .shift])
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesCommand(model: model)
            }
            CommandGroup(replacing: .newItem) {
                NewProjectCommand(model: model)
            }
            CommandGroup(replacing: .importExport) {
                ProjectExchangeCommands(model: model)
            }
            CommandGroup(replacing: .help) {
                HelpCommands(model: model)
            }
        }

        Window("datLibrary.windowTitle", id: WindowID.datLibrary) {
            DatLibraryView()
                .environment(model)
        }
        .defaultSize(width: 860, height: 520)
        .keyboardShortcut("d", modifiers: [.command, .shift])

        Window("journal.windowTitle", id: WindowID.journal) {
            JournalView()
                .environment(model)
        }
        .defaultSize(width: 800, height: 480)
        .keyboardShortcut("j", modifiers: [.command, .shift])

        Window("help.windowTitle", id: WindowID.help) {
            HelpWindowView()
                .environment(model)
        }
        .defaultSize(width: 940, height: 660)

        // Fenêtre de mise à jour (F-36) : ouverte par sa commande seulement, jamais rouverte au lancement.
        Window("update.windowTitle", id: WindowID.update) {
            UpdateWindowView()
                .environment(model)
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

/// Export et import d'un projet (F-37) ; l'export vise le projet ouvert, sinon celui sélectionné à l'accueil.
private struct ProjectExchangeCommands: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    private var projectID: UUID? {
        (model.openProjectID ?? model.homeSelection).flatMap { model.project($0)?.id }
    }

    var body: some View {
        Button("project.import") {
            openWindow(id: WindowID.home)
            ProjectPanels.import(model: model)
        }
        Button("project.export") {
            if let projectID { ProjectPanels.export(projectID, model: model) }
        }
        .disabled(projectID == nil)
    }
}

private struct NewProjectCommand: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("home.newProject") {
            openWindow(id: WindowID.home)
            model.openProjectID = nil
            model.isCreatingProject = true
        }
        .keyboardShortcut("n", modifiers: .command)
    }
}
