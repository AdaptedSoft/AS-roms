import AppKit
import Foundation
import RomCore
import SwiftUI

/// Simulation de sortie d'un projet (lot 4a), en mémoire. Le plan est recalculé à la demande.
@MainActor
@Observable
final class OutputSession {
    let projectID: UUID
    var plan: CopyPlan?
    var isPlanning = false
    /// Espace libre sur le volume de la cible, lu lors de la simulation.
    var freeSpace: Int64?
    var targetAccessLost = false
    /// La cible touche un dossier du projet (projet réglé avant l'avenant 1.7) : la copie sera refusée.
    var targetConflict: TargetGuard.Conflict?
    /// Date du rapport et réglages utilisés par le plan, pour savoir s'il est à jour.
    var planReportDate: Date?
    var planSelection: SelectionSettings?
    /// Dernier résumé écrit au journal, pour ne pas le répéter à chaque recalcul.
    var lastLoggedSummary: String?

    init(projectID: UUID) {
        self.projectID = projectID
    }
}

extension AppModel {
    func outputSession(for projectID: UUID) -> OutputSession? {
        outputSessions[projectID]
    }

    /// Enregistre de nouveaux réglages de sortie ; le plan précédent n'est plus valable.
    func updateOutput(_ settings: OutputSettings, for projectID: UUID) {
        guard var project = project(projectID), project.output != settings else { return }
        project.output = settings
        if save(project) != nil {
            outputSessions[projectID]?.plan = nil
        }
    }

    /// Dossier cible choisi par l'utilisateur : signet mémorisé (NF-12), rien n'y est écrit ici.
    func chooseTarget(_ url: URL, for projectID: UUID) {
        guard let project = project(projectID) else { return }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        // Avenant 1.7 : jamais un dossier du projet comme cible, ni dedans, ni au-dessus.
        if let conflict = TargetGuard.conflict(target: url, protected: protectedFolders(of: project)) {
            refuse(conflict, files: [url.path], projectID: projectID)
            return
        }
        var settings = project.output
        settings.targetPath = url.path
        settings.targetBookmark = try? FolderBookmark.make(for: url)
        updateOutput(settings, for: projectID)
        outputSessions[projectID]?.targetAccessLost = false
        log(.outputTargetChosen, details: project.name, files: [url.path], projectID: projectID)
    }

    /// Le plan en mémoire correspond-il aux réglages, à la sélection et au rapport actuels ?
    func isPlanCurrent(for projectID: UUID) -> Bool {
        guard let project = project(projectID), let session = outputSessions[projectID], let plan = session.plan else { return false }
        return plan.settings == project.output && session.planSelection == project.selection
            && session.planReportDate == scanSession(for: projectID)?.report?.date
    }

    /// Calcule le plan de copie (F-30) sans rien écrire : lecture des tailles dans les sources et la cible.
    /// Appelé sans clic à chaque changement de réglage ou de sélection (avenant 1.4, P-18) : si les réglages
    /// changent pendant le calcul, il recommence, pour que le plan affiché soit toujours celui des réglages en vigueur.
    func simulate(for projectID: UUID) async {
        guard project(projectID)?.output.targetPath != nil else { return }
        let session = outputSessions[projectID] ?? OutputSession(projectID: projectID)
        outputSessions[projectID] = session
        guard !session.isPlanning else { return }
        session.isPlanning = true
        defer { session.isPlanning = false }

        var attempts = 0
        while attempts < 5 {
            attempts += 1
            guard let project = project(projectID), let targetPath = project.output.targetPath else { return }
            await loadStoredReport(for: projectID)
            guard let report = scanSession(for: projectID)?.report else { return }
            await buildSelection(for: projectID)
            guard let selectionSession = selectionSessions[projectID], let result = selectionSession.result else { return }
            let entries = selectionSession.entries
            let settings = project.output
            let selectionSettings = project.selection
            let datName = report.datName ?? project.datID.flatMap { datRecord($0) }?.name ?? ""

            // Accès aux dossiers (bac à sable) le temps du calcul.
            var accessed: [URL] = []
            for folder in project.sources + project.biosFolders {
                if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
                    accessed.append(resolved.url)
                }
            }
            var targetURL = URL(fileURLWithPath: targetPath, isDirectory: true)
            if let data = settings.targetBookmark, let resolved = try? FolderBookmark.resolve(data) {
                targetURL = resolved.url
                if resolved.url.startAccessingSecurityScopedResource() { accessed.append(resolved.url) }
            }
            session.targetAccessLost = !FileManager.default.isReadableFile(atPath: targetURL.path)
            session.targetConflict = TargetGuard.conflict(target: targetURL, protected: protectedFolders(of: project))
            session.freeSpace = FreeSpace.available(at: targetURL)

            let library = datLibrary
            let record = report.isArcade ? project.datID.flatMap { datRecord($0) } : nil
            // Images des jeux retenus (lot 6c), d'après l'inventaire du projet.
            await buildMedia(for: projectID)
            var media: [String: [MediaFile]] = [:]
            if settings.copyMedia {
                let included = Set(result.decisions.filter(\.included).map(\.name))
                for entry in entries where included.contains(entry.name) {
                    let files = self.media(for: entry, in: projectID)
                    if !files.isEmpty { media[entry.name] = files }
                }
            }
            let plan = await Task.detached { [media] in
                // Arcade : le DAT fournit la liste des roms de chaque set à reconstruire.
                let dat = record.flatMap { try? library.load($0) }
                return CopyPlanner.plan(report: report, entries: entries, selection: result, settings: settings, datName: datName, environment: .fileSystem, dat: dat, media: media)
            }.value
            for url in accessed { url.stopAccessingSecurityScopedResource() }

            // Réglages ou sélection modifiés pendant le calcul : ce plan est déjà périmé, on recommence.
            if let current = self.project(projectID), current.output != settings || current.selection != selectionSettings { continue }
            session.plan = plan
            session.planReportDate = report.date
            session.planSelection = selectionSettings
            if let plan {
                // Journal : une ligne par résultat différent, pas une par case cochée.
                let skipped = plan.skippedSets.isEmpty ? "" : String(localized: "log.detail.simulationSkipped \(plan.skippedSets.count)")
                let summary = String(localized: "log.detail.simulation \(project.name) \(plan.gameCount) \(plan.filesToWrite) \(plan.skippedCount)") + skipped
                if session.lastLoggedSummary != summary {
                    session.lastLoggedSummary = summary
                    log(.outputSimulated, details: summary, files: [targetPath], projectID: projectID)
                }
            }
            return
        }
    }
}

// MARK: - Séparation source et cible (avenant 1.7)

extension AppModel {
    /// Dossiers que le projet lit et où rien ne doit être écrit : roms, BIOS et images.
    func protectedFolders(of project: Project) -> [URL] {
        (project.sources + project.biosFolders + project.mediaFolders).map(currentURL)
    }

    /// Emplacement actuel d'un dossier : celui du signet s'il répond (dossier déplacé), sinon le chemin enregistré.
    private func currentURL(of folder: SourceFolder) -> URL {
        folder.bookmark.flatMap { try? FolderBookmark.resolve($0).url } ?? folder.url
    }

    func currentTargetURL(of project: Project) -> URL? {
        project.output.targetBookmark.flatMap { try? FolderBookmark.resolve($0).url } ?? project.output.targetURL
    }

    func describe(_ conflict: TargetGuard.Conflict) -> String {
        let folder = (conflict.folder as NSString).abbreviatingWithTildeInPath
        return switch conflict.relation {
        case .same: String(localized: "target.conflict.same \(folder)")
        case .inside: String(localized: "target.conflict.inside \(folder)")
        case .above: String(localized: "target.conflict.above \(folder)")
        }
    }

    func refuse(_ conflict: TargetGuard.Conflict, files: [String], projectID: UUID) {
        let message = describe(conflict)
        errorMessage = message
        log(.error, details: message, files: files, projectID: projectID)
    }
}

// MARK: - Finder

extension AppModel {
    /// Ouvre un dossier dans le Finder (accès au bac à sable rétabli par le signet s'il y en a un).
    func revealInFinder(path: String, bookmark: Data? = nil) {
        var url = URL(fileURLWithPath: path, isDirectory: true)
        var scoped: URL?
        if let bookmark, let resolved = try? FolderBookmark.resolve(bookmark) {
            if path == resolved.url.path {
                url = resolved.url
            } else if path.hasPrefix(resolved.url.path + "/") {
                let relative = String(path.dropFirst(resolved.url.path.count + 1))
                url = resolved.url.appendingPathComponent(relative, isDirectory: true)
            }
            if resolved.url.startAccessingSecurityScopedResource() { scoped = resolved.url }
        }
        defer { scoped?.stopAccessingSecurityScopedResource() }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
            // Ouvre le dossier lui-même (et non son parent avec le dossier sélectionné).
            NSWorkspace.shared.open(url)
        } else if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }
}
