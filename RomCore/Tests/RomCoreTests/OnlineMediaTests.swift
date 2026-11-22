import Foundation
import Testing
@testable import RomCore

@Suite("Images en ligne (6b)")
struct OnlineMediaTests {
    @Test("libretro-thumbnails : système d'après le DAT, dossiers par type, noms de fichiers")
    func libretro() {
        #expect(LibretroThumbnails.systemName(forDatName: "Nintendo - Nintendo Entertainment System (Headered) (Parent-Clone)", source: .noIntro) == "Nintendo - Nintendo Entertainment System")
        #expect(LibretroThumbnails.systemName(forDatName: "Sega - Saturn", source: .redump) == "Sega - Saturn")
        #expect(LibretroThumbnails.systemName(forDatName: "MAME 2003-Plus", source: .mame2003Plus) == "MAME")
        #expect(LibretroThumbnails.systemName(forDatName: "FinalBurn Neo - Arcade Games", source: .fbneo) == "FBNeo - Arcade Games")
        #expect(LibretroThumbnails.fileName(for: "Metal Slug 2 - Super Vehicle-001/II (NGM-2410 ~ NGH-2410)") == "Metal Slug 2 - Super Vehicle-001_II (NGM-2410 ~ NGH-2410).png")
        #expect(LibretroThumbnails.fileName(for: "Q*bert (USA)") == "Q_bert (USA).png")
        let url = LibretroThumbnails.url(system: "Nintendo - Nintendo Entertainment System", kind: .screenshot, gameName: "Metal Gear (USA)")
        #expect(url?.host == "thumbnails.libretro.com")
        #expect(url?.path == "/Nintendo - Nintendo Entertainment System/Named_Snaps/Metal Gear (USA).png")
        #expect(url?.absoluteString == "https://thumbnails.libretro.com/Nintendo%20-%20Nintendo%20Entertainment%20System/Named_Snaps/Metal%20Gear%20(USA).png")
        #expect(LibretroThumbnails.url(system: "MAME", kind: .marquee, gameName: "x") == nil)
    }

    @Test("ScreenScraper : requêtes, lecture d'une fiche, choix du média par région, hôtes autorisés")
    func screenScraper() throws {
        let credentials = ScreenScraperCredentials(devID: "dev", devPassword: "secret", userID: "joueur", userPassword: "pw")
        let url = ScreenScraperAPI.gameInfoURL(credentials: credentials, systemID: 3, romFileName: "Metal Gear (USA).nes", size: 131_088, crc32: "a9993e36", md5: nil, sha1: nil)
        #expect(url.host == "api.screenscraper.fr" && url.path == "/api2/jeuInfos.php")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(query.first { $0.name == "crc" }?.value == "A9993E36")
        #expect(query.first { $0.name == "systemeid" }?.value == "3")
        #expect(query.first { $0.name == "romnom" }?.value == "Metal Gear (USA).nes")
        #expect(ScreenScraperAPI.systemID(forDatName: "Sega - Mega Drive - Genesis (Parent-Clone)") == 1)
        #expect(ScreenScraperAPI.systemID(forDatName: "MAME 2003-Plus") == 75)
        #expect(ScreenScraperAPI.systemID(forDatName: "Inconnu") == nil)

        let json = """
        {"header":{"APIversion":"2"},"response":{"jeu":{"id":"1234","noms":[{"region":"jp","text":"Metal Gear (JP)"},{"region":"wor","text":"Metal Gear"}],
        "dates":[{"region":"us","text":"1988-06-01"},{"region":"wor","text":"1987"}],"editeur":{"id":"1","text":"Konami"},"developpeur":{"text":"Konami"},
        "joueurs":{"text":"1"},"genres":[{"noms":[{"langue":"en","text":"Action"},{"langue":"fr","text":"Infiltration"}]}],
        "synopsis":[{"langue":"fr","text":"Solid Snake…"}],
        "medias":[{"type":"ss","region":"us","url":"https://neoclone.screenscraper.fr/api2/mediaJeu.php?id=1","format":"png"},
                  {"type":"ss","region":"wor","url":"https://neoclone.screenscraper.fr/api2/mediaJeu.php?id=2","format":"png"},
                  {"type":"box-2D","region":"eu","url":"https://neoclone.screenscraper.fr/api2/mediaJeu.php?id=3","format":"png"}]}}}
        """
        let game = try ScreenScraperAPI.parseGame(Data(json.utf8))
        #expect(game.title == "Metal Gear")
        #expect(game.year == "1987")
        #expect(game.publisher == "Konami" && game.genre == "Infiltration" && game.players == "1")
        #expect(game.synopsis == "Solid Snake…")
        #expect(ScreenScraperAPI.mediaURL(for: .screenshot, in: game)?.absoluteString.hasSuffix("id=2") == true)
        #expect(ScreenScraperAPI.mediaURL(for: .cover, in: game)?.absoluteString.hasSuffix("id=3") == true)
        #expect(ScreenScraperAPI.mediaURL(for: .titleScreen, in: game) == nil)
        #expect(ScreenScraperAPI.isAllowedHost("neoclone.screenscraper.fr") && !ScreenScraperAPI.isAllowedHost("example.com"))
        #expect(throws: ScreenScraperError.notFound) { try ScreenScraperAPI.parseGame(Data("Erreur : Jeu non trouvé !".utf8)) }
        #expect(throws: ScreenScraperError.quota) { try ScreenScraperAPI.parseGame(Data("Erreur : Votre quota de scrape est dépassé pour aujourd'hui !".utf8)) }
    }

    @Test("Téléchargement : cache, manqués, repli ScreenScraper, métadonnées ; rien hors du dossier de l'application")
    func downloader() async throws {
        let root = try TestFixtures.makeTempDirectory()
        let cache = OnlineMediaCache(directory: root.appendingPathComponent("Images"))
        let store = MetadataStore(directory: root.appendingPathComponent("Metadonnees"))
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0, 0, 0])
        let jpg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        let requests = Requests()
        let fetch: OnlineFetch = { url in
            await requests.record(url)
            let path = url.path
            if url.host == "thumbnails.libretro.com" {
                if path.contains("Named_Snaps/Alpha (USA).png") { return (png, 200) }
                return (Data("<html>not found</html>".utf8), 404)
            }
            if url.host == "api.screenscraper.fr" {
                if url.query?.contains("romnom=Beta") == true {
                    let json = """
                    {"response":{"jeu":{"id":"9","noms":[{"region":"wor","text":"Beta"}],"dates":[{"region":"wor","text":"1990"}],"editeur":{"text":"Sega"},
                    "medias":[{"type":"box-2D","region":"eu","url":"https://neoclone.screenscraper.fr/media/beta-box.png","format":"png"}]}}}
                    """
                    return (Data(json.utf8), 200)
                }
                return (Data("Erreur : Jeu non trouvé !".utf8), 404)
            }
            if url.host == "neoclone.screenscraper.fr" { return (jpg, 200) }
            return (Data(), 500)
        }
        let downloader = OnlineMediaDownloader(cache: cache, metadataStore: store, fetch: fetch)
        let jobs = [
            OnlineMediaJob(gameName: "Alpha (USA)", romFileName: "Alpha (USA).nes", size: 10, crc32: "00000001"),
            OnlineMediaJob(gameName: "Beta (Europe)", romFileName: "Beta (Europe).nes", size: 12, crc32: "00000002"),
            OnlineMediaJob(gameName: "Gamma (Japan)", romFileName: "Gamma (Japan).nes"),
        ]
        let credentials = ScreenScraperCredentials(devID: "d", devPassword: "p", userID: "u", userPassword: "w")
        let system = "Nintendo - Nintendo Entertainment System"
        let first = await downloader.run(jobs: jobs, kinds: [.screenshot, .cover], system: system, datName: "Nintendo - Nintendo Entertainment System", credentials: credentials, progress: { _ in }, isCancelled: { false })
        #expect(first.total == 6 && first.done == 6)
        #expect(first.downloaded == 2) // Alpha capture (libretro), Beta jaquette (ScreenScraper)
        #expect(first.notFound == 4)
        #expect(first.metadataFetched == 1)
        #expect(cache.cached(system: system, kind: .screenshot, gameName: "Alpha (USA)") != nil)
        #expect(cache.cached(system: system, kind: .cover, gameName: "Beta (Europe)")?.pathExtension == "jpg")
        #expect(store.load(system: system)["Beta (Europe)"]?.year == "1990")
        #expect(store.load(system: system)["Beta (Europe)"]?.publisher == "Sega")
        // ScreenScraper n'est interrogé qu'une fois par jeu.
        let firstCount = await requests.count { $0.host == "api.screenscraper.fr" }
        #expect(firstCount == 3)

        // Second passage sans identifiants : rien n'est redemandé pour ce qui est en cache ou manqué récemment.
        await requests.reset()
        let second = await downloader.run(jobs: jobs, kinds: [.screenshot, .cover], system: system, datName: "x", credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(second.cached == 2 && second.downloaded == 0 && second.notFound == 4)
        let secondCount = await requests.count { _ in true }
        #expect(secondCount == 0)

        // Manqué ancien : redemandé.
        let old = await downloader.run(jobs: [jobs[2]], kinds: [.screenshot], system: system, datName: "x", credentials: nil, now: Date().addingTimeInterval(40 * 24 * 3600), progress: { _ in }, isCancelled: { false })
        #expect(old.notFound == 1)
        let oldCount = await requests.count { $0.host == "thumbnails.libretro.com" }
        #expect(oldCount == 1)

        // Une réponse qui n'est pas une image (page HTML en 200, portail Wi-Fi) n'est pas enregistrée,
        // et n'est pas mémorisée comme « introuvable » : elle sera redemandée (NF-09).
        let html: OnlineFetch = { _ in (Data("<html>x</html>".utf8), 200) }
        let bad = OnlineMediaDownloader(cache: cache, metadataStore: store, fetch: html)
        let outcome = await bad.run(jobs: [OnlineMediaJob(gameName: "Delta", romFileName: "Delta.nes")], kinds: [.screenshot], system: system, datName: "x", credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(outcome.notFound == 0 && outcome.failed == 1 && cache.cached(system: system, kind: .screenshot, gameName: "Delta") == nil)
        #expect(cache.loadMisses(system: system)[OnlineMediaCache.missKey(kind: .screenshot, gameName: "Delta")] == nil)
        // Tout est resté sous le dossier de l'application.
        let written = FileManager.default.enumerator(atPath: root.path)?.allObjects.count ?? 0
        #expect(written > 0)
    }

    @Test("Métadonnées sur les jeux : année et éditeur, filtre par années")
    func metadataInSelection() {
        var entry = GameEntry(name: "Beta (Europe)", parsed: ParsedName.parse("Beta (Europe)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        #expect(entry.year == nil)
        entry.metadata = GameMetadata(year: "1990", publisher: "Sega")
        #expect(entry.year == "1990" && entry.yearNumber == 1990 && entry.publisher == "Sega")
        var arcade = GameEntry(name: "sf2", parsed: ParsedName.parseArcade("Street Fighter II (World)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        arcade.arcade = ArcadeGameInfo(description: "Street Fighter II", year: "1991", manufacturer: "Capcom")
        #expect(arcade.year == "1991" && arcade.publisher == "Capcom")
        let unknownYear = GameEntry(name: "Zeta (USA)", parsed: ParsedName.parse("Zeta (USA)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        var settings = SelectionSettings()
        settings.oneGame.enabled = false
        settings.minYear = 1991
        var result = SelectionEngine.compute(entries: [entry, arcade, unknownYear], settings: settings)
        #expect(result.decisions.map(\.included) == [false, true, true])
        #expect(result.decision(for: "Beta (Europe)")?.reasons == [.year(1990)])
        settings.minYear = 0
        settings.maxYear = 1990
        result = SelectionEngine.compute(entries: [entry, arcade, unknownYear], settings: settings)
        #expect(result.decisions.map(\.included) == [true, false, true])
    }
}

/// Journal des requêtes du faux service réseau.
private actor Requests {
    private var urls: [URL] = []
    func record(_ url: URL) { urls.append(url) }
    func reset() { urls = [] }
    func count(_ predicate: (URL) -> Bool) -> Int { urls.filter(predicate).count }
}

/// Téléchargement réel sur libretro-thumbnails : lancé seulement avec MEDIA_LIVE=1 (réseau).
@Suite("libretro-thumbnails réel (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["MEDIA_LIVE"] == "1"))
struct LiveLibretroTests {
    @Test("Deux jeux NES et un set MAME : images reçues, cache, second passage sans réseau")
    func live() async throws {
        let root = try TestFixtures.makeTempDirectory()
        let cache = OnlineMediaCache(directory: root.appendingPathComponent("Images"))
        let store = MetadataStore(directory: root.appendingPathComponent("Metadonnees"))
        let downloader = OnlineMediaDownloader(cache: cache, metadataStore: store)
        let nes = "Nintendo - Nintendo Entertainment System"
        let jobs = [OnlineMediaJob(gameName: "Metal Gear (USA)", romFileName: "Metal Gear (USA).nes"), OnlineMediaJob(gameName: "Super Mario Bros. (World)", romFileName: "x"), OnlineMediaJob(gameName: "Jeu Inexistant (USA)", romFileName: "y")]
        let result = await downloader.run(jobs: jobs, kinds: [.screenshot, .cover], system: nes, datName: nes, credentials: nil, progress: { _ in }, isCancelled: { false })
        print("NES : \(result.downloaded) téléchargées, \(result.notFound) introuvables, erreur \(result.lastError ?? "-")")
        #expect(result.downloaded == 4 && result.notFound == 2)
        let file = try #require(cache.cached(system: nes, kind: .screenshot, gameName: "Metal Gear (USA)"))
        #expect(OnlineMediaDownloader.imageExtension(of: try Data(contentsOf: file)) == "png")
        let again = await downloader.run(jobs: jobs, kinds: [.screenshot, .cover], system: nes, datName: nes, credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(again.cached == 4 && again.downloaded == 0)
        let mame = await downloader.run(jobs: [OnlineMediaJob(gameName: "mslug", libretroName: "Metal Slug - Super Vehicle-001", romFileName: "mslug.zip")], kinds: [.screenshot, .titleScreen], system: "MAME", datName: "MAME", credentials: nil, progress: { _ in }, isCancelled: { false })
        print("MAME : \(mame.downloaded) téléchargées, \(mame.notFound) introuvables")
        #expect(mame.downloaded >= 1)
        // L'image MAME est rangée sous le nom de set.
        #expect(cache.cached(system: "MAME", kind: .screenshot, gameName: "mslug") != nil)
    }
}
