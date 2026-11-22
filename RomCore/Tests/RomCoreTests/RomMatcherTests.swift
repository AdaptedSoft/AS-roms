import Foundation
import Testing
@testable import RomCore

@Suite("Correspondance roms / DAT")
struct RomMatcherTests {
    let sourceA = UUID()
    let sourceB = UUID()

    /// DAT : Alpha (Europe) sha1 de « abc », Alpha (USA) sha1 vide, Beta (Proto) deux roms sans sha1 (crc seulement).
    var dat: DatFile { try! DatParser.parse(Data(SampleDat.logiqx().utf8)) }

    private func rom(_ name: String, in container: String, source: UUID, hashes: RomHashes, container kind: ContainerKind = .file, headerless: RomHashes? = nil, header: RomHeaderKind? = nil) -> ScannedRom {
        ScannedRom(sourceID: source, containerPath: "/src/" + container, relativePath: container, entryName: kind.isArchive ? name : nil, container: kind, level: .full, hashes: hashes, header: header, headerlessHashes: headerless)
    }

    let abc = StreamingHasher.hashes(of: Data("abc".utf8))
    let empty = StreamingHasher.hashes(of: Data())

    @Test("Conforme, mal nommée, inconnue, manquante")
    func statuses() {
        let roms = [
            rom("Jeu Alpha (Europe).nes", in: "Jeu Alpha (Europe).nes", source: sourceA, hashes: RomHashes(size: 40_976, crc32: abc.crc32, md5: abc.md5, sha1: abc.sha1)),
            rom("jeu1.sfc", in: "jeu1.sfc", source: sourceA, hashes: RomHashes(size: 40_976, crc32: empty.crc32, md5: empty.md5, sha1: empty.sha1)),
            rom("truc.bin", in: "truc.bin", source: sourceA, hashes: StreamingHasher.hashes(of: Data("autre".utf8))),
        ]
        let result = RomMatcher.match(roms: roms, against: dat)
        #expect(result.roms.map(\.status) == [.matched, .misnamed, .unknown])
        #expect(result.roms[1].gameName == "Jeu Alpha (USA)")
        #expect(result.roms[1].datRomName == "Jeu Alpha (USA).nes")
        #expect(result.summary.matched == 1)
        #expect(result.summary.misnamed == 1)
        #expect(result.summary.unknown == 1)
        #expect(result.summary.gamesTotal == 3)
        #expect(result.summary.gamesComplete == 2)
        #expect(result.summary.gamesMissing == 1)
        #expect(result.missing.map(\.romName) == ["Jeu Beta (Japan) (Proto).nes", "Jeu Beta (Japan) (Proto).bin"])
        #expect(result.summary.duplicates == 0)
    }

    @Test("Correspondance par CRC + taille en analyse rapide, jeu partiel")
    func quickCrcAndPartial() {
        let roms = [
            rom("x.bin", in: "x.bin", source: sourceA, hashes: RomHashes(size: 12, crc32: 0x1111_2222)),
            rom("y.bin", in: "y.bin", source: sourceA, hashes: RomHashes(size: 13, crc32: 0x1111_2222)), // mauvaise taille
        ]
        let result = RomMatcher.match(roms: roms, against: dat)
        #expect(result.roms[0].status == .misnamed)
        #expect(result.roms[0].datRomName == "Jeu Beta (Japan) (Proto).bin")
        #expect(result.roms[1].status == .unknown)
        #expect(result.summary.gamesPartial == 1)
        #expect(result.missing.map(\.romName) == ["Jeu Alpha (Europe).nes", "Jeu Alpha (USA).nes", "Jeu Beta (Japan) (Proto).nes"])
    }

    @Test("Une archive nommée comme le jeu est conforme ; les doublons sont comptés entre sources")
    func archivesAndDuplicates() {
        let hashes = RomHashes(size: 40_976, crc32: abc.crc32, md5: abc.md5, sha1: abc.sha1)
        let roms = [
            rom("alpha.nes", in: "Jeu Alpha (Europe).zip", source: sourceA, hashes: hashes, container: .zip),
            rom("Jeu Alpha (Europe).nes", in: "pack.zip", source: sourceB, hashes: hashes, container: .zip),
            rom("renommee.nes", in: "divers.7z", source: sourceB, hashes: hashes, container: .sevenZip),
        ]
        let result = RomMatcher.match(roms: roms, against: dat)
        #expect(result.roms.map(\.status) == [.matched, .matched, .misnamed])
        #expect(result.roms.allSatisfy { $0.copies == 3 })
        #expect(result.summary.duplicates == 2)
        #expect(result.summary.gamesComplete == 1)
    }

    @Test("Une rom avec en-tête iNES est reconnue par son empreinte sans en-tête (F-29)")
    func headerless() {
        let full = StreamingHasher.hashes(of: Data("NES\u{1A}".utf8) + Data(repeating: 0, count: 12) + Data("abc".utf8))
        let roms = [
            rom("Jeu Alpha (Europe).nes", in: "Jeu Alpha (Europe).nes", source: sourceA, hashes: full, headerless: RomHashes(size: 40_976, crc32: abc.crc32, md5: abc.md5, sha1: abc.sha1), header: .ines),
        ]
        let result = RomMatcher.match(roms: roms, against: dat)
        #expect(result.roms[0].status == .matched)
        #expect(result.roms[0].matchedWithoutHeader)
    }

    @Test("Sans DAT, tout est inconnu")
    func noDat() {
        let result = RomMatcher.match(roms: [rom("a.bin", in: "a.bin", source: sourceA, hashes: abc)], against: nil)
        #expect(result.roms[0].status == .unknown)
        #expect(result.missing.isEmpty)
        #expect(result.summary.unknown == 1)
    }

    @Test("Deux comparaisons identiques donnent le même résultat (NF-16)")
    func deterministic() {
        let roms = [
            rom("a.nes", in: "a.nes", source: sourceA, hashes: RomHashes(size: 40_976, crc32: abc.crc32, md5: abc.md5, sha1: abc.sha1)),
            rom("b.bin", in: "b.bin", source: sourceB, hashes: RomHashes(size: 12, crc32: 0x1111_2222)),
        ]
        #expect(RomMatcher.match(roms: roms, against: dat) == RomMatcher.match(roms: roms, against: dat))
    }
}

@Suite("Rapport d'analyse et export CSV")
struct AnalysisReportTests {
    @Test("Enregistrer puis recharger un rapport")
    func persistence() throws {
        let store = AnalysisStore(directory: try TestFixtures.makeTempDirectory().appendingPathComponent("Analyses"))
        let projectID = UUID()
        let scan = ScanResult(level: .quick, roms: [], issues: [ScanIssue(containerPath: "/x.zip", message: "cassé")], filesScanned: 1, cacheHits: 0, duration: 0.5)
        let dat = try DatParser.parse(Data(SampleDat.logiqx().utf8))
        let report = AnalysisReport.make(projectID: projectID, scan: scan, dat: dat, datID: UUID())
        #expect(store.load(projectID: projectID) == nil)
        try store.save(report)
        let loaded = store.load(projectID: projectID)
        #expect(loaded == report)
        #expect(loaded?.summary.missing == 4)
        #expect(loaded?.issues.count == 1)
        #expect(loaded?.datName == "Nintendo - Test System (Parent-Clone)")
    }

    @Test("CSV : échappement et contenu")
    func csv() throws {
        #expect(CsvExport.escape("simple") == "simple")
        #expect(CsvExport.escape("a,b") == "\"a,b\"")
        #expect(CsvExport.escape("dit \"oui\"") == "\"dit \"\"oui\"\"\"")
        let source = UUID()
        let rom = ScannedRom(sourceID: source, containerPath: "/src/Jeu, Le (Europe).zip", relativePath: "Jeu, Le (Europe).zip", entryName: "Jeu, Le (Europe).nes", container: .zip, level: .quick, hashes: RomHashes(size: 10, crc32: 0xABCD))
        let scan = ScanResult(level: .quick, roms: [rom])
        let report = AnalysisReport.make(projectID: UUID(), scan: scan, dat: nil, datID: nil)
        let csv = CsvExport.fullReport(report, headers: ["statut", "jeu", "rom", "fichier", "entrée", "source", "taille", "crc", "md5", "sha1", "en-tête", "exemplaires", "jeu disque"], sourceName: { _ in "nes" }, statusLabel: { $0.rawValue })
        let lines = csv.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("\u{FEFF}statut,jeu"))
        #expect(lines[1] == "unknown,,,\"Jeu, Le (Europe).zip\",\"Jeu, Le (Europe).nes\",nes,10,0000abcd,,,,1,")
        let unknown = CsvExport.unknownReport(report, headers: ["f", "e", "s", "t", "c", "h"], sourceName: { _ in "nes" })
        #expect(unknown.split(separator: "\n").count == 2)
    }
}
