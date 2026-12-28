import Foundation
import RomCore

/// Ce qu'il reste à faire après un import (F-37).
struct ImportNotice: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

// MARK: - Export et import d'un projet (F-37), suppression d'un groupe avec ses projets

extension AppModel {
    /// Raison de refuser d'écrire à cet endroit : l'application n'écrit jamais dans un dossier lu par un projet (NF-01).
    func exportConflict(at url: URL) -> String? {
        let destination = url.deletingLastPathComponent()
        for project in projects {
            for folder in project.sources + project.biosFolders + project.mediaFolders {
                let urls = [folder.url] + (folder.bookmark.flatMap { try? FolderBookmark.resolve($0).url }.map { [$0] } ?? [])
                for protected in urls {
                    if let conflict = TargetGuard.conflict(target: destination, protected: [protected]), conflict.relation != .above {
                        return String(localized: "project.export.refused \(project.name)")
                    }
                }
            }
        }
        return nil
    }

    @discardableResult
    func exportProject(_ id: UUID, to url: URL, includeFolders: Bool) async -> Bool {
        guard let project = project(id) else { return false }
        if let conflict = exportConflict(at: url) {
            fail(conflict, files: [url.path], projectID: id)
            return false
        }
        let library = datLibrary
        let record = project.datID.flatMap { datRecord($0) }
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                let reference = record.map { library.reference(for: $0) } ?? project.expectedDat
                let data = try ProjectExport(project: project, dat: reference, includeFolders: includeFolders).encoded()
                try data.write(to: url, options: [.atomic])
            }
        }.value
        switch result {
        case .success:
            log(.projectExported, details: project.name, files: [url.path], projectID: id)
            return true
        case .failure(let error):
            fail(error.localizedDescription, files: [url.path], projectID: id)
            return false
        }
    }

    /// Crée toujours un nouveau projet ; en cas d'erreur, rien n'est créé.
    @discardableResult
    func importProject(from url: URL) async -> Project? {
        let library = datLibrary
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                let export = try ProjectExport.read(from: url)
                return (export, export.dat.flatMap { library.record(matching: $0) })
            }
        }.value
        switch result {
        case .failure(let error):
            fail(error.localizedDescription, files: [url.path])
            return nil
        case .success(let (export, record)):
            var project = export.makeProject(existingNames: projects.map(\.name))
            project.sortIndex = (projects.map(\.sortIndex).max() ?? -1) + 1
            if let record {
                project.datID = record.id
                project.expectedDat = nil
            }
            guard let saved = save(project) else { return nil }
            log(.projectImported, details: saved.name, files: [url.path], projectID: saved.id)
            openProjectID = saved.id
            importNotice = ImportNotice(message: notice(for: saved, record: record))
            return saved
        }
    }

    private func notice(for project: Project, record: DatRecord?) -> String {
        let hasFolders = !(project.sources + project.biosFolders + project.mediaFolders).isEmpty
        var lines = [String(localized: "project.import.done \(project.name)")]
        lines.append(hasFolders ? String(localized: "project.import.folders") : String(localized: "project.import.noFolders"))
        if let record {
            lines.append(String(localized: "project.import.dat.attached \(record.name)"))
        } else if let expected = project.expectedDat {
            lines.append(String(localized: "project.import.dat.expected \(expected.label)"))
        }
        lines.append(String(localized: "project.import.target"))
        return lines.joined(separator: "\n\n")
    }

    // MARK: Groupe

    func projects(inGroup group: String) -> [Project] {
        orderedProjects.filter { $0.group == group }
    }

    /// Supprime un groupe et les fiches de ses projets (données de l'application). Refusé en bloc si l'un d'eux copie.
    @discardableResult
    func deleteGroup(_ group: String) -> Bool {
        let members = projects(inGroup: group)
        if let busy = members.first(where: { executionSessions[$0.id]?.isBusy == true }) {
            errorMessage = String(localized: "project.group.delete.busy \(group) \(busy.name)")
            return false
        }
        for project in members { deleteProject(project.id) }
        return projects(inGroup: group).isEmpty
    }

    // MARK: Dossiers à désigner de nouveau

    /// Rattache un dossier dont l'accès est perdu, au même endroit ou ailleurs. Aucun fichier n'est touché.
    func relinkFolder(_ folderID: SourceFolder.ID, to url: URL, in id: UUID) {
        guard var project = project(id) else { return }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        if let target = currentTargetURL(of: project), let conflict = TargetGuard.conflict(target: target, protected: [url]) {
            refuse(conflict, files: [url.path], projectID: id)
            return
        }
        let bookmark: Data
        do {
            bookmark = try FolderBookmark.make(for: url)
        } catch {
            fail(String(localized: "log.detail.bookmarkFailed \(error.localizedDescription)"), files: [url.path], projectID: id)
            return
        }
        func relink(_ folders: inout [SourceFolder]) {
            guard let index = folders.firstIndex(where: { $0.id == folderID }) else { return }
            let path = url.standardizedFileURL.path
            guard !folders.contains(where: { $0.id != folderID && $0.url.standardizedFileURL.path == path }) else { return }
            folders[index].path = url.path
            folders[index].bookmark = bookmark
        }
        relink(&project.sources)
        relink(&project.biosFolders)
        relink(&project.mediaFolders)
        if save(project) != nil {
            log(.sourceAccessRestored, details: project.name, files: [url.path], projectID: id)
            invalidateMedia(for: id)
        }
    }

    private func fail(_ message: String, files: [String], projectID: UUID? = nil) {
        errorMessage = message
        log(.error, details: message, files: files, projectID: projectID)
    }
}

extension DatReference {
    /// « No-Intro, Nintendo - Game Boy, version 20261201 »
    var label: String {
        [source == .other ? nil : String(localized: String.LocalizationValue("datSource." + source.rawValue)), name, version.isEmpty ? nil : String(localized: "datReference.version \(version)")]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
