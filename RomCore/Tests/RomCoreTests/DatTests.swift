import Foundation
import Testing
@testable import RomCore

/// DAT d'essai écrit à la main (aucun DAT officiel dans le dépôt).
enum SampleDat {
    static func logiqx(name: String = "Nintendo - Test System (Parent-Clone)", version: String = "20241105-120000", games: String = defaultGames) -> String {
        """
        <?xml version="1.0"?>
        <!DOCTYPE datafile PUBLIC "-//Logiqx//DTD ROM Management Datafile//EN" "http://www.logiqx.com/Dats/datafile.dtd">
        <datafile>
        \t<header>
        \t\t<name>\(name)</name>
        \t\t<description>Test System</description>
        \t\t<version>\(version)</version>
        \t\t<date>20241105-120000</date>
        \t\t<author>No-Intro</author>
        \t\t<homepage>No-Intro</homepage>
        \t\t<url>https://www.no-intro.org</url>
        \t\t<clrmamepro header="No-Intro_NES.xml"/>
        \t</header>
        \(games)
        </datafile>
        """
    }

    static let defaultGames = """
    \t<game name="Jeu Alpha (Europe)">
    \t\t<description>Jeu Alpha (Europe)</description>
    \t\t<release name="Jeu Alpha (Europe)" region="EUR"/>
    \t\t<rom name="Jeu Alpha (Europe).nes" size="40976" crc="1A2B3C4D" md5="900150983CD24FB0D6963F7D28E17F72" sha1="A9993E364706816ABA3E25717850C26C9CD0D89D" status="verified"/>
    \t</game>
    \t<game name="Jeu Alpha (USA)" cloneof="Jeu Alpha (Europe)">
    \t\t<description>Jeu Alpha (USA)</description>
    \t\t<release name="Jeu Alpha (USA)" region="USA"/>
    \t\t<rom name="Jeu Alpha (USA).nes" size="40976" crc="deadbeef" md5="d41d8cd98f00b204e9800998ecf8427e" sha1="da39a3ee5e6b4b0d3255bfef95601890afd80709"/>
    \t</game>
    \t<game name="Jeu Beta (Japan) (Proto)">
    \t\t<description>Jeu Beta (Japan) (Proto)</description>
    \t\t<category>Preproduction</category>
    \t\t<rom name="Jeu Beta (Japan) (Proto).nes" size="131088" crc="0000ffff" status="baddump"/>
    \t\t<rom name="Jeu Beta (Japan) (Proto).bin" size="12" crc="11112222"/>
    \t</game>
    """
}

@Suite("Lecture des DAT")
struct DatParserTests {
    @Test("En-tête, jeux, clones, sorties et roms")
    func parseLogiqx() throws {
        let dat = try DatParser.parse(Data(SampleDat.logiqx().utf8))
        #expect(dat.rootElement == "datafile")
        #expect(dat.header.name == "Nintendo - Test System (Parent-Clone)")
        #expect(dat.header.version == "20241105-120000")
        #expect(dat.header.headerSkipper == "No-Intro_NES.xml")
        #expect(dat.source == .noIntro)
        #expect(dat.games.count == 3)
        #expect(dat.hasParentClone)
        #expect(dat.romCount == 4)

        let alpha = dat.games[0]
        #expect(alpha.releases == [DatRelease(name: "Jeu Alpha (Europe)", region: "EUR")])
        #expect(alpha.roms[0].crc32 == "1a2b3c4d")
        #expect(alpha.roms[0].sha1 == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(alpha.roms[0].size == 40_976)
        #expect(alpha.roms[0].status == .verified)

        let usa = dat.games[1]
        #expect(usa.cloneOf == "Jeu Alpha (Europe)")
        #expect(usa.isClone)

        let beta = dat.games[2]
        #expect(beta.category == "Preproduction")
        #expect(beta.roms[0].status == .baddump)
        #expect(beta.roms[1].sha1 == nil)
    }

    @Test("Lecture de l'en-tête seul, même sur des données tronquées")
    func headerOnly() throws {
        let full = Data(SampleDat.logiqx().utf8)
        let header = try DatParser.parseHeader(full)
        #expect(header.header.name == "Nintendo - Test System (Parent-Clone)")
        #expect(header.games.isEmpty)
        let truncated = full.prefix(full.count - 200)
        let partial = try DatParser.parseHeader(truncated)
        #expect(partial.header.version == "20241105-120000")
    }

    @Test("Format MAME -listxml : racine <mame> et <machine>")
    func mameFormat() throws {
        let xml = """
        <?xml version="1.0"?>
        <mame build="0.261">
        \t<machine name="neogeo" isbios="yes"><description>Neo-Geo</description><year>1990</year><manufacturer>SNK</manufacturer>
        \t\t<rom name="sp-s2.sp1" size="131072" crc="9036d879" sha1="4f0c6f3b5e1c0c5fbdb6d3c6ee3c1a94a2b1b3f8"/></machine>
        \t<machine name="mslug" cloneof="neogeo" romof="neogeo"><description>Metal Slug</description><year>1996</year>
        \t\t<rom name="201-p1.p1" size="2097152" crc="08d8daa5"/><disk name="cd" sha1="abcd"/></machine>
        </mame>
        """
        let dat = try DatParser.parse(Data(xml.utf8))
        #expect(dat.rootElement == "mame")
        #expect(dat.games.count == 2)
        #expect(dat.games[0].isBios)
        #expect(dat.games[0].manufacturer == "SNK")
        #expect(dat.games[1].romOf == "neogeo")
        #expect(dat.games[1].roms.count == 2)
        #expect(dat.games[1].roms[1].isDisk)
    }

    @Test("Un fichier qui n'est pas un DAT est refusé")
    func notADat() {
        #expect(throws: (any Error).self) { try DatParser.parse(Data("<html><body>non</body></html>".utf8)) }
        #expect(throws: (any Error).self) { try DatParser.parse(Data("pas du xml".utf8)) }
    }

    @Test("Détection de la source")
    func sourceDetection() {
        var header = DatHeader()
        header.url = "http://redump.org/"
        #expect(DatSource.detect(header: header) == .redump)
        header = DatHeader()
        header.name = "Commodore Amiga - Games - [ADF]"
        header.author = "TOSEC"
        #expect(DatSource.detect(header: header) == .tosec)
        header = DatHeader()
        header.name = "FBNeo - Arcade Games"
        #expect(DatSource.detect(header: header) == .fbneo)
        header = DatHeader()
        header.name = "MAME 2003-Plus"
        #expect(DatSource.detect(header: header) == .mame2003Plus)
        header = DatHeader()
        header.name = "Quelque chose"
        #expect(DatSource.detect(header: header) == .other)
    }

    @Test("Comparaison de versions")
    func versions() {
        #expect(DatVersion.isNewer("20241106-000000", than: "20241105-235959"))
        #expect(!DatVersion.isNewer("20241105-120000", than: "20241105-120000"))
        #expect(DatVersion.isNewer("2023-02-01", than: "2023-01-23"))
        #expect(DatVersion.isNewer("0.261", than: "0.99"))
        #expect(DatVersion.compare("1.2", "1.2") == .orderedSame)
    }
}

@Suite("Bibliothèque DAT")
struct DatLibraryTests {
    private func makeLibrary() throws -> DatLibrary {
        DatLibrary(directory: try TestFixtures.makeTempDirectory().appendingPathComponent("DAT"))
    }

    @Test("Import, index, rechargement et retrait")
    func importAndReload() throws {
        let library = try makeLibrary()
        #expect(library.records().isEmpty)
        let outcome = try library.importDat(data: Data(SampleDat.logiqx().utf8), originalFileName: "test.dat")
        guard case .added(let record) = outcome else { Issue.record("attendu : added"); return }
        #expect(record.gameCount == 3)
        #expect(record.romCount == 4)
        #expect(record.source == .noIntro)
        #expect(record.hasParentClone)
        #expect(record.originalFileName == "test.dat")
        #expect(library.records() == [record])
        let loaded = try library.load(record)
        #expect(loaded.games.count == 3)
        try library.remove(record)
        #expect(library.records().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: library.fileURL(for: record).path))
    }

    @Test("Un DAT de même nom est remplacé et sa version signalée")
    func replaceAndStatus() throws {
        let library = try makeLibrary()
        try library.importDat(data: Data(SampleDat.logiqx(version: "20240101-000000").utf8), originalFileName: "old.dat")
        var newer = DatHeader()
        newer.name = "Nintendo - Test System (Parent-Clone)"
        newer.version = "20241105-120000"
        guard case .newer = library.status(of: newer) else { Issue.record("attendu : newer"); return }
        var older = newer
        older.version = "20230101-000000"
        guard case .older = library.status(of: older) else { Issue.record("attendu : older"); return }
        var same = newer
        same.version = "20240101-000000"
        guard case .sameVersion = library.status(of: same) else { Issue.record("attendu : sameVersion"); return }
        var unknown = newer
        unknown.name = "Autre"
        #expect(library.status(of: unknown) == .new)

        let outcome = try library.importDat(data: Data(SampleDat.logiqx(version: "20241105-120000").utf8), originalFileName: "new.dat")
        guard case .replaced(let old, let new) = outcome else { Issue.record("attendu : replaced"); return }
        #expect(old.version == "20240101-000000")
        #expect(new.version == "20241105-120000")
        #expect(old.id == new.id)
        #expect(library.records().count == 1)
    }

    @Test("Inventaire d'un pack zip et import sélectif")
    func pack() throws {
        let library = try makeLibrary()
        let dir = try TestFixtures.makeTempDirectory()
        let packURL = dir.appendingPathComponent("pack.zip")
        try TestFixtures.makeZip(at: packURL, files: [
            "Nintendo - A.dat": Data(SampleDat.logiqx(name: "Nintendo - A").utf8),
            "Nintendo - B (Parent-Clone).dat": Data(SampleDat.logiqx(name: "Nintendo - B (Parent-Clone)").utf8),
            "lisez-moi.txt": Data("pas un dat".utf8),
            "casse.xml": Data("<datafile><header><name>Cassé".utf8),
        ])
        let entries = try DatLibrary.listPack(at: packURL)
        #expect(entries.map(\.entryName) == ["casse.xml", "Nintendo - A.dat", "Nintendo - B (Parent-Clone).dat"])
        #expect(entries[1].header?.name == "Nintendo - A")
        #expect(entries[0].error != nil)

        let results = try library.importFromPack(at: packURL, entryNames: ["Nintendo - A.dat", "absent.dat"])
        guard case .success(.added(let record)) = results["Nintendo - A.dat"] else { Issue.record("import attendu"); return }
        #expect(record.name == "Nintendo - A")
        guard case .failure = results["absent.dat"] else { Issue.record("échec attendu"); return }
        #expect(library.records().count == 1)
    }
}

@Suite("Redump")
struct RedumpTests {
    @Test("Le catalogue contient les systèmes du cahier des charges et des URL correctes")
    func catalog() {
        for slug in ["psx", "ps2", "ss", "dc"] {
            #expect(RedumpCatalog.systems.contains { $0.slug == slug })
        }
        let saturn = RedumpCatalog.system(named: "Sega - Saturn")
        #expect(saturn?.slug == "ss")
        #expect(RedumpCatalog.url(for: saturn!).absoluteString == "http://redump.org/datfile/ss/")
        #expect(Set(RedumpCatalog.systems.map(\.slug)).count == RedumpCatalog.systems.count)
    }

    @Test("Import d'un pack reçu en mémoire, fichier temporaire effacé")
    func importPackData() throws {
        let library = DatLibrary(directory: try TestFixtures.makeTempDirectory().appendingPathComponent("DAT"))
        let dir = try TestFixtures.makeTempDirectory()
        let zipURL = dir.appendingPathComponent("Sega - Saturn - Datfile.zip")
        try TestFixtures.makeZip(at: zipURL, files: ["Sega - Saturn - Datfile (1).dat": Data(SampleDat.logiqx(name: "Sega - Saturn", version: "2026-06-14 12-36-08").utf8)])
        let results = try library.importPack(data: try Data(contentsOf: zipURL), fileName: "Sega - Saturn - Datfile.zip")
        #expect(results.count == 1)
        guard case .success(.added(let record)) = results.values.first else { Issue.record("import attendu"); return }
        #expect(record.name == "Sega - Saturn")
        #expect(record.version == "2026-06-14 12-36-08")
        let tmp = library.directory.appendingPathComponent("tmp")
        #expect((try? FileManager.default.contentsOfDirectory(atPath: tmp.path))?.isEmpty ?? true)
    }
}

@Suite("Bibliothèque de DAT robuste (audit, I8 et I14)")
struct DatRobustnessTests {
    private func dat(_ version: String, name: String = "Essai") -> Data {
        Data("<?xml version=\"1.0\"?><datafile><header><name>\(name)</name><version>\(version)</version></header><game name=\"A\"><description>A</description><rom name=\"a\" size=\"1\" crc=\"1\"/></game></datafile>".utf8)
    }

    @Test("Un DAT coupé est annoncé incomplet, pas mal formé ; un DAT mal formé garde son message")
    func truncated() throws {
        let cut = dat("1").prefix(150)
        #expect(throws: DatParserError.truncated) { try DatParser.parse(Data(cut)) }
        let url = try TestFixtures.makeTempDirectory().appendingPathComponent("coupe.dat")
        try cut.write(to: url)
        #expect(throws: DatParserError.truncated) { try DatParser.parse(contentsOf: url) }
        #expect { try DatParser.parse(Data("<datafile><game></rom></game></datafile>".utf8)) } throws: { error in
            if case DatParserError.malformed = error { true } else { false }
        }
    }

    @Test("Index abîmé : la copie précédente sert, l'index abîmé est mis de côté ; DAT plus ancien refusé sans accord")
    func index() throws {
        let library = DatLibrary(directory: try TestFixtures.makeTempDirectory())
        try library.importDat(data: dat("2026-01-02"), originalFileName: "a.dat")
        try library.importDat(data: dat("1", name: "Autre"), originalFileName: "b.dat")
        let index = library.directory.appendingPathComponent("index.json")
        try Data("{ coupé".utf8).write(to: index)
        #expect(library.isIndexDamaged)
        #expect(library.records().map(\.name) == ["Essai"])
        try library.importDat(data: dat("1", name: "Autre"), originalFileName: "b.dat")
        #expect(!library.isIndexDamaged)
        #expect(library.records().map(\.name) == ["Autre", "Essai"])
        #expect(try String(contentsOf: library.directory.appendingPathComponent("index.illisible.json"), encoding: .utf8) == "{ coupé")

        #expect(throws: DatLibraryError.self) { try library.importDat(data: dat("2025-01-01"), originalFileName: "a.dat", allowOlder: false) }
        #expect(library.records().last?.version == "2026-01-02")
        try library.importDat(data: dat("2025-01-01"), originalFileName: "a.dat", allowOlder: true)
        #expect(library.records().last?.version == "2025-01-01")
    }
}
