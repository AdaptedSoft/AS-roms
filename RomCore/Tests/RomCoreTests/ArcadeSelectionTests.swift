import Foundation
import Testing
@testable import RomCore

@Suite("Sélection arcade (5b)")
struct ArcadeSelectionTests {
    typealias S = SampleArcadeDat

    @Test("Descriptions MAME : régions, révision, étiquettes, titre")
    func parseDescriptions() {
        let sf2 = ParsedName.parseArcade("Street Fighter II: The World Warrior (World 910522)")
        #expect(sf2.title == "Street Fighter II: The World Warrior")
        #expect(sf2.regions == ["World"])
        #expect(sf2.revision == "910522")
        let us = ParsedName.parseArcade("Street Fighter II: The World Warrior (US 910214)")
        #expect(us.regions == ["USA"] && us.revision == "910214")
        let jp = ParsedName.parseArcade("Metal Slug X - Super Vehicle-001 (NGM-2500 ~ NGH-2500)")
        #expect(jp.regions.isEmpty && jp.tags == ["NGM-2500 ~ NGH-2500"])
        let boot = ParsedName.parseArcade("Pac-Man (Midway, bootleg)")
        #expect(boot.flags.contains(.pirate) && boot.tags == ["Midway"])
        let euro = ParsedName.parseArcade("Golden Axe (set 6, US, FD1094 317-0122)")
        #expect(euro.regions == ["USA"])
        #expect(euro.tags == ["set 6, FD1094 317-0122"])
        let ver = ParsedName.parseArcade("Puzzle Bobble (Japan, v1.1)")
        #expect(ver.regions == ["Japan"] && ver.revision == "v1.1")
        let proto = ParsedName.parseArcade("Un jeu (prototype)")
        #expect(proto.flags.contains(.proto))
        let mahjong = ParsedName.parseArcade("Mahjong Hana no Momoko (Japan)")
        #expect(mahjong.genres.contains(.mahjong))
    }

    @Test("Le catalogue arcade ne liste que les jeux jouables présents, avec titre, année et commandes")
    func catalog() {
        let roms = [
            S.zipRom("neogeo.zip", "sp-s2.sp1", crc: "aaaa0001"),
            S.zipRom("neogeo.zip", "sfix.sfix", crc: "aaaa0002"),
            S.zipRom("mslug.zip", "201-p1.p1", crc: "cccc0001"),
            S.zipRom("mslug.zip", "201-s1.s1", crc: "cccc0002"),
            S.zipRom("mslugx.zip", "250-p1.p1", crc: "dddd0001"),
            S.zipRom("sfa3.zip", "sz3.03", crc: "eeee0001"),
            S.zipRom("pinball1.zip", "pb.bin", crc: "acac0001"),
            S.zipRom("vrac.zip", "inconnu.bin", crc: "12121212"),
            S.zipRom("vrac.zip", "autre.bin", crc: "13131313"),
            S.zipRom("seul.bin", "seul.bin", crc: "14141414", container: .file),
        ]
        let scan = ScanResult(level: .quick, roms: roms)
        let report = AnalysisReport.make(projectID: UUID(), scan: scan, dat: S.dat, datID: UUID())
        let entries = GameCatalog.build(report: report, dat: S.dat)
        let names = entries.map(\.name)
        // Jeux reconnus par titre d'abord (Metal Slug, Metal Slug X, Street Fighter Alpha 3), puis les inconnus :
        // l'archive vrac.zip fait une seule ligne.
        #expect(names == ["mslug", "mslugx", "sfa3", "seul.bin", "vrac"])
        #expect(entries[4].isUnknown && entries[4].romIDs.count == 2)
        let mslug = entries[0]
        #expect(mslug.arcade?.description == "Metal Slug - Super Vehicle-001")
        #expect(mslug.parsed.title == "Metal Slug - Super Vehicle-001")
        #expect(mslug.arcade?.year == "1996" && mslug.arcade?.manufacturer == "Nazca")
        #expect(mslug.arcade?.players == 2 && mslug.arcade?.buttons == 4 && mslug.arcade?.orientation == .horizontal)
        #expect(mslug.isComplete && mslug.romCount == 2 && mslug.presentRomCount == 2)
        #expect(mslug.romIDs.count == 2) // ses deux roms propres ; celles du BIOS sont rattachées à neogeo
        #expect(mslug.size == 8)
        let mslugx = entries[1]
        #expect(mslugx.cloneOf == "mslug" && mslugx.arcade?.orientation == .vertical)
        let sfa3 = entries[2]
        #expect(!sfa3.isComplete && sfa3.arcade?.missingDependencies == ["qsnd"])
    }

    private func entry(_ name: String, _ description: String, cloneOf: String? = nil, players: Int? = 2, buttons: Int? = 2, orientation: ScreenOrientation? = .horizontal, driver: String? = "good", complete: Bool = true, year: String? = "1990") -> GameEntry {
        var entry = GameEntry(name: name, parsed: ParsedName.parseArcade(description), cloneOf: cloneOf, isUnknown: false, isComplete: complete, isVerified: false, romCount: 1, presentRomCount: complete ? 1 : 0, size: 1, romIDs: [UUID()], sourceIDs: [])
        entry.arcade = ArcadeGameInfo(description: description, year: year, manufacturer: "X", players: players, buttons: buttons, orientation: orientation, driverStatus: driver)
        return entry
    }

    @Test("Filtres arcade : écran vertical, joueurs, boutons, émulation, liste")
    func filters() {
        let entries = [
            entry("sf2", "Street Fighter II: The World Warrior (World 910522)", buttons: 6),
            entry("sf2j", "Street Fighter II: The World Warrior (Japan 910522)", cloneOf: "sf2", buttons: 6),
            entry("ddonpach", "DoDonPachi (International, Master Ver. 97/02/05)", players: 2, buttons: 2, orientation: .vertical),
            entry("puckman", "Puck Man (Japan set 1)", players: 2, buttons: 0, driver: "good"),
            entry("area51", "Area 51 (R3000)", players: 2, buttons: 1, driver: "imperfect"),
            entry("solo", "Solo Game", players: 1, buttons: 3),
        ]
        var settings = SelectionSettings()
        settings.oneGame.enabled = false
        var result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.includedCount == 6)

        settings.arcade.excludedOrientations = [.horizontal]
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["ddonpach"])
        #expect(result.decision(for: "sf2")?.reasons == [.orientation(.horizontal)])

        settings.arcade = ArcadeSelection(minButtons: 4)
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2", "sf2j"])
        #expect(result.decision(for: "puckman")?.reasons == [.buttons(0)])

        settings.arcade = ArcadeSelection(minPlayers: 2)
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decision(for: "solo")?.reasons == [.players(1)])
        #expect(result.includedCount == 5)

        settings.arcade = ArcadeSelection(requireGoodDriver: true)
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decision(for: "area51")?.reasons == [.imperfectDriver("imperfect")])

        // Liste : un clone compte comme son parent.
        settings.arcade = ArcadeSelection(list: ArcadeGameList(kind: .custom, title: "Ma liste", names: ["SF2", "solo"]))
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2", "sf2j", "solo"])
        #expect(result.decision(for: "puckman")?.reasons == [.notInList("Ma liste")])

        // Listes prédéfinies.
        settings.arcade = ArcadeSelection(list: ArcadeGameList(kind: .top50))
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2", "sf2j", "ddonpach", "puckman"])
        settings.arcade = ArcadeSelection(list: ArcadeGameList(kind: .nineties))
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2", "sf2j", "ddonpach", "area51"])
    }

    @Test("Une version par jeu en arcade : région préférée, puis le parent avant ses clones")
    func oneGame() {
        let entries = [
            entry("sf2", "Street Fighter II: The World Warrior (World 910522)"),
            entry("sf2j", "Street Fighter II: The World Warrior (Japan 910522)", cloneOf: "sf2"),
            entry("sf2eb", "Street Fighter II: The World Warrior (World 910214)", cloneOf: "sf2"),
            entry("sf2ua", "Street Fighter II: The World Warrior (USA 910206)", cloneOf: "sf2"),
        ]
        var settings = SelectionSettings()
        settings.oneGame.apply(.france)
        var result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2"])
        #expect(result.decision(for: "sf2eb")?.reasons == [.notPreferredVersion("sf2")])
        settings.oneGame.apply(.japan)
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decisions.filter(\.included).map(\.name) == ["sf2j"])
    }

    @Test("Classiques : 200 sets uniques, top 50, décennies")
    func topList() {
        let all = ArcadeTopList.entries
        #expect(all.count == 200)
        #expect(Set(all.map(\.name)).count == 200)
        #expect(all.allSatisfy { $0.name == $0.name.lowercased() && !$0.name.contains(" ") })
        #expect(ArcadeTopList.top50.count == 50)
        #expect(ArcadeTopList.top50.first?.name == "puckman")
        let eighties = ArcadeTopList.decade(1980)
        let nineties = ArcadeTopList.decade(1990)
        #expect(eighties.count > 60 && nineties.count > 60)
        #expect(eighties.allSatisfy { (1980...1989).contains($0.year) })
        #expect(nineties.allSatisfy { (1990...1999).contains($0.year) })
        #expect(ArcadeTopList.classic(named: "SF2")?.title == "Street Fighter II: The World Warrior")
        #expect(ArcadeTopList.classic(named: "sf2t")?.name == "sf2hf")
        #expect(ArcadeGameList(kind: .top200).setNames.contains("sf2t"))
        #expect(ArcadeGameList(kind: .top200).setNameGroups.count == 200)
    }

    @Test("Import CSV : lecture des noms, résolution par set ou par titre, rapport des absents")
    func csvImport() {
        let text = """
        \u{FEFF}Nom;Commentaire
        mslug;Metal Slug
        "Metal Slug X";clone ramené au parent ?
        MSLUGX
        # commentaire
        Street Fighter Alpha 3

        Area 51
        inconnu total
        """
        let names = ArcadeListImport.names(from: text)
        #expect(names == ["mslug", "Metal Slug X", "MSLUGX", "Street Fighter Alpha 3", "Area 51", "inconnu total"])

        let collection = [
            entry("mslug", "Metal Slug - Super Vehicle-001"),
            entry("sfa3", "Street Fighter Alpha 3"),
        ]
        let resolutions = ArcadeListImport.resolve(names, dat: S.dat, collection: collection)
        #expect(resolutions.map(\.outcome) == [.inCollection, .inCollection, .inCollection, .inCollection, .notInCollection, .unknown])
        // « Metal Slug X » est un clone de mslug : ramené au parent, présent.
        #expect(resolutions[1].setName == "mslug")
        #expect(resolutions[4].setName == "area51" && resolutions[4].title == "Area 51")
        let list = ArcadeListImport.list(title: "liste.csv", from: resolutions)
        #expect(list.kind == .custom && list.names == ["mslug", "sfa3", "area51"])

        let report = ArcadeListReport.make(list: list, collection: collection, datNames: Set(S.dat.games.map { $0.name.lowercased() }))
        #expect(report.total == 3)
        #expect(report.present.map(\.name) == ["mslug", "sfa3"])
        #expect(report.absent.map(\.name) == ["area51"])
        #expect(report.absent[0].inDat == true)

        let top = ArcadeListReport.make(list: ArcadeGameList(kind: .top50), collection: collection, datNames: Set(S.dat.games.map { $0.name.lowercased() }))
        #expect(top.present.map(\.name) == ["mslug", "sfa3"])
        #expect(top.absent.count == 48)
        #expect(top.absent.first { $0.name == "sfa3" } == nil)
        #expect(top.absent.first { $0.name == "puckman" }?.inDat == false)
        #expect(top.absent.first { $0.name == "puckman" }?.title == "Pac-Man (Puck Man)")
    }

    @Test("Réglages arcade enregistrés et relus ; anciens projets sans réglages arcade")
    func settingsRoundTrip() throws {
        var settings = SelectionSettings()
        settings.arcade = ArcadeSelection(excludedOrientations: [.vertical], minPlayers: 2, minButtons: 4, requireGoodDriver: true, list: ArcadeGameList(kind: .custom, title: "l", names: ["Sf2"]))
        let data = try JSONCoding.encoder.encode(settings)
        let decoded = try JSONCoding.decoder.decode(SelectionSettings.self, from: data)
        #expect(decoded == settings)
        #expect(decoded.arcade.list?.names == ["sf2"])
        #expect(decoded.arcade.activeCount == 5)
        let old = try JSONCoding.decoder.decode(SelectionSettings.self, from: Data("{\"includeUnknown\":true}".utf8))
        #expect(old.arcade == ArcadeSelection())
    }
}

/// Vrais DAT : quels classiques manquent au DAT (noms de sets à corriger).
@Suite("Classiques contre les vrais DAT (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["ARCADE_DAT_DIR"] != nil))
struct RealArcadeTopListTests {
    @Test("Noms de sets connus de MAME 2003-Plus et de FBNeo")
    func knownSets() throws {
        let directory = URL(fileURLWithPath: ProcessInfo.processInfo.environment["ARCADE_DAT_DIR"] ?? "")
        for file in ["m2003.xml", "fbneo.dat"] {
            let dat = try DatParser.parse(contentsOf: directory.appendingPathComponent(file))
            let names = Set(dat.games.map { $0.name.lowercased() })
            let missing = ArcadeTopList.entries.filter { !names.contains($0.name) }
            print("\(file) : \(missing.count) classiques absents : \(missing.map(\.name).joined(separator: " "))")
        }
    }
}
