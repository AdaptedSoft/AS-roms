import Foundation
import Testing
@testable import RomCore

private actor Requests {
    var all: [URLRequest] = []
    func record(_ request: URLRequest) { all.append(request) }
    var count: Int { all.count }
}

private func answer(_ url: URL, status: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [:])!
}

@Suite("Recherche de mise à jour (F-36)")
struct UpdateTests {
    private let source = UpdateSource(path: "exemple/gestionnaire-roms")!

    private func transport(status: Int = 200, body: String, requests: Requests? = nil) -> NetworkGate.Transport {
        { request in
            await requests?.record(request)
            return (Data(body.utf8), answer(request.url!, status: status))
        }
    }

    @Test("Numéros de version : lecture et comparaison")
    func versions() throws {
        #expect(AppVersion("1.0")! == AppVersion("1.0.0")!)
        #expect(AppVersion("v1.2")! == AppVersion("1.2")!)
        #expect(AppVersion("0.1.0")! < AppVersion("1.0")!)
        #expect(AppVersion("1.0")! < AppVersion("1.0.1")!)
        #expect(AppVersion("1.9")! < AppVersion("1.10")!)
        #expect(AppVersion("1.10")! < AppVersion("2")!)
        #expect(!(AppVersion("1.0.0")! < AppVersion("1.0")!))
        #expect(AppVersion("1.1-beta")! == AppVersion("1.1")!)
        #expect(AppVersion(" V2.0.1 ")?.description == "2.0.1")
        for wrong in ["", "v", "version 2", "1..2", "1.x", "1.2.3.4.5", "-1", "1,2", "12345678901"] {
            #expect(AppVersion(wrong) == nil, "\(wrong)")
        }
    }

    @Test("Dépôt de publication : adresses formées, page de téléchargement contrôlée")
    func updateSource() throws {
        #expect(source.latestReleaseURL.absoluteString == "https://api.github.com/repos/exemple/gestionnaire-roms/releases/latest")
        #expect(source.releasesPage.absoluteString == "https://github.com/exemple/gestionnaire-roms/releases")
        // L'adresse interrogée est une adresse déjà autorisée par le garde-fou (liste inchangée).
        #expect(NetworkGate.isAllowed(source.latestReleaseURL))
        #expect(NetworkGate.allowedHosts.contains(UpdateSource.apiHost))
        for wrong in ["", "exemple", "exemple/", "/depot", "a/b/c", "exemple/dépôt", "ex emple/depot", "exemple/..", "exemple/depot?x=1"] {
            #expect(UpdateSource(path: wrong) == nil, "\(wrong)")
        }
        #expect(source.isDownloadPage(URL(string: "https://github.com/exemple/gestionnaire-roms/releases/tag/v1.1")!))
        #expect(source.isDownloadPage(URL(string: "https://github.com/Exemple/Gestionnaire-ROMS/releases")!))
        for wrong in [
            "http://github.com/exemple/gestionnaire-roms/releases",
            "https://github.com/autre/gestionnaire-roms/releases/tag/v1.1",
            "https://github.com/exemple/gestionnaire-roms-faux/releases",
            "https://github.com/exemple/gestionnaire-roms/releasesX",
            "https://github.com.example.net/exemple/gestionnaire-roms/releases",
            "https://user@github.com/exemple/gestionnaire-roms/releases",
            "https://example.com/telechargement",
            "file:///Applications",
        ] {
            #expect(!source.isDownloadPage(URL(string: wrong)!), "\(wrong)")
        }
    }

    @Test("F-36 : « à jour » quand la version publiée est égale ou antérieure")
    func upToDate() async throws {
        let same = UpdateChecker(source: source, transport: transport(body: #"{"tag_name":"v1.0","html_url":"https://github.com/exemple/gestionnaire-roms/releases/tag/v1.0"}"#))
        #expect(try await same.check(installed: "1.0.0") == .upToDate(installed: AppVersion("1.0")!, latest: AppVersion("1.0")!))
        let older = UpdateChecker(source: source, transport: transport(body: #"{"tag_name":"1.0"}"#))
        #expect(try await older.check(installed: "1.1") == .upToDate(installed: AppVersion("1.1")!, latest: AppVersion("1.0")!))
    }

    @Test("F-36 : « version X disponible » avec la page de téléchargement du dépôt")
    func available() async throws {
        let requests = Requests()
        let page = "https://github.com/exemple/gestionnaire-roms/releases/tag/v1.1"
        let checker = UpdateChecker(source: source, transport: transport(body: #"{"tag_name":"v1.1","html_url":"\#(page)","body":"notes"}"#, requests: requests))
        #expect(try await checker.check(installed: "1.0") == .available(installed: AppVersion("1.0")!, latest: AppVersion("1.1")!, page: URL(string: page)!))

        // Une seule requête, vers l'adresse prévue, sans rien sur l'utilisateur : ni corps, ni
        // paramètre, ni identifiant ; seulement le nom de l'application et le format attendu.
        let sent = await requests.all
        #expect(sent.count == 1)
        let request = try #require(sent.first)
        #expect(request.url == source.latestReleaseURL)
        #expect(request.url?.query == nil)
        #expect((request.httpMethod ?? "GET") == "GET")
        #expect(request.httpBody == nil && request.httpBodyStream == nil)
        #expect(request.allHTTPHeaderFields == ["User-Agent": "Gestionnaire ROMS", "Accept": "application/vnd.github+json"])

        // Une page annoncée qui n'est pas celle du dépôt n'est jamais ouverte : repli sur la page des versions.
        for foreign in ["https://example.com/malware.dmg", "http://github.com/exemple/gestionnaire-roms/releases/tag/v1.1", "https://github.com/autre/depot/releases/tag/v1.1"] {
            let other = UpdateChecker(source: source, transport: transport(body: #"{"tag_name":"v1.1","html_url":"\#(foreign)"}"#))
            #expect(try await other.check(installed: "1.0") == .available(installed: AppVersion("1.0")!, latest: AppVersion("1.1")!, page: source.releasesPage))
        }
        let noPage = UpdateChecker(source: source, transport: transport(body: #"{"tag_name":"v1.1"}"#))
        #expect(try await noPage.check(installed: "1.0") == .available(installed: AppVersion("1.0")!, latest: AppVersion("1.1")!, page: source.releasesPage))
    }

    @Test("F-36 : recherche impossible, message clair et aucun plantage")
    func failures() async throws {
        // Sans connexion : l'erreur du garde-fou, telle quelle.
        let offline = UpdateChecker(source: source, transport: { _ in throw URLError(.notConnectedToInternet) })
        await #expect(throws: NetworkError.offline) { _ = try await offline.check(installed: "1.0") }
        let slow = UpdateChecker(source: source, transport: { _ in throw URLError(.timedOut) })
        await #expect(throws: NetworkError.timedOut("api.github.com")) { _ = try await slow.check(installed: "1.0") }
        // Aucune publication (404), refus du serveur (403), réponse illisible.
        let none = UpdateChecker(source: source, transport: transport(status: 404, body: #"{"message":"Not Found"}"#))
        await #expect(throws: UpdateCheckError.notPublished) { _ = try await none.check(installed: "1.0") }
        let refused = UpdateChecker(source: source, transport: transport(status: 403, body: "{}"))
        await #expect(throws: UpdateCheckError.unavailable(403)) { _ = try await refused.check(installed: "1.0") }
        for body in ["<html>", "{}", #"{"tag_name":"dernière"}"#, #"{"tag_name":12}"#] {
            let unreadable = UpdateChecker(source: source, transport: transport(body: body))
            await #expect(throws: UpdateCheckError.unreadable) { _ = try await unreadable.check(installed: "1.0") }
        }
        // Un serveur qui renvoie ailleurs n'est pas suivi.
        let away: NetworkGate.Transport = { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": "https://example.net/latest"])!)
        }
        await #expect(throws: NetworkError.redirectRefused("example.net")) { _ = try await UpdateChecker(source: source, transport: away).check(installed: "1.0") }
    }

    @Test("F-36 : dépôt non renseigné, aucune connexion n'est ouverte")
    func notConfigured() async throws {
        let requests = Requests()
        let checker = UpdateChecker(source: nil, transport: transport(body: "{}", requests: requests))
        await #expect(throws: UpdateCheckError.notPublished) { _ = try await checker.check(installed: "1.0") }
        #expect(await requests.count == 0)
    }

    @Test("Messages de la recherche dans les deux langues, sans clé brute")
    func messages() throws {
        for language in ["fr", "en"] {
            let path = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["error.update.notPublished", "error.update.unavailable %@", "error.update.unreadable"] {
                #expect(bundle.localizedString(forKey: key, value: "?", table: nil) != "?", "\(language) : \(key)")
            }
        }
        for error in [UpdateCheckError.notPublished, .unavailable(403), .unreadable] {
            #expect(error.localizedDescription.hasPrefix("error.") == false)
        }
        #expect(UpdateCheckError.unavailable(403).localizedDescription.contains("403"))
    }

    @Test("F-36 : la recherche ne part que de la commande (balayage du code de l'application)")
    func onlyOnDemand() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let app = root.appendingPathComponent("Gestionnaire ROMS")
        let enumerator = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        var checkerUsers: Set<String> = []
        var callers: Set<String> = []
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains("UpdateChecker(") { checkerUsers.insert(file.lastPathComponent) }
            if text.contains("checkForUpdates()") { callers.insert(file.lastPathComponent) }
        }
        // Un seul endroit interroge le serveur, et seule la fenêtre de mise à jour le déclenche.
        #expect(checkerUsers == ["AppModel+Update.swift"])
        #expect(callers == ["AppModel+Update.swift", "UpdateView.swift"])
        // Dans cette fenêtre, la recherche n'est lancée que par un bouton : rien à l'ouverture.
        let view = try String(contentsOf: app.appendingPathComponent("Views/UpdateView.swift"), encoding: .utf8)
        for automatic in [".task", ".onAppear", ".onChange", "Timer", "init("] {
            #expect(!view.contains(automatic), "\(automatic)")
        }
    }
}

/// Le dépôt de l'application n'étant pas encore en ligne, l'essai réel se fait sur un dépôt public
/// connu, déjà contacté pour les DAT arcade : il vérifie que la vraie réponse de GitHub est bien lue.
@Suite("Recherche de mise à jour réelle par le garde-fou (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["UPDATE_LIVE"] == "1"))
struct UpdateLiveTests {
    @Test("La dernière version publiée d'un dépôt public est lue par la session gardée")
    func live() async throws {
        let source = try #require(UpdateSource(path: "libretro/RetroArch"))
        let newer = try await UpdateChecker(source: source).check(installed: "0.0.1")
        guard case .available(_, let latest, let page) = newer else {
            Issue.record("résultat inattendu : \(newer)")
            return
        }
        #expect(latest > AppVersion("1.0")!)
        #expect(source.isDownloadPage(page))
        let older = try await UpdateChecker(source: source).check(installed: "999.0")
        #expect(older == .upToDate(installed: AppVersion("999.0")!, latest: latest))
        // Un dépôt introuvable (comme celui de l'application avant sa mise en ligne) répond « aucune version publiée ».
        let empty = try #require(UpdateSource(path: "libretro/depot-absent-essai-gestionnaire-roms"))
        await #expect(throws: UpdateCheckError.notPublished) { _ = try await UpdateChecker(source: empty).check(installed: "1.0") }
    }
}
