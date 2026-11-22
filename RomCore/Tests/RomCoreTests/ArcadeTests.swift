import Foundation
import Testing
@testable import RomCore

/// DAT arcade d'essai écrit à la main : un BIOS, un parent, un clone, un périphérique avec rom,
/// un jeu à disque, un jeu avec samples. Empreintes inventées.
enum SampleArcadeDat {
    static let listxml = """
    <?xml version="1.0"?>
    <mame build="0.261 (mame0261)" debug="no" mameconfig="10">
    \t<machine name="neogeo" sourcefile="neogeo/neogeo.cpp" isbios="yes" runnable="no">
    \t\t<description>Neo-Geo MVS</description><year>1990</year><manufacturer>SNK</manufacturer>
    \t\t<biosset name="euro" description="Europe MVS (Ver. 2)" default="yes"/>
    \t\t<rom name="sp-s2.sp1" bios="euro" size="4" crc="aaaa0001" sha1="0000000000000000000000000000000000000001"/>
    \t\t<rom name="sfix.sfix" size="4" crc="aaaa0002" sha1="0000000000000000000000000000000000000002"/>
    \t\t<rom name="000-lo.lo" size="4" crc="aaaa0003" sha1="0000000000000000000000000000000000000003" status="nodump"/>
    \t</machine>
    \t<machine name="z80" sourcefile="cpu/z80.cpp" isdevice="yes" runnable="no"><description>Zilog Z80</description></machine>
    \t<machine name="qsnd" sourcefile="sound/qsound.cpp" isdevice="yes" runnable="no"><description>QSound</description>
    \t\t<rom name="dl-1425.bin" size="4" crc="bbbb0001" sha1="0000000000000000000000000000000000000011"/>
    \t</machine>
    \t<machine name="mslug" sourcefile="neogeo/neogeo.cpp" romof="neogeo">
    \t\t<description>Metal Slug - Super Vehicle-001</description><year>1996</year><manufacturer>Nazca</manufacturer>
    \t\t<rom name="201-p1.p1" size="4" crc="cccc0001" sha1="0000000000000000000000000000000000000021"/>
    \t\t<rom name="201-s1.s1" size="4" crc="cccc0002" sha1="0000000000000000000000000000000000000022"/>
    \t\t<rom name="sp-s2.sp1" merge="sp-s2.sp1" bios="euro" size="4" crc="aaaa0001" sha1="0000000000000000000000000000000000000001"/>
    \t\t<rom name="sfix.sfix" merge="sfix.sfix" size="4" crc="aaaa0002" sha1="0000000000000000000000000000000000000002"/>
    \t\t<device_ref name="z80"/>
    \t\t<display tag="screen" type="raster" rotate="0" width="320" height="224" refresh="59.185606"/>
    \t\t<input players="2" coins="2"><control type="joy" player="1" buttons="4" ways="8"/><control type="joy" player="2" buttons="4" ways="8"/></input>
    \t\t<driver status="good" emulation="good"/>
    \t</machine>
    \t<machine name="mslugx" sourcefile="neogeo/neogeo.cpp" cloneof="mslug" romof="mslug">
    \t\t<description>Metal Slug X</description><year>1999</year><manufacturer>SNK</manufacturer>
    \t\t<rom name="250-p1.p1" size="4" crc="dddd0001" sha1="0000000000000000000000000000000000000031"/>
    \t\t<rom name="201-s1.s1" merge="201-s1.s1" size="4" crc="cccc0002" sha1="0000000000000000000000000000000000000022"/>
    \t\t<rom name="sp-s2.sp1" merge="sp-s2.sp1" bios="euro" size="4" crc="aaaa0001" sha1="0000000000000000000000000000000000000001"/>
    \t\t<rom name="sfix.sfix" merge="sfix.sfix" size="4" crc="aaaa0002" sha1="0000000000000000000000000000000000000002"/>
    \t\t<display tag="screen" type="raster" rotate="270" width="224" height="320" refresh="60"/>
    \t\t<input players="1" coins="1"><control type="joy" player="1" buttons="2" ways="8"/></input>
    \t</machine>
    \t<machine name="sfa3" sourcefile="capcom/cps2.cpp">
    \t\t<description>Street Fighter Alpha 3</description><year>1998</year><manufacturer>Capcom</manufacturer>
    \t\t<rom name="sz3.03" size="4" crc="eeee0001" sha1="0000000000000000000000000000000000000041"/>
    \t\t<device_ref name="qsnd"/>
    \t</machine>
    \t<machine name="area51" sourcefile="jaguar.cpp">
    \t\t<description>Area 51</description><year>1995</year><manufacturer>Atari</manufacturer>
    \t\t<rom name="136105-0003c.3h" size="4" crc="ffff0001" sha1="0000000000000000000000000000000000000051"/>
    \t\t<disk name="area51" sha1="1111111111111111111111111111111111111111" region="disk"/>
    \t</machine>
    \t<machine name="zaxxon" sourcefile="sega/zaxxon.cpp" sampleof="zaxxon">
    \t\t<description>Zaxxon</description><year>1982</year><manufacturer>Sega</manufacturer>
    \t\t<rom name="zaxxon3.u27" size="4" crc="abab0001" sha1="0000000000000000000000000000000000000061"/>
    \t\t<sample name="03.wav"/><sample name="04.wav"/>
    \t\t<display tag="screen" type="raster" rotate="90" width="256" height="224" refresh="60"/>
    \t\t<input players="2" coins="2"><control type="joy" player="1" buttons="1" ways="8"/></input>
    \t\t<driver status="imperfect" emulation="imperfect"/>
    \t</machine>
    \t<machine name="pinball1" sourcefile="pinball/x.cpp" ismechanical="yes"><description>Un flipper</description>
    \t\t<rom name="pb.bin" size="4" crc="acac0001"/>
    \t</machine>
    </mame>
    """

    static var dat: DatFile { try! DatParser.parse(Data(listxml.utf8)) }

    static let sourceID = UUID()

    /// Rom trouvée dans une archive, par CRC et taille (analyse rapide).
    static func zipRom(_ archive: String, _ entry: String, crc: String, size: Int64 = 4, sha1: String? = nil, container: ContainerKind = .zip) -> ScannedRom {
        ScannedRom(sourceID: sourceID, containerPath: "/src/" + archive, relativePath: archive, entryName: container.isArchive ? entry : nil, container: container, level: .quick, hashes: RomHashes(size: size, crc32: UInt32(crc, radix: 16)!, sha1: sha1))
    }

    static func chd(_ file: String, sha1: String) -> ScannedRom {
        var rom = ScannedRom(sourceID: sourceID, containerPath: "/src/" + file, relativePath: file, entryName: "track01.bin", container: .chd, level: .quick, hashes: RomHashes(size: 2352, crc32: 1))
        rom.containerSHA1 = sha1
        return rom
    }
}

@Suite("DAT arcade : lecture étendue")
struct ArcadeDatParsingTests {
    @Test("Version MAME, BIOS, périphériques, merge, samples, écran, commandes, pilote")
    func parseListxml() throws {
        let dat = SampleArcadeDat.dat
        #expect(dat.header.name == "MAME")
        #expect(dat.header.version == "0.261")
        #expect(dat.source == .mame)
        #expect(dat.isArcade)
        let games = dat.gamesByName()
        let neogeo = try #require(games["neogeo"])
        #expect(neogeo.isBios && !neogeo.runnable && !neogeo.isPlayable)
        #expect(neogeo.roms[0].bios == "euro")
        #expect(neogeo.requiredRoms.count == 2) // la rom nodump n'est pas exigée
        let z80 = try #require(games["z80"])
        #expect(z80.isDevice && z80.requiredRoms.isEmpty)
        let mslug = try #require(games["mslug"])
        #expect(mslug.isPlayable)
        #expect(mslug.romOf == "neogeo")
        #expect(mslug.roms[2].merge == "sp-s2.sp1")
        #expect(mslug.roms[2].isMerged && !mslug.roms[0].isMerged)
        #expect(mslug.deviceRefs == ["z80"])
        #expect(mslug.players == 2)
        #expect(mslug.buttons == 4)
        #expect(mslug.orientation == .horizontal)
        #expect(mslug.driverStatus == "good")
        #expect(mslug.sourceFile == "neogeo/neogeo.cpp")
        let mslugx = try #require(games["mslugx"])
        #expect(mslugx.cloneOf == "mslug")
        #expect(mslugx.orientation == .vertical)
        #expect(mslugx.buttons == 2)
        let zaxxon = try #require(games["zaxxon"])
        #expect(zaxxon.sampleOf == "zaxxon")
        #expect(zaxxon.samples == ["03.wav", "04.wav"])
        #expect(zaxxon.orientation == .vertical)
        #expect(zaxxon.driverStatus == "imperfect")
        let pinball = try #require(games["pinball1"])
        #expect(pinball.isMechanical && !pinball.isPlayable)
    }

    @Test("Format MAME 2003-Plus : <game> sans en-tête, runnable=no, video orientation, input buttons")
    func parseOldListxml() throws {
        let xml = """
        <?xml version="1.0"?>
        <!DOCTYPE mame [
        <!ELEMENT mame (game+)>
        <!ELEMENT game (description, year?, manufacturer, rom*, video?, input?, driver?)>
        <!ATTLIST game name CDATA #REQUIRED>
        <!ATTLIST game runnable (yes|no) "yes">
        <!ATTLIST game cloneof CDATA #IMPLIED>
        <!ATTLIST game romof CDATA #IMPLIED>
        <!ATTLIST game sampleof CDATA #IMPLIED>
        <!ATTLIST game sourcefile CDATA #IMPLIED>
        <!ELEMENT description (#PCDATA)>
        <!ELEMENT year (#PCDATA)>
        <!ELEMENT manufacturer (#PCDATA)>
        <!ELEMENT rom EMPTY>
        <!ATTLIST rom name CDATA #REQUIRED>
        <!ATTLIST rom size CDATA #REQUIRED>
        <!ATTLIST rom crc CDATA #IMPLIED>
        <!ATTLIST rom sha1 CDATA #IMPLIED>
        <!ATTLIST rom merge CDATA #IMPLIED>
        <!ATTLIST rom bios CDATA #IMPLIED>
        <!ELEMENT video EMPTY>
        <!ATTLIST video orientation (vertical|horizontal) #REQUIRED>
        <!ELEMENT input EMPTY>
        <!ATTLIST input players CDATA #REQUIRED>
        <!ATTLIST input buttons CDATA #IMPLIED>
        <!ELEMENT driver EMPTY>
        <!ATTLIST driver status (good|preliminary|protection) #REQUIRED>
        ]>
        <mame>
        \t<game runnable="no" name="neogeo">
        \t\t<description>Neo-Geo</description><year>1990</year><manufacturer>SNK</manufacturer>
        \t\t<rom name="sp-s2.sp1" bios="euro" size="131072" crc="9036d879" sha1="4f5ed7105b7128794654ce82b51723e16e389543"/>
        \t</game>
        \t<game name="mslug2" sourcefile="neogeo.c" romof="neogeo">
        \t\t<description>Metal Slug 2</description><year>1998</year><manufacturer>SNK</manufacturer>
        \t\t<rom name="241-p1.bin" size="1048576" crc="2a53c5da" sha1="5a6aba482cac588a6c2c51179c95b487c6e11899"/>
        \t\t<rom name="sp-s2.sp1" merge="sp-s2.sp1" bios="euro" size="131072" crc="9036d879" sha1="4f5ed7105b7128794654ce82b51723e16e389543"/>
        \t\t<video orientation="vertical"/>
        \t\t<input players="2" buttons="4"/>
        \t\t<driver status="good"/>
        \t</game>
        </mame>
        """
        let dat = try DatParser.parse(Data(xml.utf8))
        #expect(dat.header.name.isEmpty)
        #expect(dat.rootElement == "mame")
        #expect(dat.isArcade)
        let neogeo = dat.games[0]
        #expect(!neogeo.runnable)
        #expect(neogeo.isBios)
        #expect(neogeo.roms[0].bios == "euro")
        let mslug2 = dat.games[1]
        #expect(mslug2.runnable)
        #expect(mslug2.orientation == .vertical)
        #expect(mslug2.players == 2 && mslug2.buttons == 4)
        #expect(mslug2.roms[1].isMerged)
        #expect(DatLibrary.fallbackName(forFileName: "mame2003-plus.xml") == "MAME 2003-Plus")
        #expect(DatLibrary.fallbackName(forFileName: "mame.xml") == "MAME")
        #expect(DatLibrary.fallbackName(forFileName: "autre.xml") == "autre")
    }

    @Test("FBNeo : en-tête Logiqx, samples, isbios, détection de la source")
    func parseFBNeo() throws {
        let xml = """
        <?xml version="1.0"?>
        <datafile>
        \t<header><name>FinalBurn Neo - Arcade Games</name><description>FinalBurn Neo v1.0.0.03 Arcade Games</description><version>1.0.0.03</version><author>FinalBurn Neo</author><clrmamepro forcenodump="ignore"/></header>
        \t<game name="neogeo" isbios="yes"><description>Neo Geo BIOS</description><year>1990</year><manufacturer>SNK</manufacturer>
        \t\t<rom name="sp-s2.sp1" size="131072" crc="9036d879"/></game>
        \t<game name="astrob" sourcefile="sega/d_astrob.cpp"><description>Astro Blaster</description><year>1981</year><manufacturer>Sega</manufacturer>
        \t\t<rom name="829b" size="2048" crc="14ae953c"/><sample name="invadr1.wav"/></game>
        \t<game name="astrob2" cloneof="astrob" romof="astrob" sampleof="astrob"><description>Astro Blaster (version 2)</description><year>1981</year><manufacturer>Sega</manufacturer>
        \t\t<rom name="829b" merge="829b" size="2048" crc="14ae953c"/><rom name="888" size="2048" crc="42601744"/><sample name="invadr1.wav"/></game>
        </datafile>
        """
        let dat = try DatParser.parse(Data(xml.utf8))
        #expect(dat.source == .fbneo)
        #expect(dat.isArcade)
        #expect(dat.games[0].isBios)
        #expect(dat.games[1].sampleOf == "astrob")
        #expect(dat.games[2].sampleOf == "astrob")
        #expect(dat.games[2].roms[0].isMerged)
        #expect(dat.games[2].requiredRoms.count == 2)
    }

    @Test("Un DAT de console n'est pas arcade")
    func consoleIsNotArcade() throws {
        let dat = try DatParser.parse(Data(SampleDat.logiqx().utf8))
        #expect(!dat.isArcade)
    }
}

@Suite("Catalogue et téléchargement arcade")
struct ArcadeCatalogTests {
    @Test("Adresses GitHub des DAT (NF-10 : seuls raw.githubusercontent.com et api.github.com)")
    func urls() {
        let item = ArcadeCatalog.mame2003Plus
        #expect(item.downloadURL.absoluteString == "https://raw.githubusercontent.com/libretro/mame2003-plus-libretro/master/metadata/mame2003-plus.xml")
        #expect(item.commitsURL.host == ArcadeCatalog.apiHost)
        #expect(item.commitsURL.path == "/repos/libretro/mame2003-plus-libretro/commits")
        let fbneo = ArcadeCatalog.fbneoItem(fileName: "FinalBurn Neo (ClrMame Pro XML, Arcade only).dat")
        #expect(fbneo.downloadURL.host == ArcadeCatalog.rawHost)
        #expect(fbneo.downloadURL.path == "/libretro/FBNeo/master/dats/FinalBurn Neo (ClrMame Pro XML, Arcade only).dat")
        #expect(fbneo.name == "FinalBurn Neo - Arcade Games")
        #expect(ArcadeCatalog.fbneoItem(fileName: "FinalBurn Neo (ClrMame Pro XML, NES Games only).dat").name == "FinalBurn Neo - NES Games")
        for item in ArcadeCatalog.fbneoFallback + [ArcadeCatalog.mame2003Plus] {
            #expect(ArcadeCatalog.allowedHosts.contains(item.downloadURL.host ?? ""))
            #expect(ArcadeCatalog.allowedHosts.contains(item.commitsURL.host ?? ""))
        }
    }

    @Test("Réponses de l'API GitHub : liste des DAT FBNeo et date du dernier commit")
    func apiDecoding() throws {
        let listing = """
        [{"name":"FinalBurn Neo (ClrMame Pro XML, Arcade only).dat","type":"file"},{"name":"README.md","type":"file"},{"name":"old","type":"dir"},{"name":"FinalBurn Neo (ClrMame Pro XML, Neogeo only).dat","type":"file"}]
        """
        let items = try ArcadeCatalog.fbneoItems(fromListing: Data(listing.utf8))
        #expect(items.map(\.name) == ["FinalBurn Neo - Arcade Games", "FinalBurn Neo - Neogeo Games"])
        let commits = """
        [{"sha":"e455f1","commit":{"author":{"date":"2026-10-31T23:59:00Z"},"committer":{"date":"2026-11-01T12:01:14Z"}}}]
        """
        #expect(ArcadeCatalog.commitDate(fromCommits: Data(commits.utf8)) == "2026-11-01")
        #expect(ArcadeCatalog.commitDate(fromCommits: Data("[]".utf8)) == nil)
    }

    @Test("Import avec nom imposé et version datée ; rechargement avec l'en-tête de la fiche")
    func importWithOverrides() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dat-arcade-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = DatLibrary(directory: directory)
        let xml = """
        <mame><game name="puckman"><description>Puckman</description><year>1980</year><manufacturer>Namco</manufacturer><rom name="a" size="4" crc="00000001"/></game></mame>
        """
        let download = ArcadeDownloader.Download(data: Data(xml.utf8), fileName: "mame2003-plus.xml", commitDate: "2026-11-01")
        let outcome = try library.importArcade(download, item: ArcadeCatalog.mame2003Plus)
        guard case .added(let record) = outcome else { Issue.record("expected .added"); return }
        #expect(record.name == "MAME 2003-Plus")
        #expect(record.version == "2026-11-01")
        #expect(record.source == .mame2003Plus)
        let loaded = try library.load(record)
        #expect(loaded.header.name == "MAME 2003-Plus")
        #expect(loaded.header.version == "2026-11-01")
        #expect(loaded.games.count == 1)

        // Une version plus récente remplace l'ancienne, sous le même nom.
        let newer = ArcadeDownloader.Download(data: Data(xml.utf8), fileName: "mame2003-plus.xml", commitDate: "2026-12-05")
        let second = try library.importArcade(newer, item: ArcadeCatalog.mame2003Plus)
        guard case .replaced(let old, let new) = second else { Issue.record("expected .replaced"); return }
        #expect(old.version == "2026-11-01" && new.version == "2026-12-05")
        #expect(library.records().count == 1)

        // FBNeo : la version d'en-tête est complétée par la date du dépôt.
        let overrides = ArcadeDownloader.overrides(for: ArcadeCatalog.fbneoFallback[0], headerVersion: "1.0.0.03", commitDate: "2026-11-01")
        #expect(overrides.version == "1.0.0.03 (2026-11-01)")
        #expect(DatVersion.isNewer("1.0.0.03 (2026-12-01)", than: "1.0.0.03 (2026-11-01)"))
    }
}

@Suite("Analyse des sets arcade")
struct ArcadeAnalyzerTests {
    typealias S = SampleArcadeDat

    /// Collection « split » : le BIOS dans neogeo.zip, les roms du parent dans mslug.zip, le clone sans les roms communes.
    var splitRoms: [ScannedRom] {
        [
            S.zipRom("neogeo.zip", "sp-s2.sp1", crc: "aaaa0001"),
            S.zipRom("neogeo.zip", "sfix.sfix", crc: "aaaa0002"),
            S.zipRom("mslug.zip", "201-p1.p1", crc: "cccc0001"),
            S.zipRom("mslug.zip", "201-s1.s1", crc: "cccc0002"),
            S.zipRom("mslugx.zip", "250-p1.p1", crc: "dddd0001"),
            S.zipRom("sfa3.zip", "sz3.03", crc: "eeee0001"),
            S.zipRom("area51.zip", "136105-0003c.3h", crc: "ffff0001"),
            S.chd("area51/area51.chd", sha1: "1111111111111111111111111111111111111111"),
            S.zipRom("zaxxon.zip", "zaxxon3.u27", crc: "abab0001"),
            S.zipRom("zaxxon.zip", "03.wav", crc: "12345678", size: 100),
        ]
    }

    @Test("Sets complets, partiels, manquants ; BIOS et périphériques séparés des jeux")
    func states() {
        let analysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: splitRoms)
        let sets = Dictionary(uniqueKeysWithValues: analysis.sets.map { ($0.name, $0) })
        #expect(sets["z80"] == nil) // périphérique sans rom : ignoré
        #expect(sets["neogeo"]?.kind == .bios)
        #expect(sets["neogeo"]?.state == .complete)
        #expect(sets["qsnd"]?.kind == .device)
        #expect(sets["qsnd"]?.state == .missing)
        // mslug : ses roms et celles du BIOS sont là, où qu'elles soient rangées.
        #expect(sets["mslug"]?.state == .complete)
        // Les deux roms du BIOS ne sont pas comptées avec le jeu : elles sont jugées avec le set neogeo.
        #expect(sets["mslug"]?.romsRequired == 2 && sets["mslug"]?.romsPresent == 2)
        #expect(sets["neogeo"]?.isUsable == true)
        #expect(sets["mslug"]?.ownRomsRequired == 2)
        #expect(sets["mslug"]?.dependencies == ["neogeo"])
        #expect(sets["mslug"]?.locations == ["mslug.zip"])
        // mslugx (clone, split) : complet grâce au parent et au BIOS.
        #expect(sets["mslugx"]?.state == .complete)
        #expect(sets["mslugx"]?.dependencies == ["mslug", "neogeo"])
        // sfa3 : ses roms sont là mais le périphérique QSound manque.
        #expect(sets["sfa3"]?.state == .partial)
        #expect(sets["sfa3"]?.missingDependencies == ["qsnd"])
        // area51 : rom + disque .chd reconnu par le SHA-1 d'en-tête.
        #expect(sets["area51"]?.state == .complete)
        #expect(sets["area51"]?.disksRequired == 1 && sets["area51"]?.disksPresent == 1)
        // zaxxon : complet, samples trouvés dans zaxxon.zip.
        #expect(sets["zaxxon"]?.state == .complete)
        #expect(sets["zaxxon"]?.samplesFound == true)
        // flipper : hors des jeux comptés.
        #expect(sets["pinball1"]?.isPlayable == false)
        #expect(sets["pinball1"]?.state == .missing)

        let summary = analysis.summary
        #expect(summary.gamesTotal == 5) // mslug, mslugx, sfa3, area51, zaxxon
        #expect(summary.gamesComplete == 4)
        #expect(summary.gamesPartial == 1)
        #expect(summary.gamesMissing == 0)
        #expect(summary.biosTotal == 1 && summary.biosComplete == 1)
        #expect(summary.devicesTotal == 1 && summary.devicesComplete == 0)
        #expect(summary.layout == .split)
        // Manquants : la rom du QSound et celle du flipper, une seule fois chacune.
        #expect(analysis.missing.map(\.id).sorted() == ["pinball1/pb.bin", "qsnd/dl-1425.bin"])
    }

    @Test("BIOS : utilisable avec une variante entière et ses roms communes ; les variantes facultatives manquantes ne rendent pas les jeux incomplets")
    func biosVariants() throws {
        func dat(marked: Bool) throws -> DatFile {
            func attr(_ name: String) -> String { marked ? " bios=\"\(name)\"" : "" }
            let xml = """
            <mame build="0.261">
            <machine name="sysbios" isbios="yes" runnable="no"><description>BIOS</description>
            <rom name="euro.bin"\(attr("euro")) size="4" crc="a0000001"/><rom name="us.bin"\(attr("us")) size="4" crc="a0000002"/>
            <rom name="debug.bin"\(attr("debug")) size="4" crc="a0000003"/><rom name="common.bin" size="4" crc="a0000004"/></machine>
            <machine name="jeu" romof="sysbios"><description>Jeu</description>
            <rom name="jeu.p1" size="4" crc="b0000001"/>
            <rom name="euro.bin" merge="euro.bin"\(attr("euro")) size="4" crc="a0000001"/><rom name="us.bin" merge="us.bin"\(attr("us")) size="4" crc="a0000002"/>
            <rom name="debug.bin" merge="debug.bin"\(attr("debug")) size="4" crc="a0000003"/><rom name="common.bin" merge="common.bin" size="4" crc="a0000004"/></machine>
            </mame>
            """
            return try DatParser.parse(Data(xml.utf8))
        }
        func analyze(_ dat: DatFile, bios crcs: [String]) -> (game: ArcadeSet, bios: ArcadeSet, summary: ArcadeSummary) {
            var roms = [S.zipRom("jeu.zip", "jeu.p1", crc: "b0000001")]
            for (index, crc) in crcs.enumerated() { roms.append(S.zipRom("sysbios.zip", "rom\(index).bin", crc: crc)) }
            let analysis = ArcadeAnalyzer.analyze(dat: dat, roms: roms)
            return (analysis.sets.first { $0.name == "jeu" }!, analysis.sets.first { $0.name == "sysbios" }!, analysis.summary)
        }
        let marked = try dat(marked: true)
        // Tout le BIOS : complet.
        var result = analyze(marked, bios: ["a0000001", "a0000002", "a0000003", "a0000004"])
        #expect(result.game.state == .complete && result.bios.state == .complete && result.bios.isUsable == true)
        // Une seule variante (Europe) et la rom commune : le BIOS est partiel mais utilisable, le jeu est complet.
        result = analyze(marked, bios: ["a0000001", "a0000004"])
        #expect(result.bios.state == .partial && result.bios.isUsable == true)
        #expect(result.game.state == .complete && result.game.missingDependencies.isEmpty)
        #expect(result.game.romsRequired == 1 && result.summary.gamesComplete == 1)
        // La rom commune manque : inutilisable, le jeu est incomplet et le dit.
        result = analyze(marked, bios: ["a0000001", "a0000002", "a0000003"])
        #expect(result.bios.isUsable == false)
        #expect(result.game.state == .partial && result.game.missingDependencies == ["sysbios"])
        // Aucune variante entière : inutilisable.
        result = analyze(marked, bios: ["a0000004"])
        #expect(result.bios.isUsable == false && result.game.state == .partial)
        // Sans marques de variantes (FBNeo) : utilisable à partir des trois quarts des roms.
        let unmarked = try dat(marked: false)
        result = analyze(unmarked, bios: ["a0000001", "a0000002", "a0000004"])
        #expect(result.bios.isUsable == true && result.game.state == .complete)
        result = analyze(unmarked, bios: ["a0000001", "a0000004"])
        #expect(result.bios.isUsable == false && result.game.state == .partial)
    }

    @Test("Roms manquantes partagées listées une seule fois, sous le set propriétaire")
    func missingDeduplicated() {
        // Sans BIOS du tout : sp-s2.sp1 et sfix.sfix manquent à neogeo, mslug et mslugx, mais sont listées sous neogeo.
        let roms = splitRoms.filter { $0.relativePath != "neogeo.zip" }
        let analysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: roms)
        let sets = Dictionary(uniqueKeysWithValues: analysis.sets.map { ($0.name, $0) })
        #expect(sets["neogeo"]?.state == .missing)
        #expect(sets["mslug"]?.state == .partial)
        #expect(sets["mslugx"]?.state == .partial)
        let shared = analysis.missing.filter { $0.romName == "sp-s2.sp1" }
        #expect(shared.count == 1)
        #expect(shared.first?.gameName == "neogeo")
        #expect(analysis.summary.gamesComplete == 2)
    }

    @Test("Organisation détectée : non-merged, merged, inconnue")
    func layouts() {
        var nonMerged = splitRoms
        nonMerged.append(S.zipRom("mslugx.zip", "201-s1.s1", crc: "cccc0002"))
        nonMerged.append(S.zipRom("mslugx.zip", "sp-s2.sp1", crc: "aaaa0001"))
        nonMerged.append(S.zipRom("mslugx.zip", "sfix.sfix", crc: "aaaa0002"))
        #expect(ArcadeAnalyzer.analyze(dat: S.dat, roms: nonMerged).summary.layout == .nonMerged)

        var merged = splitRoms.filter { $0.relativePath != "mslugx.zip" }
        merged.append(S.zipRom("mslug.zip", "250-p1.p1", crc: "dddd0001"))
        let mergedAnalysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: merged)
        #expect(mergedAnalysis.summary.layout == .merged)
        #expect(mergedAnalysis.sets.first { $0.name == "mslugx" }?.state == .complete)

        let noClone = splitRoms.filter { $0.relativePath != "mslugx.zip" }
        #expect(ArcadeAnalyzer.analyze(dat: S.dat, roms: noClone).summary.layout == .unknown)
    }

    @Test("Une rom mal rangée est reconnue par son empreinte ; le SHA-1 départage un CRC identique")
    func hashRecognition() {
        var roms = splitRoms.filter { $0.relativePath != "mslugx.zip" }
        roms.append(S.zipRom("vrac.zip", "fichier_sans_nom.bin", crc: "dddd0001"))
        var analysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: roms)
        #expect(analysis.sets.first { $0.name == "mslugx" }?.state == .complete)
        #expect(analysis.sets.first { $0.name == "mslugx" }?.locations == ["vrac.zip"])

        // Même CRC et taille, SHA-1 différent (analyse complète) : refusé.
        roms.removeLast()
        roms.append(S.zipRom("vrac.zip", "250-p1.p1", crc: "dddd0001", sha1: "9999999999999999999999999999999999999999"))
        analysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: roms)
        #expect(analysis.sets.first { $0.name == "mslugx" }?.state == .missing)
    }

    @Test("Le rapport d'analyse reprend les comptes arcade et les manquants dédoublonnés")
    func reportIntegration() {
        let scan = ScanResult(level: .quick, roms: splitRoms, filesScanned: 8)
        let report = AnalysisReport.make(projectID: UUID(), scan: scan, dat: S.dat, datID: UUID())
        #expect(report.isArcade)
        #expect(report.summary.gamesTotal == 5)
        #expect(report.summary.gamesComplete == 4)
        #expect(report.summary.missing == 2)
        #expect(report.missing.count == 2)
        // Les roms du BIOS rangées dans neogeo.zip sont rattachées au set neogeo, pas à un jeu.
        let bios = report.roms.first { $0.rom.entryName == "sp-s2.sp1" }
        #expect(bios?.gameName == "neogeo")
        #expect(bios?.status == .matched)
        // Aller-retour JSON.
        let data = try! JSONCoding.lineEncoder.encode(report)
        let decoded = try! JSONCoding.decoder.decode(AnalysisReport.self, from: data)
        #expect(decoded.arcade == report.arcade)
    }

    @Test("Export CSV des sets")
    func csv() {
        let analysis = ArcadeAnalyzer.analyze(dat: S.dat, roms: splitRoms)
        let text = CsvExport.arcadeSetsReport(analysis.sets, headers: ["Set", "Description", "Type", "État", "Présentes", "Exigées", "Disques", "Disques exigés", "Parent", "Dépendances", "Manquantes", "Année", "Fabricant", "Joueurs", "Boutons", "Écran", "Emplacements"], kindLabel: { $0.rawValue }, stateLabel: { $0.rawValue })
        #expect(text.contains("mslugx,Metal Slug X,game,complete,2,2,0,0,mslug,mslug neogeo,,1999,SNK,1,2,vertical,mslugx.zip"))
        #expect(text.contains("sfa3,Street Fighter Alpha 3,game,partial,1,1,0,0,,qsnd,qsnd,1998,Capcom,,,,sfa3.zip"))
    }
}

/// Essais sur les vrais fichiers (MAME 2003-Plus, FBNeo) : lancés seulement si ARCADE_DAT_DIR désigne
/// un dossier contenant m2003.xml et fbneo.dat (jamais dans le dépôt).
@Suite("DAT arcade réels (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["ARCADE_DAT_DIR"] != nil))
struct RealArcadeDatTests {
    var directory: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["ARCADE_DAT_DIR"] ?? "") }

    /// Collection « split » fabriquée d'après le DAT lui-même : chaque set dans son archive, sans les roms communes.
    private func splitCollection(from dat: DatFile, limit: Int) -> [ScannedRom] {
        let source = UUID()
        var roms: [ScannedRom] = []
        for game in dat.games.prefix(limit) {
            for rom in game.requiredRoms where !rom.isMerged {
                guard let crc = rom.crc32, let value = UInt32(crc, radix: 16), let size = rom.size else { continue }
                roms.append(ScannedRom(sourceID: source, containerPath: "/src/\(game.name).zip", relativePath: "\(game.name).zip", entryName: rom.name, container: .zip, level: .quick, hashes: RomHashes(size: size, crc32: value)))
            }
        }
        return roms
    }

    @Test("MAME 2003-Plus : lecture, sets, organisation détectée, durée")
    func mame2003Plus() throws {
        let url = directory.appendingPathComponent("m2003.xml")
        let start = Date()
        let dat = try DatParser.parse(contentsOf: url)
        let parseTime = Date().timeIntervalSince(start)
        #expect(dat.isArcade)
        #expect(dat.games.count > 4000)
        let bios = dat.games.filter { !$0.runnable }
        #expect(bios.count > 10)
        #expect(dat.games.contains { $0.sampleOf != nil })
        #expect(dat.games.contains { $0.orientation == .vertical })
        let roms = splitCollection(from: dat, limit: 3000)
        let analyzeStart = Date()
        let analysis = ArcadeAnalyzer.analyze(dat: dat, roms: roms)
        let analyzeTime = Date().timeIntervalSince(analyzeStart)
        print("MAME 2003-Plus : \(dat.games.count) sets lus en \(parseTime) s ; \(roms.count) roms analysées en \(analyzeTime) s ; organisation \(analysis.summary.layout) ; jeux \(analysis.summary.gamesComplete)/\(analysis.summary.gamesTotal) complets, \(analysis.summary.gamesPartial) partiels ; manquants \(analysis.missing.count)")
        #expect(analysis.summary.layout == .split)
        #expect(analysis.summary.gamesComplete > 2000)
        #expect(parseTime < 10)
        #expect(analyzeTime < 5)
    }

    @Test("FBNeo arcade : lecture et sets")
    func fbneo() throws {
        let url = directory.appendingPathComponent("fbneo.dat")
        let dat = try DatParser.parse(contentsOf: url)
        #expect(dat.source == .fbneo)
        #expect(dat.isArcade)
        #expect(dat.games.count > 8000)
        #expect(dat.games.contains { $0.isBios })
        let roms = splitCollection(from: dat, limit: 2000)
        let analysis = ArcadeAnalyzer.analyze(dat: dat, roms: roms)
        print("FBNeo : \(dat.games.count) sets ; organisation \(analysis.summary.layout) ; jeux \(analysis.summary.gamesComplete)/\(analysis.summary.gamesTotal) complets ; BIOS \(analysis.summary.biosComplete)/\(analysis.summary.biosTotal)")
        #expect(analysis.summary.layout == .split)
        #expect(analysis.summary.gamesComplete > 1000)
    }
}

/// Téléchargement réel depuis GitHub : lancé seulement avec ARCADE_LIVE=1 (réseau).
@Suite("Téléchargement GitHub réel (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["ARCADE_LIVE"] == "1"))
struct LiveArcadeDownloadTests {
    @Test("Liste FBNeo, XML MAME 2003-Plus et date du dernier commit")
    func live() async throws {
        let downloader = ArcadeDownloader()
        let items = await downloader.listFBNeo()
        #expect(items.contains { $0.name == "FinalBurn Neo - Arcade Games" })
        print("FBNeo : \(items.count) DAT listés")
        let download = try await downloader.download(ArcadeCatalog.mame2003Plus)
        #expect(download.data.count > 1_000_000)
        #expect(download.commitDate?.count == 10)
        print("MAME 2003-Plus : \(download.data.count) octets, commit du \(download.commitDate ?? "?")")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dat-live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = DatLibrary(directory: directory)
        let outcome = try library.importArcade(download, item: ArcadeCatalog.mame2003Plus)
        guard case .added(let record) = outcome else { Issue.record("expected .added"); return }
        #expect(record.name == "MAME 2003-Plus")
        #expect(record.source == .mame2003Plus)
        #expect(record.version == download.commitDate)
        #expect(record.gameCount > 4000)
        print("Fiche : \(record.name) — \(record.version), \(record.gameCount) sets")
    }
}
