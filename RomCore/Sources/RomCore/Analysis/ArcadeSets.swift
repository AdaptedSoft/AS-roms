import Foundation

/// Nature d'un set arcade.
public enum ArcadeSetKind: String, Codable, Sendable, CaseIterable {
    case game
    case bios
    case device
}

/// État d'un set par rapport à la collection.
public enum ArcadeSetState: String, Codable, Sendable, CaseIterable {
    /// Toutes les roms exigées (y compris celles du parent, du BIOS et des périphériques) sont présentes.
    case complete
    /// Au moins une rom propre au set est présente, mais il en manque.
    case partial
    /// Aucune rom propre au set n'est présente.
    case missing
}

/// Organisation de la collection, détectée d'après l'emplacement des roms communes aux clones.
public enum ArcadeLayout: String, Codable, Sendable {
    /// Chaque archive contient toutes les roms de son jeu.
    case nonMerged
    /// Les roms communes au parent sont dans l'archive du parent seulement.
    case split
    /// Les clones sont rangés dans l'archive du parent.
    case merged
    /// Plusieurs organisations se côtoient.
    case mixed
    /// Aucun clone présent : impossible de trancher.
    case unknown
}

/// Un set arcade du DAT et son état dans la collection.
public struct ArcadeSet: Codable, Identifiable, Sendable, Equatable {
    public var name: String
    public var description: String
    public var kind: ArcadeSetKind
    public var cloneOf: String?
    public var romOf: String?
    public var year: String?
    public var manufacturer: String?
    public var players: Int?
    public var buttons: Int?
    public var orientation: ScreenOrientation?
    public var driverStatus: String?
    /// Jouable : jeu exécutable, ni BIOS, ni périphérique, ni machine mécanique.
    public var isPlayable: Bool
    public var state: ArcadeSetState
    /// Roms exigées du set : ses roms propres et celles partagées avec son parent. Les roms du BIOS
    /// ne sont pas comptées ici : elles relèvent du set BIOS, jugé à part (`isUsable`).
    public var romsRequired: Int
    public var romsPresent: Int
    /// Roms propres au set (sans `merge`).
    public var ownRomsRequired: Int
    public var ownRomsPresent: Int
    public var disksRequired: Int
    public var disksPresent: Int
    /// Sets dont dépend celui-ci (parent, BIOS, périphériques porteurs de roms).
    public var dependencies: [String]
    /// Parmi les dépendances, celles dont au moins une rom exigée manque.
    public var missingDependencies: [String]
    /// Set de samples attendu, et sa présence (archive du même nom dans les sources) si connue.
    public var sampleOf: String?
    public var samplesFound: Bool?
    /// Archives (chemins relatifs) où des roms propres au set ont été trouvées, les plus fréquentes d'abord (cinq au plus).
    public var locations: [String]
    /// Pour un set BIOS : utilisable même s'il lui manque des variantes facultatives (BIOS de débogage,
    /// autres régions). `nil` pour les autres sets et pour les rapports antérieurs.
    public var isUsable: Bool? = nil

    public var id: String { name }
    public var isClone: Bool { cloneOf != nil }
}

/// Comptes de l'analyse arcade.
public struct ArcadeSummary: Codable, Sendable, Equatable {
    public var layout: ArcadeLayout = .unknown
    public var gamesTotal = 0
    public var gamesComplete = 0
    public var gamesPartial = 0
    public var gamesMissing = 0
    public var biosTotal = 0
    public var biosComplete = 0
    public var devicesTotal = 0
    public var devicesComplete = 0
    /// Roms distinctes manquantes (une rom partagée n'est comptée qu'une fois).
    public var missingRoms = 0

    public init() {}
}

/// Résultat de l'analyse d'une collection arcade par rapport à un DAT MAME / FBNeo.
public struct ArcadeAnalysis: Codable, Sendable, Equatable {
    public var sets: [ArcadeSet]
    /// Roms manquantes, chacune listée une seule fois sous le set qui la possède en propre.
    public var missing: [MissingRom]
    public var summary: ArcadeSummary

    public init(sets: [ArcadeSet], missing: [MissingRom], summary: ArcadeSummary) {
        self.sets = sets
        self.missing = missing
        self.summary = summary
    }
}

extension ArcadeAnalyzer {
    /// Propriétaire d'une rom partagée : le set qui la liste sans `merge`, en remontant `romof`
    /// (un clone Neo Geo → son parent → le BIOS neogeo). Renvoie aussi le nom de la rom chez lui.
    static func owner(of rom: DatRom, in game: DatGame, games: [String: DatGame]) -> (set: String, romName: String) {
        var current = game
        var romName = rom.name
        var mergeName = rom.merge
        var hops = 0
        while let merge = mergeName, let parentName = current.romOf, let parent = games[parentName], hops < 8 {
            hops += 1
            guard let parentRom = parent.roms.first(where: { $0.name == merge && !$0.isDisk }) ?? parent.roms.first(where: { $0.crc32 == rom.crc32 && !$0.isDisk }) else {
                return (parentName, merge)
            }
            current = parent
            romName = parentRom.name
            mergeName = parentRom.merge
        }
        return (current.name, romName)
    }
}

/// Analyse des sets arcade (F-17, préparation de F-18 et F-19) : chaque rom est reconnue par son
/// empreinte où qu'elle soit rangée ; un set est complet quand toutes ses roms exigées existent
/// quelque part dans les sources, celles de son parent, de son BIOS et de ses périphériques comprises.
public enum ArcadeAnalyzer {
    private enum Key: Hashable {
        case crcSize(UInt32, Int64)
        case sha1(String)
    }

    private struct Found {
        /// Nom de base du conteneur (archive sans extension, ou dossier pour un fichier nu).
        var containerBase: String
        var relativePath: String
        var sha1: String?
    }

    public static func analyze(dat: DatFile, roms: [ScannedRom]) -> ArcadeAnalysis {
        // Index des roms trouvées, par CRC + taille (analyse rapide) et par SHA-1.
        var index: [Key: [Found]] = [:]
        var diskSHA1s = Set<String>()
        var archiveNames = Set<String>()
        for rom in roms where !rom.isBios {
            let fileName = (rom.containerPath as NSString).lastPathComponent
            let base: String
            if rom.container == .chd {
                if let sha1 = rom.containerSHA1 { diskSHA1s.insert(sha1) }
                continue
            } else if rom.container.isArchive {
                base = (fileName as NSString).deletingPathExtension
                archiveNames.insert(base.lowercased())
            } else {
                base = ((rom.relativePath as NSString).deletingLastPathComponent as NSString).lastPathComponent
            }
            let found = Found(containerBase: base, relativePath: rom.relativePath, sha1: rom.hashes.sha1)
            index[.crcSize(rom.hashes.crc32, rom.hashes.size), default: []].append(found)
            if let sha1 = rom.hashes.sha1 { index[.sha1(sha1), default: []].append(found) }
        }

        func matches(_ rom: DatRom) -> [Found] {
            var candidates: [Found] = []
            if let crc = rom.crc32, let size = rom.size, let value = UInt32(crc, radix: 16) {
                candidates = index[.crcSize(value, size)] ?? []
            } else if let sha1 = rom.sha1 {
                candidates = index[.sha1(sha1)] ?? []
            }
            // Quand les deux SHA-1 sont connus, ils doivent coïncider (le CRC seul peut tromper).
            if let sha1 = rom.sha1 {
                candidates = candidates.filter { $0.sha1 == nil || $0.sha1 == sha1 }
            }
            return candidates
        }

        let games = dat.gamesByName()
        // Roms exigées manquantes par set, d'après ses propres roms (sans dépendances).
        var ownMissing: [String: Bool] = [:]
        func hasMissingOwnRom(_ game: DatGame) -> Bool {
            if let cached = ownMissing[game.name] { return cached }
            let result = game.requiredRoms.contains { matches($0).isEmpty }
            ownMissing[game.name] = result
            return result
        }

        func owner(of rom: DatRom, in game: DatGame) -> (set: String, romName: String) {
            Self.owner(of: rom, in: game, games: games)
        }

        // Un set BIOS regroupe des variantes (Europe, USA, Japon, débogage…) dont une seule sert : il est
        // utilisable sans être complet. Avec les marques `bios` du DAT (MAME), il faut toutes les roms
        // communes et au moins une variante entière. Sans marques (FBNeo), on ne peut pas distinguer :
        // il est jugé utilisable quand les trois quarts de ses roms sont là, et signalé partiel.
        var biosUsable: [String: Bool] = [:]
        func isBiosUsable(_ bios: DatGame) -> Bool {
            if let cached = biosUsable[bios.name] { return cached }
            let roms = bios.requiredRoms
            let presentCount = roms.filter { !matches($0).isEmpty }.count
            let usable: Bool
            if presentCount == roms.count {
                usable = true
            } else if roms.contains(where: { $0.bios != nil }) {
                let common = roms.filter { $0.bios == nil }
                let variants = Dictionary(grouping: roms.filter { $0.bios != nil }, by: { $0.bios ?? "" })
                usable = common.allSatisfy { !matches($0).isEmpty } && variants.values.contains { $0.allSatisfy { !matches($0).isEmpty } }
            } else {
                usable = !roms.isEmpty && presentCount * 4 >= roms.count * 3
            }
            biosUsable[bios.name] = usable
            return usable
        }

        var sets: [ArcadeSet] = []
        sets.reserveCapacity(dat.games.count)
        var missing: [MissingRom] = []
        var missingSeen = Set<String>()
        var summary = ArcadeSummary()
        var layoutVotes: [ArcadeLayout: Int] = [:]

        for game in dat.games {
            let kind: ArcadeSetKind = game.isBios ? .bios : (game.isDevice ? .device : .game)
            // Les périphériques sans rom n'intéressent pas la collection.
            if kind == .device, game.requiredRoms.isEmpty, game.disks.isEmpty { continue }

            var romsRequired = 0, romsPresent = 0, ownRequired = 0, ownPresent = 0
            var ownLocations: [String: Int] = [:]
            var mergedLocations: [String: Int] = [:]
            for rom in game.requiredRoms {
                // Rom du BIOS répétée dans la liste du jeu : elle est jugée avec le set BIOS, pas ici.
                if kind == .game, rom.isMerged, games[owner(of: rom, in: game).set]?.isBios == true { continue }
                romsRequired += 1
                let found = matches(rom)
                if !found.isEmpty { romsPresent += 1 }
                if rom.isMerged {
                    for f in found { mergedLocations[f.containerBase.lowercased(), default: 0] += 1 }
                } else {
                    ownRequired += 1
                    if !found.isEmpty { ownPresent += 1 }
                    for f in found { ownLocations[f.relativePath, default: 0] += 1 }
                }
                if found.isEmpty {
                    let owner = owner(of: rom, in: game)
                    if missingSeen.insert(owner.set + "/" + owner.romName).inserted {
                        missing.append(MissingRom(gameName: owner.set, romName: owner.romName, size: rom.size, crc32: rom.crc32, sha1: rom.sha1))
                    }
                }
            }
            var disksRequired = 0, disksPresent = 0
            for disk in game.disks where disk.status != .nodump && !disk.isOptional {
                disksRequired += 1
                if let sha1 = disk.sha1, diskSHA1s.contains(sha1) { disksPresent += 1 }
            }

            // Dépendances : parent (roms partagées), BIOS, périphériques porteurs de roms.
            var dependencies: [String] = []
            var missingDependencies: [String] = []
            var chain = game.romOf
            var hops = 0
            while let name = chain, let parent = games[name], hops < 8, !dependencies.contains(name) {
                dependencies.append(name)
                if parent.isBios, !isBiosUsable(parent) { missingDependencies.append(name) }
                chain = parent.romOf
                hops += 1
            }
            for device in game.deviceRefs {
                guard let deviceGame = games[device], !deviceGame.requiredRoms.isEmpty, !dependencies.contains(device) else { continue }
                dependencies.append(device)
                if hasMissingOwnRom(deviceGame) { missingDependencies.append(device) }
            }

            let state: ArcadeSetState
            let effectiveOwnRequired = ownRequired > 0 ? ownRequired : romsRequired
            let effectiveOwnPresent = ownRequired > 0 ? ownPresent : romsPresent
            if romsRequired + disksRequired == 0 {
                state = .complete
            } else if effectiveOwnPresent == 0 && effectiveOwnRequired > 0 {
                state = .missing
            } else if romsPresent == romsRequired && disksPresent == disksRequired && missingDependencies.isEmpty {
                state = .complete
            } else {
                state = .partial
            }

            // Vote d'organisation : clone avec roms propres présentes et roms communes au parent.
            if let parentName = game.cloneOf, ownPresent > 0, !mergedLocations.isEmpty {
                let clone = game.name.lowercased()
                let parent = parentName.lowercased()
                let ownInClone = ownLocations.keys.contains { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased() == clone }
                let ownInParent = ownLocations.keys.contains { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased() == parent }
                if ownInParent && !ownInClone {
                    layoutVotes[.merged, default: 0] += 1
                } else if ownInClone {
                    if mergedLocations[clone] != nil {
                        layoutVotes[.nonMerged, default: 0] += 1
                    } else if mergedLocations[parent] != nil || mergedLocations.keys.contains(where: { $0 != clone }) {
                        layoutVotes[.split, default: 0] += 1
                    }
                }
            }

            var samplesFound: Bool?
            if let sampleOf = game.sampleOf {
                samplesFound = archiveNames.contains(sampleOf.lowercased())
            }

            let locations = ownLocations.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).map(\.key)
            sets.append(ArcadeSet(
                name: game.name,
                description: game.description,
                kind: kind,
                cloneOf: game.cloneOf,
                romOf: game.romOf,
                year: game.year,
                manufacturer: game.manufacturer,
                players: game.players,
                buttons: game.buttons,
                orientation: game.orientation,
                driverStatus: game.driverStatus,
                isPlayable: game.isPlayable,
                state: state,
                romsRequired: romsRequired,
                romsPresent: romsPresent,
                ownRomsRequired: ownRequired,
                ownRomsPresent: ownPresent,
                disksRequired: disksRequired,
                disksPresent: disksPresent,
                dependencies: dependencies,
                missingDependencies: missingDependencies,
                sampleOf: game.sampleOf,
                samplesFound: samplesFound,
                locations: locations,
                isUsable: kind == .bios ? isBiosUsable(game) : nil
            ))

            switch kind {
            case .game:
                guard game.isPlayable else { break }
                summary.gamesTotal += 1
                switch state {
                case .complete: summary.gamesComplete += 1
                case .partial: summary.gamesPartial += 1
                case .missing: summary.gamesMissing += 1
                }
            case .bios:
                summary.biosTotal += 1
                if state == .complete { summary.biosComplete += 1 }
            case .device:
                summary.devicesTotal += 1
                if state == .complete { summary.devicesComplete += 1 }
            }
        }

        let totalVotes = layoutVotes.values.reduce(0, +)
        if totalVotes == 0 {
            summary.layout = .unknown
        } else if let best = layoutVotes.max(by: { $0.value < $1.value }), Double(best.value) >= 0.8 * Double(totalVotes) {
            summary.layout = best.key
        } else {
            summary.layout = .mixed
        }
        summary.missingRoms = missing.count
        return ArcadeAnalysis(sets: sets, missing: missing, summary: summary)
    }
}
