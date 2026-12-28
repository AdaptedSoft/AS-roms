import AppKit
import RomCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Fichier d'export d'un projet (F-37), déclaré dans Config/Info.plist.
    static let romProject = UTType(exportedAs: "io.github.adaptedsoft.gestionnaireroms.projet", conformingTo: .json)
}

/// Panneaux de macOS pour l'export et l'import d'un projet.
@MainActor
enum ProjectPanels {
    /// Refuse, avant toute écriture, un emplacement situé dans un dossier source.
    private final class Guard: NSObject, NSOpenSavePanelDelegate {
        let conflict: (URL) -> String?

        init(conflict: @escaping (URL) -> String?) { self.conflict = conflict }

        func panel(_ sender: Any, validate url: URL) throws {
            if let message = conflict(url) {
                throw NSError(domain: "GestionnaireROMS", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
            }
        }
    }

    static func export(_ projectID: UUID, model: AppModel) {
        guard let project = model.project(projectID) else { return }
        let panel = NSSavePanel()
        panel.title = String(localized: "project.export.title")
        panel.message = String(localized: "project.export.message")
        panel.allowedContentTypes = [.romProject]
        panel.nameFieldStringValue = project.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let withoutFolders = NSButton(checkboxWithTitle: String(localized: "project.export.withoutFolders"), target: nil, action: nil)
        withoutFolders.toolTip = String(localized: "project.export.withoutFolders.help")
        let accessory = NSStackView(views: [withoutFolders])
        accessory.edgeInsets = NSEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        panel.accessoryView = accessory
        let delegate = Guard { model.exportConflict(at: $0) }
        panel.delegate = delegate
        let response = withExtendedLifetime(delegate) { panel.runModal() }
        guard response == .OK, let url = panel.url else { return }
        let includeFolders = withoutFolders.state != .on
        Task { await model.exportProject(projectID, to: url, includeFolders: includeFolders) }
    }

    static func `import`(model: AppModel) {
        let panel = NSOpenPanel()
        panel.title = String(localized: "project.import.title")
        panel.message = String(localized: "project.import.message")
        panel.allowedContentTypes = [.romProject, .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await model.importProject(from: url) }
    }
}

/// Confirmation de la suppression d'un groupe avec ses projets : elle les nomme tous, « Annuler » par défaut.
struct DeleteGroupSheet: View {
    let group: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let projects = model.projects(inGroup: group)
        VStack(alignment: .leading, spacing: 14) {
            Text("project.group.delete.title \(group)")
                .font(.title2)
                .bold()
            Text("project.group.delete.count \(projects.count)")
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(projects) { Label($0.name, systemImage: "square.stack.3d.up") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            .frame(height: min(180, CGFloat(projects.count) * 24 + 16))
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            Text("project.group.delete.message")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("project.group.delete.action", role: .destructive) {
                    dismiss()
                    model.deleteGroup(group)
                }
                Button("newProject.cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onExitCommand { dismiss() }
    }
}
