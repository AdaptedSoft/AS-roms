import Foundation

/// Numéro de version d'une application (« 1.0 », « 1.2.3 », « v1.1 »), comparable (F-36).
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let components: [Int]

    /// Lit « 1.2.3 » ; un « v » initial et un suffixe (« -beta », « +build ») sont ignorés.
    /// `nil` si le texte ne commence pas par des nombres séparés par des points.
    public init?(_ text: String) {
        var trimmed = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if let first = trimmed.first, first == "v" || first == "V" { trimmed = trimmed.dropFirst() }
        let core = trimmed.prefix { $0 != "-" && $0 != "+" && $0 != " " }
        let parts = core.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 9, part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else { return nil }
            numbers.append(number)
        }
        components = numbers
    }

    public var description: String { components.map(String.init).joined(separator: ".") }

    /// « 1.0 » et « 1.0.0 » sont la même version.
    private var normalized: [Int] {
        var result = components
        while result.count > 1, result.last == 0 { result.removeLast() }
        return result
    }

    public static func == (lhs: AppVersion, rhs: AppVersion) -> Bool { lhs.normalized == rhs.normalized }

    public func hash(into hasher: inout Hasher) { hasher.combine(normalized) }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let left = lhs.normalized, right = rhs.normalized
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a < b }
        }
        return false
    }
}

/// Dépôt GitHub où l'application est publiée (F-36) : c'est là, et là seulement, que l'application
/// lit le numéro de la dernière version.
public struct UpdateSource: Sendable, Equatable {
    public let owner: String
    public let repository: String

    /// Dépôt de publication de l'application (« compte/dépôt »). Tant qu'aucune version n'y est
    /// publiée, GitHub répond « introuvable » et la recherche affiche « aucune version publiée ».
    public static let application = UpdateSource(path: "AdaptedSoft/gestionnaire-roms")

    public static let apiHost = "api.github.com"
    public static let pageHost = "github.com"

    /// Lit « compte/dépôt » ; `nil` si le texte est vide ou mal formé.
    public init?(path: String) {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, parts.allSatisfy(Self.isValidName) else { return nil }
        owner = parts[0]
        repository = parts[1]
    }

    private static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 100 && name != "." && name != ".."
            && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == ".") }
    }

    /// Adresse interrogée : la dernière version publiée (ni brouillon, ni préversion).
    public var latestReleaseURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.apiHost
        components.path = "/repos/\(owner)/\(repository)/releases/latest"
        return components.url!
    }

    /// Page des versions, ouverte dans le navigateur (jamais contactée par l'application).
    public var releasesPage: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.pageHost
        components.path = "/\(owner)/\(repository)/releases"
        return components.url!
    }

    /// Vrai si l'adresse est bien une page de versions de ce dépôt, en https.
    public func isDownloadPage(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.host?.lowercased() == Self.pageHost, url.user == nil, url.port == nil else { return false }
        let prefix = releasesPage.path.lowercased()
        let path = url.path.lowercased()
        return path == prefix || path.hasPrefix(prefix + "/")
    }
}

/// Résultat d'une recherche de mise à jour.
public enum UpdateCheckResult: Sendable, Equatable {
    /// La version publiée est égale ou antérieure à la version installée.
    case upToDate(installed: AppVersion, latest: AppVersion)
    /// Une version plus récente est publiée ; `page` est la page de téléchargement à ouvrir.
    case available(installed: AppVersion, latest: AppVersion, page: URL)
}

public enum UpdateCheckError: LocalizedError, Equatable, Sendable {
    /// Aucune version publiée (dépôt non renseigné, ou aucune publication).
    case notPublished
    /// Le serveur a répondu autre chose que la réponse attendue (code HTTP).
    case unavailable(Int)
    /// Réponse illisible : pas de numéro de version reconnaissable.
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .notPublished: CoreText.text("error.update.notPublished")
        case .unavailable(let status): CoreText.text("error.update.unavailable %@", status)
        case .unreadable: CoreText.text("error.update.unreadable")
        }
    }
}

/// Recherche de mise à jour (F-36) : lit le numéro de la dernière version publiée et le compare à
/// la version installée. Ne télécharge et n'installe rien. La requête passe par le garde-fou réseau
/// (NF-10) et ne contient aucune information sur l'utilisateur, sa collection ou son Mac.
public struct UpdateChecker: Sendable {
    public var source: UpdateSource?
    public var transport: NetworkGate.Transport?

    public init(source: UpdateSource? = UpdateSource.application, transport: NetworkGate.Transport? = nil) {
        self.source = source
        self.transport = transport
    }

    /// Requête envoyée : l'adresse, le nom de l'application, le format attendu. Rien d'autre.
    public static func request(for source: UpdateSource) -> URLRequest {
        var request = URLRequest(url: source.latestReleaseURL)
        request.timeoutInterval = 20
        request.setValue("Gestionnaire ROMS", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        return request
    }

    public func check(installed installedText: String) async throws -> UpdateCheckResult {
        guard let source else { throw UpdateCheckError.notPublished }
        guard let installed = AppVersion(installedText) else { throw UpdateCheckError.unreadable }
        let (data, http) = try await NetworkGate.data(for: Self.request(for: source), transport: transport)
        switch http.statusCode {
        case 200: break
        case 404: throw UpdateCheckError.notPublished
        default: throw UpdateCheckError.unavailable(http.statusCode)
        }
        return try Self.result(fromLatestRelease: data, installed: installed, source: source)
    }

    /// Lit la réponse (« tag_name », « html_url ») ; la page n'est retenue que si elle appartient au dépôt.
    static func result(fromLatestRelease data: Data, installed: AppVersion, source: UpdateSource) throws -> UpdateCheckResult {
        struct Release: Decodable {
            var tag_name: String
            var html_url: String?
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data), let latest = AppVersion(release.tag_name) else {
            throw UpdateCheckError.unreadable
        }
        guard latest > installed else { return .upToDate(installed: installed, latest: latest) }
        let announced = release.html_url.flatMap { URL(string: $0) }
        let page = announced.flatMap { source.isDownloadPage($0) ? $0 : nil } ?? source.releasesPage
        return .available(installed: installed, latest: latest, page: page)
    }
}
