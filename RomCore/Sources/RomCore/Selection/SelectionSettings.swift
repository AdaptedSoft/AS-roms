import Foundation

/// Réglages de sélection d'un projet (lot 3), enregistrés avec lui (F-10, NF-16).
public struct SelectionSettings: Codable, Sendable, Equatable {
    /// Catégories exclues (F-21).
    public var excludedFlags: Set<NameFlag>
    /// Genres exclus (F-21).
    public var excludedGenres: Set<GameGenre>
    /// Inclure les fichiers absents du DAT.
    public var includeUnknown: Bool
    /// Exclure les jeux dont il manque des roms.
    public var requireComplete: Bool
    /// Exclure les jeux dont le dump n'est pas marqué vérifié dans le DAT (F-23).
    public var requireVerified: Bool
    /// Régions exclues (F-23) : un jeu est écarté si toutes ses régions sont exclues ; sans région, il est gardé.
    public var excludedRegions: Set<String>
    /// Règle « une version par jeu » et exceptions (F-06, F-22).
    public var oneGame: OneGameRules
    /// Filtres et liste propres à l'arcade (F-20).
    public var arcade: ArcadeSelection
    /// Années retenues (F-04) : bornes incluses, 0 = sans borne ; un jeu sans année connue est gardé.
    public var minYear: Int = 0
    public var maxYear: Int = 0

    public init(excludedFlags: Set<NameFlag> = [.badDump], excludedGenres: Set<GameGenre> = [], includeUnknown: Bool = false, requireComplete: Bool = true, requireVerified: Bool = false, excludedRegions: Set<String> = [], oneGame: OneGameRules = OneGameRules(), arcade: ArcadeSelection = ArcadeSelection()) {
        self.excludedFlags = excludedFlags
        self.excludedGenres = excludedGenres
        self.includeUnknown = includeUnknown
        self.requireComplete = requireComplete
        self.requireVerified = requireVerified
        self.excludedRegions = excludedRegions
        self.oneGame = oneGame
        self.arcade = arcade
    }

    private enum CodingKeys: String, CodingKey {
        case excludedFlags, excludedGenres, includeUnknown, requireComplete, requireVerified, excludedRegions, oneGame, arcade, minYear, maxYear
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        excludedFlags = try container.decodeIfPresent(Set<NameFlag>.self, forKey: .excludedFlags) ?? [.badDump]
        excludedGenres = try container.decodeIfPresent(Set<GameGenre>.self, forKey: .excludedGenres) ?? []
        includeUnknown = try container.decodeIfPresent(Bool.self, forKey: .includeUnknown) ?? false
        requireComplete = try container.decodeIfPresent(Bool.self, forKey: .requireComplete) ?? true
        requireVerified = try container.decodeIfPresent(Bool.self, forKey: .requireVerified) ?? false
        excludedRegions = try container.decodeIfPresent(Set<String>.self, forKey: .excludedRegions) ?? []
        oneGame = try container.decodeIfPresent(OneGameRules.self, forKey: .oneGame) ?? OneGameRules()
        arcade = try container.decodeIfPresent(ArcadeSelection.self, forKey: .arcade) ?? ArcadeSelection()
        minYear = try container.decodeIfPresent(Int.self, forKey: .minYear) ?? 0
        maxYear = try container.decodeIfPresent(Int.self, forKey: .maxYear) ?? 0
    }
}

/// Liste de jeux arcade (F-20) : prédéfinie (classiques) ou importée d'un fichier CSV.
public struct ArcadeGameList: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case top50
        case top200
        case eighties
        case nineties
        case custom
    }

    public var kind: Kind
    /// Titre affiché (nom du fichier pour une liste importée).
    public var title: String
    /// Sets retenus (noms courts, minuscules) ; vide pour une liste prédéfinie, résolue à l'emploi.
    public var names: [String]

    public init(kind: Kind, title: String = "", names: [String] = []) {
        self.kind = kind
        self.title = title
        self.names = names.map { $0.lowercased() }
    }

    /// Jeux de la liste, chacun avec ses noms possibles (le premier est le nom de référence).
    public var setNameGroups: [[String]] {
        switch kind {
        case .custom: names.map { [$0] }
        case .top50: ArcadeTopList.top50.map(\.allNames)
        case .top200: ArcadeTopList.entries.map(\.allNames)
        case .eighties: ArcadeTopList.decade(1980).map(\.allNames)
        case .nineties: ArcadeTopList.decade(1990).map(\.allNames)
        }
    }

    /// Tous les noms de sets acceptés par la liste.
    public var setNames: [String] { setNameGroups.flatMap { $0 } }

    /// Un jeu appartient à la liste par son nom ou par celui de son parent (clones compris).
    public func contains(_ entry: GameEntry) -> Bool {
        contains(entry, names: Set(setNames))
    }

    /// Même test avec l'ensemble des noms déjà construit (évite de le refaire pour chaque jeu).
    public func contains(_ entry: GameEntry, names: Set<String>) -> Bool {
        if names.contains(entry.name.lowercased()) { return true }
        if let parent = entry.cloneOf, names.contains(parent.lowercased()) { return true }
        return false
    }
}

/// Filtres arcade (F-20) : orientation de l'écran, joueurs, boutons, qualité d'émulation, liste.
public struct ArcadeSelection: Codable, Sendable, Equatable {
    public var excludedOrientations: Set<ScreenOrientation>
    /// Nombre de joueurs minimal (0 = sans condition).
    public var minPlayers: Int
    /// Nombre de boutons minimal (0 = sans condition).
    public var minButtons: Int
    /// Écarter les jeux dont l'émulation n'est pas « good » (imperfect, preliminary).
    public var requireGoodDriver: Bool
    public var list: ArcadeGameList?

    public init(excludedOrientations: Set<ScreenOrientation> = [], minPlayers: Int = 0, minButtons: Int = 0, requireGoodDriver: Bool = false, list: ArcadeGameList? = nil) {
        self.excludedOrientations = excludedOrientations
        self.minPlayers = minPlayers
        self.minButtons = minButtons
        self.requireGoodDriver = requireGoodDriver
        self.list = list
    }

    private enum CodingKeys: String, CodingKey {
        case excludedOrientations, minPlayers, minButtons, requireGoodDriver, list
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        excludedOrientations = try c.decodeIfPresent(Set<ScreenOrientation>.self, forKey: .excludedOrientations) ?? []
        minPlayers = try c.decodeIfPresent(Int.self, forKey: .minPlayers) ?? 0
        minButtons = try c.decodeIfPresent(Int.self, forKey: .minButtons) ?? 0
        requireGoodDriver = try c.decodeIfPresent(Bool.self, forKey: .requireGoodDriver) ?? false
        list = try c.decodeIfPresent(ArcadeGameList.self, forKey: .list)
    }

    /// Nombre de règles arcade actives.
    public var activeCount: Int {
        excludedOrientations.count + (minPlayers > 0 ? 1 : 0) + (minButtons > 0 ? 1 : 0) + (requireGoodDriver ? 1 : 0) + (list == nil ? 0 : 1)
    }
}

/// Pourquoi un jeu est écarté.
public enum ExclusionReason: Codable, Sendable, Equatable, Hashable {
    case category(NameFlag)
    case genre(GameGenre)
    case incomplete
    case unknown
    /// Dump non marqué vérifié dans le DAT.
    case notVerified
    /// Toutes les régions du jeu sont exclues ; valeur : la première.
    case region(String)
    /// Une autre version du même jeu a été préférée (1G1R) ; valeur : nom de la version retenue.
    case notPreferredVersion(String)
    /// Exception « toujours exclure ».
    case alwaysExcluded
    // Arcade (F-20).
    case orientation(ScreenOrientation)
    /// Moins de joueurs que demandé ; valeur : joueurs du jeu.
    case players(Int)
    /// Moins de boutons que demandé ; valeur : boutons du jeu.
    case buttons(Int)
    /// Émulation imparfaite ; valeur : état du pilote.
    case imperfectDriver(String)
    /// Absent de la liste choisie ; valeur : titre de la liste.
    case notInList(String)
    /// Hors des années retenues ; valeur : année du jeu.
    case year(Int)
}

/// Décision pour un jeu.
public struct SelectionDecision: Codable, Sendable, Equatable, Identifiable {
    public var name: String
    public var included: Bool
    public var reasons: [ExclusionReason]
    /// Gardé par l'exception « toujours garder », au-delà des règles.
    public var keptByException: Bool = false

    public var id: String { name }
}

/// Résultat d'une sélection : une décision par jeu, et les comptes.
public struct SelectionResult: Sendable, Equatable {
    public var decisions: [SelectionDecision]
    public var includedCount: Int
    public var includedSize: Int64
    public var includedRomCount: Int

    public func decision(for name: String) -> SelectionDecision? {
        decisions.first { $0.name == name }
    }
}

/// Moteur de sélection : applique les réglages à la liste des jeux. Déterministe (NF-16) :
/// l'ordre des décisions suit l'ordre des jeux, et aucune donnée extérieure n'intervient.
public enum SelectionEngine {
    public static func compute(entries: [GameEntry], settings: SelectionSettings) -> SelectionResult {
        let listNames = settings.arcade.list.map { Set($0.setNames) } ?? []
        // 1. Filtres (catégories, genres, complétude, inconnus).
        var decisions: [SelectionDecision] = entries.map { entry in
            var reasons: [ExclusionReason] = []
            if entry.isUnknown, !settings.includeUnknown {
                reasons.append(.unknown)
            }
            if !entry.isUnknown, settings.requireComplete, !entry.isComplete {
                reasons.append(.incomplete)
            }
            if !entry.isUnknown, settings.requireVerified, !entry.isVerified {
                reasons.append(.notVerified)
            }
            if !settings.excludedRegions.isEmpty, !entry.parsed.regions.isEmpty, entry.parsed.regions.allSatisfy({ settings.excludedRegions.contains($0) }) {
                reasons.append(.region(entry.parsed.regions[0]))
            }
            for flag in NameFlag.allCases where settings.excludedFlags.contains(flag) && entry.parsed.flags.contains(flag) {
                reasons.append(.category(flag))
            }
            for genre in GameGenre.allCases where settings.excludedGenres.contains(genre) && entry.parsed.genres.contains(genre) {
                reasons.append(.genre(genre))
            }
            if let year = entry.yearNumber, (settings.minYear > 0 && year < settings.minYear) || (settings.maxYear > 0 && year > settings.maxYear) {
                reasons.append(.year(year))
            }
            if let info = entry.arcade {
                let arcade = settings.arcade
                if let orientation = info.orientation, arcade.excludedOrientations.contains(orientation) {
                    reasons.append(.orientation(orientation))
                }
                if arcade.minPlayers > 0, (info.players ?? 1) < arcade.minPlayers {
                    reasons.append(.players(info.players ?? 1))
                }
                if arcade.minButtons > 0, (info.buttons ?? 0) < arcade.minButtons {
                    reasons.append(.buttons(info.buttons ?? 0))
                }
                if arcade.requireGoodDriver, !info.isDriverGood {
                    reasons.append(.imperfectDriver(info.driverStatus ?? ""))
                }
                if let list = arcade.list, !list.contains(entry, names: listNames) {
                    reasons.append(.notInList(list.title))
                }
            }
            return SelectionDecision(name: entry.name, included: reasons.isEmpty, reasons: reasons)
        }

        // 2. Exceptions par nom (F-22), prioritaires sur tout : « toujours exclure » l'emporte sur « toujours garder ».
        let rules = settings.oneGame
        for index in entries.indices {
            let entry = entries[index]
            let keys = [entry.name, GameFamilies.versionKey(entry.name)]
            if keys.contains(where: { rules.alwaysExclude.contains($0) }) {
                decisions[index].reasons = [.alwaysExcluded]
                decisions[index].included = false
            } else if keys.contains(where: { rules.alwaysKeep.contains($0) }) {
                decisions[index].reasons = []
                decisions[index].included = true
                decisions[index].keptByException = true
            }
        }

        // 3. Une version par jeu (F-06) : par famille, la version la mieux classée ; les autres sont écartées.
        if rules.enabled {
            applyOneGamePerFamily(entries: entries, rules: rules, decisions: &decisions)
        }

        var count = 0
        var size: Int64 = 0
        var roms = 0
        for (entry, decision) in zip(entries, decisions) where decision.included {
            count += 1
            size += entry.size
            roms += entry.romIDs.count
        }
        return SelectionResult(decisions: decisions, includedCount: count, includedSize: size, includedRomCount: roms)
    }

    private static func applyOneGamePerFamily(entries: [GameEntry], rules: OneGameRules, decisions: inout [SelectionDecision]) {
        let hasCloneLinks = entries.contains { $0.cloneOf != nil }
        // famille → version → indices des jeux (disques) ; ordre d'apparition conservé.
        var families: [String: [String: [Int]]] = [:]
        var familyOrder: [String] = []
        for (index, entry) in entries.enumerated() where !entry.isUnknown {
            let family = GameFamilies.familyKey(entry, datHasCloneLinks: hasCloneLinks)
            let version = GameFamilies.versionKey(entry.name)
            if families[family] == nil { familyOrder.append(family) }
            families[family, default: [:]][version, default: []].append(index)
        }
        for family in familyOrder {
            guard let versions = families[family], versions.count > 1 else { continue }
            let forced = versions.filter { $0.value.contains { decisions[$0].keptByException } }
            var winners = Set(forced.keys)
            if winners.isEmpty {
                let candidates = versions.filter { $0.value.contains { decisions[$0].included } }
                guard !candidates.isEmpty else { continue }
                let best = candidates.min { lhs, rhs in
                    score(version: lhs.key, indices: lhs.value, entries: entries, rules: rules) < score(version: rhs.key, indices: rhs.value, entries: entries, rules: rules)
                }!
                winners = [best.key]
            }
            let winnerName = winners.sorted().joined(separator: ", ")
            for (version, indices) in versions where !winners.contains(version) {
                for index in indices where decisions[index].included && !decisions[index].keptByException {
                    decisions[index].included = false
                    decisions[index].reasons.append(.notPreferredVersion(winnerName))
                }
            }
        }
    }

    /// Classement d'une version : ses critères dans l'ordre des règles, puis son nom (déterminisme).
    private static func score(version: String, indices: [Int], entries: [GameEntry], rules: OneGameRules) -> VersionScore {
        let members = indices.map { entries[$0] }
        let representative = members.min { ($0.parsed.discNumber ?? 0, $0.name) < ($1.parsed.discNumber ?? 0, $1.name) }!
        let parsed = representative.parsed
        let expectedDiscs = members.map(\.discCount).max() ?? 1
        let presentDiscs = Set(members.map { $0.parsed.discNumber ?? 1 }).count
        let complete = members.allSatisfy(\.isComplete) && presentDiscs >= expectedDiscs
        let revision = OneGameRules.revisionNumbers(parsed.revision)
        var components: [Int] = []
        for criterion in rules.criteria {
            switch criterion {
            case .region: components.append(rules.regionScore(parsed))
            case .language: components.append(rules.languageScore(parsed))
            case .videoStandard: components.append(rules.videoScore(parsed))
            case .verified: components.append(members.allSatisfy(\.isVerified) ? 0 : 1)
            case .complete: components.append(complete ? 0 : 1)
            case .revision:
                // Révision la plus récente d'abord : on compare l'opposé, composante par composante, sur une largeur fixe.
                let padded = revision + Array(repeating: 0, count: max(0, 4 - revision.count))
                components.append(contentsOf: padded.prefix(4).map { -$0 })
            }
        }
        // Arcade : à critères égaux, le set parent (version de référence de MAME) passe avant ses clones.
        if representative.arcade != nil {
            components.append(representative.isClone ? 1 : 0)
        }
        return VersionScore(components: components, tieBreaker: version)
    }
}
