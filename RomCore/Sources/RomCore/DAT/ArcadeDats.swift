import Foundation

/// Cœur arcade (F-17) : chaque émulateur attend son propre DAT.
public enum ArcadeCore: String, Codable, Sendable, CaseIterable, Identifiable {
    /// MAME courant : DAT généré par `mame -listxml` ou repris sur Progetto-Snaps (import d'un fichier).
    case mame
    /// Cœur RetroArch MAME 2003-Plus : XML publié dans son dépôt GitHub.
    case mame2003Plus
    /// FinalBurn Neo : DAT publiés dans son dépôt GitHub (dossier dats).
    case fbneo

    public var id: String { rawValue }

    public var datSource: DatSource {
        switch self {
        case .mame: .mame
        case .mame2003Plus: .mame2003Plus
        case .fbneo: .fbneo
        }
    }
}

/// Un DAT arcade téléchargeable depuis GitHub (SPEC point 3).
public struct ArcadeDatItem: Identifiable, Sendable, Equatable, Hashable {
    public let core: ArcadeCore
    /// Chemin du fichier dans le dépôt, ex. « metadata/mame2003-plus.xml ».
    public let path: String
    /// Nom tel qu'il figurera dans la bibliothèque (en-tête du DAT, ou nom imposé s'il n'en a pas).
    public let name: String

    public var id: String { core.rawValue + "/" + path }

    public init(core: ArcadeCore, path: String, name: String) {
        self.core = core
        self.path = path
        self.name = name
    }

    public var repository: String { ArcadeCatalog.repository(for: core) }

    /// Fichier brut.
    public var downloadURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = ArcadeCatalog.rawHost
        components.path = "/" + repository + "/master/" + path
        return components.url!
    }

    /// Dernier commit touchant le fichier (date de publication = version).
    public var commitsURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = ArcadeCatalog.apiHost
        components.path = "/repos/" + repository + "/commits"
        components.queryItems = [URLQueryItem(name: "path", value: path), URLQueryItem(name: "per_page", value: "1")]
        return components.url!
    }

    public var fileName: String { (path as NSString).lastPathComponent }
}

public enum ArcadeCatalog {
    public static let rawHost = "raw.githubusercontent.com"
    public static let apiHost = "api.github.com"
    /// Seuls hôtes contactés (NF-10).
    public static let allowedHosts: Set<String> = [rawHost, apiHost]

    public static func repository(for core: ArcadeCore) -> String {
        switch core {
        case .mame: "mamedev/mame"
        case .mame2003Plus: "libretro/mame2003-plus-libretro"
        case .fbneo: "libretro/FBNeo"
        }
    }

    /// Page des DAT MAME sur Progetto-Snaps (ouverte dans le navigateur, jamais contactée par l'application).
    public static let progettoSnapsDats = URL(string: "https://www.progettosnaps.net/dats/MAME/")!

    public static let mame2003Plus = ArcadeDatItem(core: .mame2003Plus, path: "metadata/mame2003-plus.xml", name: "MAME 2003-Plus")

    /// Dossier des DAT FBNeo dans le dépôt.
    public static let fbneoFolder = "dats"

    /// Liste de repli des DAT FBNeo (relevée le 6 novembre 2026) si le dépôt ne peut pas être interrogé.
    public static let fbneoFallback: [ArcadeDatItem] = [
        "FinalBurn Neo (ClrMame Pro XML, Arcade only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Neogeo only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Megadrive only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Master System only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Game Gear only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Sega SG-1000 only).dat",
        "FinalBurn Neo (ClrMame Pro XML, PC-Engine only).dat",
        "FinalBurn Neo (ClrMame Pro XML, TurboGrafx16 only).dat",
        "FinalBurn Neo (ClrMame Pro XML, SuprGrafx only).dat",
        "FinalBurn Neo (ClrMame Pro XML, NES Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, FDS Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, SNES Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, GBA Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, NeoGeo Pocket Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, ColecoVision only).dat",
        "FinalBurn Neo (ClrMame Pro XML, MSX 1 Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, ZX Spectrum Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Bally Astrocade Games only).dat",
        "FinalBurn Neo (ClrMame Pro XML, Fairchild Channel F Games only).dat",
    ].map { fbneoItem(fileName: $0) }

    public static func fbneoItem(fileName: String) -> ArcadeDatItem {
        ArcadeDatItem(core: .fbneo, path: fbneoFolder + "/" + fileName, name: fbneoName(forFileName: fileName))
    }

    /// Nom d'en-tête des DAT FBNeo : « FinalBurn Neo (ClrMame Pro XML, Arcade only).dat » → « FinalBurn Neo - Arcade Games ».
    /// L'en-tête fait foi à l'import ; ce nom sert à retrouver la fiche déjà importée.
    static func fbneoName(forFileName fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        guard let open = base.range(of: "XML, "), let close = base.range(of: " only", options: .backwards) else { return base }
        var subject = String(base[open.upperBound..<close.lowerBound])
        if !subject.hasSuffix("Games") { subject += " Games" }
        return "FinalBurn Neo - " + subject
    }

    /// Liste des DAT FBNeo publiés (API GitHub « contents »), décodée depuis la réponse JSON.
    static func fbneoItems(fromListing data: Data) throws -> [ArcadeDatItem] {
        struct Entry: Decodable { let name: String; let type: String }
        let entries = try JSONDecoder().decode([Entry].self, from: data)
        return entries
            .filter { $0.type == "file" && ($0.name as NSString).pathExtension.lowercased() == "dat" }
            .map { fbneoItem(fileName: $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Date du dernier commit (« 2026-11-01 »), lue dans la réponse de l'API « commits ».
    static func commitDate(fromCommits data: Data) -> String? {
        struct Commit: Decodable {
            struct Inner: Decodable {
                struct Who: Decodable { let date: String }
                let committer: Who?
                let author: Who?
            }
            let commit: Inner
        }
        guard let commits = try? JSONDecoder().decode([Commit].self, from: data), let first = commits.first else { return nil }
        let date = first.commit.committer?.date ?? first.commit.author?.date ?? ""
        return date.isEmpty ? nil : String(date.prefix(10))
    }
}

public enum ArcadeDownloadError: Error, Equatable, LocalizedError {
    case unavailable(Int)
    case notADat

    public var errorDescription: String? {
        switch self {
        case .unavailable(let code): CoreText.text("error.github.status %@", code)
        case .notADat: CoreText.text("error.github.notADat")
        }
    }
}

/// Téléchargement des DAT arcade depuis GitHub (NF-10 : seuls raw.githubusercontent.com et api.github.com sont contactés, par le garde-fou réseau).
public struct ArcadeDownloader: Sendable {
    public var transport: NetworkGate.Transport?

    public init(transport: NetworkGate.Transport? = nil) {
        self.transport = transport
    }

    public struct Download: Sendable {
        public var data: Data
        public var fileName: String
        /// Date du dernier commit du fichier, si l'API a répondu.
        public var commitDate: String?
    }

    private func request(_ url: URL) throws -> URLRequest {
        guard ArcadeCatalog.allowedHosts.contains(url.host ?? "") else { throw NetworkError.hostNotAllowed(url.host ?? url.absoluteString) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 180
        request.setValue("Gestionnaire ROMS", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func fetch(_ url: URL) async throws -> Data {
        let (data, http) = try await NetworkGate.data(for: try request(url), transport: transport)
        guard http.statusCode == 200 else { throw ArcadeDownloadError.unavailable(http.statusCode) }
        return data
    }

    /// Liste des DAT FBNeo du dépôt ; la liste de repli si l'API ne répond pas.
    public func listFBNeo() async -> [ArcadeDatItem] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = ArcadeCatalog.apiHost
        components.path = "/repos/" + ArcadeCatalog.repository(for: .fbneo) + "/contents/" + ArcadeCatalog.fbneoFolder
        guard let url = components.url, let data = try? await fetch(url),
              let items = try? ArcadeCatalog.fbneoItems(fromListing: data), !items.isEmpty else {
            return ArcadeCatalog.fbneoFallback
        }
        return items
    }

    public func download(_ item: ArcadeDatItem) async throws -> Download {
        let data = try await fetch(item.downloadURL)
        // Un DAT commence par « <?xml » ou « <datafile » / « <mame » (BOM ou espaces tolérés).
        let head = String(decoding: data.prefix(256), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard head.hasPrefix("<") || head.hasPrefix("\u{FEFF}<") else { throw ArcadeDownloadError.notADat }
        let commitDate = (try? await fetch(item.commitsURL)).flatMap(ArcadeCatalog.commitDate(fromCommits:))
        return Download(data: data, fileName: item.fileName, commitDate: commitDate)
    }

    /// Compléments d'en-tête à l'import : nom imposé pour un XML sans en-tête, version datée du dépôt.
    public static func overrides(for item: ArcadeDatItem, headerVersion: String, commitDate: String?) -> DatHeaderOverrides {
        var overrides = DatHeaderOverrides(name: item.name)
        if let commitDate {
            overrides.date = commitDate
            overrides.version = headerVersion.isEmpty ? commitDate : "\(headerVersion) (\(commitDate))"
        }
        return overrides
    }
}

extension DatLibrary {
    /// Importe un DAT arcade téléchargé : nom et version complétés depuis le dépôt.
    @discardableResult
    public func importArcade(_ download: ArcadeDownloader.Download, item: ArcadeDatItem, now: Date = Date()) throws -> DatImportOutcome {
        let header = (try? DatParser.parseHeader(download.data).header) ?? DatHeader()
        let overrides = ArcadeDownloader.overrides(for: item, headerVersion: header.version, commitDate: download.commitDate)
        return try importDat(data: download.data, originalFileName: download.fileName, now: now, overrides: overrides)
    }
}
