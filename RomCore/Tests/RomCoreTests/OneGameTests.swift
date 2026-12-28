import Foundation
import Testing
@testable import RomCore

@Suite("Règle une version par jeu (1G1R) et exceptions")
struct OneGameTests {
    private func entry(_ name: String, cloneOf: String? = nil, complete: Bool = true, verified: Bool = false, discCount: Int = 1) -> GameEntry {
        GameEntry(name: name, parsed: ParsedName.parse(name), cloneOf: cloneOf, isUnknown: false, isComplete: complete, isVerified: verified, romCount: 1, presentRomCount: complete ? 1 : 0, size: 100, romIDs: [UUID()], sourceIDs: [], discCount: discCount)
    }

    private func kept(_ result: SelectionResult) -> [String] {
        result.decisions.filter(\.included).map(\.name)
    }

    private func settings(_ rules: OneGameRules, requireComplete: Bool = true) -> SelectionSettings {
        SelectionSettings(excludedFlags: [], excludedGenres: [], includeUnknown: false, requireComplete: requireComplete, oneGame: rules)
    }

    /// Alpha en Europe, USA et Japon (clones du parent USA), Beta seulement au Japon.
    private var alphaFamily: [GameEntry] {
        [
            entry("Alpha (USA)"),
            entry("Alpha (Europe)", cloneOf: "Alpha (USA)"),
            entry("Alpha (Japan)", cloneOf: "Alpha (USA)"),
            entry("Beta (Japan)"),
        ]
    }

    @Test("F-06 : ordre Europe > USA > Japon, seule la version Europe est retenue")
    func europeFirst() {
        var rules = OneGameRules()
        rules.apply(.europe)
        let result = SelectionEngine.compute(entries: alphaFamily, settings: settings(rules))
        #expect(kept(result) == ["Alpha (Europe)", "Beta (Japan)"])
        #expect(result.decision(for: "Alpha (USA)")?.reasons == [.notPreferredVersion("Alpha (Europe)")])
        #expect(result.decision(for: "Alpha (Japan)")?.reasons == [.notPreferredVersion("Alpha (Europe)")])
        #expect(result.includedCount == 2)
    }

    @Test("Préréglages : France préfère la version française, USA et Japon la leur ; désactivée, tout est gardé")
    func presets() {
        let entries = alphaFamily + [entry("Alpha (France)", cloneOf: "Alpha (USA)")]
        for (preset, expected) in [(SelectionPreset.france, "Alpha (France)"), (.europe, "Alpha (Europe)"), (.usa, "Alpha (USA)"), (.japan, "Alpha (Japan)")] {
            var rules = OneGameRules()
            rules.apply(preset)
            let result = SelectionEngine.compute(entries: entries, settings: settings(rules))
            #expect(Set(kept(result)) == [expected, "Beta (Japan)"], "\(preset)")
        }
        var off = OneGameRules()
        off.enabled = false
        #expect(kept(SelectionEngine.compute(entries: entries, settings: settings(off))).count == 5)
    }

    @Test("Langues et standard vidéo : (Europe) (En,Fr,De) l'emporte sur (Europe) sans français ; PAL préféré à NTSC")
    func languagesAndVideo() {
        var rules = OneGameRules()
        rules.apply(.france)
        let entries = [
            entry("Gamma (Europe)"),
            entry("Gamma (Europe) (En,Fr,De)", cloneOf: "Gamma (Europe)"),
            entry("Gamma (USA)", cloneOf: "Gamma (Europe)"),
        ]
        #expect(kept(SelectionEngine.compute(entries: entries, settings: settings(rules))) == ["Gamma (Europe) (En,Fr,De)"])
        // Régions à égalité (toutes deux absentes de la liste) : le standard vidéo tranche.
        rules.regions = ["France"]
        rules.languages = []
        let mixed = [entry("Delta (Australia)"), entry("Delta (Korea)", cloneOf: "Delta (Australia)")]
        #expect(kept(SelectionEngine.compute(entries: mixed, settings: settings(rules))) == ["Delta (Australia)"])
        rules.videoStandard = .ntsc
        #expect(kept(SelectionEngine.compute(entries: mixed, settings: settings(rules))) == ["Delta (Korea)"])
    }

    @Test("Révision la plus récente et dumps vérifiés")
    func revisionAndVerified() {
        var rules = OneGameRules()
        rules.apply(.usa)
        let entries = [entry("Epsilon (USA)"), entry("Epsilon (USA) (Rev 1)", cloneOf: "Epsilon (USA)"), entry("Epsilon (USA) (Rev 2)", cloneOf: "Epsilon (USA)")]
        #expect(kept(SelectionEngine.compute(entries: entries, settings: settings(rules))) == ["Epsilon (USA) (Rev 2)"])
        #expect(OneGameRules.revisionNumbers("v1.1") == [1, 1])
        #expect(OneGameRules.revisionNumbers("Rev B") == [2])
        #expect(OneGameRules.revisionNumbers(nil) == [0])
        let verified = [entry("Zeta (USA)", verified: true), entry("Zeta (USA) (Rev 1)", cloneOf: "Zeta (USA)")]
        // Vérifié passe avant révision dans l'ordre par défaut…
        #expect(kept(SelectionEngine.compute(entries: verified, settings: settings(rules))) == ["Zeta (USA)"])
        // … sauf si l'utilisateur place la révision en tête.
        rules.criteria = [.revision] + rules.criteria.filter { $0 != .revision }
        #expect(kept(SelectionEngine.compute(entries: verified, settings: settings(rules))) == ["Zeta (USA) (Rev 1)"])
    }

    @Test("Multi-disques sans lien parent/clone (Redump) : la version complète est préférée, et ses disques vont ensemble")
    func multiDisc() {
        var rules = OneGameRules()
        rules.apply(.usa)
        rules.criteria = [.complete, .region, .language, .videoStandard, .verified, .revision]
        // Le DAT compte deux disques pour chaque version ; il manque le disque 2 de la version USA.
        let entries = [
            entry("Omega (Europe) (Disc 1)", discCount: 2),
            entry("Omega (Europe) (Disc 2)", discCount: 2),
            entry("Omega (USA) (Disc 1)", discCount: 2),
        ]
        let result = SelectionEngine.compute(entries: entries, settings: settings(rules, requireComplete: false))
        #expect(kept(result) == ["Omega (Europe) (Disc 1)", "Omega (Europe) (Disc 2)"])
        #expect(result.decision(for: "Omega (USA) (Disc 1)")?.reasons == [.notPreferredVersion("Omega (Europe)")])
        #expect(GameFamilies.versionKey("Omega (USA) (Disc 1)") == "Omega (USA)")
        #expect(GameFamilies.normalizedTitle(ParsedName.parse("Omega - The Game (USA)")) == "omega the game")
    }

    @Test("F-22 : « toujours garder » l'emporte sur les règles, « toujours exclure » sur tout")
    func exceptions() {
        var rules = OneGameRules()
        rules.apply(.europe)
        rules.alwaysKeep = ["Alpha (Japan)"]
        var result = SelectionEngine.compute(entries: alphaFamily, settings: settings(rules))
        #expect(kept(result) == ["Alpha (Japan)", "Beta (Japan)"])
        #expect(result.decision(for: "Alpha (Japan)")?.keptByException == true)
        #expect(result.decision(for: "Alpha (Europe)")?.reasons == [.notPreferredVersion("Alpha (Japan)")])

        // Gardé malgré une catégorie exclue et une incomplétude.
        var filtered = settings(rules)
        filtered.excludedFlags = [.proto]
        let proto = [entry("Theta (Japan) (Proto)", complete: false)]
        #expect(kept(SelectionEngine.compute(entries: proto, settings: filtered)).isEmpty)
        filtered.oneGame.alwaysKeep = ["Theta (Japan) (Proto)"]
        #expect(kept(SelectionEngine.compute(entries: proto, settings: filtered)) == ["Theta (Japan) (Proto)"])

        rules.alwaysExclude = ["Alpha (Japan)", "Beta (Japan)"]
        result = SelectionEngine.compute(entries: alphaFamily, settings: settings(rules))
        #expect(kept(result) == ["Alpha (Europe)"])
        #expect(result.decision(for: "Beta (Japan)")?.reasons == [.alwaysExcluded])
    }

    @Test("F-05 : tout décocher écarte aussi les autres versions, puis cocher quelques jeux ne garde qu'eux")
    func uncheckAllThenCheckSome() {
        var rules = OneGameRules()
        rules.apply(.europe)
        let start = settings(rules)
        let all = Set(alphaFamily.map(\.name))
        let none = start.settingIncluded(false, games: all, entries: alphaFamily)
        #expect(kept(SelectionEngine.compute(entries: alphaFamily, settings: none)).isEmpty)

        let one = none.settingIncluded(true, games: ["Alpha (Japan)"], entries: alphaFamily)
        #expect(kept(SelectionEngine.compute(entries: alphaFamily, settings: one)) == ["Alpha (Japan)"])

        let everything = none.settingIncluded(true, games: all, entries: alphaFamily)
        #expect(Set(kept(SelectionEngine.compute(entries: alphaFamily, settings: everything))) == all)
    }

    @Test("F-05 : décocher puis recocher un jeu gardé par les règles ne laisse pas d'exception")
    func recheckRestoresRules() {
        var rules = OneGameRules()
        rules.apply(.europe)
        let start = settings(rules)
        let off = start.settingIncluded(false, games: ["Alpha (Europe)"], entries: alphaFamily)
        #expect(off.oneGame.alwaysExclude == ["Alpha (Europe)"])
        #expect(off.settingIncluded(true, games: ["Alpha (Europe)"], entries: alphaFamily) == start)
        #expect(start.settingIncluded(false, games: ["Absent"], entries: alphaFamily) == start)
    }

    @Test("Réglages enregistrés avec le projet, et projets antérieurs sans règles : France par défaut")
    func persistence() throws {
        var rules = OneGameRules()
        rules.apply(.japan)
        rules.criteria = [.revision, .region, .language, .videoStandard, .verified, .complete]
        rules.alwaysKeep = ["Alpha (USA)"]
        let settings = SelectionSettings(oneGame: rules)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(SelectionSettings.self, from: data) == settings)
        let legacy = try JSONDecoder().decode(SelectionSettings.self, from: Data(#"{"includeUnknown":true}"#.utf8))
        #expect(legacy.oneGame == OneGameRules())
        #expect(legacy.oneGame.preset == .france)
        #expect(legacy.oneGame.enabled)
        // Critère manquant dans un fichier ancien : replacé en fin de liste.
        let partial = try JSONDecoder().decode(OneGameRules.self, from: Data(#"{"criteria":["region"]}"#.utf8))
        #expect(partial.criteria == [.region, .language, .videoStandard, .verified, .complete, .revision])
    }

    @Test("F-23 : régions exclues ; un jeu multi-régions est gardé tant qu'une région reste")
    func excludedRegions() {
        var settings = settings(OneGameRules(enabled: false))
        settings.excludedRegions = ["Japan", "Korea"]
        let entries = [entry("Alpha (Japan)"), entry("Beta (Japan, USA)"), entry("Gamma (Europe)"), entry("Delta")]
        let result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(kept(result) == ["Beta (Japan, USA)", "Gamma (Europe)", "Delta"])
        #expect(result.decision(for: "Alpha (Japan)")?.reasons == [.region("Japan")])
        let data = try! JSONEncoder().encode(settings)
        #expect(try! JSONDecoder().decode(SelectionSettings.self, from: data).excludedRegions == ["Japan", "Korea"])
    }

    @Test("F-23 : dumps vérifiés seulement")
    func verifiedOnly() {
        var settings = settings(OneGameRules(enabled: false))
        settings.requireVerified = true
        let entries = [entry("Alpha (USA)", verified: true), entry("Beta (USA)")]
        let result = SelectionEngine.compute(entries: entries, settings: settings)
        #expect(kept(result) == ["Alpha (USA)"])
        #expect(result.decision(for: "Beta (USA)")?.reasons == [.notVerified])
    }

    @Test("F-23 : un filtre enregistré se réapplique à l'identique à un autre projet, sans ses exceptions")
    func savedFilters() throws {
        var source = SelectionSettings(excludedFlags: [.proto, .demo], excludedGenres: [.casino], includeUnknown: true, requireComplete: false, requireVerified: true)
        source.oneGame.apply(.japan)
        source.oneGame.criteria = [.revision, .region, .language, .videoStandard, .verified, .complete]
        source.oneGame.alwaysKeep = ["Alpha (USA)"]
        let filter = SavedFilter(name: "Japon, vérifiés", settings: source)
        #expect(filter.settings.oneGame.alwaysKeep.isEmpty)

        var target = SelectionSettings()
        target.oneGame.alwaysExclude = ["Beta (Japan)"]
        let applied = target.applying(filter)
        #expect(applied.portable == source.portable)
        #expect(applied.oneGame.alwaysExclude == ["Beta (Japan)"])
        #expect(applied.oneGame.alwaysKeep.isEmpty)
        // Même sélection sur les mêmes jeux (déterminisme, NF-16).
        let entries = alphaFamily
        #expect(SelectionEngine.compute(entries: entries, settings: applied) == SelectionEngine.compute(entries: entries, settings: applied))

        let library = FilterLibrary(fileURL: try TestFixtures.makeTempDirectory().appendingPathComponent("Filtres/filters.json"))
        #expect(library.load().isEmpty)
        try library.save([filter, SavedFilter(name: "Europe", settings: SelectionSettings())])
        let loaded = library.load()
        #expect(loaded.map(\.name) == ["Europe", "Japon, vérifiés"])
        let reloaded = loaded.first { $0.id == filter.id }
        #expect(reloaded?.name == filter.name)
        #expect(reloaded?.settings == filter.settings)
    }
}
