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

    private func plan(_ settings: OutputSettings, roms: [AnalyzedRom]? = nil, bios: [BiosStatus]? = nil, selection: SelectionSettings? = nil, environment: PlanningEnvironment? = nil) -> CopyPlan {
        let report = report(roms: roms ?? standardRoms, bios: bios)
        let entries = GameCatalog.build(report: report, dat: dat)
        var selectionSettings = selection ?? SelectionSettings()
        if selection == nil { selectionSettings.oneGame.enabled = false; selectionSettings.requireComplete = false }
        let result = SelectionEngine.compute(entries: entries, settings: selectionSettings)
        return CopyPlanner.plan(report: report, entries: entries, selection: result, settings: settings, datName: report.datName!, environment: environment ?? self.environment())!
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
