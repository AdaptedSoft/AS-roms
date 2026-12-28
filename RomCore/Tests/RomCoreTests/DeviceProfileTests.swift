import Foundation
import Testing
@testable import RomCore

@Suite("Profils RetroDECK, MiSTer et Analogue Pocket (F-13)")
struct DeviceProfileTests {
    private let source = UUID()

    private func rom(_ path: String, entry: String? = nil, _ container: ContainerKind = .file, game: String, name: String, group: UUID? = nil) -> AnalyzedRom {
        var scanned = ScannedRom(sourceID: source, containerPath: "/src/" + path, relativePath: path, entryName: entry, container: container, level: .full, hashes: RomHashes(size: 100, crc32: 1))
        scanned.groupID = group
        scanned.groupKind = group == nil ? nil : .cue
        return AnalyzedRom(rom: scanned, status: .matched, gameName: game, datRomName: name)
    }

    private func plan(_ profile: FrontendProfile, dat datName: String, roms: [AnalyzedRom], format: OutputFormat = .copy, bios names: [String] = [], components: [FolderComponent] = []) throws -> CopyPlan {
        var games: [String: Set<String>] = [:]
        for rom in roms { games[rom.gameName!, default: []].insert(rom.datRomName!) }
        let xml = games.sorted { $0.key < $1.key }.map { game, names in
            "\t<game name=\"\(game)\"><description>\(game)</description>" + names.sorted().map { "<rom name=\"\($0)\" size=\"100\" crc=\"1\"/>" }.joined() + "</game>"
        }.joined(separator: "\n")
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: datName.replacingOccurrences(of: "&", with: "&amp;"), games: xml).utf8))
        let bios = names.map { BiosStatus(entry: BiosEntry(system: datName, fileName: $0, description: "", md5: nil), state: .present, foundPath: "/bios/" + $0) }
        let report = AnalysisReport(projectID: UUID(), level: .full, datID: UUID(), datName: datName, datVersion: "1", roms: roms, missing: [], issues: [], bios: bios, summary: AnalysisSummary(), filesScanned: roms.count, cacheHits: 0, duration: 0, wasCancelled: false)
        let entries = GameCatalog.build(report: report, dat: dat)
        var selection = SelectionSettings()
        selection.oneGame.enabled = false
        selection.requireComplete = false
        let result = SelectionEngine.compute(entries: entries, settings: selection)
        let media = Dictionary(uniqueKeysWithValues: games.keys.map { ($0, [MediaFile(folderID: source, path: "/img/\($0)-image.png", kind: .screenshot, gameKey: $0.lowercased(), size: 9)]) })
        return try #require(CopyPlanner.plan(
            report: report, entries: entries, selection: result,
            settings: OutputSettings(targetPath: "/cible", profile: profile, format: format, folderComponents: components), datName: datName,
            environment: PlanningEnvironment(sourceSize: { _ in 100 }, destinationSize: { _ in nil }), media: media
        ))
    }

    private let nes = "Nintendo - Nintendo Entertainment System"
    private var cartridges: [AnalyzedRom] {
        [
            rom("a.nes", game: "Alpha (USA)", name: "Alpha (USA).nes"),
            rom("b.zip", entry: "x.nes", .zip, game: "Beta (USA)", name: "Beta (USA).nes"),
            rom("c.7z", entry: "y.nes", .sevenZip, game: "Gamma (USA)", name: "Gamma (USA).nes"),
        ]
    }

    @Test("RetroDECK : roms/, bios/, images ES-DE, noms d'ES-DE")
    func retrodeck() throws {
        let plan = try plan(.retrodeck, dat: "Atari - Lynx", roms: [rom("a.lnx", game: "Alpha (USA)", name: "Alpha (USA).lnx")], bios: ["lynxboot.img"])
        #expect(plan.items.map(\.destination) == ["ES-DE/downloaded_media/atarilynx/screenshots/Alpha (USA).png", "bios/lynxboot.img", "roms/atarilynx/Alpha (USA).lnx"])
        #expect(FrontendProfile.retrodeck.systemFolder(forDatName: "Nintendo - GameCube") == "gc")
        // ES-DE attend les mêmes noms.
        let names = ["Atari - Lynx": "atarilynx", "Atari - Jaguar": "atarijaguar", "Sega - SG-1000": "sg-1000", "Philips - CD-i": "cdimono1"]
        for (dat, folder) in names {
            #expect(FrontendProfile.esde.systemFolder(forDatName: dat) == folder)
            #expect(FrontendProfile.retrodeck.systemFolder(forDatName: dat) == folder)
        }
        #expect(FrontendProfile.retrobat.systemFolder(forDatName: "Atari - Lynx") == "lynx")
    }

    @Test("MiSTer : games/<cœur>, .zip gardé, .7z extrait, pas d'images")
    func misterCartridges() throws {
        let plan = try plan(.mister, dat: nes, roms: cartridges)
        #expect(plan.items.map(\.destination) == ["games/NES/Alpha (USA).nes", "games/NES/Beta (USA).zip", "games/NES/Gamma (USA).nes"])
        #expect(plan.items.map(\.action) == [.copy, .copy, .extract])
        #expect(plan.items[2].members.first?.entryName == "y.nes")
        // .7z demandé : non lu par MiSTer, ramené à la copie ; .zip : tout est compressé.
        #expect(try self.plan(.mister, dat: nes, roms: cartridges, format: .sevenZip).items == plan.items)
        #expect(try self.plan(.mister, dat: nes, roms: cartridges, format: .zip).items.allSatisfy { $0.action == .compress && $0.destination.hasSuffix(".zip") })
    }

    @Test("MiSTer, PlayStation : disques d'un jeu réunis, archive extraite, .chd gardé, noms de BIOS")
    func misterDiscs() throws {
        let group = UUID()
        let roms = [
            rom("1.cue", game: "Omega (Europe) (Disc 1)", name: "Omega (Europe) (Disc 1).cue", group: group),
            rom("1.bin", game: "Omega (Europe) (Disc 1)", name: "Omega (Europe) (Disc 1).bin", group: group),
            rom("2.zip", entry: "2.cue", .zip, game: "Omega (Europe) (Disc 2)", name: "Omega (Europe) (Disc 2).cue"),
            rom("2.zip", entry: "2.bin", .zip, game: "Omega (Europe) (Disc 2)", name: "Omega (Europe) (Disc 2).bin"),
            rom("z.chd", .chd, game: "Zeta (USA)", name: "Zeta (USA).bin"),
        ]
        let bios = ["scph1001.bin", "scph5500.bin", "scph5501.bin", "scph5502.bin", "psxonpsp660.bin"]
        for format in [OutputFormat.copy, .zip] {
            let plan = try plan(.mister, dat: "Sony - PlayStation", roms: roms, format: format, bios: bios)
            #expect(plan.items.filter { !$0.isBios }.map(\.destination) == [
                "games/PSX/Omega (Europe)/Omega (Europe) (Disc 1).bin", "games/PSX/Omega (Europe)/Omega (Europe) (Disc 1).cue",
                "games/PSX/Omega (Europe)/Omega (Europe) (Disc 2).bin", "games/PSX/Omega (Europe)/Omega (Europe) (Disc 2).cue",
                "games/PSX/Zeta (USA)/Zeta (USA).chd",
            ])
            let found = Dictionary(uniqueKeysWithValues: plan.items.filter(\.isBios).map { ($0.destination, $0.sourcePath) })
            #expect(found == ["games/PSX/boot.rom": "/bios/scph5501.bin", "games/PSX/boot1.rom": "/bios/scph5500.bin", "games/PSX/boot2.rom": "/bios/scph5502.bin"])
            #expect(plan.unplacedBios == ["psxonpsp660.bin", "scph1001.bin"])
        }
        let chd = try plan(.mister, dat: "Sony - PlayStation", roms: roms, format: .chd)
        #expect(chd.items.contains { $0.destination == "games/PSX/Omega (Europe)/Omega (Europe) (Disc 1).chd" && $0.action == .convert })
    }

    @Test("MiSTer, Mega CD : BIOS régional dans le dossier du jeu")
    func misterRegionalBios() throws {
        let roms = ["Alpha (USA)", "Beta (Europe)", "Gamma (Japan)", "Delta (USA, Europe)"].map { rom($0 + ".chd", .chd, game: $0, name: $0 + ".bin") }
        let plan = try plan(.mister, dat: "Sega - Mega CD & Sega CD", roms: roms, bios: ["bios_CD_E.bin", "bios_CD_U.bin"])
        let found = Dictionary(uniqueKeysWithValues: plan.items.filter(\.isBios).map { ($0.destination, $0.sourcePath) })
        #expect(found == ["games/MegaCD/boot.rom": "/bios/bios_CD_U.bin", "games/MegaCD/Beta (Europe)/cd_bios.rom": "/bios/bios_CD_E.bin"])
        #expect(plan.unplacedBios.isEmpty)
    }

    @Test("Analogue Pocket : Assets/<plateforme>/common, archives toujours extraites, BIOS à côté des jeux")
    func pocket() throws {
        for format in OutputFormat.allCases {
            let plan = try plan(.pocket, dat: nes, roms: cartridges, format: format, components: [.region])
            #expect(plan.items.map(\.destination) == ["Alpha", "Beta", "Gamma"].map { "Assets/nes/common/USA/\($0) (USA).nes" })
            #expect(plan.items.map(\.action) == [.copy, .extract, .extract])
        }
        let gb = try plan(.pocket, dat: "Nintendo - Game Boy", roms: [rom("a.gb", game: "Alpha (USA)", name: "Alpha (USA).gb")], bios: ["gb_bios.bin"])
        #expect(gb.items.filter(\.isBios).map(\.destination) == ["Assets/gb/common/dmg_bios.bin", "Assets/gb/common/gb_bios.bin"])
    }

    @Test("Analogue Pocket : .chd signalé, système sans cœur connu refusé")
    func pocketUnsupported() throws {
        let chd = try plan(.pocket, dat: "NEC - PC Engine CD & TurboGrafx CD", roms: [rom("z.chd", .chd, game: "Zeta (USA)", name: "Zeta (USA).bin")], bios: ["syscard3.pce"])
        #expect(chd.unsupportedGames == ["Zeta (USA)"])
        #expect(chd.items.map(\.destination) == ["Assets/pcecd/common/bios_3_0_jap.pce"])
        let restored = try JSONDecoder().decode(CopyPlan.self, from: JSONEncoder().encode(chd))
        #expect(restored == chd)
        for (profile, dat) in [(FrontendProfile.pocket, "Sony - PlayStation"), (.mister, "Sega - Dreamcast")] {
            let none = try plan(profile, dat: dat, roms: [rom("z.chd", .chd, game: "Zeta (USA)", name: "Zeta (USA).bin")])
            #expect(none.items.isEmpty && none.warnings == [.systemNotSupported])
        }
    }

    @Test("Toutes les correspondances partent d'un dossier connu de la table RetroBat")
    func tables() {
        let known = Set(FrontendProfile.systemFolders.values)
        #expect(Set(FrontendProfile.misterFolders.keys).isSubset(of: known))
        #expect(Set(FrontendProfile.pocketFolders.keys).isSubset(of: known))
        #expect(Set(FrontendProfile.esdeOverrides.keys).isSubset(of: known))
        let biosNames = Set(BiosCatalog.entries.map(\.fileName))
        for profile in [FrontendProfile.mister, .pocket] {
            #expect(profile.biosSlots!.flatMap(\.candidates).allSatisfy(biosNames.contains))
        }
    }

    @Test("Arcade : games/mame sur MiSTer, sans samples ni disques ; Pocket et FBNeo sur MiSTer refusés")
    func arcade() throws {
        typealias S = SampleArcadeDat
        let roms = [
            S.zipRom("neogeo.zip", "sp-s2.sp1", crc: "aaaa0001"), S.zipRom("neogeo.zip", "sfix.sfix", crc: "aaaa0002"),
            S.zipRom("mslug.zip", "201-p1.p1", crc: "cccc0001"), S.zipRom("mslug.zip", "201-s1.s1", crc: "cccc0002"),
        ]
        let report = AnalysisReport.make(projectID: UUID(), scan: ScanResult(level: .quick, roms: roms), dat: S.dat, datID: UUID())
        let entries = GameCatalog.build(report: report, dat: S.dat)
        var selection = SelectionSettings()
        selection.oneGame.enabled = false
        selection.requireComplete = false
        let result = SelectionEngine.compute(entries: entries, settings: selection)
        func plan(_ profile: FrontendProfile) -> CopyPlan? {
            CopyPlanner.plan(report: report, entries: entries, selection: result, settings: OutputSettings(targetPath: "/cible", profile: profile), datName: "MAME", environment: PlanningEnvironment(sourceSize: { _ in 4 }, destinationSize: { _ in nil }), dat: S.dat)
        }
        let mister = try #require(plan(.mister))
        #expect(mister.items.contains { $0.destination == "games/mame/mslug.zip" })
        #expect(mister.items.allSatisfy { $0.destination.hasPrefix("games/mame/") && $0.destination.hasSuffix(".zip") })
        #expect(plan(.pocket)?.warnings == [.systemNotSupported])
        #expect(FrontendProfile.mister.arcadeSystemFolder(for: .fbneo) == nil)
    }

    @Test("Exécution : rom extraite d'un .zip, contrôlée avec l'empreinte de l'analyse")
    func extraction() throws {
        let root = try TestFixtures.makeTempDirectory()
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let zip = root.appendingPathComponent("jeu.zip")
        let data = TestFixtures.bytes(count: 4000, seed: 5)
        try TestFixtures.makeZip(at: zip, files: ["x.nes": data])
        var hasher = RomHasher(level: .full)
        data.withUnsafeBytes { hasher.update($0) }
        let good = hasher.finalize().hashes.crc32Hex
        for (crc, failures) in [(good, 0), ("deadbeef", 1)] {
            let name = "Assets/nes/common/\(crc).nes"
            let item = PlannedItem(destination: name, gameName: "Jeu", sourceID: nil, sourcePath: zip.path, action: .extract, status: .new, size: 4000,
                                   members: [PlannedMember(sourcePath: zip.path, entryName: "x.nes", container: .zip, name: "Jeu.nes", size: 4000, crc32: crc)])
            let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: [item], warnings: [], settings: OutputSettings(targetPath: target.path, profile: .pocket))
            let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), environment: .fileSystem)
            let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
            #expect(result.failedCount == failures)
            let written = target.appendingPathComponent(name)
            #expect(FileManager.default.fileExists(atPath: written.path) == (failures == 0))
            if failures == 0 { #expect(try Data(contentsOf: written) == data) }
        }
    }
}
