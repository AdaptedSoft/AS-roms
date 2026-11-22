import Foundation

/// Erreurs réseau montrées à l'utilisateur (NF-09 : messages clairs hors ligne ; NF-10 : refus des
/// adresses hors liste).
public enum NetworkError: LocalizedError, Equatable, Sendable {
    /// Pas de connexion à Internet.
    case offline
    /// Serveur introuvable ou injoignable.
    case unreachable(String)
    /// Pas de réponse dans le délai.
    case timedOut(String)
    /// Adresse absente de la liste du point 3 de `SPEC.md` : aucune connexion n'est ouverte.
    case hostNotAllowed(String)
    /// Adresse non chiffrée (autre que https) : aucune connexion n'est ouverte.
    case insecure(String)
    /// Le serveur renvoie vers une adresse hors liste : le renvoi n'est pas suivi.
    case redirectRefused(String)
    /// Autre erreur de transport.
    case other(String)

    public var errorDescription: String? {
        switch self {
        case .offline: CoreText.text("error.network.offline")
        case .unreachable(let host): CoreText.text("error.network.unreachable %@", host)
        case .timedOut(let host): CoreText.text("error.network.timedOut %@", host)
        case .hostNotAllowed(let host): CoreText.text("error.network.hostNotAllowed %@", host)
        case .insecure(let host): CoreText.text("error.network.insecure %@", host)
        case .redirectRefused(let host): CoreText.text("error.network.redirect %@", host)
        case .other(let detail): CoreText.text("error.network.other %@", detail)
        }
    }

    /// Vrai quand la panne vient de la connexion ou du serveur, et non de la ressource demandée.
    public var isConnectivity: Bool {
        switch self {
        case .offline, .unreachable, .timedOut: true
        default: false
        }
    }
}

/// Garde-fou réseau (NF-10) : **seul point du code qui ouvre une connexion**. Toute requête passe par
/// `data(for:)`, qui refuse avant toute connexion une adresse absente de `allowedHosts` ou non
/// chiffrée (sauf `unencryptedHosts`), et ne suit un renvoi (redirection) que vers une adresse de la liste. La session est
/// éphémère : ni cookie, ni cache sur disque. Aucune télémétrie.
public enum NetworkGate {
    /// Les sources du point 3 de `SPEC.md`, et elles seules.
    public static let allowedHosts: Set<String> = [
        "redump.org",                    // DAT Redump
        "raw.githubusercontent.com",     // DAT MAME 2003-Plus et FBNeo
        "api.github.com",                // liste et date des DAT arcade
        "thumbnails.libretro.com",       // images libretro-thumbnails
        "api.screenscraper.fr",          // ScreenScraper : recherche
        "screenscraper.fr",              // ScreenScraper : médias
        "neoclone.screenscraper.fr",     // ScreenScraper : médias (miroir)
    ]

    /// Seule exception au chiffrement : redump.org ne propose pas le https (constat du 15 novembre 2026,
    /// port 443 fermé). Le DAT reçu est contrôlé (archive zip, puis lecture du DAT) avant tout import.
    public static let unencryptedHosts: Set<String> = ["redump.org"]

    /// Transport injectable pour les tests ; par défaut, la session gardée.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public static func isAllowed(_ url: URL?) -> Bool {
        (try? check(url)) != nil
    }

    /// Lève l'erreur correspondante si l'adresse n'est pas autorisée.
    public static func check(_ url: URL?) throws {
        let host = url?.host?.lowercased() ?? url?.absoluteString ?? "?"
        guard let url, let urlHost = url.host?.lowercased(), allowedHosts.contains(urlHost) else {
            throw NetworkError.hostNotAllowed(host)
        }
        let scheme = url.scheme?.lowercased()
        guard scheme == "https" || (scheme == "http" && unencryptedHosts.contains(urlHost)) else { throw NetworkError.insecure(host) }
    }

    /// Exécute une requête vers une adresse autorisée. Les erreurs de transport sont traduites en
    /// `NetworkError` ; une annulation reste une `CancellationError`.
    public static func data(for request: URLRequest, transport: Transport? = nil) async throws -> (Data, HTTPURLResponse) {
        try check(request.url)
        let host = request.url?.host ?? "?"
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await (transport ?? guardedTransport)(request)
        } catch let error as NetworkError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            throw translate(error, host: host)
        } catch {
            throw NetworkError.other(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw NetworkError.other(host) }
        // Un renvoi non suivi arrive ici tel quel : c'est qu'il visait une adresse hors liste.
        if (300..<400).contains(http.statusCode), http.statusCode != 304 {
            let location = http.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0, relativeTo: request.url) }
            throw NetworkError.redirectRefused(location?.host ?? location?.absoluteString ?? host)
        }
        // La réponse finale doit elle aussi venir d'une adresse de la liste.
        if let finalURL = http.url, !isAllowed(finalURL) {
            throw NetworkError.redirectRefused(finalURL.host ?? host)
        }
        return (data, http)
    }

    static func translate(_ error: URLError, host: String) -> Error {
        switch error.code {
        case .cancelled:
            return CancellationError()
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return NetworkError.offline
        case .timedOut:
            return NetworkError.timedOut(host)
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
            return NetworkError.unreachable(host)
        default:
            return NetworkError.other(error.localizedDescription)
        }
    }

    // MARK: - Session gardée

    private static let guardedTransport: Transport = { request in
        try await session.data(for: request)
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration, delegate: RedirectGuard(), delegateQueue: nil)
    }()

    /// Ne laisse suivre un renvoi que vers une adresse de la liste.
    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(NetworkGate.isAllowed(request.url) ? request : nil)
        }
    }
}
