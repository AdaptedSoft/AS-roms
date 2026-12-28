import Foundation
import RomCore
import SwiftUI

/// État d'accès à un dossier source, vérifié à l'ouverture du projet (NF-12).
enum SourceAccess: Sendable {
    case ok
    case lost
}

/// Modèle partagé par toutes les fenêtres : projets, journal, erreurs à afficher.
@MainActor
@Observable
final class AppModel {
    let directories: AppDirectories
    let repository: ProjectRepository
    let journal: LogStore
    let datLibrary: DatLibrary
    let analysisStore: AnalysisStore
    let filterLibrary: FilterLibrary
    let consolidationStore: ConsolidationStore

    private(set) var projects: [Project] = []
    /// Filtres enregistrés (F-23), partagés par tous les projets.
    var savedFilters: [SavedFilter] = []
    var datRecords: [DatRecord] = []
    /// Question posée avant de remplacer un DAT par un plus ancien (nom, version présente, version du fichier).
    var confirmOlderDat: @MainActor (String, String, String) -> Bool = AppModel.askOlderDat
    private(set) var journalEntries: [LogEntry] = []
    /// Message d'erreur à présenter à l'utilisateur, s'il y en a un.
    var errorMessage: String?
    var isCreatingProject = false
    /// Projet dont le renommage est demandé (feuille de la fenêtre principale).
    var projectToRename: UUID?
    /// Projet pour lequel un nouveau groupe est demandé (feuille de la fenêtre principale).
    var projectForNewGroup: UUID?
    /// Groupe à renommer.
    var groupToRename: String?
    /// Projet dont la suppression est demandée (confirmation dans la fenêtre principale).
    var projectToDelete: UUID?
    /// Groupe à supprimer avec ses projets (avenant 1.6).
    var groupToDelete: String?
    /// Ce qu'il reste à faire après l'import d'un projet (F-37).
    var importNotice: ImportNotice?
    /// Tri des projets (avenant 1.2), mémorisé.
    var sortOrder: ProjectSortOrder {
        didSet { UserDefaults.standard.set(sortOrder.rawValue, forKey: "projectSortOrder") }
    }
    /// Projet affiché dans la fenêtre principale ; `nil` pour l'accueil.
    var openProjectID: UUID?
    /// Projet sélectionné dans la liste de l'accueil (pour l'inspecteur).
    var homeSelection: UUID?
    /// Fenêtres annexes ouvertes (pour que leurs boutons les ouvrent ou les ferment).
    var isJournalWindowOpen = false
    var isDatLibraryWindowOpen = false
    /// Page affichée par la fenêtre d'aide (F-35).
    var helpTarget = HelpTarget(page: .gettingStarted)

    /// Recherche de mise à jour (F-36) : état montré par la fenêtre de mise à jour.
    var updateCheck: UpdateCheckState = .idle

    /// Page d'aide de ce que l'utilisateur regarde : l'étape du projet ouvert, sinon les premiers pas.
    var contextualHelpPage: HelpPage {
        guard let id = openProjectID, let project = project(id) else { return .gettingStarted }
        return HelpPage(step: project.currentStep)
    }
    /// Analyse en cours ou terminée, par projet (en mémoire ; le cache des empreintes est sur disque).
    var scanSessions: [UUID: ScanSession] = [:]
    /// Liste des jeux et sélection calculée, par projet (lot 3).
    var selectionSessions: [UUID: SelectionSession] = [:]
    /// Simulation de sortie, par projet (lot 4).
    var outputSessions: [UUID: OutputSession] = [:]
    var mediaSessions: [UUID: MediaSession] = [:]
    var onlineMediaSessions: [UUID: OnlineMediaSession] = [:]
    /// Consolidation en cours ou dernière opération, par projet (lot 4).
    var executionSessions: [UUID: ExecutionSession] = [:]

    init(directories: AppDirectories = .standard) {
        self.directories = directories
        self.repository = ProjectRepository(directory: directories.projectsDirectory)
        self.journal = LogStore(fileURL: directories.journalFile)
        self.datLibrary = DatLibrary(directory: directories.datDirectory)
        self.analysisStore = AnalysisStore(directory: directories.analysesDirectory)
        self.filterLibrary = FilterLibrary(fileURL: directories.filtersFile)
        self.consolidationStore = ConsolidationStore(directory: directories.consolidationsDirectory)
        self.savedFilters = filterLibrary.load()
        self.sortOrder = ProjectSortOrder(rawValue: UserDefaults.standard.string(forKey: "projectSortOrder") ?? "") ?? .manual
        do { try journal.archiveOldEntries() } catch { report(error) }
        reloadJournal()
        reloadDats()
        log(.appLaunched, details: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
        reloadProjects()
        if datLibrary.isIndexDamaged {
            errorMessage = String(localized: "datLibrary.damaged")
            log(.error, details: String(localized: "datLibrary.damaged"), files: [directories.datDirectory.path])
        }
    }

    // MARK: - Projets

    func project(_ id: UUID) -> Project? {
        projects.first { $0.id == id }
    }

    func reloadProjects() {
        do {
            let result = try repository.loadAll()
            projects = result.projects
            for file in result.skipped {
                log(.error, details: String(localized: "log.detail.projectUnreadable"), files: [file.path])
            }
        } catch {
            report(error)
        }
    }

    @discardableResult
    func createProject(named name: String) -> Project? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var project = Project(name: trimmed)
        project.sortIndex = (projects.map(\.sortIndex).max() ?? -1) + 1
        guard let saved = save(project) else { return nil }
        log(.projectCreated, details: saved.name, projectID: saved.id)
        return saved
    }

    @discardableResult
    func save(_ project: Project) -> Project? {
        do {
            let saved = try repository.save(project)
            if let index = projects.firstIndex(where: { $0.id == saved.id }) {
                projects[index] = saved
            } else {
                projects.append(saved)
            }
            projects.sort { $0.updatedAt > $1.updatedAt }
            return saved
        } catch {
            report(error)
            return nil
        }
    }

    /// Projets dans l'ordre de tri choisi.
    var orderedProjects: [Project] { sortOrder.sorted(projects) }

    /// Groupes existants, par ordre alphabétique.
    var groups: [String] {
        Array(Set(projects.compactMap(\.group))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Monte ou descend un projet dans l'ordre manuel.
    func moveProject(_ id: UUID, up: Bool) {
        if sortOrder != .manual {
            // L'ordre manuel part de l'ordre affiché actuel.
            for project in ProjectOrdering.renumbered(orderedProjects) {
                save(project)
            }
            sortOrder = .manual
        }
        for project in ProjectOrdering.move(id, up: up, in: projects) {
            save(project)
        }
    }

    /// Réordonnancement natif d'une liste (glisser dans le même groupe).
    func reorderProjects(inGroup group: String?, from offsets: IndexSet, to destination: Int) {
        var ordered = orderedProjects
        var members = ordered.filter { $0.group == group }
        members.move(fromOffsets: offsets, toOffset: destination)
        var iterator = members.makeIterator()
        for index in ordered.indices where ordered[index].group == group {
            if let next = iterator.next() { ordered[index] = next }
        }
        for project in ProjectOrdering.renumbered(ordered) {
            save(project)
        }
        sortOrder = .manual
    }

    /// Insertion d'un projet glissé à une position de la liste d'un groupe (le même ou un autre).
    /// `position` est l'indice dans la liste affichée du groupe cible, projet glissé compris.
    func insertProject(_ id: UUID, inGroup group: String?, at position: Int) {
        let members = orderedProjects.filter { $0.group == group }
        var target: UUID? = position < members.count ? members[position].id : nil
        if target == id {
            return // lâché sur sa propre position
        }
        if let targetID = target, let draggedIndex = members.firstIndex(where: { $0.id == id }), draggedIndex < position {
            // Déplacement vers le bas dans la même liste : la cible reste celle à `position`.
            target = targetID
        }
        placeProject(id, before: target, inGroup: group)
    }

    /// Glisser-déposer : place un projet devant un autre, ou en fin de groupe ; passe en tri manuel.
    func placeProject(_ id: UUID, before targetID: UUID?, inGroup group: String?) {
        guard id != targetID else { return }
        for project in ProjectOrdering.place(id, before: targetID, inGroup: group, in: orderedProjects) {
            save(project)
        }
        sortOrder = .manual
    }

    /// Place un projet dans un groupe (`nil` : hors groupe).
    func setGroup(_ group: String?, for id: UUID) {
        let trimmed = group?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var project = project(id) else { return }
        project.group = (trimmed?.isEmpty ?? true) ? nil : trimmed
        save(project)
    }

    func renameGroup(_ group: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != group else { return }
        for var project in projects where project.group == group {
            project.group = trimmed
            save(project)
        }
    }

    /// Dissout un groupe : ses projets reviennent hors groupe.
    func dissolveGroup(_ group: String) {
        for var project in projects where project.group == group {
            project.group = nil
            save(project)
        }
    }

    /// Supprime la fiche d'un projet et son rapport (données de l'application) ; sources et DAT intacts.
    func deleteProject(_ id: UUID) {
        guard let project = project(id) else { return }
        // Une copie en cours écrit dans la cible : sa trace ne doit pas disparaître avec la fiche.
        guard executionSessions[id]?.isBusy != true else {
            errorMessage = String(localized: "home.delete.busy \(project.name)")
            return
        }
        do {
            try repository.delete(id: id)
        } catch {
            report(error)
            return
        }
        analysisStore.delete(projectID: id)
        consolidationStore.delete(projectID: id)
        scanSessions[id]?.task?.cancel()
        scanSessions[id] = nil
        selectionSessions[id] = nil
        executionSessions[id] = nil
        outputSessions[id] = nil
        mediaSessions[id]?.releaseAccess()
        mediaSessions[id] = nil
        onlineMediaSessions[id]?.worker?.cancel()
        onlineMediaSessions[id] = nil
        projects.removeAll { $0.id == id }
        if openProjectID == id { openProjectID = nil }
        log(.projectDeleted, details: project.name, projectID: id)
    }

    func renameProject(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var project = project(id), !trimmed.isEmpty, trimmed != project.name else { return }
        let oldName = project.name
        project.name = trimmed
        if save(project) != nil {
            log(.projectRenamed, details: "\(oldName) → \(trimmed)", projectID: id)
        }
    }

    func didOpenProject(_ id: UUID) {
        guard let project = project(id) else { return }
        log(.projectOpened, details: project.name, projectID: id)
    }

    func go(to step: ProjectStep, in id: UUID) {
        guard var project = project(id), project.canGo(to: step), step != project.currentStep else { return }
        project.go(to: step)
        if save(project) != nil {
            log(.stepChanged, details: "\(project.name) → \(step.rawValue)", projectID: id)
        }
    }

    func completeCurrentStep(in id: UUID) {
        guard var project = project(id) else { return }
        let finished = project.currentStep
        project.completeCurrentStep()
        if save(project) != nil {
            log(.stepChanged, details: "\(project.name) : \(finished.rawValue) ✓ → \(project.currentStep.rawValue)", projectID: id)
        }
    }

    // MARK: - Sources

    /// Ajoute un dossier source (ou BIOS) au projet et mémorise l'accès (signet sécurisé).
    /// Rôle d'un dossier ajouté au projet.
    enum FolderRole { case source, bios, media }

    func addSource(_ url: URL, to id: UUID, asBios: Bool = false) {
        addFolder(url, to: id, role: asBios ? .bios : .source)
    }

    func addFolder(_ url: URL, to id: UUID, role: FolderRole) {
        guard var project = project(id) else { return }
        var isDirectory: ObjCBool = false
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return
        }
        // Avenant 1.7 : un dossier qui touche la cible déjà choisie est refusé.
        if let target = currentTargetURL(of: project), let conflict = TargetGuard.conflict(target: target, protected: [url]) {
            refuse(conflict, files: [url.path], projectID: id)
            return
        }
        let bookmark: Data?
        do {
            bookmark = try FolderBookmark.make(for: url)
        } catch {
            bookmark = nil
            log(.error, details: String(localized: "log.detail.bookmarkFailed \(error.localizedDescription)"), files: [url.path], projectID: id)
        }
        // Dossier déjà listé mais dont l'accès est perdu : le désigner de nouveau suffit à le retrouver.
        let listed = role == .source ? project.sources : role == .bios ? project.biosFolders : project.mediaFolders
        if let known = listed.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
            if known.bookmark.flatMap({ try? FolderBookmark.resolve($0) }) == nil { relinkFolder(known.id, to: url, in: id) }
            return
        }
        let folder = SourceFolder(path: url.path, bookmark: bookmark)
        let added: Bool
        let action: LogAction
        switch role {
        case .source: added = project.addSource(folder); action = .sourceAdded
        case .bios: added = project.addBiosFolder(folder); action = .biosFolderAdded
        case .media: added = project.addMediaFolder(folder); action = .mediaFolderAdded
        }
        guard added else { return }
        if save(project) != nil {
            log(action, details: project.name, files: [url.path], projectID: id)
            if role == .media { invalidateMedia(for: id) }
        }
    }

    /// Retire un dossier de la liste des sources (ou des dossiers BIOS) du projet. Aucun fichier n'est touché.
    func removeSource(_ folderID: SourceFolder.ID, from id: UUID) {
        guard var project = project(id) else { return }
        if let folder = project.sources.first(where: { $0.id == folderID }) {
            project.removeSource(id: folderID)
            if save(project) != nil {
                log(.sourceRemoved, details: project.name, files: [folder.path], projectID: id)
            }
        } else if let folder = project.mediaFolders.first(where: { $0.id == folderID }) {
            project.removeMediaFolder(id: folderID)
            if save(project) != nil {
                log(.mediaFolderRemoved, details: project.name, files: [folder.path], projectID: id)
                invalidateMedia(for: id)
            }
        } else if let folder = project.biosFolders.first(where: { $0.id == folderID }) {
            project.removeBiosFolder(id: folderID)
            if save(project) != nil {
                log(.biosFolderRemoved, details: project.name, files: [folder.path], projectID: id)
            }
        }
    }

    /// Vérifie l'accès à chaque source via son signet ; rafraîchit les signets périmés.
    func checkAccess(of id: UUID) -> [SourceFolder.ID: SourceAccess] {
        guard var project = project(id) else { return [:] }
        var result: [SourceFolder.ID: SourceAccess] = [:]
        var changed = false
        // Lu avant : `check` modifie les listes du projet, qui ne peut pas être relu pendant ce temps.
        let name = project.name
        func check(_ folders: inout [SourceFolder]) {
            for (index, folder) in folders.enumerated() {
                var access = SourceAccess.lost
                if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data) {
                    if FolderBookmark.isReadable(resolved.url) {
                        access = .ok
                        if resolved.isStale, let fresh = try? FolderBookmark.withAccess(to: resolved.url, FolderBookmark.make) {
                            folders[index].bookmark = fresh
                            folders[index].path = resolved.url.path
                            changed = true
                            log(.sourceAccessRestored, details: name, files: [resolved.url.path], projectID: id)
                        }
                    }
                }
                if access == .lost {
                    log(.sourceAccessLost, details: name, files: [folder.path], projectID: id)
                }
                result[folder.id] = access
            }
        }
        check(&project.sources)
        check(&project.biosFolders)
        check(&project.mediaFolders)
        if changed {
            save(project)
        }
        return result
    }

    // MARK: - Journal

    func reloadJournal() {
        do {
            journalEntries = try journal.readAll()
        } catch {
            report(error)
        }
    }

    func log(_ action: LogAction, details: String = "", files: [String] = [], projectID: UUID? = nil) {
        let entry = LogEntry(action: action, details: details, files: files, projectID: projectID)
        do {
            try journal.append(entry)
            journalEntries.append(entry)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func report(_ error: Error) {
        errorMessage = error.localizedDescription
        log(.error, details: error.localizedDescription)
    }
}
