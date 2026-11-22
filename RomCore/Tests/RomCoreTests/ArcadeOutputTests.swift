import Foundation
import Testing
@testable import RomCore

@Suite("Sortie arcade (5c) : plan")
struct ArcadeCopyPlanTests {
    typealias S = SampleArcadeDat
    let projectID = UUID()

    /// Collection « split » complète : BIOS, parent, clone (sans roms communes), QSound, disque, samples.
    var roms: [ScannedRom] {
        [
            S.zipRom("neogeo.zip", "sp-s2.sp1", crc: "aaaa0001"),
            S.zipRom("neogeo.zip", "sfix.sfix", crc: "aaaa0002"),
            S.zipRom("mslug.zip", "201-p1.p1", crc: "cccc0001"),
            S.zipRom("mslug.zip", "201-s1.s1", crc: "cccc0002"),
            S.zipRom("mslugx.zip", "250-p1.p1", crc: "dddd0001"),
            S.zipRom("sfa3.zip", "sz3.03", crc: "eeee0001"),
            S.zipRom("qsnd.zip", "dl-1425.bin", crc: "bbbb0001"),
            S.zipRom("area51.zip", "136105-0003c.3h", crc: "ffff0001"),
            S.chd("area51/area51.chd", sha1: "1111111111111111111111111111111111111111"),
            S.zipRom("zaxxon.zip", "zaxxon3.u27", crc: "abab0001"),
            S.zipRom("zaxxon.zip", "03.wav", crc: "12345678", size: 100),
        ]
    }

    private func makePlan(roms: [ScannedRom], layout: ArcadeSetLayout = .nonMerged, completeOnly: Bool = true, include: Set<String>? = nil, profile: FrontendProfile = .retrobat) -> CopyPlan {
        let report = AnalysisReport.make(projectID: projectID, scan: ScanResult(level: .quick, roms: roms), dat: S.dat, datID: UUID())
        let entries = GameCatalog.build(report: report, dat: S.dat)
        var settings = SelectionSettings()
        settings.oneGame.enabled = false
        settings.requireComplete = false
        if let include { settings.arcade.list = ArcadeGameList(kind: .custom, title: "t", names: Array(include)) }
        let selection = SelectionEngine.compute(entries: entries, settings: settings)
        let output = OutputSettings(targetPath: "/cible", profile: profile, arcade: ArcadeOutputSettings(layout: layout, completeSetsOnly: completeOnly))
        let environment = PlanningEnvironment(sourceSize: { _ in 4 }, destinationSize: { _ in nil })
        return CopyPlanner.plan(report: report, entries: entries, selection: selection, settings: output, datName: "MAME", environment: environment, dat: S.dat)!
    }

    @Test("F-18 non-merged : chaque jeu autonome, BIOS à part ; F-19 BIOS, périphérique, disque, samples")
    func nonMerged() {
        let plan = makePlan(roms: roms)
        let items = Dictionary(uniqueKeysWithValues: plan.items.map { ($0.destination, $0) })
        #expect(plan.systemFolder == "mame")
        #expect(plan.skippedSets.isEmpty)
        // Le clone contient ses roms et celles du parent, pas celles du BIOS.
        let mslugx = items["roms/mame/mslugx.zip"]!
        #expect(mslugx.action == .compress)
        #expect(mslugx.members.map(\.name) == ["201-s1.s1", "250-p1.p1"])
        #expect(mslugx.members.map(\.sourcePath) == ["/src/mslug.zip", "/src/mslugx.zip"])
        #expect(mslugx.members[0].crc32 == "cccc0002" && mslugx.members[0].sha1 == "0000000000000000000000000000000000000022")
        let mslug = items["roms/mame/mslug.zip"]!
        #expect(mslug.members.map(\.name) == ["201-p1.p1", "201-s1.s1"])
        // BIOS exporté une fois, avec ses roms exigées (la rom nodump exclue).
        let neogeo = items["roms/mame/neogeo.zip"]!
        #expect(neogeo.isBios && neogeo.notes == [.arcadeBios] && neogeo.members.map(\.name) == ["sfix.sfix", "sp-s2.sp1"])
        // BIOS auquel il manque une variante facultative : exporté avec ce qui existe, les jeux restent exportés.
        var variantDat = S.dat
        if let index = variantDat.games.firstIndex(where: { $0.name == "neogeo" }) {
            variantDat.games[index].roms.append(DatRom(name: "debug.sp1", size: 4, crc32: "aaaa0009", bios: "debug"))
        }
        let report = AnalysisReport.make(projectID: projectID, scan: ScanResult(level: .quick, roms: roms), dat: variantDat, datID: UUID())
        let entries = GameCatalog.build(report: report, dat: variantDat)
        var selectionSettings = SelectionSettings()
        selectionSettings.oneGame.enabled = false
        let selection = SelectionEngine.compute(entries: entries, settings: selectionSettings)
        let partialPlan = CopyPlanner.plan(report: report, entries: entries, selection: selection, settings: OutputSettings(targetPath: "/cible"), datName: "MAME", environment: PlanningEnvironment(sourceSize: { _ in 4 }, destinationSize: { _ in nil }), dat: variantDat)!
        let partialBios = partialPlan.items.first { $0.destination == "roms/mame/neogeo.zip" }
        #expect(partialBios?.notes == [.arcadeBios, .partialBios])
        #expect(partialPlan.items.contains { $0.destination == "roms/mame/mslug.zip" })
        #expect(!partialPlan.skippedSets.contains("mslug"))
        // Périphérique QSound pour sfa3.
        let qsnd = items["roms/mame/qsnd.zip"]!
        #expect(qsnd.notes == [.arcadeDevice] && qsnd.members.map(\.name) == ["dl-1425.bin"])
        // Disque dans le dossier du set ; samples sous bios/mame/samples.
        let disk = items["roms/mame/area51/area51.chd"]!
        #expect(disk.action == .copy && disk.notes == [.arcadeDisk] && disk.sourcePath == "/src/area51/area51.chd")
        let samples = items["bios/mame/samples/zaxxon.zip"]!
        #expect(samples.action == .copy && samples.notes == [.arcadeSamples])
        #expect(plan.gameCount == 5)
        // Déterminisme (NF-16).
        #expect(makePlan(roms: roms) == plan)
    }

    @Test("F-18 split et merged")
    func splitAndMerged() {
        // Split, seul le clone retenu : archive du clone sans roms communes, parent exporté pour lui.
        let split = makePlan(roms: roms, layout: .split, include: ["mslugx"])
        let splitItems = Dictionary(uniqueKeysWithValues: split.items.map { ($0.destination, $0) })
        #expect(splitItems["roms/mame/mslugx.zip"]?.members.map(\.name) == ["250-p1.p1"])
        #expect(splitItems["roms/mame/mslug.zip"]?.notes == [.parentForClone])
        #expect(splitItems["roms/mame/mslug.zip"]?.members.map(\.name) == ["201-p1.p1", "201-s1.s1"])
        #expect(splitItems["roms/mame/neogeo.zip"] != nil)
        #expect(split.items.count == 3)

        // Merged : le clone rejoint l'archive du parent.
        let merged = makePlan(roms: roms, layout: .merged, include: ["mslug", "mslugx"])
        let mergedItems = Dictionary(uniqueKeysWithValues: merged.items.map { ($0.destination, $0) })
        #expect(mergedItems["roms/mame/mslugx.zip"] == nil)
        #expect(mergedItems["roms/mame/mslug.zip"]?.members.map(\.name) == ["201-p1.p1", "201-s1.s1", "250-p1.p1"])
        #expect(mergedItems["roms/mame/mslug.zip"]?.size == 12)
    }

    @Test("F-18 sets complets uniquement : set incomplet ou périphérique manquant écarté, sinon exporté avec remarque")
    func completeSetsOnly() {
        let partial = roms.filter { $0.relativePath != "qsnd.zip" && $0.entryName != "201-s1.s1" }
        let strict = makePlan(roms: partial)
        #expect(strict.skippedSets == ["mslug", "mslugx", "sfa3"])
        #expect(!strict.items.contains { $0.destination == "roms/mame/sfa3.zip" })
        #expect(!strict.items.contains { $0.destination == "roms/mame/mslugx.zip" })
        let lenient = makePlan(roms: partial, completeOnly: false)
        #expect(lenient.skippedSets.isEmpty)
        let sfa3 = lenient.items.first { $0.destination == "roms/mame/sfa3.zip" }
        #expect(sfa3?.notes == [.incompleteSet])
        let mslugx = lenient.items.first { $0.destination == "roms/mame/mslugx.zip" }
        #expect(mslugx?.members.map(\.name) == ["250-p1.p1"] && mslugx?.notes == [.incompleteSet])
    }

    @Test("Dossiers par cœur et profil ; DAT illisible")
    func folders() {
        #expect(FrontendProfile.retrobat.arcadeSystemFolder(for: .mame) == "mame")
        #expect(FrontendProfile.retrobat.arcadeSystemFolder(for: .mame2003Plus) == "mame")
        #expect(FrontendProfile.esde.arcadeSystemFolder(for: .fbneo) == "fbneo")
        #expect(FrontendProfile.none.arcadeSystemFolder(for: .fbneo) == nil)
        #expect(FrontendProfile.arcadeCoreFolder(for: .mame2003Plus) == "mame2003-plus")
        let flat = makePlan(roms: roms, include: ["zaxxon"], profile: .none)
        #expect(flat.items.map(\.destination) == ["bios/mame/samples/zaxxon.zip", "zaxxon.zip"])
        let report = AnalysisReport.make(projectID: projectID, scan: ScanResult(level: .quick, roms: roms), dat: S.dat, datID: UUID())
        let noDat = CopyPlanner.plan(report: report, entries: [], selection: SelectionResult(decisions: [], includedCount: 0, includedSize: 0, includedRomCount: 0), settings: OutputSettings(targetPath: "/cible"), datName: "MAME", environment: PlanningEnvironment(sourceSize: { _ in nil }, destinationSize: { _ in nil }))
        #expect(noDat?.warnings == [.datUnavailable])
    }

    @Test("Réglages arcade de sortie enregistrés ; anciens projets sans réglages")
    func settingsRoundTrip() throws {
        let settings = OutputSettings(targetPath: "/c", arcade: ArcadeOutputSettings(layout: .split, completeSetsOnly: false))
        let decoded = try JSONCoding.decoder.decode(OutputSettings.self, from: JSONCoding.encoder.encode(settings))
        #expect(decoded == settings)
        let old = try JSONCoding.decoder.decode(OutputSettings.self, from: Data("{\"targetPath\":\"/c\"}".utf8))
        #expect(old.arcade == ArcadeOutputSettings())
    }
}

@Suite("Sortie arcade (5c) : consolidation réelle")
struct ArcadeConsolidationTests {
    /// Un petit jeu d'essai sur disque : BIOS, parent, clone en split, samples ; DAT écrit d'après les contenus.
    @Test("Reconstruction non-merged vérifiée, BIOS et samples copiés, lisible par unzip")
    func rebuildNonMerged() async throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let bios1 = TestFixtures.bytes(count: 3000, seed: 1), bios2 = TestFixtures.bytes(count: 2000, seed: 2)
        let p1 = TestFixtures.bytes(count: 5000, seed: 3), s1 = TestFixtures.bytes(count: 1500, seed: 4)
        let x1 = TestFixtures.bytes(count: 4000, seed: 5)
        let wav = TestFixtures.bytes(count: 800, seed: 6)
        try TestFixtures.makeZip(at: source.appendingPathComponent("neogeo.zip"), files: ["sp-s2.sp1": bios1, "sfix.sfix": bios2])
        try TestFixtures.makeZip(at: source.appendingPathComponent("mslug.zip"), files: ["201-p1.p1": p1, "201-s1.s1": s1])
        try TestFixtures.makeZip(at: source.appendingPathComponent("mslugx.zip"), files: ["250-p1.p1": x1])
        try TestFixtures.makeZip(at: source.appendingPathComponent("mslug.zip"), files: ["201-p1.p1": p1, "201-s1.s1": s1])
        try TestFixtures.makeZip(at: source.appendingPathComponent("zaxxon.zip"), files: ["03.wav": wav])
        func rom(_ name: String, _ data: Data, merge: String? = nil, bios: String? = nil) -> String {
            let h = StreamingHasher.hashes(of: data)
            let mergeAttr = merge.map { " merge=\"\($0)\"" } ?? ""
            let biosAttr = bios.map { " bios=\"\($0)\"" } ?? ""
            return "<rom name=\"\(name)\"\(mergeAttr)\(biosAttr) size=\"\(data.count)\" crc=\"\(h.crc32Hex)\" sha1=\"\(h.sha1!)\"/>"
        }
        let xml = """
        <?xml version="1.0"?>
        <mame build="0.261 (mame0261)">
        <machine name="neogeo" isbios="yes" runnable="no"><description>Neo-Geo MVS</description><year>1990</year><manufacturer>SNK</manufacturer>
        \(rom("sp-s2.sp1", bios1, bios: "euro"))\(rom("sfix.sfix", bios2))</machine>
        <machine name="mslug" romof="neogeo"><description>Metal Slug</description><year>1996</year><manufacturer>Nazca</manufacturer>
        \(rom("201-p1.p1", p1))\(rom("201-s1.s1", s1))\(rom("sp-s2.sp1", bios1, merge: "sp-s2.sp1", bios: "euro"))\(rom("sfix.sfix", bios2, merge: "sfix.sfix"))
        <input players="2"><control type="joy" buttons="4"/></input></machine>
        <machine name="mslugx" cloneof="mslug" romof="mslug"><description>Metal Slug X</description><year>1999</year><manufacturer>SNK</manufacturer>
        \(rom("250-p1.p1", x1))\(rom("201-s1.s1", s1, merge: "201-s1.s1"))\(rom("sp-s2.sp1", bios1, merge: "sp-s2.sp1", bios: "euro"))\(rom("sfix.sfix", bios2, merge: "sfix.sfix"))</machine>
        <machine name="zaxxon" sampleof="zaxxon"><description>Zaxxon</description><year>1982</year><manufacturer>Sega</manufacturer>
        <rom name="zaxxon3.u27" size="4" crc="abab0001"/><sample name="03.wav"/></machine>
        </mame>
        """
        let dat = try DatParser.parse(Data(xml.utf8))

        // Analyse réelle des archives (rapide : CRC du répertoire central).
        let sourceID = UUID()
        let scanner = SourceScanner(maxConcurrency: 2)
        let scan = await scanner.scan(sources: [ScanSource(id: sourceID, url: source, isBios: false)], level: .quick, cache: HashCache()) { _ in }
        let projectID = UUID()
        let report = AnalysisReport.make(projectID: projectID, scan: scan, dat: dat, datID: UUID())
        #expect(report.arcade?.summary.layout == .split)
        let entries = GameCatalog.build(report: report, dat: dat)
        var selection = SelectionSettings()
        selection.oneGame.enabled = false
        let result = SelectionEngine.compute(entries: entries, settings: selection)
        #expect(result.decisions.filter(\.included).map(\.name) == ["mslug", "mslugx"]) // zaxxon incomplet (rom absente)
        let output = OutputSettings(targetPath: target.path, profile: .retrobat)
        let plan = try #require(CopyPlanner.plan(report: report, entries: entries, selection: result, settings: output, datName: "MAME", environment: .fileSystem, dat: dat))
        #expect(plan.items.map(\.destination) == ["roms/mame/mslug.zip", "roms/mame/mslugx.zip", "roms/mame/neogeo.zip"])

        let store = ConsolidationStore(directory: root.appendingPathComponent("Consolidations", isDirectory: true))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, environment: .fileSystem)
        let done = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { try? store.save($0) }, progress: { _ in }, isCancelled: { false })
        #expect(done.failedCount == 0, "\(done.records.compactMap { $0.error })")
        #expect(done.doneCount == 3)

        // Le clone est autonome : ses roms et celle du parent, relues et identiques ; archive TorrentZip.
        let clone = target.appendingPathComponent("roms/mame/mslugx.zip")
        #expect(TorrentZipWriter.isTorrentZipped(clone))
        let zip = try ZipArchive(url: clone)
        #expect(zip.fileEntries.map(\.name).sorted() == ["201-s1.s1", "250-p1.p1"])
        for (name, expected) in [("201-s1.s1", s1), ("250-p1.p1", x1)] {
            let entry = try #require(zip.entries.first { $0.name == name })
            var read = Data()
            try zip.read(entry) { read.append(contentsOf: $0) }
            #expect(read == expected)
        }
        let bios = try ZipArchive(url: target.appendingPathComponent("roms/mame/neogeo.zip"))
        #expect(bios.fileEntries.map(\.name).sorted() == ["sfix.sfix", "sp-s2.sp1"])
        #expect(try TestFixtures.run("/usr/bin/unzip", ["-t", clone.path], in: root).contains("No errors detected"))
        // Les sources sont intactes (NF-01).
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: source.path)) == ["neogeo.zip", "mslug.zip", "mslugx.zip", "zaxxon.zip"])
    }
}

