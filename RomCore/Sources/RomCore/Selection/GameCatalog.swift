import Foundation

/// Un jeu présent dans les sources, tel que vu par l'étape Sélection.
public struct GameEntry: Codable, Identifiable, Sendable, Equatable {
    /// Nom du jeu du DAT, ou nom du fichier pour un fichier inconnu.
    public var name: String
    public var parsed: ParsedName
    /// Jeu parent (lien parent/clone du DAT), `nil` pour un parent ou un fichier inconnu.
    public var cloneOf: String?
    /// Absent du DAT.
    public var isUnknown: Bool
    /// Toutes les roms du jeu sont présentes.
    public var isComplete: Bool
    /// Au moins une rom est marquée « verified » dans le DAT.
    public var isVerified: Bool
    public var romCount: Int
    public var presentRomCount: Int
    public var size: Int64
    /// Identifiants des roms analysées qui composent le jeu.
    public var romIDs: [UUID]
    public var sourceIDs: [UUID]
    /// Nombre de disques du jeu (même nom sans numéro de disque) dans le DAT ; 1 pour un jeu simple.
    public var discCount: Int = 1
    /// Données arcade (lot 5) ; `nil` pour un jeu de console ou un fichier inconnu.
    public var arcade: ArcadeGameInfo?
    /// Métadonnées obtenues en ligne (lot 6b) ; `nil` tant qu'aucune n'a été récupérée.
    public var metadata: GameMetadata?

    public var id: String { name }
    /// Année : du DAT arcade d'abord, sinon des métadonnées en ligne.
    public var year: String? { arcade?.year ?? metadata?.year }
    public var yearNumber: Int? { year.flatMap { Int($0.prefix(4)) } }
    /// Éditeur : métadonnées en ligne, sinon le fabricant du DAT arcade.
    public var publisher: String? { metadata?.publisher ?? arcade?.manufacturer }
    public var isClone: Bool { cloneOf != nil }
    public var familyName: String { cloneOf ?? name }
}

/// Ce que l'étape Sélection sait d'un set arcade (titre complet, année, commandes, état).
public struct ArcadeGameInfo: Codable, Sendable, Equatable {
    public var description: String
    public var year: String?
    public var manufacturer: String?
    public var players: Int?
    public var buttons: Int?
    public var orientation: ScreenOrientation?
    public var driverStatus: String?
    public var missingDependencies: [String]
    public var sampleOf: String?

    public init(description: String, year: String? = nil, manufacturer: String? = nil, players: Int? = nil, buttons: Int? = nil, orientation: ScreenOrientation? = nil, driverStatus: String? = nil, missingDependencies: [String] = [], sampleOf: String? = nil) {
        self.description = description
        self.year = year
        self.manufacturer = manufacturer
        self.players = players
        self.buttons = buttons
        self.orientation = orientation
        self.driverStatus = driverStatus
        self.missingDependencies = missingDependencies
        self.sampleOf = sampleOf
    }

    /// Année en nombre (« 1991 » ; « 199?" » → nil).
    public var yearNumber: Int? { year.flatMap { Int($0) } }
    /// Pilote marqué « good » (ni « imperfect » ni « preliminary ») ; inconnu = bon.
    public var isDriverGood: Bool { driverStatus == nil || driverStatus == "good" }
}

/// Construit la liste des jeux présents à partir du rapport d'analyse et du DAT.
public enum GameCatalog {
    public static func build(report: AnalysisReport, dat: DatFile?) -> [GameEntry] {
        var byGame: [String: [AnalyzedRom]] = [:]
        var unknown: [AnalyzedRom] = []
        for entry in report.roms where !entry.rom.isBios {
            if let game = entry.gameName, entry.status != .unknown {
                byGame[game, default: []].append(entry)
                for other in Set((entry.alsoIn ?? []).map(\.gameName)) where other != game {
                    byGame[other, default: []].append(contentsOf: entry.credits(forGame: other))
                }
                if entry.alsoIn?.contains(where: { $0.gameName == game }) == true {
                    byGame[game, default: []].append(contentsOf: entry.credits(forGame: game).dropFirst())
                }
            } else {
                unknown.append(entry)
            }
        }
        var entries: [GameEntry] = []
        if let arcade = report.arcade {
            // Arcade : un jeu par set jouable présent (BIOS, périphériques, machines mécaniques et sets
            // absents écartés) ; le titre vient de la description du DAT.
            for set in arcade.sets where set.kind == .game && set.isPlayable && set.state != .missing {
                let roms = (byGame[set.name] ?? []).sorted { ($0.rom.relativePath, $0.rom.entryName ?? "") < ($1.rom.relativePath, $1.rom.entryName ?? "") }
                var seen = Set<String>()
                var size: Int64 = 0
                for rom in roms where seen.insert(rom.datRomName ?? rom.rom.displayName).inserted { size += rom.rom.size }
                var entry = GameEntry(
                    name: set.name,
                    parsed: ParsedName.parseArcade(set.description),
                    cloneOf: set.cloneOf,
                    isUnknown: false,
                    isComplete: set.state == .complete,
                    isVerified: false,
                    romCount: set.romsRequired + set.disksRequired,
                    presentRomCount: set.romsPresent + set.disksPresent,
                    size: size,
                    romIDs: roms.map(\.id),
                    sourceIDs: Array(Set(roms.map(\.rom.sourceID))).sorted { $0.uuidString < $1.uuidString }
                )
                entry.arcade = ArcadeGameInfo(description: set.description, year: set.year, manufacturer: set.manufacturer, players: set.players, buttons: set.buttons, orientation: set.orientation, driverStatus: set.driverStatus, missingDependencies: set.missingDependencies, sampleOf: set.sampleOf)
                entries.append(entry)
            }
            byGame = [:]
        }
        // Un DAT peut, par erreur, répéter un nom de jeu : on garde le premier.
        let games = Dictionary((dat?.games ?? []).map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var discCounts: [String: Int] = [:]
        for game in dat?.games ?? [] { discCounts[GameFamilies.versionKey(game.name), default: 0] += 1 }
        for (name, roms) in byGame {
            let game = games[name]
            let datRoms = game?.roms.filter { !$0.isDisk } ?? []
            // Une rom du DAT comptée une fois même si plusieurs exemplaires sont présents.
            let presentNames = Set(roms.compactMap(\.datRomName))
            let descriptorFound = datRoms.contains { ["cue", "gdi", "ccd"].contains(($0.name as NSString).pathExtension.lowercased()) }
            let presentCount = datRoms.isEmpty ? presentNames.count : datRoms.filter { rom in
                presentNames.contains(rom.name) || (descriptorFound && ["cue", "gdi", "ccd"].contains((rom.name as NSString).pathExtension.lowercased()) && roms.contains { $0.rom.container == .chd })
            }.count
            let romCount = datRoms.isEmpty ? presentNames.count : datRoms.count
            // Taille : un exemplaire par rom du DAT (le premier rencontré).
            var seen = Set<String>()
            var size: Int64 = 0
            var ids: [UUID] = []
            for rom in roms.sorted(by: { ($0.rom.relativePath, $0.rom.entryName ?? "") < ($1.rom.relativePath, $1.rom.entryName ?? "") }) {
                if !ids.contains(rom.id) { ids.append(rom.id) }
                if let datName = rom.datRomName, seen.insert(datName).inserted {
                    size += rom.rom.size
                }
            }
            entries.append(GameEntry(
                name: name,
                parsed: ParsedName.parse(name),
                cloneOf: game?.cloneOf,
                isUnknown: false,
                isComplete: presentCount >= romCount,
                isVerified: datRoms.contains { $0.status == .verified },
                romCount: romCount,
                presentRomCount: presentCount,
                size: size,
                romIDs: ids,
                sourceIDs: Array(Set(roms.map(\.rom.sourceID))).sorted { $0.uuidString < $1.uuidString },
                discCount: max(1, discCounts[GameFamilies.versionKey(name)] ?? 1)
            ))
        }
        // Fichiers inconnus : un jeu par fichier (ou par jeu disque regroupé). En arcade, une archive
        // inconnue (set d'une autre version de MAME) fait une seule ligne, nommée comme l'archive.
        let isArcade = report.arcade != nil
        var byUnknownGroup: [String: [AnalyzedRom]] = [:]
        for entry in unknown {
            let key = entry.rom.groupID?.uuidString ?? (isArcade && entry.rom.container.isArchive ? "archive:" + entry.rom.containerPath : entry.id.uuidString)
            byUnknownGroup[key, default: []].append(entry)
        }
        // Les noms servent d'identifiants : deux fichiers inconnus de même nom (dossiers différents,
        // doublons) sont distingués par leur chemin, de façon déterministe.
        var usedNames = Set(entries.map(\.name))
        let unknownGroups = byUnknownGroup.values.map { roms -> (name: String, path: String, roms: [AnalyzedRom]) in
            let first = roms[0]
            if isArcade, first.rom.container.isArchive, first.rom.groupID == nil {
                let archive = ((first.rom.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension
                return (archive, first.rom.relativePath, roms.sorted { ($0.rom.entryName ?? "") < ($1.rom.entryName ?? "") })
            }
            return (first.rom.groupName ?? first.rom.displayName, first.rom.relativePath, roms)
        }.sorted { ($0.name, $0.path) < ($1.name, $1.path) }
        var nameCounts: [String: Int] = [:]
        for group in unknownGroups { nameCounts[group.name, default: 0] += 1 }
        for group in unknownGroups {
            let roms = group.roms
            var name = group.name
            if nameCounts[group.name, default: 0] > 1 || usedNames.contains(name) {
                name = "\(group.name) [\(group.path)]"
            }
            var counter = 2
            while !usedNames.insert(name).inserted {
                name = "\(group.name) [\(group.path)] (\(counter))"
                counter += 1
            }
            entries.append(GameEntry(
                name: name,
                parsed: ParsedName.parse(name),
                cloneOf: nil,
                isUnknown: true,
                isComplete: true,
                isVerified: false,
                romCount: roms.count,
                presentRomCount: roms.count,
                size: roms.reduce(0) { $0 + $1.rom.size },
                romIDs: roms.map(\.id),
                sourceIDs: Array(Set(roms.map(\.rom.sourceID))).sorted { $0.uuidString < $1.uuidString }
            ))
        }
        // Arcade : jeux reconnus d'abord, par titre ; les archives inconnues ensuite.
        if isArcade {
            return entries.sorted {
                if $0.isUnknown != $1.isUnknown { return !$0.isUnknown }
                let byTitle = $0.parsed.title.localizedCaseInsensitiveCompare($1.parsed.title)
                return byTitle == .orderedSame ? $0.name < $1.name : byTitle == .orderedAscending
            }
        }
        // Jeux du DAT d'abord, fichiers inconnus ensuite (avenant 1.4, P-15).
        return entries.sorted {
            if $0.isUnknown != $1.isUnknown { return !$0.isUnknown }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}
