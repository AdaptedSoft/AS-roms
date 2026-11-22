import Foundation
import Testing
@testable import RomCore

@Suite("Images vers la sortie (6c)")
struct OutputMediaTests {
    private func entry(_ name: String, publisher: String? = nil, year: String? = nil) -> GameEntry {
        var entry = GameEntry(name: name, parsed: ParsedName.parse(name), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        if publisher != nil || year != nil { entry.metadata = GameMetadata(year: year, publisher: publisher) }
        return entry
    }

    @Test("Emplacement des images selon le profil (F-13)")
    func destinations() {
        let es = FrontendProfile.retrobat
        #expect(es.mediaDestination(kind: .screenshot, base: "roms/nes", systemFolder: "nes", gameFile: "Metal Gear (USA)", fileExtension: "png") == "roms/nes/images/Metal Gear (USA)-image.png")
        #expect(es.mediaDestination(kind: .cover, base: "roms/nes", systemFolder: "nes", gameFile: "Metal Gear (USA)", fileExtension: "jpg") == "roms/nes/images/Metal Gear (USA)-thumb.jpg")
        #expect(es.mediaDestination(kind: .video, base: "roms/nes", systemFolder: "nes", gameFile: "Metal Gear (USA)", fileExtension: "mp4") == "roms/nes/videos/Metal Gear (USA)-video.mp4")
        #expect(es.mediaDestination(kind: .other, base: "roms/nes", systemFolder: "nes", gameFile: "x", fileExtension: "png") == nil)
        let esde = FrontendProfile.esde
        #expect(esde.mediaDestination(kind: .screenshot, base: "ROMs/nes", systemFolder: "nes", gameFile: "Metal Gear (USA)", fileExtension: "png") == "ES-DE/downloaded_media/nes/screenshots/Metal Gear (USA).png")
        #expect(esde.mediaDestination(kind: .cover, base: "ROMs/nes", systemFolder: "nes", gameFile: "Metal Gear (USA)", fileExtension: "png") == "ES-DE/downloaded_media/nes/covers/Metal Gear (USA).png")
        #expect(esde.mediaDestination(kind: .flyer, base: "ROMs/mame", systemFolder: "mame", gameFile: "sf2", fileExtension: "png") == nil)
        #expect(FrontendProfile.none.mediaDestination(kind: .screenshot, base: "", systemFolder: "", gameFile: "Jeu", fileExtension: "png") == "images/Jeu-image.png")
    }

    @Test("Plan console : une image par type copié, extraction depuis un pack, filtre des types, désactivation")
    func consolePlan() throws {
        let dat = try DatParser.parse(Data(SampleDat.logiqx().utf8))
        let folderID = UUID()
        let alpha = entry("Jeu Alpha (Europe)")
        let media: [String: [MediaFile]] = [
            "Jeu Alpha (Europe)": [
                MediaFile(folderID: folderID, path: "/img/Jeu Alpha (Europe)-image.png", kind: .screenshot, gameKey: "jeu alpha (europe)", size: 100),
                MediaFile(folderID: folderID, path: "/img/titles.zip", entryName: "Jeu Alpha (Europe).png", kind: .titleScreen, gameKey: "jeu alpha (europe)", size: 50),
                MediaFile(folderID: folderID, path: "/img/Jeu Alpha (Europe)-marquee.png", kind: .marquee, gameKey: "jeu alpha (europe)", size: 30),
                MediaFile(folderID: folderID, path: "/img/Jeu Alpha (Europe)-image2.png", kind: .screenshot, gameKey: "jeu alpha (europe)", size: 99),
            ],
        ]
        let report = AnalysisReport(projectID: UUID(), level: .quick, datID: UUID(), datName: dat.header.name, roms: [], missing: [], issues: [], summary: AnalysisSummary(), filesScanned: 0, cacheHits: 0, duration: 0, wasCancelled: false)
        let selection = SelectionResult(decisions: [SelectionDecision(name: alpha.name, included: true, reasons: [])], includedCount: 1, includedSize: 1, includedRomCount: 1)
        var settings = OutputSettings(targetPath: "/cible", profile: .retrobat)
        settings.mediaKinds = [.screenshot, .titleScreen]
        let environment = PlanningEnvironment(sourceSize: { _ in 100 }, destinationSize: { _ in nil })
        let plan = try #require(CopyPlanner.plan(report: report, entries: [alpha], selection: selection, settings: settings, datName: dat.header.name, environment: environment, media: media))
        let items = plan.items.filter { $0.notes.contains(.media) }
        // Le DAT d'essai n'est pas dans la table des systèmes : dossier déduit de son nom.
        let folder = plan.systemFolder
        #expect(folder == "nintendo-test-system")
        #expect(items.map(\.destination) == ["roms/\(folder)/images/Jeu Alpha (Europe)-image.png", "roms/\(folder)/images/Jeu Alpha (Europe)-title.png"])
        #expect(items[0].action == .copy && items[0].sourcePath == "/img/Jeu Alpha (Europe)-image.png")
        #expect(items[1].action == .extract && items[1].members.first?.entryName == "Jeu Alpha (Europe).png")
        // Désactivé : aucune image.
        settings.copyMedia = false
        let none = try #require(CopyPlanner.plan(report: report, entries: [alpha], selection: selection, settings: settings, datName: dat.header.name, environment: environment, media: media))
        #expect(!none.items.contains { $0.notes.contains(.media) })
        // ES-DE.
        settings.copyMedia = true
        settings.profile = .esde
        let esde = try #require(CopyPlanner.plan(report: report, entries: [alpha], selection: selection, settings: settings, datName: dat.header.name, environment: environment, media: media))
        #expect(esde.items.filter { $0.notes.contains(.media) }.map(\.destination) == ["ES-DE/downloaded_media/\(folder)/screenshots/Jeu Alpha (Europe).png", "ES-DE/downloaded_media/\(folder)/titlescreens/Jeu Alpha (Europe).png"])
    }

    @Test("Plan arcade : images nommées comme le set, seulement pour les sets exportés")
    func arcadePlan() {
        typealias S = SampleArcadeDat
        let roms = [
            S.zipRom("neogeo.zip", "sp-s2.sp1", crc: "aaaa0001"), S.zipRom("neogeo.zip", "sfix.sfix", crc: "aaaa0002"),
            S.zipRom("mslug.zip", "201-p1.p1", crc: "cccc0001"), S.zipRom("mslug.zip", "201-s1.s1", crc: "cccc0002"),
            S.zipRom("sfa3.zip", "sz3.03", crc: "eeee0001"),
        ]
        let report = AnalysisReport.make(projectID: UUID(), scan: ScanResult(level: .quick, roms: roms), dat: S.dat, datID: UUID())
        let entries = GameCatalog.build(report: report, dat: S.dat)
        var selectionSettings = SelectionSettings()
        selectionSettings.oneGame.enabled = false
        selectionSettings.requireComplete = false
        let selection = SelectionEngine.compute(entries: entries, settings: selectionSettings)
        let folderID = UUID()
        let media: [String: [MediaFile]] = [
            "mslug": [MediaFile(folderID: folderID, path: "/img/screenshots/mslug.png", kind: .screenshot, gameKey: "mslug", size: 10)],
            "sfa3": [MediaFile(folderID: folderID, path: "/img/screenshots/sfa3.png", kind: .screenshot, gameKey: "sfa3", size: 10)],
        ]
        let settings = OutputSettings(targetPath: "/cible", profile: .retrobat)
        let environment = PlanningEnvironment(sourceSize: { _ in 4 }, destinationSize: { _ in nil })
        let plan = CopyPlanner.plan(report: report, entries: entries, selection: selection, settings: settings, datName: "MAME", environment: environment, dat: S.dat, media: media)!
        let images = plan.items.filter { $0.notes.contains(.media) }.map(\.destination)
        // sfa3 est écarté (périphérique manquant, sets complets uniquement) : pas d'image pour lui.
        #expect(images == ["roms/mame/images/mslug-image.png"])
    }

    @Test("F-33 : sous-dossiers éditeur et année")
    func folderComponents() {
        let sega = entry("Sonic (Europe)", publisher: "Sega", year: "1991")
        let unknown = entry("Mystère (USA)")
        #expect(CopyPlanner.subfolder(for: sega, components: [.year, .publisher]) == "1991/Sega")
        #expect(CopyPlanner.subfolder(for: unknown, components: [.year, .publisher]) == "Other/Other")
        #expect(CopyPlanner.subfolder(for: sega, components: [.publisher, .letter]) == "Sega/S")
        #expect(CopyPlanner.subfolder(for: entry("X (Europe)", publisher: "Namco / Bandai"), components: [.publisher]) == "Namco - Bandai")
    }

    @Test("Exécution : image extraite d'un pack .zip, vérifiée ; image nue copiée")
    func extractAndCopy() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("images", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let png = Data([0x89, 0x50, 0x4E, 0x47]) + TestFixtures.bytes(count: 5000, seed: 77)
        let title = Data([0x89, 0x50, 0x4E, 0x47]) + TestFixtures.bytes(count: 3000, seed: 78)
        try png.write(to: source.appendingPathComponent("Jeu-image.png"))
        try TestFixtures.makeZip(at: source.appendingPathComponent("titles.zip"), files: ["Jeu.png": title, "Autre.png": Data([1, 2, 3])])
        let items = [
            PlannedItem(destination: "roms/nes/images/Jeu-image.png", gameName: "Jeu", sourceID: nil, sourcePath: source.appendingPathComponent("Jeu-image.png").path, action: .copy, status: .new, size: Int64(png.count), notes: [.media]),
            PlannedItem(destination: "roms/nes/images/Jeu-title.png", gameName: "Jeu", sourceID: nil, sourcePath: source.appendingPathComponent("titles.zip").path, action: .extract, status: .new, size: Int64(title.count), notes: [.media],
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("titles.zip").path, entryName: "Jeu.png", container: .zip, name: "Jeu-title.png", size: Int64(title.count))]),
        ]
        let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: items, warnings: [], settings: OutputSettings(targetPath: target.path))
        let store = ConsolidationStore(directory: root.appendingPathComponent("Consolidations", isDirectory: true))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), environment: .fileSystem)
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { try? store.save($0) }, progress: { _ in }, isCancelled: { false })
        #expect(result.failedCount == 0, "\(result.records.compactMap { $0.error })")
        #expect(try Data(contentsOf: target.appendingPathComponent("roms/nes/images/Jeu-image.png")) == png)
        #expect(try Data(contentsOf: target.appendingPathComponent("roms/nes/images/Jeu-title.png")) == title)
        // Le pack source est intact (NF-01).
        #expect(try ZipArchive(url: source.appendingPathComponent("titles.zip")).fileEntries.count == 2)
        // Une altération pendant l'extraction est détectée.
        let corrupting = ConsolidationEnvironment(freeSpace: { _ in nil }, afterCopy: { temporary in
            var data = try! Data(contentsOf: temporary); data[10] ^= 0xFF; try! data.write(to: temporary)
        })
        var replace = plan; replace.settings.replaceExisting = true
        let retry = try ConsolidationRunner.prepare(plan: replace, projectID: UUID(), environment: corrupting)
        let corrupted = ConsolidationRunner.run(manifest: retry, plan: replace, environment: corrupting, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(corrupted.failedCount == 2)
    }

    @Test("Réglages d'images de sortie enregistrés ; anciens projets")
    func settings() throws {
        var settings = OutputSettings(targetPath: "/c")
        settings.copyMedia = false
        settings.mediaKinds = [.video]
        settings.folderComponents = [.year, .publisher]
        let decoded = try JSONCoding.decoder.decode(OutputSettings.self, from: JSONCoding.encoder.encode(settings))
        #expect(decoded == settings)
        let old = try JSONCoding.decoder.decode(OutputSettings.self, from: Data("{\"targetPath\":\"/c\"}".utf8))
        #expect(old.copyMedia && old.mediaKinds == [.screenshot, .cover])
    }
}
