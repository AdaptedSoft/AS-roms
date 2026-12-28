import Foundation

/// Résultat brut de la comparaison roms / DAT.
public struct MatchResult: Sendable, Equatable {
    public var roms: [AnalyzedRom]
    public var missing: [MissingRom]
    public var summary: AnalysisSummary
}

/// Rapprochement des roms trouvées avec un DAT, par empreinte (F-26), avec ou sans en-tête (F-29).
public enum RomMatcher {
    /// Clé de recherche : SHA-1, MD5, ou CRC32 + taille (analyse rapide).
    enum HashKey: Hashable {
        case sha1(String)
        case md5(String)
        case crcSize(UInt32, Int64)
    }

    /// Position d'une rom dans le DAT.
    struct DatPosition: Hashable {
        let game: Int
        let rom: Int
    }

    public static func match(roms: [ScannedRom], against dat: DatFile?) -> MatchResult {
        guard let dat else {
            let analyzed = roms.map { AnalyzedRom(rom: $0, status: .unknown) }
            var summary = AnalysisSummary()
            summary.unknown = analyzed.count
            return MatchResult(roms: analyzed, missing: [], summary: summary)
        }

        // Index du DAT : chaque empreinte peut désigner plusieurs roms (même contenu dans deux jeux).
        var index: [HashKey: [DatPosition]] = [:]
        for (g, game) in dat.games.enumerated() {
            for (r, rom) in game.roms.enumerated() where !rom.isDisk {
                let position = DatPosition(game: g, rom: r)
                if let sha1 = rom.sha1 { index[.sha1(sha1), default: []].append(position) }
                if let md5 = rom.md5 { index[.md5(md5), default: []].append(position) }
                if let crc = rom.crc32, let size = rom.size, let value = UInt32(crc, radix: 16) {
                    index[.crcSize(value, size), default: []].append(position)
                }
            }
        }

        func candidates(for hashes: RomHashes) -> [DatPosition] {
            if let sha1 = hashes.sha1, let found = index[.sha1(sha1)] { return found }
            if let md5 = hashes.md5, let found = index[.md5(md5)] { return found }
            if let found = index[.crcSize(hashes.crc32, hashes.size)] { return found }
            return []
        }

        func nameMatches(_ scanned: ScannedRom, game: DatGame, rom: DatRom) -> Bool {
            if scanned.displayName == rom.name { return true }
            let containerBase = ((scanned.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension
            if scanned.container.isArchive, containerBase == game.name { return true }
            if !scanned.container.isArchive, containerBase == (rom.name as NSString).deletingPathExtension,
               (scanned.containerPath as NSString).pathExtension.lowercased() == (rom.name as NSString).pathExtension.lowercased() {
                return true
            }
            return false
        }

        func matchScore(_ scanned: ScannedRom, position: DatPosition) -> Int {
            let game = dat.games[position.game]
            let rom = game.roms[position.rom]
            let containerBase = ((scanned.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension
            var score = 0
            if scanned.container.isArchive, containerBase == game.name { score += 8 }
            if scanned.displayName == rom.name { score += 2 }
            if !rom.isMerged { score += 1 }
            if !scanned.container.isArchive, containerBase == (rom.name as NSString).deletingPathExtension { score += 4 }
            return score
        }

        // Rapprochement de chaque rom trouvée.
        var found: [DatPosition: Int] = [:]
        var credited: Set<DatPosition> = []
        var foundContainers: [DatPosition: Set<ContainerKind>] = [:]
        var analyzed: [AnalyzedRom] = []
        analyzed.reserveCapacity(roms.count)
        var chosen: [DatPosition?] = []
        // Fichier trouvé pour chaque rom du DAT au contenu identique à celle retenue.
        var sameContent: [DatPosition: Int] = [:]
        for scanned in roms {
            var positions = candidates(for: scanned.hashes)
            var withoutHeader = false
            if positions.isEmpty, let headerless = scanned.headerlessHashes {
                positions = candidates(for: headerless)
                withoutHeader = !positions.isEmpty
            }
            if positions.isEmpty, let alternate = scanned.alternateHashes {
                positions = candidates(for: alternate)
            }
            guard !positions.isEmpty else {
                analyzed.append(AnalyzedRom(rom: scanned, status: .unknown))
                chosen.append(nil)
                continue
            }
            // Plusieurs jeux peuvent partager une même rom (BIOS arcade, roms communes à un parent
            // et ses clones) : l'archive nommée comme le jeu l'emporte, puis le set qui possède la
            // rom en propre (sans `merge`), puis le nom d'entrée.
            let best = positions.max { lhs, rhs in
                let l = matchScore(scanned, position: lhs)
                let r = matchScore(scanned, position: rhs)
                return l < r || (l == r && lhs.game > rhs.game)
            } ?? positions[0]
            let game = dat.games[best.game]
            let rom = game.roms[best.rom]
            let status: RomStatus = nameMatches(scanned, game: game, rom: rom) ? .matched : .misnamed
            analyzed.append(AnalyzedRom(rom: scanned, status: status, gameName: game.name, datRomName: rom.name, matchedWithoutHeader: withoutHeader))
            chosen.append(best)
            if positions.count > 1 {
                for position in positions where position != best && sameContent[position] == nil { sameContent[position] = analyzed.count - 1 }
            }
            found[best, default: 0] += 1
            foundContainers[best, default: []].insert(scanned.container)
        }

        // Un .chd ne contient pas le .cue/.gdi d'origine : quand toutes les pistes d'un jeu viennent
        // d'un .chd, son descripteur est considéré présent (il sera régénéré à la sortie).
        let descriptorExtensions: Set<String> = ["cue", "gdi", "ccd"]
        for (g, game) in dat.games.enumerated() {
            var descriptors: [DatPosition] = []
            var others: [DatPosition] = []
            for (r, rom) in game.roms.enumerated() where !rom.isDisk {
                let position = DatPosition(game: g, rom: r)
                if descriptorExtensions.contains((rom.name as NSString).pathExtension.lowercased()) {
                    descriptors.append(position)
                } else {
                    others.append(position)
                }
            }
            guard !descriptors.isEmpty, !others.isEmpty,
                  others.allSatisfy({ found[$0] != nil }),
                  others.contains(where: { foundContainers[$0]?.contains(.chd) ?? false }) else { continue }
            for position in descriptors where found[position] == nil {
                found[position] = 1
            }
        }

        // Deux jeux au contenu identique : le second est crédité s'il est entier ainsi (C6). L'arcade a ses
        // propres règles de partage (parents, BIOS).
        if !sameContent.isEmpty, !dat.isArcade {
            for (g, game) in dat.games.enumerated() {
                let positions = game.roms.enumerated().filter { !$0.element.isDisk }.map { DatPosition(game: g, rom: $0.offset) }
                let lacking = positions.filter { found[$0] == nil }
                guard !lacking.isEmpty, lacking.allSatisfy({ sameContent[$0] != nil }) else { continue }
                for position in lacking {
                    guard let index = sameContent[position] else { continue }
                    analyzed[index].alsoIn = (analyzed[index].alsoIn ?? []) + [GameRomReference(gameName: game.name, romName: game.roms[position.rom].name)]
                    credited.insert(position)
                }
            }
        }

        // Nombre d'exemplaires par rom du DAT (doublons entre sources ou dans une même source).
        for (i, position) in chosen.enumerated() {
            if let position { analyzed[i].copies = found[position] ?? 1 }
        }

        // Manquants et état des jeux.
        var summary = AnalysisSummary()
        var missing: [MissingRom] = []
        summary.gamesTotal = dat.games.count
        for (g, game) in dat.games.enumerated() {
            let roms = game.roms.enumerated().filter { !$0.element.isDisk }
            guard !roms.isEmpty else { continue }
            var present = 0
            for (r, rom) in roms {
                let position = DatPosition(game: g, rom: r)
                if found[position] != nil || credited.contains(position) {
                    present += 1
                } else {
                    missing.append(MissingRom(gameName: game.name, romName: rom.name, size: rom.size, crc32: rom.crc32, sha1: rom.sha1))
                }
            }
            if present == roms.count {
                summary.gamesComplete += 1
            } else if present > 0 {
                summary.gamesPartial += 1
            } else {
                summary.gamesMissing += 1
            }
        }
        summary.missing = missing.count
        summary.duplicates = found.values.reduce(0) { $0 + max(0, $1 - 1) }
        for rom in analyzed {
            switch rom.status {
            case .matched: summary.matched += 1
            case .misnamed: summary.misnamed += 1
            case .unknown: summary.unknown += 1
            }
        }
        return MatchResult(roms: analyzed, missing: missing, summary: summary)
    }
}
