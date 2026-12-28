import Foundation
import Testing
@testable import RomCore

@Suite("Contrôle des BIOS (F-08)")
struct BiosTests {
    @Test("Table : systèmes retrouvés d'après le nom du DAT")
    func catalog() {
        #expect(BiosCatalog.system(forDatName: "Sony - PlayStation") == "Sony - PlayStation")
        #expect(BiosCatalog.system(forDatName: "Sony - PlayStation - Datfile (10853)") == "Sony - PlayStation")
        // Une autre console, pas une précision du nom (audit, I10).
        #expect(BiosCatalog.system(forDatName: "Sony - PlayStation 2") != "Sony - PlayStation")
        #expect(BiosCatalog.system(forDatName: "Sony - PlayStation Portable") != "Sony - PlayStation")
        #expect(BiosCatalog.system(forDatName: "Sega - Saturn") == "Sega - Saturn")
        #expect(BiosCatalog.system(forDatName: "Nintendo - Game Boy Color") == "Nintendo - Game Boy Color")
        #expect(BiosCatalog.system(forDatName: "Nintendo - Game Boy Advance (Parent-Clone)") == "Nintendo - Game Boy Advance")
        #expect(BiosCatalog.system(forDatName: "Nintendo - Nintendo Entertainment System (Headered)") == nil)
        #expect(BiosCatalog.entries(forSystem: "Sega - Dreamcast").count == 2)
        #expect(Set(BiosCatalog.entries.map(\.id)).count == BiosCatalog.entries.count)
        #expect(BiosCatalog.entries.allSatisfy { $0.md5 == nil || $0.md5!.count == 32 })
    }

    private func rom(_ name: String, md5: String?, source: UUID = UUID(), bios: Bool = false) -> ScannedRom {
        var rom = ScannedRom(sourceID: source, containerPath: "/bios/" + name, relativePath: name, container: .file, level: md5 == nil ? .quick : .full, hashes: RomHashes(size: 512 * 1024, crc32: 1, md5: md5, sha1: nil))
        rom.fromBiosFolder = bios ? true : nil
        return rom
    }

    @Test("Présent par empreinte même mal nommé, invalide par nom, manquant, non vérifié")
    func states() {
        let entries = BiosCatalog.entries(forSystem: "Sega - Dreamcast") + [BiosEntry(system: "Sega - Dreamcast", fileName: "optionnel.bin", description: "test", md5: nil, required: false)]
        let roms = [
            rom("boot_renomme.bin", md5: "e10c53c2f8b90bab96ead2d368858623", bios: true),
            rom("DC_FLASH.BIN", md5: "00000000000000000000000000000000", bios: true),
            rom("optionnel.bin", md5: nil),
        ]
        let statuses = BiosChecker.check(entries: entries, roms: roms)
        #expect(statuses.map(\.state) == [.present, .invalid, .presentUnverified])
        #expect(statuses[0].foundPath == "/bios/boot_renomme.bin")
        let missing = BiosChecker.check(entries: entries, roms: [])
        #expect(missing.allSatisfy { $0.state == .missing })
    }

    @Test("Dossier BIOS : haché en complet même en analyse rapide, exclu de la comparaison au DAT, BIOS dans le rapport")
    func scanWithBiosFolder() async throws {
        let roms = try TestFixtures.makeTempDirectory()
        let bios = try TestFixtures.makeTempDirectory()
        try TestFixtures.bytes(count: 1_000, seed: 1).write(to: roms.appendingPathComponent("jeu.bin"))
        let bootData = TestFixtures.bytes(count: 2_000, seed: 2)
        try bootData.write(to: bios.appendingPathComponent("dc_boot.bin"))
        let sources = [ScanSource(id: UUID(), url: roms), ScanSource(id: UUID(), url: bios, isBios: true)]
        let scan = await SourceScanner().scan(sources: sources, level: .quick, cache: HashCache()) { _ in }
        let boot = scan.roms.first { $0.displayName == "dc_boot.bin" }
        #expect(boot?.isBios == true)
        #expect(boot?.hashes.md5 == StreamingHasher.hashes(of: bootData).md5)
        #expect(scan.roms.first { $0.displayName == "jeu.bin" }?.hashes.md5 == nil)

        let games = "\t<game name=\"Jeu\"><description>Jeu</description><rom name=\"jeu.bin\" size=\"1000\" crc=\"00000000\"/></game>\n"
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: "Sega - Dreamcast", games: games).utf8))
        let report = AnalysisReport.make(projectID: UUID(), scan: scan, dat: dat, datID: UUID())
        #expect(report.roms.count == 1, "le BIOS n'est pas comparé au DAT")
        #expect(report.bios?.count == 2)
        #expect(report.bios?.first { $0.entry.fileName == "dc_boot.bin" }?.state == .invalid)
        #expect(report.bios?.first { $0.entry.fileName == "dc_flash.bin" }?.state == .missing)
    }

    @Test("Un projet enregistré sans dossier BIOS se recharge")
    func projectDecoding() throws {
        let repository = ProjectRepository(directory: try TestFixtures.makeTempDirectory())
        var project = Project(name: "PS1")
        try repository.save(project)
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: repository.fileURL(for: project.id))) as! [String: Any]
        json.removeValue(forKey: "biosFolders")
        try JSONSerialization.data(withJSONObject: json).write(to: repository.fileURL(for: project.id))
        let loaded = try repository.load(id: project.id)
        #expect(loaded.biosFolders.isEmpty)
        project.addBiosFolder(SourceFolder(path: "/bios"))
        let addedAgain = project.addBiosFolder(SourceFolder(path: "/bios/"))
        #expect(!addedAgain)
        #expect(project.biosFolders.count == 1)
    }
}
