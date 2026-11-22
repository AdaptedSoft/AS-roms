import Foundation
import Testing
@testable import RomCore

/// Vérifications transversales de la recette (lot 7a) : réseau limité, textes traduits, clones APFS.
@Suite("Recette (lot 7)")
struct RecetteTests {
    /// Racine du dépôt, déduite de l'emplacement de ce fichier.
    static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    static func swiftFiles(under folder: String) -> [URL] {
        let root = repositoryRoot.appendingPathComponent(folder)
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    @Test("NF-10 : le code ne connaît que les hôtes du point 3 (DAT, images) et aucune télémétrie")
    func allowedHostsOnly() throws {
        let allowed: Set<String> = [
            "redump.org", "raw.githubusercontent.com", "api.github.com", "thumbnails.libretro.com",
            "api.screenscraper.fr", "screenscraper.fr", "neoclone.screenscraper.fr",
            // Liens ouverts dans le navigateur par l'utilisateur, jamais contactés par l'application.
            "datomatic.no-intro.org", "www.tosecdev.org", "www.progettosnaps.net", "www.no-intro.org", "www.logiqx.com", "neo-source.com",
            "docs.swift.org", "www.anthropic.com", "neo-source.com",
        ]
        let pattern = try NSRegularExpression(pattern: #"https?://([A-Za-z0-9.-]+)"#)
        var offenders: [String] = []
        for file in Self.swiftFiles(under: "RomCore/Sources") + Self.swiftFiles(under: "Gestionnaire ROMS") {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let host = String(text[Range(match.range(at: 1), in: text)!])
                if !allowed.contains(host) { offenders.append(file.lastPathComponent + " : " + host) }
            }
        }
        #expect(offenders.isEmpty, "\(offenders)")
        // Les hôtes dynamiques (URLComponents.host = …) sont ceux des constantes contrôlées par les tests dédiés.
        #expect(ArcadeCatalog.allowedHosts == ["raw.githubusercontent.com", "api.github.com"])
        #expect(LibretroThumbnails.host == "thumbnails.libretro.com")
        #expect(ScreenScraperAPI.host == "api.screenscraper.fr")
        #expect(RedumpCatalog.baseURL.host == "redump.org")
    }

    @Test("NF-14 : aucune phrase codée en dur dans les vues (les textes passent par les clés de traduction)")
    func noHardCodedSentences() throws {
        // Un texte littéral avec un espace et une minuscule accentuée ou un mot français courant trahit une phrase non traduite.
        let pattern = try NSRegularExpression(pattern: #"Text\("([^"\\]*[ ][^"\\]*)"\)"#)
        var offenders: [String] = []
        for file in Self.swiftFiles(under: "Gestionnaire ROMS/Views") {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let literal = String(text[Range(match.range(at: 1), in: text)!])
                // Une clé de traduction n'a pas d'espace ; « %@ » et les interpolations sont des clés avec arguments.
                // Un séparateur sans lettre (« / ») n'est pas une phrase.
                if literal.contains(" "), !literal.contains("\\("), !literal.hasPrefix("%"), literal.contains(where: \.isLetter) {
                    offenders.append(file.lastPathComponent + " : " + literal)
                }
            }
        }
        #expect(offenders.isEmpty, "\(offenders)")
        // Chaque clé a bien ses deux langues.
        let data = try Data(contentsOf: Self.repositoryRoot.appendingPathComponent("Gestionnaire ROMS/Resources/Localizable.xcstrings"))
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let strings = json["strings"] as! [String: Any]
        var missing: [String] = []
        for (key, value) in strings {
            let localizations = (value as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
            if localizations["fr"] == nil || localizations["en"] == nil { missing.append(key) }
        }
        #expect(missing.isEmpty, "\(missing.prefix(20))")
        #expect(strings.count > 800)
    }

    @Test("NF-14 (cœur et journal) : messages d'erreur et problèmes d'analyse traduits en français et en anglais ; aucun détail de journal en dur")
    func coreAndJournalTexts() throws {
        func strings(_ language: String) throws -> [String: String] {
            let url = Self.repositoryRoot.appendingPathComponent("RomCore/Sources/RomCore/Resources/\(language).lproj/Localizable.strings")
            let text = try String(contentsOf: url, encoding: .utf8)
            let pattern = try NSRegularExpression(pattern: #"^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";$"#, options: [.anchorsMatchLines])
            var result: [String: String] = [:]
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                result[String(text[Range(match.range(at: 1), in: text)!])] = String(text[Range(match.range(at: 2), in: text)!])
            }
            return result
        }
        let french = try strings("fr"), english = try strings("en")
        #expect(french.count > 40)
        #expect(Set(french.keys) == Set(english.keys))
        // Même nombre d'arguments dans les deux langues.
        for (key, value) in french {
            #expect(value.components(separatedBy: "%@").count == english[key]?.components(separatedBy: "%@").count, "\(key)")
        }

        let keyPattern = try NSRegularExpression(pattern: #"CoreText\.text\("([^"]+)""#)
        let errorBlock = try NSRegularExpression(pattern: #"errorDescription: String\? \{(.*?)\n    \}"#, options: [.dotMatchesLineSeparators])
        var missingKeys: [String] = []
        var literals: [String] = []
        for file in Self.swiftFiles(under: "RomCore/Sources/RomCore") {
            let text = try String(contentsOf: file, encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            for match in keyPattern.matches(in: text, range: range) {
                let key = String(text[Range(match.range(at: 1), in: text)!])
                if french[key] == nil { missingKeys.append(file.lastPathComponent + " : " + key) }
            }
            // Un message d'erreur ou un problème d'analyse écrit en toutes lettres dans le code.
            for match in errorBlock.matches(in: text, range: range) {
                let block = String(text[Range(match.range(at: 1), in: text)!])
                if block.contains(": \"") { literals.append(file.lastPathComponent + " : errorDescription") }
            }
            if text.contains("message: \"") { literals.append(file.lastPathComponent + " : message") }
        }
        #expect(missingKeys.isEmpty, "\(missingKeys)")
        #expect(literals.isEmpty, "\(literals)")

        // Journal de l'application : un détail ne contient que des données, ou passe par une clé de traduction.
        let detailPattern = try NSRegularExpression(pattern: #"details: "((?:[^"\\]|\\.)*)""#)
        let interpolation = try NSRegularExpression(pattern: #"\\\([^)]*\)"#)
        var hardCoded: [String] = []
        for file in Self.swiftFiles(under: "Gestionnaire ROMS") {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in detailPattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                var literal = String(text[Range(match.range(at: 1), in: text)!])
                literal = interpolation.stringByReplacingMatches(in: literal, range: NSRange(literal.startIndex..., in: literal), withTemplate: "")
                for properName in ["Redump", "GitHub", "ScreenScraper"] { literal = literal.replacingOccurrences(of: properName, with: "") }
                if literal.contains(where: \.isLetter) { hardCoded.append(file.lastPathComponent + " : " + literal) }
            }
        }
        #expect(hardCoded.isEmpty, "\(hardCoded)")
    }

    @Test("P-10 : le rapport garde l'empreinte des dossiers analysés ; elle change quand une source ou un dossier BIOS change")
    func scanSignature() throws {
        var project = Project(name: "Test")
        project.addSource(SourceFolder(path: "/roms/nes"))
        let first = project.scanSignature
        let report = AnalysisReport.make(projectID: project.id, scan: ScanResult(level: .quick), dat: nil, datID: nil, sourceSignature: first)
        #expect(report.sourceSignature == first)
        let decoded = try JSONCoding.decoder.decode(AnalysisReport.self, from: JSONCoding.lineEncoder.encode(report))
        #expect(decoded.sourceSignature == first)
        project.addSource(SourceFolder(path: "/roms/nes2"))
        #expect(project.scanSignature != first)
        var other = Project(name: "Test")
        other.addSource(SourceFolder(path: "/roms/nes2"))
        other.addSource(SourceFolder(path: "/roms/nes"))
        // L'ordre d'ajout ne compte pas ; un dossier BIOS, si.
        #expect(other.scanSignature == project.scanSignature)
        other.addBiosFolder(SourceFolder(path: "/bios"))
        #expect(other.scanSignature != project.scanSignature)
        // Un rapport antérieur n'a pas d'empreinte : il n'est pas jugé périmé pour cette raison.
        let old = AnalysisReport.make(projectID: project.id, scan: ScanResult(level: .quick), dat: nil, datID: nil)
        #expect(old.sourceSignature == nil)
    }

    @Test("F-32 : copie par clone APFS, espace libre du volume quasi inchangé, source intacte si la copie est modifiée",
          .enabled(if: ProcessInfo.processInfo.environment["RECETTE_APFS"] != nil))
    func apfsClone() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        // Un fichier d'un gigaoctet, incompressible (pseudo-aléatoire par blocs).
        let gigabyte = 1 << 30
        let file = source.appendingPathComponent("gros.bin")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        let block = TestFixtures.bytes(count: 1 << 20, seed: 99)
        for _ in 0..<(gigabyte >> 20) { try handle.write(contentsOf: block) }
        try handle.close()
        let hashes = try SourceScanner.hashFile(at: file, level: .full).hashes
        func freeSpace() -> Int64 {
            (try? root.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity.map(Int64.init) ?? 0
        }
        let before = freeSpace()
        let item = PlannedItem(destination: "roms/x/gros.bin", gameName: "x", sourceID: nil, sourcePath: file.path, action: .copy, status: .new, size: Int64(gigabyte), expectedCRC32: hashes.crc32Hex, expectedSHA1: hashes.sha1)
        let plan = CopyPlan(targetPath: target.path, systemFolder: "x", items: [item], warnings: [], settings: OutputSettings(targetPath: target.path))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), environment: .fileSystem)
        let start = Date()
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
        let duration = Date().timeIntervalSince(start)
        let after = freeSpace()
        #expect(result.failedCount == 0)
        #expect(result.records.first?.cloned == true)
        let consumed = before - after
        print("F-32 : 1 Go copié par clone en \(duration) s ; espace consommé \(consumed / 1_000_000) Mo (avant \(before / 1_000_000) Mo, après \(after / 1_000_000) Mo)")
        // Le clone ne consomme pas l'espace du fichier (tolérance : 5 % du fichier, métadonnées et activité du système).
        #expect(consumed < Int64(gigabyte) / 20)
        // Modifier la copie laisse la source intacte.
        let copy = target.appendingPathComponent("roms/x/gros.bin")
        let editing = try FileHandle(forWritingTo: copy)
        try editing.seek(toOffset: 4096)
        try editing.write(contentsOf: Data([0xFF, 0xFF, 0xFF, 0xFF]))
        try editing.close()
        #expect(try SourceScanner.hashFile(at: file, level: .full).hashes == hashes)
        #expect(try SourceScanner.hashFile(at: copy, level: .full).hashes != hashes)
        try? FileManager.default.removeItem(at: root)
    }
}

/// Essai « jouable » de la recette (F-18, F-19) : reconstruit quelques sets arcade d'une vraie collection
/// avec un vrai DAT, dans un dossier de travail, pour les lancer ensuite dans un émulateur. Facultatif :
/// RECETTE_PLAY_DAT (fichier DAT), RECETTE_PLAY_SOURCES (dossiers séparés par « : », lus seulement),
/// RECETTE_PLAY_TARGET (dossier de travail vide).
@Suite("Recette : sets arcade reconstruits pour un essai de lancement (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["RECETTE_PLAY_DAT"] != nil))
struct RecettePlayTests {
    @Test("Clone Neo Geo, parent Neo Geo et clone hors Neo Geo reconstruits en non-merged, avec leur BIOS")
    func rebuild() async throws {
        let env = ProcessInfo.processInfo.environment
        let dat = try DatParser.parse(contentsOf: URL(fileURLWithPath: env["RECETTE_PLAY_DAT"]!))
        let target = URL(fileURLWithPath: env["RECETTE_PLAY_TARGET"]!, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let sources = env["RECETTE_PLAY_SOURCES"]!.split(separator: ":").map { ScanSource(id: UUID(), url: URL(fileURLWithPath: String($0), isDirectory: true), isBios: false) }
        let scan = await SourceScanner(maxConcurrency: 8).scan(sources: sources, level: .quick, cache: HashCache()) { _ in }
        let projectID = UUID()
        let report = AnalysisReport.make(projectID: projectID, scan: scan, dat: dat, datID: UUID())
        let arcade = try #require(report.arcade)
        print("Analyse : \(scan.roms.count) roms, jeux complets \(arcade.summary.gamesComplete)/\(arcade.summary.gamesTotal), organisation \(arcade.summary.layout.rawValue), BIOS \(arcade.summary.biosComplete)/\(arcade.summary.biosTotal)")
        let entries = GameCatalog.build(report: report, dat: dat)
        let complete = entries.filter { $0.arcade != nil && $0.isComplete && $0.romIDs.count > 0 }
        let games = dat.gamesByName()
        func usesNeoGeo(_ name: String) -> Bool {
            var current = games[name]?.romOf
            var hops = 0
            while let parent = current, hops < 6 { if parent == "neogeo" { return true }; current = games[parent]?.romOf; hops += 1 }
            return false
        }
        // Les plus petits d'abord, pour un essai rapide.
        let bySize = complete.sorted { $0.size < $1.size }
        var chosen: [GameEntry] = []
        if let entry = bySize.first(where: { $0.isClone && usesNeoGeo($0.name) }) { chosen.append(entry) }
        if let entry = bySize.first(where: { !$0.isClone && usesNeoGeo($0.name) }) { chosen.append(entry) }
        if let entry = bySize.first(where: { $0.isClone && !usesNeoGeo($0.name) && $0.size > 50_000 }) { chosen.append(entry) }
        if let entry = bySize.first(where: { !$0.isClone && !usesNeoGeo($0.name) && $0.size > 200_000 }) { chosen.append(entry) }
        #expect(!chosen.isEmpty)
        for entry in chosen {
            print("Choisi : \(entry.name) — \(entry.arcade?.description ?? "") — parent \(entry.cloneOf ?? "-") — Neo Geo \(usesNeoGeo(entry.name))")
        }
        var selection = SelectionSettings()
        selection.oneGame.enabled = false
        selection.arcade.list = ArcadeGameList(kind: .custom, title: "essai", names: chosen.map(\.name))
        // Seuls les sets choisis : la liste accepte aussi les clones d'un parent listé, on les écarte.
        selection.oneGame.alwaysExclude = Set(entries.filter { entry in !chosen.contains { $0.name == entry.name } }.map(\.name))
        let result = SelectionEngine.compute(entries: entries, settings: selection)
        let settings = OutputSettings(targetPath: target.path, profile: .retrobat)
        let plan = try #require(CopyPlanner.plan(report: report, entries: entries, selection: result, settings: settings, datName: dat.header.name, environment: .fileSystem, dat: dat))
        for item in plan.items { print("Plan : \(item.destination) (\(item.members.count) roms, \(item.notes.map(\.rawValue).joined(separator: ",")))") }
        #expect(plan.skippedSets.isEmpty, "\(plan.skippedSets)")
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, environment: .fileSystem)
        let done = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
        print("Consolidation : \(done.doneCount) fichiers écrits et vérifiés, \(done.failedCount) échecs \(done.records.compactMap(\.error))")
        #expect(done.failedCount == 0)
    }
}
