import RomCore
import SwiftUI
import UniformTypeIdentifiers

/// Étape 1 : répertoires sources de roms et dossier BIOS facultatif, chacun dans son cadre
/// avec son bouton et sa propre zone de dépôt (glisser-déposer depuis le Finder).
struct SourcesStepView: View {
    let project: Project
    let access: [SourceFolder.ID: SourceAccess]
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                FolderBox(
                    titleKey: "sources.section.roms",
                    hintKey: "sources.roms.hint",
                    addKey: "sources.addFolder",
                    emptyKey: "sources.empty.description",
                    folders: project.sources,
                    access: access,
                    onAdd: { urls in for url in urls { model.addSource(url, to: project.id) } },
                    onRemove: { model.removeSource($0, from: project.id) },
                    onRelink: { model.relinkFolder($0, to: $1, in: project.id) }
                )
                FolderBox(
                    titleKey: "sources.section.bios",
                    hintKey: "sources.bios.hint",
                    addKey: "sources.bios.add",
                    emptyKey: "sources.bios.empty",
                    folders: project.biosFolders,
                    access: access,
                    onAdd: { urls in for url in urls { model.addSource(url, to: project.id, asBios: true) } },
                    onRemove: { model.removeSource($0, from: project.id) },
                    onRelink: { model.relinkFolder($0, to: $1, in: project.id) }
                )
                FolderBox(
                    titleKey: "sources.section.media",
                    hintKey: "sources.media.hint",
                    addKey: "sources.media.add",
                    emptyKey: "sources.media.empty",
                    folders: project.mediaFolders,
                    access: access,
                    onAdd: { urls in for url in urls { model.addFolder(url, to: project.id, role: .media) } },
                    onRemove: { model.removeSource($0, from: project.id) },
                    onRelink: { model.relinkFolder($0, to: $1, in: project.id) }
                )
            }
            .padding(16)
            Spacer(minLength: 0)
        }
    }
}

/// Cadre d'une liste de dossiers : titre, liste, bouton d'ajout, zone de dépôt propre.
private struct FolderBox: View {
    let titleKey: LocalizedStringKey
    let hintKey: LocalizedStringKey
    let addKey: LocalizedStringKey
    let emptyKey: LocalizedStringKey
    let folders: [SourceFolder]
    let access: [SourceFolder.ID: SourceAccess]
    let onAdd: ([URL]) -> Void
    let onRemove: (SourceFolder.ID) -> Void
    let onRelink: (SourceFolder.ID, URL) -> Void
    @Environment(AppModel.self) private var model
    @State private var showImporter = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(titleKey)
                    .font(.headline)
                Spacer()
                Button {
                    showImporter = true
                } label: {
                    Label(addKey, systemImage: "folder.badge.plus")
                }
            }
            Text(hintKey)
                .font(.callout)
                .foregroundStyle(.secondary)
            if folders.isEmpty {
                Text(emptyKey)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 48)
            } else {
                let names = SourceFolder.distinctNames(folders)
                VStack(spacing: 0) {
                    ForEach(folders) { folder in
                        SourceRow(folder: folder, name: names[folder.id] ?? folder.displayName, access: access[folder.id]) {
                            onRemove(folder.id)
                        } onRelink: { url in
                            onRelink(folder.id, url)
                        }
                        .padding(.vertical, 6)
                        if folder.id != folders.last?.id {
                            Divider()
                        }
                    }
                }
            }
            Label("sources.box.drop", systemImage: "arrow.down.doc")
                .font(.caption)
                .foregroundStyle(isDropTargeted ? Color.accentColor : .secondary)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: [8, 6]))
                .foregroundStyle(isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.5))
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                onAdd(urls)
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let directories = urls.filter { url in
                var isDirectory: ObjCBool = false
                return url.hasDirectoryPath || (FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue)
            }
            onAdd(directories)
            // Le Finder reste sinon au premier plan, et les boutons de l'application paraissent grisés.
            NSApp.activate()
            return !directories.isEmpty
        } isTargeted: { isDropTargeted = $0 }
    }
}

private struct SourceRow: View {
    let folder: SourceFolder
    let name: String
    let access: SourceAccess?
    let onRemove: () -> Void
    let onRelink: (URL) -> Void
    @Environment(AppModel.self) private var model
    @State private var showPicker = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                Text(folder.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
                    .lineLimit(1)
            }
            Spacer()
            SourceAccessBadge(access: access)
            if access == .lost {
                Button("sources.relink") { showPicker = true }
                    .help("sources.relink.help")
                    .fileImporter(isPresented: $showPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                        switch result {
                        case .success(let urls): if let url = urls.first { onRelink(url) }
                        case .failure(let error): model.errorMessage = error.localizedDescription
                        }
                    }
            }
            Button {
                model.revealInFinder(path: folder.path, bookmark: folder.bookmark)
            } label: {
                Label("finder.open", systemImage: "folder")
            }
            .buttonStyle(.link)
            .help("finder.open")
            Button(role: .destructive) {
                onRemove()
            } label: {
                Label("sources.remove", systemImage: "minus.circle")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help("sources.remove.help")
        }
    }
}

/// État d'accès : accessible, perdu, ou en cours de vérification.
struct SourceAccessBadge: View {
    let access: SourceAccess?

    var body: some View {
        switch access {
        case .ok:
            Label("sources.access.ok", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .lost:
            Label("sources.access.lost", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case nil:
            Label("sources.access.checking", systemImage: "clock")
                .foregroundStyle(.secondary)
        }
    }
}
