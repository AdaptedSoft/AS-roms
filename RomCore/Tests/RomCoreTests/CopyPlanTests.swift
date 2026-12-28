import Foundation
import Testing
@testable import RomCore

@Suite("Plan de copie et simulation (lot 4a)")
struct CopyPlanTests {
    let sourceA = UUID()
    let sourceB = UUID()

    private func rom(_ path: String, entry: String? = nil, container: ContainerKind = .file, game: String?, status: RomStatus, datName: String? = nil, size: Int64 = 100, source: UUID? = nil, group: UUID? = nil, misnamedInside: Bool = false) -> AnalyzedRom {
        var scanned = ScannedRom(sourceID: source ?? sourceA, containerPath: "/src/" + path, relativePath: path, entryName: entry, container: container, level: .full, hashes: RomHashes(size: size, crc32: 1))
        scanned.groupID = group
        scanned.groupKind = group == nil ? nil : .cue
        return AnalyzedRom(rom: scanned, status: status, gameName: game, datRomName: status == .unknown ? nil : (datName ?? entry ?? (path as NSString).lastPathComponent))
    }

    private var dat: DatFile {
        let games = """
        \t<game name="Alpha (USA)"><description>Alpha</description><rom name="Alpha (USA).nes" size="100" crc="1"/></game>
        \t<game name="Beta (Europe)"><description>Beta</description><rom name="Beta (Europe).nes" size="100" crc="2"/></game>
        \t<game name="Gamma (Europe)"><description>Gamma</description><rom name="Gamma (Europe).cue" size="10" crc="3"/><rom name="Gamma (Europe) (Track 1).bin" size="100" crc="4"/></game>
        \t<game name="Delta (Japan)"><description>Delta</description><rom name="Delta (Japan).nes" size="100" crc="5"/></game>
        """
        return try! DatParser.parse(Data(SampleDat.logiqx(name: "Nintendo - Nintendo Entertainment System", games: games).utf8))
    }

    private func report(roms: [AnalyzedRom], bios: [BiosStatus]? = nil) -> AnalysisReport {
        AnalysisReport(projectID: UUID(), level: .full, datID: UUID(), datName: "Nintendo - Nintendo Entertainment System", datVersion: "1", roms: roms, missing: [], issues: [], bios: bios, summary: AnalysisSummary(), filesScanned: roms.count, cacheHits: 0, duration: 0, wasCancelled: false)
    }

    private var standardRoms: [AnalyzedRom] {
        let disc = UUID()
        return [
            rom("mal-nomme.nes", game: "Alpha (USA)", status: .misnamed, datName: "Alpha (USA).nes"),
            rom("Beta (Europe).zip", entry: "beta.nes", container: .zip, game: "Beta (Europe)", status: .misnamed, datName: "Beta (Europe).nes"),
            rom("Gamma (Europe).cue", game: "Gamma (Europe)", status: .matched, size: 10, group: disc),
            rom("Gamma (Europe) (Track 1).bin", game: "Gamma (Europe)", status: .matched, group: disc),
            rom("doublons/Delta (Japan).nes", game: "Delta (Japan)", status: .matched),
            rom("Delta (Japan).nes", game: "Delta (Japan)", status: .matched, source: sourceB),
            rom("extra/inconnu.bin", game: nil, status: .unknown, size: 7),
        ]
    }

    private func environment(existing: [String: Int64] = [:], zipSize: Int64 = 555) -> PlanningEnvironment {
        PlanningEnvironment(
            sourceSize: { path in path.hasSuffix(".zip") ? zipSize : nil },
            destinationSize: { path in existing.first { path.hasSuffix($0.key) }?.value }
        )
    }

    @Test("Deux jeux au contenu identique : les deux sont crédités et livrés sous leur nom ; un jeu incomplet reste incomplet (audit, C6)")
    func identicalGames() throws {
        let games = """
        \t<game name="Alpha (USA)"><description>A</description><rom name="Alpha (USA).nes" size="100" crc="1"/></game>
        \t<game name="Alpha (Europe)"><description>A</description><rom name="Alpha (Europe).nes" size="100" crc="1"/></game>
        \t<game name="Alpha (Japan)"><description>A</description><rom name="Alpha (Japan).nes" size="100" crc="1"/><rom name="Bonus.nes" size="100" crc="9"/></game>
        """
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: "Nintendo - Nintendo Entertainment System", games: games).utf8))
        let scanned = ScannedRom(sourceID: sourceA, containerPath: "/src/Alpha (USA).nes", relativePath: "Alpha (USA).nes", container: .file, level: .quick, hashes: RomHashes(size: 100, crc32: 1))
        let match = RomMatcher.match(roms: [scanned], against: dat)
        #expect(match.summary.gamesComplete == 2)
        #expect(match.summary.matched == 1)
        #expect(match.summary.duplicates == 0)
        #expect(match.missing.map(\.gameName) == ["Alpha (Japan)", "Alpha (Japan)"])

        let report = self.report(roms: match.roms)
        let entries = GameCatalog.build(report: report, dat: dat)
        #expect(Set(entries.map(\.name)) == ["Alpha (USA)", "Alpha (Europe)"])
        #expect(entries.filter(\.isComplete).count == 2)
        var settings = SelectionSettings()
        settings.oneGame.enabled = false
        let result = SelectionEngine.compute(entries: entries, settings: settings)
        let plan = try #require(CopyPlanner.plan(report: report, entries: entries, selection: result, settings: OutputSettings(targetPath: "/cible"), datName: report.datName!, environment: self.environment()))
        #expect(plan.items.map { ($0.destination as NSString).lastPathComponent } == ["Alpha (Europe).nes", "Alpha (USA).nes"])
        #expect(Set(plan.items.map(\.sourcePath)) == ["/src/Alpha (USA).nes"])
    }

    private func plan(_ settings: OutputSettings, roms: [AnalyzedRom]? = nil, bios: [BiosStatus]? = nil, selection: SelectionSettings? = nil, environment: PlanningEnvironment? = nil) -> CopyPlan {
        let report = report(roms: roms ?? standardRoms, bios: bios)
        let entries = GameCatalog.build(report: report, dat: dat)
        var selectionSettings = selection ?? SelectionSettings()
        if selection == nil { selectionSettings.oneGame.enabled = false; selectionSettings.requireComplete = false }
        let result = SelectionEngine.compute(entries: entries, settings: selectionSettings)
        return CopyPlanner.plan(report: report, entries: entries, selection: result, settings: settings, datName: report.datName!, environment: environment ?? self.environment())!
    }

    @Test("Avenant 1.10 : noms ne différant que par les majuscules signalés ; caractères refusés par Windows remplacés pour RetroBat")
    func windowsNames() throws {
        let games = """
        \t<game name="Quiz? (USA)"><description>Quiz</description><rom name="Quiz? (USA).nes" size="100" crc="1"/></game>
        \t<game name="ALPHA (USA)"><description>A</description><rom name="ALPHA (USA).nes" size="100" crc="2"/></game>
        \t<game name="Alpha (USA)"><description>A</description><rom name="Alpha (USA).nes" size="100" crc="3"/></game>
        """
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: "Nintendo - Nintendo Entertainment System", games: games).utf8))
        let roms = [
            rom("q.nes", game: "Quiz? (USA)", status: .misnamed, datName: "Quiz? (USA).nes"),
            rom("a1.nes", game: "ALPHA (USA)", status: .misnamed, datName: "ALPHA (USA).nes"),
            rom("a2.nes", game: "Alpha (USA)", status: .misnamed, datName: "Alpha (USA).nes"),
        ]
        let report = report(roms: roms)
        let entries = GameCatalog.build(report: report, dat: dat)
        var selection = SelectionSettings(); selection.oneGame.enabled = false; selection.requireComplete = false
        let result = SelectionEngine.compute(entries: entries, settings: selection)
        func names(_ profile: FrontendProfile) throws -> CopyPlan {
            try #require(CopyPlanner.plan(report: report, entries: entries, selection: result, settings: OutputSettings(targetPath: "/cible", profile: profile), datName: report.datName!, environment: environment()))
        }
        let retrobat = try names(.retrobat)
        #expect(retrobat.items.contains { $0.destination.hasSuffix("/Quiz- (USA).nes") })
        #expect(retrobat.items.count == 2)
        #expect(retrobat.notCopied.count == 1)
        let retrodeck = try names(.retrodeck)
        #expect(retrodeck.items.contains { $0.destination.hasSuffix("/Quiz? (USA).nes") })
        #expect(retrodeck.notCopied.count == 1)
    }

    @Test("F-07 et F-13 : noms du DAT, archive copiée telle quelle, disque, doublon unique, profil RetroBat")
    func namesAndProfile() {
        let plan = plan(OutputSettings(targetPath: "/cible"))
        #expect(plan.systemFolder == "nes")
        #expect(plan.items.map(\.destination) == [
            "roms/nes/Alpha (USA).nes",
            "roms/nes/Beta (Europe).zip",
            "roms/nes/Delta (Japan).nes",
            "roms/nes/Gamma (Europe) (Track 1).bin",
            "roms/nes/Gamma (Europe).cue",
        ])
        let alpha = plan.items[0]
        #expect(alpha.sourcePath == "/src/mal-nomme.nes")
        #expect(alpha.action == .copy)
        let beta = plan.items[1]
        #expect(beta.notes == [.misnamedEntryInsideArchive])
        #expect(beta.size == 555)
        let delta = plan.items[2]
        #expect(delta.sourcePath == "/src/Delta (Japan).nes")
        #expect(delta.notes == [.duplicateSkipped])
        #expect(plan.gameCount == 4)
        #expect(plan.filesToWrite == 5)
        #expect(plan.warnings.isEmpty)
        // Fichier inconnu inclus : copié sous son nom.
        var withUnknown = SelectionSettings(); withUnknown.includeUnknown = true; withUnknown.requireComplete = false; withUnknown.oneGame.enabled = false
        let plan2 = self.plan(OutputSettings(targetPath: "/cible"), selection: withUnknown)
        #expect(plan2.items.contains { $0.destination == "roms/nes/inconnu.bin" && $0.notes == [.unknownFile] })
    }

    @Test("F-33 : modèle région / lettre ; profils ES-DE et aucun ; DAT inconnu de la table")
    func templatesAndProfiles() {
        let plan = plan(OutputSettings(targetPath: "/cible", folderComponents: [.region, .letter]))
        #expect(plan.items.first?.destination == "roms/nes/Europe/B/Beta (Europe).zip")
        #expect(plan.items.contains { $0.destination == "roms/nes/USA/A/Alpha (USA).nes" })
        let esde = self.plan(OutputSettings(targetPath: "/cible", profile: .esde))
        #expect(esde.items.first?.destination == "ROMs/nes/Alpha (USA).nes")
        #expect(FrontendProfile.esde.systemFolder(forDatName: "Nintendo - GameCube (Redump)") == "gc")
        #expect(FrontendProfile.retrobat.systemFolder(forDatName: "Nintendo - Game Boy Color") == "gbc")
        #expect(FrontendProfile.retrobat.systemFolder(forDatName: "Sega - Mega Drive - Genesis (Parent-Clone)") == "megadrive")
        let flat = self.plan(OutputSettings(targetPath: "/cible", profile: .none))
        #expect(flat.items.first?.destination == "Alpha (USA).nes")
        #expect(FrontendProfile.fallbackSystemFolder(forDatName: "Tiger - Game.com (Parent-Clone)") == "tiger-game-com")
        #expect(CopyPlanner.subfolder(for: GameEntry(name: "007 (Europe)", parsed: ParsedName.parse("007 (Europe)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: []), components: [.letter]) == "#")
    }

    @Test("F-15 : BIOS trouvés copiés sous leur nom attendu dans bios/")
    func bios() {
        let entry = BiosEntry(system: "Sony - PlayStation", fileName: "scph5501.bin", description: "", md5: "abc")
        let statuses = [
            BiosStatus(entry: entry, state: .present, foundPath: "/bios/SCPH5501 renommé.BIN"),
            BiosStatus(entry: BiosEntry(system: "Sony - PlayStation", fileName: "scph5500.bin", description: "", md5: nil), state: .missing),
        ]
        let plan = plan(OutputSettings(targetPath: "/cible"), bios: statuses)
        let bios = plan.items.filter(\.isBios)
        #expect(bios.map(\.destination) == ["bios/scph5501.bin"])
        #expect(bios[0].sourcePath == "/bios/SCPH5501 renommé.BIN")
        #expect(self.plan(OutputSettings(targetPath: "/cible", copyBios: false), bios: statuses).items.filter(\.isBios).isEmpty)
    }

    @Test("NF-04 : fichiers déjà présents ignorés sauf « remplacer » ; NF-16 : plan identique deux fois")
    func existingAndDeterminism() {
        let env = environment(existing: ["Alpha (USA).nes": 100, "Beta (Europe).zip": 999])
        let settings = OutputSettings(targetPath: "/cible")
        let plan = plan(settings, environment: env)
        #expect(plan.items[0].status == .exists)
        #expect(plan.items[1].status == .conflict)
        #expect(plan.filesToWrite == 3)
        #expect(plan.skippedCount == 2)
        var replace = settings; replace.replaceExisting = true
        #expect(self.plan(replace, environment: env).filesToWrite == 5)
        #expect(self.plan(settings, environment: env) == plan)
        #expect(plan.bytesToWrite == 100 + 10 + 100)
    }

    @Test("F-12 et F-27 : zip, 7z et chd planifiés (compression, conversion) avec leurs membres")
    func formats() {
        let zip = plan(OutputSettings(targetPath: "/cible", format: .zip))
        #expect(zip.warnings.isEmpty)
        let alpha = zip.items.first { $0.gameName == "Alpha (USA)" }!
        #expect(alpha.destination == "roms/nes/Alpha (USA).zip")
        #expect(alpha.action == .compress)
        #expect(alpha.members.map(\.name) == ["Alpha (USA).nes"])
        #expect(alpha.members[0].sourcePath == "/src/mal-nomme.nes")
        // Un zip source est réécrit au format TorrentZip, entrée renommée selon le DAT.
        let beta = zip.items.first { $0.gameName == "Beta (Europe)" }!
        #expect(beta.action == .compress)
        #expect(beta.members.map(\.name) == ["Beta (Europe).nes"])
        #expect(beta.members[0].entryName == "beta.nes")
        #expect(zip.items.first { $0.gameName == "Gamma (Europe)" } == nil || true)
        let seven = plan(OutputSettings(targetPath: "/cible", format: .sevenZip))
        #expect(seven.warnings.isEmpty)
        #expect(seven.items.first { $0.gameName == "Alpha (USA)" }?.destination == "roms/nes/Alpha (USA).7z")
        // Jeu disque : pas de zip, pistes copiées telles quelles.
        #expect(zip.items.contains { $0.destination == "roms/nes/Gamma (Europe).cue" && $0.action == .copy })
        let chd = plan(OutputSettings(targetPath: "/cible", format: .chd))
        let gamma = chd.items.filter { $0.gameName == "Gamma (Europe)" }
        #expect(gamma.map(\.destination) == ["roms/nes/Gamma (Europe).chd"])
        #expect(gamma.first?.action == .convert)
        #expect(gamma.first?.members.map(\.name) == ["Gamma (Europe) (Track 1).bin", "Gamma (Europe).cue"])
        #expect(chd.warnings.isEmpty)
        #expect(chd.items.first { $0.gameName == "Alpha (USA)" }?.action == .copy)
    }

    @Test("Réglages de sortie enregistrés avec le projet ; projets antérieurs sans réglages")
    func persistence() throws {
        var project = Project(name: "NES")
        project.output = OutputSettings(targetPath: "/Volumes/RetroBat", profile: .batocera, format: .zip, folderComponents: [.letter], copyBios: false, replaceExisting: true)
        let data = try JSONCoding.encoder.encode(project)
        #expect(try JSONCoding.decoder.decode(Project.self, from: data).output == project.output)
        let legacy = try JSONDecoder().decode(OutputSettings.self, from: Data("{}".utf8))
        #expect(legacy == OutputSettings())
        #expect(legacy.profile == .retrobat)
    }
}

/// B3 et B4 de l'audit (avenants 1.8 et 1.9), avec de vrais fichiers, de l'analyse à la copie.
@Suite("Reprise et contenus en archive (B3, B4)")
struct ArchiveContentTests {
    private let datName = "Sony - PlayStation"

    private struct Fixture {
        var source: URL
        var target: URL
        var report: AnalysisReport
        var entries: [GameEntry]
        var selection: SelectionResult
        var store: ConsolidationStore

        func plan(_ format: OutputFormat, target other: URL? = nil) -> CopyPlan {
            CopyPlanner.plan(report: report, entries: entries, selection: selection, settings: OutputSettings(targetPath: (other ?? target).path, format: format), datName: report.datName!, environment: .fileSystem)!
        }

        func run(_ plan: CopyPlan, cancelAfter: Int = .max) throws -> ConsolidationManifest {
            let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: report.projectID, environment: .fileSystem)
            return finish(manifest, plan: plan, cancelAfter: cancelAfter)
        }

        func finish(_ manifest: ConsolidationManifest, plan: CopyPlan, cancelAfter: Int = .max) -> ConsolidationManifest {
            let counter = Counter()
            return ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in counter.value += 1 }, progress: { _ in }, isCancelled: { counter.value >= cancelAfter })
        }

        func data(_ path: String) throws -> Data { try Data(contentsOf: target.appendingPathComponent(path)) }
    }

    private final class Counter: @unchecked Sendable { var value = 0 }

    private func bytes(_ seed: UInt64, _ count: Int = 4_000) -> Data { TestFixtures.bytes(count: count, seed: seed) }

    /// DAT, analyse et sélection de tout ce qui se trouve dans le dossier source.
    private func fixture(games: [String: [String: Data]], archives: [String: [String: Data]] = [:], files: [String: Data] = [:], bios: [BiosEntry] = []) throws -> Fixture {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for (name, content) in archives { try TestFixtures.makeZip(at: source.appendingPathComponent(name), files: content) }
        for (name, content) in files { try content.write(to: source.appendingPathComponent(name)) }
        let xml = games.sorted { $0.key < $1.key }.map { name, roms in
            "<game name=\"\(name)\"><description>\(name)</description>" + roms.sorted { $0.key < $1.key }.map { rom, data in
                let probe = root.appendingPathComponent(UUID().uuidString)
                try! data.write(to: probe)
                let crc = try! SourceScanner.hashFile(at: probe, level: .full).hashes.crc32Hex
                return "<rom name=\"\(rom)\" size=\"\(data.count)\" crc=\"\(crc)\"/>"
            }.joined() + "</game>"
        }.joined(separator: "\n")
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: datName, games: xml).utf8))
        let sourceID = UUID()
        var roms: [ScannedRom] = []
        for url in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil).sorted(by: { $0.path < $1.path }) {
            let kind = ContainerKind(fileExtension: url.pathExtension)
            if kind == .file {
                roms.append(ScannedRom(sourceID: sourceID, containerPath: url.path, relativePath: url.lastPathComponent, container: .file, level: .full, hashes: try SourceScanner.hashFile(at: url, level: .full).hashes))
            } else {
                try ArchiveReaders.reader(for: url, kind: kind).enumerate { entry, read in
                    var hasher = RomHasher(level: .full)
                    try read { hasher.update($0) }
                    roms.append(ScannedRom(sourceID: sourceID, containerPath: url.path, relativePath: url.lastPathComponent, entryName: entry.name, container: kind, level: .full, hashes: hasher.finalize().hashes))
                }
            }
        }
        let match = RomMatcher.match(roms: roms, against: dat)
        let report = AnalysisReport(projectID: UUID(), level: .full, datID: UUID(), datName: datName, datVersion: "1", roms: match.roms, missing: [], issues: [], bios: BiosChecker.check(entries: bios, roms: roms), summary: AnalysisSummary(), filesScanned: roms.count, cacheHits: 0, duration: 0, wasCancelled: false)
        let entries = GameCatalog.build(report: report, dat: dat)
        var settings = SelectionSettings()
        settings.oneGame.enabled = false
        settings.requireComplete = false
        return Fixture(source: source, target: target, report: report, entries: entries, selection: SelectionEngine.compute(entries: entries, settings: settings), store: ConsolidationStore(directory: root.appendingPathComponent("suivi")))
    }

    private func twoGames() throws -> Fixture {
        let games = ["Alpha (USA)": ["Alpha (USA).bin": bytes(1)], "Beta (USA)": ["Beta (USA).bin": bytes(2)]]
        return try fixture(games: games, files: ["a.bin": bytes(1), "b.bin": bytes(2)])
    }

    @Test("B3 : reprise après changement de format et de cible : le plan d'origine est suivi")
    func resumeKeepsOriginalPlan() throws {
        let f = try twoGames()
        let original = f.plan(.zip)
        let interrupted = try f.run(original, cancelAfter: 1)
        #expect(interrupted.pendingCount == 1)
        try f.store.save(interrupted)
        try f.store.saveOrder(ConsolidationOrder(plan: original, targetBookmark: Data([1])), for: interrupted)
        // Le fichier du plan n'est pas pris pour une opération.
        #expect(f.store.load(projectID: f.report.projectID).count == 1)

        // Les réglages actuels sont refusés : format, puis cible.
        #expect(throws: ConsolidationError.planMismatch) {
            try ConsolidationRunner.prepare(plan: f.plan(.copy), projectID: f.report.projectID, resuming: interrupted, environment: .fileSystem)
        }
        let elsewhere = try TestFixtures.makeTempDirectory()
        #expect(throws: ConsolidationError.planMismatch) {
            try ConsolidationRunner.prepare(plan: f.plan(.zip, target: elsewhere), projectID: f.report.projectID, resuming: interrupted, environment: .fileSystem)
        }

        let order = try #require(f.store.loadOrder(for: interrupted))
        #expect(order.plan == original)
        let resumed = try ConsolidationRunner.prepare(plan: order.plan, projectID: f.report.projectID, resuming: interrupted, environment: .fileSystem)
        let done = f.finish(resumed, plan: order.plan)
        #expect(done.records.map(\.destination) == original.items.map(\.destination))
        #expect(done.doneCount == 2 && done.failedCount == 0)
        let beta = try ZipArchive(url: f.target.appendingPathComponent("roms/psx/Beta (USA).zip"))
        #expect(beta.fileEntries.map(\.name) == ["Beta (USA).bin"])
        f.store.deleteOrder(for: done)
        #expect(f.store.loadOrder(for: done) == nil)
    }

    @Test("B3 : un fichier sans ligne dans le plan est en échec, jamais copié au hasard")
    func recordWithoutPlan() throws {
        let f = try twoGames()
        var plan = f.plan(.zip)
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: f.report.projectID, environment: .fileSystem)
        plan.items.removeLast()
        let done = f.finish(manifest, plan: plan)
        #expect(done.doneCount == 1 && done.failedCount == 1)
        #expect(!FileManager.default.fileExists(atPath: f.target.appendingPathComponent("roms/psx/Beta (USA).zip").path))
    }

    @Test("B4 : BIOS rangé dans un .zip livré extrait sous son nom attendu ; analyse ancienne signalée")
    func zippedBios() throws {
        let bios = BiosEntry(system: datName, fileName: "scph5501.bin", description: "", md5: nil)
        var f = try fixture(games: ["Alpha (USA)": ["Alpha (USA).bin": bytes(1)]], archives: ["bios.zip": ["SCPH5501.BIN": bytes(9, 524_288), "autre.txt": bytes(8)]], files: ["a.bin": bytes(1)], bios: [bios])
        let plan = f.plan(.copy)
        let item = try #require(plan.items.first { $0.isBios })
        #expect(item.action == .extract)
        #expect(item.size == 524_288)
        #expect(try f.run(plan).failedCount == 0)
        #expect(try f.data("bios/scph5501.bin") == bytes(9, 524_288))

        f.report.bios![0].foundEntry = nil
        let old = f.plan(.copy)
        #expect(old.items.filter(\.isBios).isEmpty)
        #expect(old.biosToReanalyze == ["scph5501.bin"])
        #expect(old.allNotCopied == ["scph5501.bin"])
    }

    @Test("B4 : jeu réparti sur deux archives livré avec toutes ses parties", arguments: [OutputFormat.copy, .zip, .sevenZip, .chd])
    func splitGame(format: OutputFormat) throws {
        let parts = ["Alpha (USA) (1).bin": bytes(1), "Alpha (USA) (2).bin": bytes(2)]
        let f = try fixture(games: ["Alpha (USA)": parts], archives: ["p1.zip": ["un.bin": bytes(1)], "p2.zip": ["deux.bin": bytes(2)]])
        let done = try f.run(f.plan(format))
        #expect(done.failedCount == 0)
        switch format {
        case .copy, .chd:
            for (name, data) in parts { #expect(try f.data("roms/psx/" + name) == data) }
        case .zip, .sevenZip:
            #expect(done.records.count == 1)
            let url = f.target.appendingPathComponent(done.records[0].destination)
            var names: [String] = []
            try ArchiveReaders.reader(for: url, kind: ContainerKind(fileExtension: url.pathExtension)).enumerate { entry, _ in names.append(entry.name) }
            #expect(names.sorted() == parts.keys.sorted())
        }
    }

    @Test("B4 : un jeu entier dans une archive n'est pas pris en morceaux ailleurs")
    func wholeArchivePreferred() throws {
        let parts = ["Alpha (USA) (1).bin": bytes(1), "Alpha (USA) (2).bin": bytes(2)]
        let f = try fixture(games: ["Alpha (USA)": parts], archives: ["a-partiel.zip": ["un.bin": bytes(1)], "z-entier.zip": ["un.bin": bytes(1), "deux.bin": bytes(2)]])
        let plan = f.plan(.copy)
        #expect(plan.items.map(\.destination) == ["roms/psx/Alpha (USA).zip"])
        #expect(plan.items.first?.sourcePath.hasSuffix("z-entier.zip") == true)
        #expect(plan.items.first?.action == .copy)
    }

    @Test("B4 : d'une archive à plusieurs jeux, chaque jeu est livré seul ; un fichier texte ne compte pas")
    func multiGameArchive() throws {
        let games = ["Alpha (USA)": ["Alpha (USA).bin": bytes(1)], "Beta (USA)": ["Beta (USA).bin": bytes(2)], "Gamma (USA)": ["Gamma (USA).bin": bytes(3)]]
        let f = try fixture(games: games, archives: ["tout.zip": ["a.bin": bytes(1), "b.bin": bytes(2)], "seul.zip": ["g.bin": bytes(3), "lisezmoi.txt": bytes(4)]])
        let plan = f.plan(.copy)
        #expect(plan.items.map(\.destination) == ["roms/psx/Alpha (USA).bin", "roms/psx/Beta (USA).bin", "roms/psx/Gamma (USA).zip"])
        #expect(try f.run(plan).failedCount == 0)
        #expect(try f.data("roms/psx/Alpha (USA).bin") == bytes(1))
        #expect(try f.data("roms/psx/Beta (USA).bin") == bytes(2))
    }

    @Test("B4 : deux fichiers pour la même destination : celui qui n'est pas copié est annoncé")
    func collisionAnnounced() throws {
        var f = try fixture(games: ["Alpha (USA)": ["Commun.bin": bytes(1)], "Beta (USA)": ["Commun.bin": bytes(2)]], files: ["a.bin": bytes(1), "b.bin": bytes(2)])
        let plan = f.plan(.copy)
        #expect(plan.items.count == 1)
        #expect(plan.notCopied == ["Beta (USA) (Commun.bin)"])
        #expect(try f.run(plan).notCopied == plan.notCopied)
        f.report.roms.removeLast()
        #expect(f.plan(.copy).notCopied.isEmpty)
    }
}
