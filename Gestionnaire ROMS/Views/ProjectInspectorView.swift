import RomCore
import SwiftUI

/// Inspecteur du projet : informations générales, état des étapes, sources.
struct ProjectInspectorView: View {
    let project: Project
    let access: [SourceFolder.ID: SourceAccess]
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("inspector.project") {
                LabeledContent("inspector.name") {
                    HStack {
                        Text(project.name)
                        Button {
                            model.projectToRename = project.id
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless)
                        .help("renameProject.title")
                    }
                }
                LabeledContent("inspector.group") {
                    Menu {
                        Button("project.group.none") { model.setGroup(nil, for: project.id) }
                            .disabled(project.group == nil)
                        ForEach(model.groups, id: \.self) { group in
                            Button(group) { model.setGroup(group, for: project.id) }
                                .disabled(project.group == group)
                        }
                        Divider()
                        Button("project.group.new") { model.projectForNewGroup = project.id }
                    } label: {
                        Text(project.group ?? String(localized: "project.group.none"))
                    }
                    .fixedSize()
                }
                LabeledContent("inspector.order") {
                    HStack(spacing: 4) {
                        Button {
                            model.moveProject(project.id, up: true)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .help("project.moveUp")
                        Button {
                            model.moveProject(project.id, up: false)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .help("project.moveDown")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                LabeledContent("inspector.dat") {
                    if let id = project.datID, let record = model.datRecord(id) {
                        Text(record.name)
                            .multilineTextAlignment(.trailing)
                    } else {
                        Text("inspector.dat.none")
                            .foregroundStyle(.secondary)
                    }
                }
                LabeledContent("inspector.created") {
                    Text(project.createdAt, format: .dateTime.day().month().year().hour().minute())
                }
                LabeledContent("inspector.updated") {
                    Text(project.updatedAt, format: .dateTime.day().month().year().hour().minute())
                }
            }
            if !project.biosFolders.isEmpty {
                Section("inspector.biosFolders") {
                    ForEach(project.biosFolders) { folder in
                        LabeledContent {
                            SourceAccessBadge(access: access[folder.id])
                                .labelStyle(.iconOnly)
                        } label: {
                            Text(project.sourceName(folder.id))
                            Text(abbreviatedPath(folder.path))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .truncationMode(.head)
                                .lineLimit(1)
                        }
                        .help(folder.path)
                        .contextMenu {
                            Button("finder.open") { model.revealInFinder(path: folder.path, bookmark: folder.bookmark) }
                        }
                    }
                }
            }
            if !project.mediaFolders.isEmpty {
                Section("inspector.mediaFolders") {
                    ForEach(project.mediaFolders) { folder in
                        LabeledContent {
                            SourceAccessBadge(access: access[folder.id])
                                .labelStyle(.iconOnly)
                        } label: {
                            Text(project.sourceName(folder.id))
                            Text(abbreviatedPath(folder.path))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .truncationMode(.head)
                                .lineLimit(1)
                        }
                        .help(folder.path)
                        .contextMenu {
                            Button("finder.open") { model.revealInFinder(path: folder.path, bookmark: folder.bookmark) }
                        }
                    }
                }
            }
            Section("inspector.sources \(project.sources.count)") {
                if project.sources.isEmpty {
                    Text("inspector.sources.none")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(project.sources) { folder in
                        LabeledContent {
                            SourceAccessBadge(access: access[folder.id])
                                .labelStyle(.iconOnly)
                        } label: {
                            Text(project.sourceName(folder.id))
                            Text(abbreviatedPath(folder.path))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .truncationMode(.head)
                                .lineLimit(1)
                        }
                        .help(folder.path)
                        .contextMenu {
                            Button("finder.open") { model.revealInFinder(path: folder.path, bookmark: folder.bookmark) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Chemin avec « ~ » pour le dossier personnel, plus court à lire.
    private func abbreviatedPath(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
