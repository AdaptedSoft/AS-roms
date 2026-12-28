import Foundation
import Testing
@testable import RomCore

@Suite("Lecture des noms No-Intro / Redump")
struct RomNameTests {
    @Test("Titre, régions, langues, révision")
    func basics() {
        let p = ParsedName.parse("Jeu Alpha (Europe) (En,Fr,De) (Rev 1).nes")
        #expect(p.title == "Jeu Alpha")
        #expect(p.regions == ["Europe"])
        #expect(p.languages == ["En", "Fr", "De"])
        #expect(p.revision == "Rev 1")
        #expect(p.flags.isEmpty)
        #expect(p.tags.isEmpty)
        let multi = ParsedName.parse("Super Jeu (USA, Europe) (v1.1)")
        #expect(multi.regions == ["USA", "Europe"])
        #expect(multi.revision == "v1.1")
        let disc = ParsedName.parse("Jeu Disque (Japan) (Disc 2)")
        #expect(disc.discNumber == 2)
        #expect(disc.regions == ["Japan"])
    }

    @Test("Catégories et étiquettes")
    func flags() {
        #expect(ParsedName.parse("Jeu (USA) (Beta)").flags == [.beta])
        #expect(ParsedName.parse("Jeu (USA) (Beta 2)").flags == [.beta])
        #expect(ParsedName.parse("Jeu (Japan) (Proto)").flags == [.proto])
        #expect(ParsedName.parse("Jeu (Europe) (Demo)").flags == [.demo])
        #expect(ParsedName.parse("Jeu (USA) (Sample)").flags == [.sample])
        #expect(ParsedName.parse("Jeu (USA) (Unl)").flags == [.unlicensed])
        #expect(ParsedName.parse("Jeu (Asia) (Pirate)").flags == [.pirate])
        #expect(ParsedName.parse("Jeu (USA) (Promo)").flags == [.promo])
        #expect(ParsedName.parse("Jeu (USA) (Bonus Disc)").flags == [.bonusDisc])
        #expect(ParsedName.parse("Outil (USA) (Program)").flags == [.program])
        #expect(ParsedName.parse("Jeu (USA) [b]").flags == [.badDump])
        #expect(ParsedName.parse("Jeu (World) (Aftermarket) (Homebrew)").flags == [.aftermarket, .homebrew])
        #expect(ParsedName.parse("Jeu (USA) (Virtual Console)").flags == [.virtualConsole])
        #expect(ParsedName.parse("Jeu (USA) (Kiosk)").flags == [.kiosk])
        #expect(ParsedName.parse("Jeu (USA) (Alt)").flags == [.alternate])
        let tagged = ParsedName.parse("Jeu (USA) (SGB Enhanced) (Proto)")
        #expect(tagged.tags == ["SGB Enhanced"])
        #expect(tagged.flags == [.proto])
    }

    @Test("Genres devinés d'après le titre")
    func genres() {
        #expect(ParsedName.parse("Super Mahjong Taikai (Japan)").genres == [.mahjong])
        #expect(ParsedName.parse("Casino Kid (USA)").genres == [.casino])
        #expect(ParsedName.parse("Jeopardy! (USA)").genres == [.quiz])
        #expect(ParsedName.parse("Pachinko Daisakusen (Japan)").genres == [.pachinko])
        #expect(ParsedName.parse("Hanafuda Yuukyou Den (Japan)").genres == [.cards])
        #expect(ParsedName.parse("Shogi Meikan (Japan)").genres == [.board])
        #expect(ParsedName.parse("Super Mario Bros. (World)").genres.isEmpty)
        // Mots entiers seulement (audit, C1).
        #expect(ParsedName.parse("Samba de Amigo (USA)").genres.isEmpty)
        #expect(ParsedName.parse("Indigo Prophecy (USA)").genres.isEmpty)
        #expect(ParsedName.parse("Donald Trump's Trump Castle (USA)").genres == [.casino])
        #expect(ParsedName.parse("Trump Boy (Japan)").genres == [.cards])
        #expect(ParsedName.parse("Igo Meikan (Japan)").genres == [.board])
        #expect(ParsedName.parse("Vegas Slots (USA)").genres == [.casino])
        #expect(!ParsedName.parse("[BIOS] Nintendo Game Boy (World)").flags.contains(.badDump))
        #expect(ParsedName.parse("Jeu (USA) [b1]").flags.contains(.badDump))
        #expect(ParsedName.parse("Golf (USA)").genres.isEmpty, "« go » ne doit pas être pris dans « golf »")
    }

    @Test("Noms sans groupes ou particuliers")
    func edgeCases() {
        let plain = ParsedName.parse("jeu1.sfc")
        #expect(plain.title == "jeu1")
        #expect(plain.regions.isEmpty)
        let parens = ParsedName.parse("Jeu (Nom Bizarre) (Europe)")
        #expect(parens.regions == ["Europe"])
        #expect(parens.tags == ["Nom Bizarre"])
        let lang = ParsedName.parse("Jeu (France) (Fr)")
        #expect(lang.regions == ["France"])
        #expect(lang.languages == ["Fr"])
    }
}

@Suite("Catalogue des jeux et moteur de sélection")
struct SelectionEngineTests {
    private func rom(_ name: String, game: String?, status: RomStatus, datName: String? = nil, size: Int64 = 100, container: ContainerKind = .file, groupID: UUID? = nil) -> AnalyzedRom {
        var scanned = ScannedRom(sourceID: UUID(), containerPath: "/src/" + name, relativePath: name, container: container, level: .full, hashes: RomHashes(size: size, crc32: 1))
        scanned.groupID = groupID
        scanned.groupName = groupID == nil ? nil : "Disque"
        return AnalyzedRom(rom: scanned, status: status, gameName: game, datRomName: status == .unknown ? nil : (datName ?? name))
    }

    private var dat: DatFile {
        let games = """
        \t<game name="Alpha (Europe)"><description>Alpha</description><rom name="Alpha (Europe).nes" size="100" crc="1" status="verified"/></game>
        \t<game name="Alpha (USA)" cloneof="Alpha (Europe)"><description>Alpha</description><rom name="Alpha (USA).nes" size="100" crc="2"/></game>
        \t<game name="Beta (Japan) (Proto)"><description>Beta</description><rom name="Beta (Japan) (Proto).nes" size="100" crc="3"/></game>
        \t<game name="Multi (Europe)"><description>Multi</description><rom name="Multi (Europe).cue" size="10" crc="4"/><rom name="Multi (Europe) (Track 1).bin" size="100" crc="5"/><rom name="Multi (Europe) (Track 2).bin" size="100" crc="6"/></game>
        \t<game name="Mahjong Club (Japan)"><description>Mahjong</description><rom name="Mahjong Club (Japan).nes" size="100" crc="7"/></game>
        """
        return try! DatParser.parse(Data(SampleDat.logiqx(name: "Test", games: games).utf8))
    }

    private var report: AnalysisReport {
        let roms = [
            rom("Alpha (Europe).nes", game: "Alpha (Europe)", status: .matched),
            rom("alpha-usa.nes", game: "Alpha (USA)", status: .misnamed, datName: "Alpha (USA).nes"),
            rom("Beta (Japan) (Proto).nes", game: "Beta (Japan) (Proto)", status: .matched),
            rom("Multi (Europe).cue", game: "Multi (Europe)", status: .matched, size: 10),
            rom("Multi (Europe) (Track 1).bin", game: "Multi (Europe)", status: .matched),
            rom("Mahjong Club (Japan).nes", game: "Mahjong Club (Japan)", status: .matched),
            rom("inconnu.bin", game: nil, status: .unknown, size: 50),
        ]
        return AnalysisReport(projectID: UUID(), level: .full, datID: UUID(), datName: "Test", datVersion: "1", roms: roms, missing: [], issues: [], summary: AnalysisSummary(), filesScanned: 7, cacheHits: 0, duration: 0, wasCancelled: false)
    }

    @Test("Le catalogue regroupe les roms par jeu, repère les clones, les jeux partiels et les inconnus")
    func catalog() {
        let entries = GameCatalog.build(report: report, dat: dat)
        #expect(entries.map(\.name) == ["Alpha (Europe)", "Alpha (USA)", "Beta (Japan) (Proto)", "Mahjong Club (Japan)", "Multi (Europe)", "inconnu.bin"])
        let alphaUSA = entries.first { $0.name == "Alpha (USA)" }!
        #expect(alphaUSA.cloneOf == "Alpha (Europe)")
        #expect(alphaUSA.familyName == "Alpha (Europe)")
        #expect(entries.first { $0.name == "Alpha (Europe)" }?.isVerified == true)
        let multi = entries.first { $0.name == "Multi (Europe)" }!
        #expect(!multi.isComplete)
        #expect(multi.romCount == 3)
        #expect(multi.presentRomCount == 2)
        #expect(multi.size == 110)
        let unknown = entries.first { $0.name == "inconnu.bin" }!
        #expect(unknown.isUnknown)
        #expect(unknown.size == 50)
    }

    @Test("Deux fichiers inconnus de même nom restent deux jeux distincts (identifiants uniques)")
    func duplicateUnknownNames() {
        var roms = report.roms
        roms.append(rom("ailleurs/inconnu.bin", game: nil, status: .unknown, size: 60))
        roms.append(rom("encore/inconnu.bin", game: nil, status: .unknown, size: 70))
        var duplicated = report
        duplicated.roms = roms
        let entries = GameCatalog.build(report: duplicated, dat: dat)
        let ids = entries.map(\.id)
        #expect(Set(ids).count == ids.count)
        let unknowns = entries.filter(\.isUnknown).map(\.name)
        #expect(unknowns == ["inconnu.bin [ailleurs/inconnu.bin]", "inconnu.bin [encore/inconnu.bin]", "inconnu.bin [inconnu.bin]"])
        // Déterminisme : même résultat au second calcul.
        #expect(GameCatalog.build(report: duplicated, dat: dat) == entries)
    }

    @Test("Exclusions par catégorie, genre, incomplet et inconnu ; comptes")
    func engine() {
        let entries = GameCatalog.build(report: report, dat: dat)
        var settings = SelectionSettings()
        settings.oneGame.enabled = false  // la règle 1G1R a ses propres tests
        var result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decision(for: "Multi (Europe)")?.reasons == [.incomplete])
        #expect(result.decision(for: "inconnu.bin")?.reasons == [.unknown])
        #expect(result.decision(for: "Beta (Japan) (Proto)")?.included == true)
        #expect(result.includedCount == 4)

        settings.excludedFlags = [.proto]
        settings.excludedGenres = [.mahjong]
        settings.includeUnknown = true
        settings.requireComplete = false
        result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(result.decision(for: "Beta (Japan) (Proto)")?.reasons == [.category(.proto)])
        #expect(result.decision(for: "Mahjong Club (Japan)")?.reasons == [.genre(.mahjong)])
        #expect(result.decision(for: "Multi (Europe)")?.included == true)
        #expect(result.decision(for: "inconnu.bin")?.included == true)
        #expect(result.decisions.filter(\.included).map(\.name) == ["Alpha (Europe)", "Alpha (USA)", "Multi (Europe)", "inconnu.bin"])
        #expect(result.includedCount == 4)
        #expect(result.includedSize == 100 + 100 + 110 + 50)
        #expect(result.includedRomCount == 1 + 1 + 2 + 1)
    }

    @Test("Déterminisme : deux calculs identiques, et réglages enregistrés avec le projet")
    func determinismAndPersistence() throws {
        let report = self.report
        let entries = GameCatalog.build(report: report, dat: dat)
        let settings = SelectionSettings(excludedFlags: [.proto, .badDump], excludedGenres: [.casino], includeUnknown: true, requireComplete: false)
        #expect(SelectionEngine.compute(entries: entries, settings: settings) == SelectionEngine.compute(entries: entries, settings: settings))
        #expect(GameCatalog.build(report: report, dat: dat) == entries)

        let repository = ProjectRepository(directory: try TestFixtures.makeTempDirectory())
        var project = Project(name: "NES")
        project.selection = settings
        try repository.save(project)
        #expect(try repository.load(id: project.id).selection == settings)
        // Projet enregistré avant le lot 3 : réglages par défaut.
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: repository.fileURL(for: project.id))) as! [String: Any]
        json.removeValue(forKey: "selection")
        try JSONSerialization.data(withJSONObject: json).write(to: repository.fileURL(for: project.id))
        #expect(try repository.load(id: project.id).selection == SelectionSettings())
    }
}
