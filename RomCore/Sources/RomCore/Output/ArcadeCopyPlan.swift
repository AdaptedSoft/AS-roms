import Foundation

/// Plan de copie d'une collection arcade (F-18, F-19) : chaque jeu retenu est reconstruit en archive
/// TorrentZip d'après le DAT, ses roms prises dans n'importe quelle archive des sources ; les BIOS,
/// périphériques, samples et disques .chd requis sont ajoutés. Déterministe (NF-16).
public enum ArcadeCopyPlanner {
    /// Rom trouvée dans les sources, candidate pour une rom du DAT.
    private struct Candidate {
        let rom: AnalyzedRom
        var containerBase: String {
            ((rom.rom.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
        }
    }

    private struct Index {
        var byKey: [String: [Candidate]] = [:]
        var disksBySHA1: [String: AnalyzedRom] = [:]
        /// Archives des sources par nom de base (minuscules), pour les samples.
        var archivesByBase: [String: AnalyzedRom] = [:]

        init(roms: [AnalyzedRom]) {
            let sorted = roms.sorted { ($0.rom.containerPath, $0.rom.entryName ?? "") < ($1.rom.containerPath, $1.rom.entryName ?? "") }
            for rom in sorted where !rom.rom.isBios {
                if rom.rom.container == .chd {
                    if let sha1 = rom.rom.containerSHA1, disksBySHA1[sha1] == nil { disksBySHA1[sha1] = rom }
                    continue
                }
                if rom.rom.container.isArchive {
                    let base = ((rom.rom.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
                    if archivesByBase[base] == nil { archivesByBase[base] = rom }
                }
                byKey[Self.key(crc32: rom.rom.hashes.crc32, size: rom.rom.hashes.size), default: []].append(Candidate(rom: rom))
            }
        }

        static func key(crc32: UInt32, size: Int64) -> String { String(format: "%08x", crc32) + ":" + String(size) }

        /// Meilleure source d'une rom du DAT : SHA-1 concordant quand les deux sont connus, archive
        /// nommée comme le set de préférence, puis ordre des chemins.
        func find(_ rom: DatRom, preferredSet: String) -> AnalyzedRom? {
            guard let crc = rom.crc32, let value = UInt32(crc, radix: 16), let size = rom.size else { return nil }
            let candidates = (byKey[Self.key(crc32: value, size: size)] ?? []).filter { candidate in
                guard let expected = rom.sha1, let actual = candidate.rom.rom.hashes.sha1 else { return true }
                return expected == actual
            }
            return (candidates.first { $0.containerBase == preferredSet.lowercased() } ?? candidates.first)?.rom
        }
    }

    public static func plan(
        report: AnalysisReport,
        entries: [GameEntry],
        selection: SelectionResult,
        settings: OutputSettings,
        dat: DatFile,
        environment: PlanningEnvironment,
        media: [String: [MediaFile]] = [:]
    ) -> CopyPlan? {
        guard let target = settings.targetPath else { return nil }
        let source = dat.source
        if settings.profile.isDevice, settings.profile.arcadeSystemFolder(for: source) == nil {
            return CopyPlan(targetPath: target, systemFolder: "", items: [], warnings: [.systemNotSupported], settings: settings)
        }
        let systemFolder = settings.profile.arcadeSystemFolder(for: source) ?? ""
        let base = [settings.profile.romsRoot, systemFolder].filter { !$0.isEmpty }.joined(separator: "/")
        let prefix = base.isEmpty ? "" : base + "/"
        let samplesPrefix = settings.profile.biosRoot + "/" + FrontendProfile.arcadeCoreFolder(for: source) + "/samples/"
        let games = dat.gamesByName()
        let sets = Dictionary((report.arcade?.sets ?? []).map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let index = Index(roms: report.roms)
        let included = Set(selection.decisions.filter(\.included).map(\.name))
        let layout = settings.arcade.layout

        var items: [String: PlannedItem] = [:]
        var skipped: [String] = []
        var notCopied: [String] = []
        var exportedAuxiliary = Set<String>()

        func status(_ destination: String, size: Int64) -> PlannedStatus {
            CopyPlanner.status(forDestination: destination, size: size, target: target, environment: environment)
        }

        func member(_ rom: DatRom, from found: AnalyzedRom, name: String) -> PlannedMember {
            PlannedMember(
                sourcePath: found.rom.containerPath, entryName: found.rom.entryName, container: found.rom.container,
                name: name, size: rom.size ?? found.rom.size, crc32: rom.crc32, sha1: rom.sha1
            )
        }

        /// Roms que l'archive d'un set doit contenir selon l'organisation ; une rom partagée avec un BIOS
        /// reste dans l'archive du BIOS.
        func archiveRoms(of game: DatGame) -> [DatRom] {
            game.requiredRoms.filter { rom in
                guard rom.isMerged else { return true }
                if layout == .split || layout == .merged { return false }
                let owner = ArcadeAnalyzer.owner(of: rom, in: game, games: games)
                return !(games[owner.set]?.isBios ?? false)
            }
        }

        /// Archive d'un set (jeu, BIOS ou périphérique) : membres trouvés et manquants.
        func archive(for game: DatGame, roms: [DatRom], destination: String, gameName: String, isBios: Bool, notes: [PlannedNote], memberPrefix: String = "") -> (item: PlannedItem?, missing: [String]) {
            var members: [PlannedMember] = []
            var missing: [String] = []
            var sourcePath = ""
            for rom in roms {
                guard let found = index.find(rom, preferredSet: game.name) else {
                    missing.append(rom.name)
                    continue
                }
                if sourcePath.isEmpty { sourcePath = found.rom.containerPath }
                members.append(member(rom, from: found, name: memberPrefix + CopyPlanner.sanitize(rom.name)))
            }
            guard !members.isEmpty else { return (nil, missing) }
            members.sort { $0.name < $1.name }
            let size = members.reduce(0) { $0 + $1.size }
            let item = PlannedItem(
                destination: destination, gameName: gameName, sourceID: nil, sourcePath: sourcePath, action: .compress,
                status: status(destination, size: size), size: size, isBios: isBios, notes: notes, members: members
            )
            return (item, missing)
        }

        func add(_ planned: PlannedItem) {
            let item = settings.profile.adapted(planned) { status($0, size: planned.size) }
            let key = CopyPlanner.collisionKey(item.destination)
            if let existing = items[key] {
                guard existing.action == .compress, item.action == .compress else {
                    // Deux fichiers différents pour une même place : le premier est gardé, l'autre est signalé.
                    if existing.sourcePath != item.sourcePath {
                        notCopied.append((item.gameName ?? (item.sourcePath as NSString).lastPathComponent) + " (" + (item.destination as NSString).lastPathComponent + ")")
                    }
                    return
                }
                // Même archive (set merged) : les membres s'ajoutent, un nom d'entrée n'apparaît qu'une fois.
                var merged = existing
                for member in item.members where !merged.members.contains(where: { $0.name == member.name }) {
                    merged.members.append(member)
                }
                merged.members.sort { $0.name < $1.name }
                merged.size = merged.members.reduce(0) { $0 + $1.size }
                merged.status = status(merged.destination, size: merged.size)
                for note in item.notes where !merged.notes.contains(note) { merged.notes.append(note) }
                items[key] = merged
            } else {
                items[key] = item
            }
        }

        /// BIOS, périphériques (récursifs) et disques d'un set, exportés une fois chacun.
        func addAuxiliary(for game: DatGame, depth: Int = 0) -> Bool {
            var complete = true
            // BIOS : toute la chaîne romof qui aboutit à un set BIOS.
            var chain = game.romOf
            var hops = 0
            while let name = chain, let parent = games[name], hops < 8 {
                hops += 1
                chain = parent.romOf
                guard parent.isBios else { continue }
                // Un BIOS auquel il manque des variantes facultatives reste utilisable : il est exporté
                // avec les roms trouvées et ne rend pas le jeu incomplet.
                let usable = sets[parent.name]?.isUsable ?? (sets[parent.name]?.state == .complete)
                if exportedAuxiliary.insert("bios:" + parent.name).inserted {
                    let result = archive(for: parent, roms: parent.requiredRoms, destination: prefix + CopyPlanner.sanitize(parent.name) + ".zip", gameName: parent.name, isBios: true, notes: [.arcadeBios])
                    if var item = result.item {
                        if !result.missing.isEmpty { item.notes.append(.partialBios) }
                        add(item)
                    }
                    if !usable { complete = false }
                } else if !usable {
                    complete = false
                }
            }
            // Périphériques porteurs de roms.
            for device in game.deviceRefs {
                guard let deviceGame = games[device], !deviceGame.requiredRoms.isEmpty else { continue }
                if exportedAuxiliary.insert("device:" + device).inserted {
                    let result = archive(for: deviceGame, roms: deviceGame.requiredRoms, destination: prefix + CopyPlanner.sanitize(device) + ".zip", gameName: device, isBios: true, notes: [.arcadeDevice])
                    if let item = result.item { add(item) }
                    if !result.missing.isEmpty { complete = false }
                    if depth < 4, !addAuxiliary(for: deviceGame, depth: depth + 1) { complete = false }
                } else if let state = sets[device]?.state, state != .complete {
                    complete = false
                }
            }
            // MiSTer reproduit les cartes d'arcade : ni disques .chd ni samples.
            if settings.profile == .mister { return complete }
            // Disques .chd, rangés dans le dossier du set propriétaire.
            for disk in game.disks where disk.status != .nodump && !disk.isOptional {
                let owner: (set: String, romName: String) = disk.isMerged ? ArcadeAnalyzer.owner(of: disk, in: game, games: games) : (game.name, disk.name)
                guard let sha1 = disk.sha1, let found = index.disksBySHA1[sha1] else {
                    complete = false
                    continue
                }
                let destination = prefix + CopyPlanner.sanitize(owner.set) + "/" + CopyPlanner.sanitize((owner.romName as NSString).deletingPathExtension) + ".chd"
                guard exportedAuxiliary.insert("disk:" + destination).inserted else { continue }
                let size = environment.sourceSize(found.rom.containerPath) ?? found.rom.size
                add(PlannedItem(destination: destination, gameName: game.name, sourceID: found.rom.sourceID, sourcePath: found.rom.containerPath, action: .copy, status: status(destination, size: size), size: size, notes: [.arcadeDisk]))
            }
            // Samples : l'archive du même nom, copiée telle quelle.
            if let sampleOf = game.sampleOf, exportedAuxiliary.insert("samples:" + sampleOf).inserted {
                if let found = index.archivesByBase[sampleOf.lowercased()] {
                    let destination = samplesPrefix + CopyPlanner.sanitize(sampleOf) + ".zip"
                    let size = environment.sourceSize(found.rom.containerPath) ?? found.rom.size
                    add(PlannedItem(destination: destination, gameName: game.name, sourceID: found.rom.sourceID, sourcePath: found.rom.containerPath, action: .copy, status: status(destination, size: size), size: size, notes: [.arcadeSamples]))
                }
            }
            return complete
        }

        for entry in entries.sorted(by: { $0.name < $1.name }) where included.contains(entry.name) && entry.arcade != nil {
            guard let game = games[entry.name] else { continue }
            let roms = archiveRoms(of: game)
            // Organisation : archive du jeu, du parent (merged), ou les deux (split : parent exporté pour le clone).
            var archiveName = game.name
            var memberPrefix = ""
            if layout == .merged, let parentName = game.cloneOf, games[parentName] != nil {
                archiveName = parentName
                // Rom du clone homonyme d'une rom du parent : rangée sous « clone/ » pour ne pas l'écraser.
                let parentNames = Set(games[parentName]?.roms.map(\.name) ?? [])
                if roms.contains(where: { parentNames.contains($0.name) }) { memberPrefix = CopyPlanner.sanitize(game.name) + "/" }
            }
            let destination = prefix + CopyPlanner.sanitize(archiveName) + ".zip"
            let result = archive(for: game, roms: roms, destination: destination, gameName: archiveName, isBios: false, notes: [], memberPrefix: memberPrefix)
            var complete = result.missing.isEmpty && (sets[game.name]?.state ?? .complete) == .complete
            var parentItem: PlannedItem?
            if layout == .split, let parentName = game.cloneOf, let parent = games[parentName] {
                let parentRoms = archiveRoms(of: parent)
                let parentResult = archive(for: parent, roms: parentRoms, destination: prefix + CopyPlanner.sanitize(parentName) + ".zip", gameName: parentName, isBios: false, notes: included.contains(parentName) ? [] : [.parentForClone])
                parentItem = parentResult.item
                if !parentResult.missing.isEmpty { complete = false }
            }
            if settings.arcade.completeSetsOnly, !complete {
                skipped.append(game.name)
                continue
            }
            guard var item = result.item else {
                skipped.append(game.name)
                continue
            }
            if !complete { item.notes.append(.incompleteSet) }
            add(item)
            if let parentItem { add(parentItem) }
            if !addAuxiliary(for: game), settings.arcade.completeSetsOnly {
                // Les dépendances manquantes rendent le set inexportable : retrait.
                items[CopyPlanner.collisionKey(destination)] = nil
                skipped.append(game.name)
            }
        }

        // Images des jeux exportés (F-11, F-13), nommées comme leur archive (nom de set).
        let exportedGames = Set(items.values.filter { !$0.isBios }.compactMap(\.gameName))
        for entry in entries.sorted(by: { $0.name < $1.name }) where included.contains(entry.name) && entry.arcade != nil {
            let archiveName = (layout == .merged ? entry.cloneOf : nil) ?? entry.name
            guard exportedGames.contains(archiveName) else { continue }
            for item in CopyPlanner.mediaItems(for: entry, gameFile: CopyPlanner.sanitize(entry.name), files: media[entry.name] ?? [], settings: settings, base: base, systemFolder: systemFolder, target: target, environment: environment) {
                add(item)
            }
        }

        let sorted = items.values.sorted { $0.destination < $1.destination }
        var plan = CopyPlan(targetPath: target, systemFolder: systemFolder, items: sorted, warnings: [], settings: settings, skippedSets: skipped.sorted())
        plan.notCopied = notCopied.sorted()
        return plan
    }
}
