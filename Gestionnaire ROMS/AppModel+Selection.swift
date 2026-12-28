import Foundation
import RomCore
import SwiftUI

/// Liste des jeux d'un projet et résultat de la sélection (lot 3), en mémoire.
@MainActor
@Observable
final class SelectionSession {
    let projectID: UUID
    /// Date du rapport d'analyse utilisé, pour détecter qu'il a changé.
    var reportDate: Date?
    var entries: [GameEntry] = []
    var result: SelectionResult?
    var isBuilding = false
    /// Jeux sélectionnés dans la table (noms).
    var selectedGames: Set<String> = []
    /// Jeu montré dans l'inspecteur : la sélection quand elle se réduit à un seul jeu.
    var selectedGame: String? { selectedGames.count == 1 ? selectedGames.first : nil }

    init(projectID: UUID) {
        self.projectID = projectID
    }
}

extension AppModel {
    func selectionSession(for projectID: UUID) -> SelectionSession? {
        selectionSessions[projectID]
    }

    /// Construit (ou reconstruit si le rapport a changé) la liste des jeux du projet, en arrière-plan.
    func buildSelection(for projectID: UUID) async {
        guard let project = project(projectID) else { return }
        await loadStoredReport(for: projectID)
        guard let report = scanSession(for: projectID)?.report else { return }
        let session = selectionSessions[projectID] ?? SelectionSession(projectID: projectID)
        selectionSessions[projectID] = session
        if session.reportDate == report.date, !session.entries.isEmpty {
            recomputeSelection(for: projectID)
            return
        }
        guard !session.isBuilding else { return }
        session.isBuilding = true
        let library = datLibrary
        let record = project.datID.flatMap { datRecord($0) }
        let entries = await Task.detached {
            let dat = record.flatMap { try? library.load($0) }
            return GameCatalog.build(report: report, dat: dat)
        }.value
        session.entries = entries
        session.reportDate = report.date
        session.isBuilding = false
        recomputeSelection(for: projectID)
        applyMetadata(for: projectID)
        // Le rapport a changé pendant la construction (nouvelle analyse) : on recommence.
        if let current = scanSession(for: projectID)?.report, current.date != report.date {
            await buildSelection(for: projectID)
        }
    }

    /// DAT du projet chargé en arrière-plan (résolution des listes arcade, F-20).
    func loadDat(for projectID: UUID) async -> DatFile? {
        guard let project = project(projectID), let record = project.datID.flatMap({ datRecord($0) }) else { return nil }
        let library = datLibrary
        return await Task.detached { try? library.load(record) }.value
    }

    /// Réapplique les réglages du projet à la liste des jeux (rapide, déterministe).
    func recomputeSelection(for projectID: UUID) {
        guard let project = project(projectID), let session = selectionSessions[projectID] else { return }
        session.result = SelectionEngine.compute(entries: session.entries, settings: project.selection)
    }

    /// Enregistre de nouveaux réglages de sélection et recalcule.
    func updateSelection(_ settings: SelectionSettings, for projectID: UUID) {
        guard var project = project(projectID), project.selection != settings else { return }
        project.selection = settings
        if save(project) != nil {
            recomputeSelection(for: projectID)
        }
    }
}

// MARK: - Sélection manuelle (F-05) et filtres enregistrés (F-23)

extension AppModel {
    /// Exception appliquée à plusieurs jeux d'un coup (clé = nom sans numéro de disque).
    func setException(_ exception: GameException, forGames names: Set<String>, in projectID: UUID) {
        guard var settings = project(projectID)?.selection else { return }
        for name in names {
            for key in [name, GameFamilies.versionKey(name)] {
                settings.oneGame.alwaysKeep.remove(key)
                settings.oneGame.alwaysExclude.remove(key)
            }
            let key = GameFamilies.versionKey(name)
            switch exception {
            case .auto: break
            case .keep: settings.oneGame.alwaysKeep.insert(key)
            case .exclude: settings.oneGame.alwaysExclude.insert(key)
            }
        }
        updateSelection(settings, for: projectID)
    }

    /// Case cochée ou décochée dans la liste (F-05), pour un ou plusieurs jeux.
    func setIncluded(_ included: Bool, forGames names: Set<String>, in projectID: UUID) {
        guard let settings = project(projectID)?.selection, let session = selectionSession(for: projectID) else { return }
        updateSelection(settings.settingIncluded(included, games: names, entries: session.entries), for: projectID)
    }

    /// Exception en vigueur pour un jeu.
    func exception(forGame name: String, in projectID: UUID) -> GameException {
        guard let rules = project(projectID)?.selection.oneGame else { return .auto }
        let keys = [name, GameFamilies.versionKey(name)]
        if keys.contains(where: { rules.alwaysExclude.contains($0) }) { return .exclude }
        if keys.contains(where: { rules.alwaysKeep.contains($0) }) { return .keep }
        return .auto
    }

    /// Enregistre les réglages courants du projet sous un nom (les exceptions ne sont pas reprises).
    func saveFilter(named name: String, from projectID: UUID) {
        guard let settings = project(projectID)?.selection else { return }
        var filters = savedFilters.filter { $0.name.localizedCaseInsensitiveCompare(name) != .orderedSame }
        filters.append(SavedFilter(name: name, settings: settings))
        persistFilters(filters)
    }

    func applyFilter(_ filter: SavedFilter, to projectID: UUID) {
        guard let settings = project(projectID)?.selection else { return }
        updateSelection(settings.applying(filter), for: projectID)
    }

    func deleteFilter(_ id: UUID) {
        persistFilters(savedFilters.filter { $0.id != id })
    }

    private func persistFilters(_ filters: [SavedFilter]) {
        do {
            try filterLibrary.save(filters)
            savedFilters = filterLibrary.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
