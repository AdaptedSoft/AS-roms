import Foundation
import Testing
@testable import RomCore

/// Compte les requêtes arrivées jusqu'au transport (donc acceptées par le garde-fou).
private actor Calls {
    var urls: [URL] = []
    func record(_ url: URL?) { if let url { urls.append(url) } }
    var count: Int { urls.count }
}

private func response(_ url: URL, status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
}

@Suite("Garde-fou réseau et hors ligne (7b)")
struct NetworkTests {
    @Test("NF-10 : la liste du garde-fou est celle du point 3, et les téléchargeurs n'en sortent pas")
    func allowedList() {
        #expect(NetworkGate.allowedHosts == [
            "redump.org", "raw.githubusercontent.com", "api.github.com", "thumbnails.libretro.com",
            "api.screenscraper.fr", "screenscraper.fr", "neoclone.screenscraper.fr",
        ])
        #expect(NetworkGate.unencryptedHosts == ["redump.org"])
        #expect(ArcadeCatalog.allowedHosts.isSubset(of: NetworkGate.allowedHosts))
        #expect(NetworkGate.allowedHosts.contains(LibretroThumbnails.host))
        #expect(NetworkGate.allowedHosts.contains(ScreenScraperAPI.host))
        for system in RedumpCatalog.systems { #expect(NetworkGate.isAllowed(RedumpCatalog.url(for: system))) }
        for item in ArcadeCatalog.fbneoFallback {
            #expect(NetworkGate.isAllowed(item.downloadURL))
            #expect(NetworkGate.isAllowed(item.commitsURL))
        }
        #expect(NetworkGate.isAllowed(LibretroThumbnails.url(system: "Nintendo - Nintendo Entertainment System", kind: .screenshot, gameName: "Alpha (USA)")))
    }

    @Test("NF-10 : adresse hors liste ou non chiffrée refusée avant toute connexion")
    func refusedBeforeConnecting() async throws {
        let calls = Calls()
        let transport: NetworkGate.Transport = { request in
            await calls.record(request.url)
            return (Data(), response(request.url!, status: 200))
        }
        for address in ["https://example.com/x", "https://www.google-analytics.com/collect", "https://redump.org.example.com/datfile/psx/", "https://evil-thumbnails.libretro.com/a.png"] {
            await #expect(throws: NetworkError.self) {
                _ = try await NetworkGate.data(for: URLRequest(url: URL(string: address)!), transport: transport)
            }
            #expect(!NetworkGate.isAllowed(URL(string: address)))
        }
        // Non chiffré : refusé partout, sauf redump.org qui ne propose pas le https.
        await #expect(throws: NetworkError.insecure("thumbnails.libretro.com")) {
            _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "http://thumbnails.libretro.com/a.png")!), transport: transport)
        }
        await #expect(throws: NetworkError.hostNotAllowed("example.com")) {
            _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "https://example.com/x")!), transport: transport)
        }
        #expect(await calls.count == 0)
        _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "http://redump.org/datfile/psx/")!), transport: transport)
        _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "https://api.github.com/repos/x")!), transport: transport)
        #expect(await calls.count == 2)
    }

    @Test("NF-10 : un renvoi vers une adresse hors liste n'est pas suivi")
    func redirectRefused() async throws {
        let away: NetworkGate.Transport = { request in
            (Data(), response(request.url!, status: 302, headers: ["Location": "https://tracker.example.net/pixel"]))
        }
        await #expect(throws: NetworkError.redirectRefused("tracker.example.net")) {
            _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "https://thumbnails.libretro.com/a.png")!), transport: away)
        }
        // Réponse finale venue d'ailleurs (renvoi suivi malgré tout) : refusée aussi.
        let elsewhere: NetworkGate.Transport = { _ in (Data(), response(URL(string: "https://cdn.example.net/a.png")!, status: 200)) }
        await #expect(throws: NetworkError.redirectRefused("cdn.example.net")) {
            _ = try await NetworkGate.data(for: URLRequest(url: URL(string: "https://thumbnails.libretro.com/a.png")!), transport: elsewhere)
        }
        // Renvoi à l'intérieur de la liste : accepté.
        let inside: NetworkGate.Transport = { _ in (Data([1]), response(URL(string: "https://neoclone.screenscraper.fr/a.png")!, status: 200)) }
        let (data, http) = try await NetworkGate.data(for: URLRequest(url: URL(string: "https://screenscraper.fr/a.png")!), transport: inside)
        #expect(data.count == 1 && http.statusCode == 200)
    }

    @Test("NF-10 : aucune connexion ouverte ailleurs que dans le garde-fou (balayage du code)")
    func singleNetworkDoor() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let forbidden = ["URLSession", "NSURLConnection", "CFNetwork", "import Network", "NWConnection", "URLDownload", "WKWebView", "Data(contentsOf: URL(string", "String(contentsOf: URL(string"]
        var offenders: [String] = []
        var scanned = 0
        for folder in ["RomCore/Sources", "Gestionnaire ROMS"] {
            guard let enumerator = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in enumerator where file.pathExtension == "swift" && file.lastPathComponent != "NetworkGate.swift" {
                scanned += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                for word in forbidden where text.contains(word) { offenders.append(file.lastPathComponent + " : " + word) }
            }
        }
        #expect(scanned > 60)
        #expect(offenders.isEmpty, "\(offenders)")
    }

    @Test("NF-09 : pannes traduites en messages clairs, en français et en anglais")
    func offlineMessages() async throws {
        let offline: NetworkGate.Transport = { _ in throw URLError(.notConnectedToInternet) }
        let url = URL(string: "https://raw.githubusercontent.com/x")!
        await #expect(throws: NetworkError.offline) { _ = try await NetworkGate.data(for: URLRequest(url: url), transport: offline) }
        await #expect(throws: NetworkError.timedOut("raw.githubusercontent.com")) {
            _ = try await NetworkGate.data(for: URLRequest(url: url), transport: { _ in throw URLError(.timedOut) })
        }
        await #expect(throws: NetworkError.unreachable("raw.githubusercontent.com")) {
            _ = try await NetworkGate.data(for: URLRequest(url: url), transport: { _ in throw URLError(.cannotFindHost) })
        }
        await #expect(throws: CancellationError.self) {
            _ = try await NetworkGate.data(for: URLRequest(url: url), transport: { _ in throw URLError(.cancelled) })
        }
        // Les téléchargeurs de DAT rendent ces mêmes erreurs, sans plantage.
        await #expect(throws: NetworkError.offline) { _ = try await RedumpDownloader(transport: offline).download(RedumpCatalog.systems[0]) }
        await #expect(throws: NetworkError.offline) { _ = try await ArcadeDownloader(transport: offline).download(ArcadeCatalog.fbneoFallback[0]) }
        // Hors ligne, la liste FBNeo de secours est proposée.
        #expect(await ArcadeDownloader(transport: offline).listFBNeo() == ArcadeCatalog.fbneoFallback)
        // Chaque message existe dans les deux langues, sans clé brute.
        let errors: [NetworkError] = [.offline, .unreachable("h"), .timedOut("h"), .hostNotAllowed("h"), .insecure("h"), .redirectRefused("h"), .other("d")]
        for language in ["fr", "en"] {
            let path = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["error.network.offline", "error.network.unreachable %@", "error.network.timedOut %@", "error.network.hostNotAllowed %@", "error.network.insecure %@", "error.network.redirect %@", "error.network.other %@", "error.network.unexpected %@"] {
                #expect(bundle.localizedString(forKey: key, value: "?", table: nil) != "?", "\(language) : \(key)")
            }
        }
        for error in errors { #expect(error.localizedDescription.hasPrefix("error.") == false) }
    }

    @Test("NF-09 : sans connexion, la recherche d'images s'arrête tout de suite et ne mémorise aucun « introuvable »")
    func imagesStopOffline() async throws {
        let root = try TestFixtures.makeTempDirectory()
        let cache = OnlineMediaCache(directory: root.appendingPathComponent("Images"))
        let store = MetadataStore(directory: root.appendingPathComponent("Metadonnees"))
        let system = "Nintendo - Nintendo Entertainment System"
        let jobs = (1...50).map { OnlineMediaJob(gameName: "Jeu \($0)", romFileName: "Jeu \($0).nes") }
        let calls = Calls()
        let offline: OnlineFetch = { url in
            await calls.record(url)
            throw NetworkError.offline
        }
        let result = await OnlineMediaDownloader(cache: cache, metadataStore: store, fetch: offline)
            .run(jobs: jobs, kinds: [.screenshot, .cover], system: system, datName: system, credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(result.interrupted)
        #expect(await calls.count == 1)
        #expect(result.failed == 1 && result.notFound == 0 && result.downloaded == 0)
        #expect(result.lastError == NetworkError.offline.localizedDescription)
        #expect(cache.loadMisses(system: system).isEmpty)

        // Serveur injoignable : arrêt après quelques essais d'affilée, pas après des milliers.
        let calls2 = Calls()
        let down: OnlineFetch = { url in
            await calls2.record(url)
            throw NetworkError.timedOut("thumbnails.libretro.com")
        }
        let second = await OnlineMediaDownloader(cache: cache, metadataStore: store, fetch: down)
            .run(jobs: jobs, kinds: [.screenshot], system: system, datName: system, credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(second.interrupted)
        #expect(await calls2.count == OnlineMediaDownloader.maxConsecutiveFailures)
        #expect(cache.loadMisses(system: system).isEmpty)
    }

    @Test("NF-09 : une panne du serveur n'est pas comptée comme « introuvable » ; un vrai 404 l'est")
    func serverErrorIsNotAMiss() async throws {
        let root = try TestFixtures.makeTempDirectory()
        let cache = OnlineMediaCache(directory: root.appendingPathComponent("Images"))
        let store = MetadataStore(directory: root.appendingPathComponent("Metadonnees"))
        let system = "Nintendo - Nintendo Entertainment System"
        let fetch: OnlineFetch = { url in
            if url.path.contains("Panne") { return (Data("Service Unavailable".utf8), 503) }
            return (Data("not found".utf8), 404)
        }
        let jobs = [OnlineMediaJob(gameName: "Panne", romFileName: "Panne.nes"), OnlineMediaJob(gameName: "Absent", romFileName: "Absent.nes")]
        let result = await OnlineMediaDownloader(cache: cache, metadataStore: store, fetch: fetch)
            .run(jobs: jobs, kinds: [.screenshot], system: system, datName: system, credentials: nil, progress: { _ in }, isCancelled: { false })
        #expect(result.failed == 1 && result.notFound == 1 && !result.interrupted)
        let misses = cache.loadMisses(system: system)
        #expect(misses[OnlineMediaCache.missKey(kind: .screenshot, gameName: "Panne")] == nil)
        #expect(misses[OnlineMediaCache.missKey(kind: .screenshot, gameName: "Absent")] != nil)
    }
}

@Suite("Redump réel par le garde-fou (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["REDUMP_LIVE"] == "1"))
struct RedumpLiveTests {
    @Test("Un DAT Redump arrive par la session gardée (seule exception non chiffrée)")
    func live() async throws {
        let system = try #require(RedumpCatalog.systems.first { $0.slug == "naomi2" })
        let download = try await RedumpDownloader().download(system)
        #expect(download.fileName.hasSuffix(".zip"))
        #expect(download.data.prefix(2) == Data([0x50, 0x4B]))
    }
}
