import Foundation

/// Un projet : une collection traitée, avec ses sources, ses réglages et l'étape atteinte (F-10).
public struct Project: Codable, Identifiable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var updatedAt: Date
    /// Étape affichée et en cours de travail.
    public var currentStep: ProjectStep
    /// État de chaque étape (à faire, en cours, terminé, à revoir).
    public var stepStates: [ProjectStep: StepState]
    /// Répertoires sources de roms.
    public var sources: [SourceFolder]
    /// DAT de référence choisi dans la bibliothèque (étape Référence).
    public var datID: UUID?
    /// DAT attendu après un import (F-37), tant qu'aucun DAT n'est choisi.
    public var expectedDat: DatReference?
    /// Dossiers contenant les BIOS (facultatif, F-08) ; lus seulement, comme les sources.
    public var biosFolders: [SourceFolder]
    /// Dossiers d'images désignés (F-02, lot 6) ; les dossiers « images » et « videos » des sources
    /// sont pris en compte sans être listés ici.
    public var mediaFolders: [SourceFolder]
    /// Groupe de la barre latérale (avenant 1.2), `nil` hors groupe.
    public var group: String?
    /// Rang dans l'ordre manuel (avenant 1.2).
    public var sortIndex: Int
    /// Réglages de sélection (lot 3).
    public var selection: SelectionSettings
    /// Réglages de sortie (étape 5, lot 4).
    public var output: OutputSettings

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.currentStep = .sources
        var states: [ProjectStep: StepState] = [:]
        for step in ProjectStep.allCases {
            states[step] = .todo
        }
        states[.sources] = .inProgress
        self.stepStates = states
        self.sources = []
        self.datID = nil
        self.biosFolders = []
        self.mediaFolders = []
        self.group = nil
        self.sortIndex = 0
        self.selection = SelectionSettings()
        self.output = OutputSettings()
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, createdAt, updatedAt, currentStep, stepStates, sources, datID, biosFolders, mediaFolders, group, sortIndex, selection, output, expectedDat
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        currentStep = try container.decode(ProjectStep.self, forKey: .currentStep)
        stepStates = try container.decode([ProjectStep: StepState].self, forKey: .stepStates)
        sources = try container.decode([SourceFolder].self, forKey: .sources)
        datID = try container.decodeIfPresent(UUID.self, forKey: .datID)
        biosFolders = try container.decodeIfPresent([SourceFolder].self, forKey: .biosFolders) ?? []
        mediaFolders = try container.decodeIfPresent([SourceFolder].self, forKey: .mediaFolders) ?? []
        group = try container.decodeIfPresent(String.self, forKey: .group)
        sortIndex = try container.decodeIfPresent(Int.self, forKey: .sortIndex) ?? 0
        selection = try container.decodeIfPresent(SelectionSettings.self, forKey: .selection) ?? SelectionSettings()
        expectedDat = try container.decodeIfPresent(DatReference.self, forKey: .expectedDat)
        output = try container.decodeIfPresent(OutputSettings.self, forKey: .output) ?? OutputSettings()
    }

    // MARK: - Étapes

    public func state(of step: ProjectStep) -> StepState {
        stepStates[step] ?? .todo
    }

    /// Une étape est accessible si elle a déjà été commencée (on peut toujours revenir en arrière,
    /// mais on ne saute pas une étape jamais atteinte).
    public func canGo(to step: ProjectStep) -> Bool {
        state(of: step) != .todo
    }

    /// Se place sur une étape déjà commencée. En revenant en arrière, les étapes suivantes
    /// déjà terminées passent « à revoir » sans perdre le travail (SPEC point 6).
    public mutating func go(to step: ProjectStep) {
        guard canGo(to: step), step != currentStep else { return }
        if step < currentStep {
            for later in step.followingSteps where state(of: later) == .done || state(of: later) == .inProgress {
                stepStates[later] = .toReview
            }
        }
        if state(of: step) == .done || state(of: step) == .toReview {
            stepStates[step] = .inProgress
        }
        currentStep = step
    }

    /// Termine l'étape en cours et ouvre la suivante.
    public mutating func completeCurrentStep() {
        stepStates[currentStep] = .done
        if let next = currentStep.next {
            if state(of: next) == .todo || state(of: next) == .toReview {
                stepStates[next] = .inProgress
            }
            currentStep = next
        }
    }

    // MARK: - Sources

    /// Ajoute un répertoire source s'il n'est pas déjà présent. Renvoie `true` s'il a été ajouté.
    @discardableResult
    public mutating func addSource(_ folder: SourceFolder) -> Bool {
        let normalized = folder.url.standardizedFileURL.path
        guard !sources.contains(where: { $0.url.standardizedFileURL.path == normalized }) else {
            return false
        }
        sources.append(folder)
        return true
    }

    public mutating func removeSource(id: SourceFolder.ID) {
        sources.removeAll { $0.id == id }
    }

    @discardableResult
    public mutating func addBiosFolder(_ folder: SourceFolder) -> Bool {
        let normalized = folder.url.standardizedFileURL.path
        guard !biosFolders.contains(where: { $0.url.standardizedFileURL.path == normalized }) else { return false }
        biosFolders.append(folder)
        return true
    }

    @discardableResult
    public mutating func addMediaFolder(_ folder: SourceFolder) -> Bool {
        let normalized = folder.url.standardizedFileURL.path
        guard !mediaFolders.contains(where: { $0.url.standardizedFileURL.path == normalized }) else { return false }
        mediaFolders.append(folder)
        return true
    }

    /// Empreinte des dossiers analysés (sources et BIOS) : si elle change, le rapport d'analyse est périmé.
    public var scanSignature: String {
        (sources.map(\.path).sorted() + ["|bios|"] + biosFolders.map(\.path).sorted()).joined(separator: "\n")
    }

    public mutating func removeMediaFolder(id: SourceFolder.ID) {
        mediaFolders.removeAll { $0.id == id }
    }

    public mutating func removeBiosFolder(id: SourceFolder.ID) {
        biosFolders.removeAll { $0.id == id }
    }
}


/// Tri des projets dans la barre latérale et à l'accueil (avenant 1.2).
public enum ProjectSortOrder: String, Codable, Sendable, CaseIterable {
    case manual
    case createdAt
    case alphabetical

    /// Projets triés ; en manuel, par rang puis date de création (projets anciens sans rang).
    public func sorted(_ projects: [Project]) -> [Project] {
        switch self {
        case .manual:
            projects.sorted { ($0.sortIndex, $0.createdAt, $0.name) < ($1.sortIndex, $1.createdAt, $1.name) }
        case .createdAt:
            projects.sorted { ($0.createdAt, $0.name) < ($1.createdAt, $1.name) }
        case .alphabetical:
            projects.sorted {
                let order = $0.name.localizedCaseInsensitiveCompare($1.name)
                return order == .orderedSame ? $0.createdAt < $1.createdAt : order == .orderedAscending
            }
        }
    }
}

public enum ProjectOrdering {
    /// Déplace un projet d'un cran dans son groupe et renumérote les rangs ; renvoie les projets modifiés.
    public static func move(_ id: UUID, up: Bool, in projects: [Project]) -> [Project] {
        var ordered = ProjectSortOrder.manual.sorted(projects)
        guard let index = ordered.firstIndex(where: { $0.id == id }) else { return [] }
        let group = ordered[index].group
        let siblings = ordered.indices.filter { ordered[$0].group == group }
        guard let position = siblings.firstIndex(of: index) else { return [] }
        let target = up ? position - 1 : position + 1
        guard siblings.indices.contains(target) else { return [] }
        ordered.swapAt(index, siblings[target])
        return renumbered(ordered)
    }

    /// Place un projet juste avant un autre (il prend son groupe), ou en fin de groupe si `before` est nil.
    /// `projects` doit être dans l'ordre affiché ; renvoie la liste entière renumérotée.
    public static func place(_ id: UUID, before targetID: UUID?, inGroup group: String?, in projects: [Project]) -> [Project] {
        var ordered = projects
        guard let index = ordered.firstIndex(where: { $0.id == id }) else { return [] }
        var moved = ordered.remove(at: index)
        if let targetID, let target = ordered.firstIndex(where: { $0.id == targetID }) {
            moved.group = ordered[target].group
            ordered.insert(moved, at: target)
        } else {
            moved.group = group
            let last = ordered.lastIndex { $0.group == group }
            ordered.insert(moved, at: last.map { $0 + 1 } ?? ordered.count)
        }
        return renumbered(ordered)
    }

    /// Attribue des rangs consécutifs dans l'ordre donné.
    public static func renumbered(_ ordered: [Project]) -> [Project] {
        var result: [Project] = []
        for (rank, var project) in ordered.enumerated() {
            project.sortIndex = rank
            result.append(project)
        }
        return result
    }
}

extension Project {
    /// Nom d'affichage d'une source ou d'un dossier BIOS, distinct des autres dossiers du projet.
    public func sourceName(_ sourceID: UUID) -> String {
        SourceFolder.distinctNames(sources + biosFolders + mediaFolders)[sourceID] ?? ""
    }
}
