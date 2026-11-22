import Foundation

// MARK: - libretro-thumbnails (F-03, source par défaut, sans compte)

/// Images du projet libretro-thumbnails : un dossier par système (nom No-Intro / Redump), trois
/// sous-dossiers (Named_Boxarts, Named_Snaps, Named_Titles), fichiers PNG nommés comme les jeux.
public enum LibretroThumbnails {
    public static let host = "thumbnails.libretro.com"

    /// Nom du système sur le serveur, d'après le DAT : « Nintendo - Nintendo Entertainment System (Headered) »
    /// → « Nintendo - Nintendo Entertainment System » ; arcade selon le cœur.
    public static func systemName(forDatName datName: String, source: DatSource) -> String {
        switch source {
        // libretro ne publie pas de dossier propre à MAME 2003-Plus : les images MAME servent (mêmes titres).
        case .mame, .mame2003Plus: return "MAME"
        case .fbneo: return "FBNeo - Arcade Games"
        default: break
        }
        var name = datName
        if let range = name.range(of: " (") { name = String(name[..<range.lowerBound]) }
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// Sous-dossier d'un type d'image ; `nil` pour un type que libretro ne publie pas.
    public static func folder(for kind: MediaKind) -> String? {
        switch kind {
        case .cover: "Named_Boxarts"
        case .screenshot: "Named_Snaps"
        case .titleScreen: "Named_Titles"
        default: nil
        }
    }

    /// Nom de fichier : caractères interdits remplacés par « _ », comme RetroArch.
    public static func fileName(for gameName: String) -> String {
        let forbidden: Set<Character> = ["&", "*", "/", ":", "`", "<", ">", "?", "\\", "|"]
        return String(gameName.map { forbidden.contains($0) ? "_" : $0 }) + ".png"
    }

    public static func url(system: String, kind: MediaKind, gameName: String) -> URL? {
        guard let folder = folder(for: kind) else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/" + system + "/" + folder + "/" + fileName(for: gameName)
        return components.url
    }
}

// MARK: - Métadonnées (F-04 : année, éditeur…)

/// Métadonnées d'un jeu obtenues en ligne (ScreenScraper), conservées dans le dossier de l'application.
public struct GameMetadata: Codable, Sendable, Equatable, Hashable {
    public var year: String?
    public var publisher: String?
    public var developer: String?
    public var genre: String?
    public var players: String?
    public var synopsis: String?
    /// Service d'origine (« screenscraper »).
    public var source: String
    public var fetchedAt: Date

    public init(year: String? = nil, publisher: String? = nil, developer: String? = nil, genre: String? = nil, players: String? = nil, synopsis: String? = nil, source: String = "screenscraper", fetchedAt: Date = Date()) {
        self.year = year
        self.publisher = publisher
        self.developer = developer
        self.genre = genre
        self.players = players
        self.synopsis = synopsis
        self.source = source
        self.fetchedAt = Date(timeIntervalSince1970: fetchedAt.timeIntervalSince1970.rounded(.down))
    }
}

/// Un fichier JSON de métadonnées par système (nom libretro), clé = nom du jeu.
public struct MetadataStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileURL(system: String) -> URL {
        directory.appendingPathComponent(OnlineMediaCache.safeComponent(system) + ".json")
    }

    public func load(system: String) -> [String: GameMetadata] {
        guard let data = try? Data(contentsOf: fileURL(system: system)),
              let decoded = try? JSONCoding.decoder.decode([String: GameMetadata].self, from: data) else { return [:] }
        return decoded
    }

    public func save(_ metadata: [String: GameMetadata], system: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONCoding.encoder.encode(metadata)
        try data.write(to: fileURL(system: system), options: .atomic)
    }

    public func merge(_ additions: [String: GameMetadata], system: String) throws {
        guard !additions.isEmpty else { return }
        var current = load(system: system)
        for (key, value) in additions { current[key] = value }
        try save(current, system: system)
    }
}

// MARK: - ScreenScraper (F-03, source complémentaire si identifiants)

/// Identifiants ScreenScraper : ceux du développeur (fichier local hors Git) et ceux de l'utilisateur (trousseau).
public struct ScreenScraperCredentials: Sendable, Equatable {
    public var devID: String
    public var devPassword: String
    public var userID: String
    public var userPassword: String

    public init(devID: String, devPassword: String, userID: String, userPassword: String) {
        self.devID = devID
        self.devPassword = devPassword
        self.userID = userID
        self.userPassword = userPassword
    }
}

/// Fiche de jeu renvoyée par ScreenScraper, réduite à ce que l'application utilise.
public struct ScreenScraperGame: Sendable, Equatable {
    public struct Media: Sendable, Equatable {
        public var type: String
        public var region: String?
        public var url: URL
        public var format: String?
    }

    public var id: String?
    public var title: String?
    public var year: String?
    public var publisher: String?
    public var developer: String?
    public var genre: String?
    public var players: String?
    public var synopsis: String?
    public var medias: [Media]

    public var metadata: GameMetadata {
        GameMetadata(year: year, publisher: publisher, developer: developer, genre: genre, players: players, synopsis: synopsis)
    }
}

public enum ScreenScraperError: Error, Equatable, LocalizedError {
    case notFound
    case status(Int)
    case malformed
    case quota

    public var errorDescription: String? {
        switch self {
        case .notFound: CoreText.text("error.screenscraper.notFound")
        case .status(let code): CoreText.text("error.screenscraper.status %@", code)
        case .malformed: CoreText.text("error.screenscraper.malformed")
        case .quota: CoreText.text("error.screenscraper.quota")
        }
    }
}

/// Construction des requêtes et lecture des réponses de l'API ScreenScraper v2 (api.screenscraper.fr).
public enum ScreenScraperAPI {
    public static let host = "api.screenscraper.fr"
    public static let softwareName = "Gestionnaire ROMS"

    /// Identifiants de systèmes ScreenScraper par préfixe de nom de DAT.
    static let systemIDs: [String: Int] = [
        "Nintendo - Nintendo Entertainment System": 3, "Nintendo - Family Computer Disk System": 106,
        "Nintendo - Super Nintendo Entertainment System": 4, "Nintendo - Nintendo 64": 14, "Nintendo - GameCube": 13, "Nintendo - Wii": 16,
        "Nintendo - Game Boy": 9, "Nintendo - Game Boy Color": 10, "Nintendo - Game Boy Advance": 12, "Nintendo - Nintendo DS": 15, "Nintendo - Virtual Boy": 11,
        "Sega - SG-1000": 109, "Sega - Master System - Mark III": 2, "Sega - Mega Drive - Genesis": 1, "Sega - 32X": 19, "Sega - Mega CD & Sega CD": 20,
        "Sega - Game Gear": 21, "Sega - Saturn": 22, "Sega - Dreamcast": 23,
        "Sony - PlayStation": 57, "Sony - PlayStation 2": 58, "Sony - PlayStation Portable": 61,
        "NEC - PC Engine - TurboGrafx-16": 31, "NEC - PC Engine CD & TurboGrafx CD": 114, "NEC - PC Engine SuperGrafx": 105,
        "SNK - Neo Geo Pocket": 25, "SNK - Neo Geo Pocket Color": 82, "SNK - Neo Geo CD": 70,
        "Atari - 2600": 26, "Atari - 5200": 40, "Atari - 7800": 41, "Atari - Lynx": 28, "Atari - Jaguar": 27,
        "Bandai - WonderSwan": 45, "Bandai - WonderSwan Color": 46, "Panasonic - 3DO": 29, "Philips - CD-i": 133,
        "Commodore - Amiga": 64, "Commodore - 64": 66, "Coleco - ColecoVision": 48, "Mattel - Intellivision": 115,
        "Microsoft - MSX": 113, "Sinclair - ZX Spectrum": 76, "Amstrad - CPC": 65, "GCE - Vectrex": 102,
        "MAME": 75, "Arcade": 75, "FinalBurn Neo": 75,
    ]

    public static func systemID(forDatName datName: String) -> Int? {
        let key = systemIDs.keys.filter { datName.hasPrefix($0) }.max { $0.count < $1.count }
        return key.flatMap { systemIDs[$0] }
    }

    /// Requête « jeuInfos » : identification par empreinte (CRC, MD5, SHA-1) et nom de fichier.
    public static func gameInfoURL(credentials: ScreenScraperCredentials, systemID: Int?, romFileName: String, size: Int64?, crc32: String?, md5: String?, sha1: String?) -> URL {
        var items = [
            URLQueryItem(name: "devid", value: credentials.devID),
            URLQueryItem(name: "devpassword", value: credentials.devPassword),
            URLQueryItem(name: "softname", value: softwareName),
            URLQueryItem(name: "output", value: "json"),
            URLQueryItem(name: "ssid", value: credentials.userID),
            URLQueryItem(name: "sspassword", value: credentials.userPassword),
            URLQueryItem(name: "romtype", value: "rom"),
            URLQueryItem(name: "romnom", value: romFileName),
        ]
        if let systemID { items.append(URLQueryItem(name: "systemeid", value: String(systemID))) }
        if let size { items.append(URLQueryItem(name: "romtaille", value: String(size))) }
        if let crc32 { items.append(URLQueryItem(name: "crc", value: crc32.uppercased())) }
        if let md5 { items.append(URLQueryItem(name: "md5", value: md5.uppercased())) }
        if let sha1 { items.append(URLQueryItem(name: "sha1", value: sha1.uppercased())) }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/api2/jeuInfos.php"
        components.queryItems = items
        return components.url!
    }

    /// Requête « ssuserInfos » : vérification des identifiants.
    public static func userInfoURL(credentials: ScreenScraperCredentials) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/api2/ssuserInfos.php"
        components.queryItems = [
            URLQueryItem(name: "devid", value: credentials.devID),
            URLQueryItem(name: "devpassword", value: credentials.devPassword),
            URLQueryItem(name: "softname", value: softwareName),
            URLQueryItem(name: "output", value: "json"),
            URLQueryItem(name: "ssid", value: credentials.userID),
            URLQueryItem(name: "sspassword", value: credentials.userPassword),
        ]
        return components.url!
    }

    /// Types de médias ScreenScraper pour chaque type d'image de l'application, par ordre de préférence.
    static func mediaTypes(for kind: MediaKind) -> [String] {
        switch kind {
        case .cover: ["box-2D", "box-2D-front"]
        case .screenshot: ["ss"]
        case .titleScreen: ["sstitle"]
        case .marquee: ["wheel", "wheel-hd", "marquee"]
        case .box3d: ["box-3D"]
        case .mix: ["mixrbv2", "mixrbv1"]
        case .fanart: ["fanart"]
        case .physicalMedia: ["support-2D"]
        case .flyer: ["flyer"]
        case .cabinet: ["cabinet"]
        case .video: ["video-normalized", "video"]
        case .other: []
        }
    }

    /// Lecture de la réponse « jeuInfos ».
    public static func parseGame(_ data: Data) throws -> ScreenScraperGame {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // Les erreurs arrivent en texte brut (« Erreur : Jeu non trouvé ! », quota…).
            let text = String(decoding: data.prefix(300), as: UTF8.self).lowercased()
            if text.contains("non trouv") { throw ScreenScraperError.notFound }
            if text.contains("quota") || text.contains("maximum") { throw ScreenScraperError.quota }
            throw ScreenScraperError.malformed
        }
        guard let response = root["response"] as? [String: Any], let game = response["jeu"] as? [String: Any] else {
            throw ScreenScraperError.notFound
        }
        func text(_ value: Any?) -> String? {
            if let string = value as? String { return string.isEmpty ? nil : string }
            if let dict = value as? [String: Any] { return text(dict["text"]) }
            return nil
        }
        /// Première valeur régionale dans l'ordre de préférence (wor, eu, fr, us, jp…), sinon la première.
        func regional(_ value: Any?, key: String = "text") -> String? {
            guard let list = value as? [[String: Any]] else { return text(value) }
            let order = ["wor", "eu", "fr", "us", "ss", "jp"]
            for region in order {
                if let found = list.first(where: { ($0["region"] as? String) == region }), let value = text(found[key]) { return value }
            }
            return list.compactMap { text($0[key]) }.first
        }
        var result = ScreenScraperGame(medias: [])
        result.id = text(game["id"])
        result.title = regional(game["noms"])
        if let date = regional(game["dates"]) { result.year = String(date.prefix(4)) }
        result.publisher = text(game["editeur"])
        result.developer = text(game["developpeur"])
        result.players = text(game["joueurs"])
        if let genres = game["genres"] as? [[String: Any]] {
            let names = genres.compactMap { genre -> String? in
                guard let noms = genre["noms"] as? [[String: Any]] else { return nil }
                return noms.first { ($0["langue"] as? String) == "fr" }.flatMap { text($0["text"]) } ?? noms.first.flatMap { text($0["text"]) }
            }
            result.genre = names.isEmpty ? nil : names.joined(separator: ", ")
        }
        if let synopses = game["synopsis"] as? [[String: Any]] {
            result.synopsis = synopses.first { ($0["langue"] as? String) == "fr" }.flatMap { text($0["text"]) } ?? synopses.first.flatMap { text($0["text"]) }
        }
        if let medias = game["medias"] as? [[String: Any]] {
            for media in medias {
                guard let type = media["type"] as? String, let urlString = media["url"] as? String, let url = URL(string: urlString) else { continue }
                result.medias.append(ScreenScraperGame.Media(type: type, region: media["region"] as? String, url: url, format: media["format"] as? String))
            }
        }
        return result
    }

    /// Média d'un type donné, région préférée d'abord.
    public static func mediaURL(for kind: MediaKind, in game: ScreenScraperGame, preferredRegions: [String] = ["wor", "eu", "fr", "us", "ss", "jp"]) -> URL? {
        for type in mediaTypes(for: kind) {
            let candidates = game.medias.filter { $0.type == type }
            guard !candidates.isEmpty else { continue }
            for region in preferredRegions {
                if let found = candidates.first(where: { $0.region == region }) { return found.url }
            }
            return candidates[0].url
        }
        return nil
    }

    /// Hôtes contactés (NF-10) : l'API et les médias qu'elle désigne.
    public static func isAllowedHost(_ host: String?) -> Bool {
        guard let host else { return false }
        return host == self.host || host.hasSuffix(".screenscraper.fr") || host == "screenscraper.fr"
    }
}

// MARK: - Cache des images téléchargées

/// Dossier de l'application où vont les images téléchargées : `Images/<système>/<type>/<jeu>.png`,
/// plus la liste des demandes restées sans réponse (pour ne pas les refaire à chaque fois).
public struct OnlineMediaCache: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    static func safeComponent(_ name: String) -> String {
        String(name.map { $0 == "/" || $0 == ":" ? "-" : $0 })
    }

    public func systemFolder(_ system: String) -> URL {
        directory.appendingPathComponent(Self.safeComponent(system), isDirectory: true)
    }

    public func fileURL(system: String, kind: MediaKind, gameName: String, fileExtension: String = "png") -> URL {
        systemFolder(system)
            .appendingPathComponent(kind.rawValue, isDirectory: true)
            .appendingPathComponent(Self.safeComponent(LibretroThumbnails.fileName(for: gameName)).replacingOccurrences(of: ".png", with: "." + fileExtension))
    }

    /// Fichier déjà en cache pour ce jeu et ce type, quelle que soit son extension.
    public func cached(system: String, kind: MediaKind, gameName: String) -> URL? {
        let folder = systemFolder(system).appendingPathComponent(kind.rawValue, isDirectory: true)
        let base = (Self.safeComponent(LibretroThumbnails.fileName(for: gameName)) as NSString).deletingPathExtension
        for ext in ["png", "jpg", "jpeg", "gif", "webp", "mp4"] {
            let url = folder.appendingPathComponent(base + "." + ext)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private func missesURL(system: String) -> URL {
        systemFolder(system).appendingPathComponent("manques.json")
    }

    /// Demandes sans résultat : clé « type/jeu » → date.
    public func loadMisses(system: String) -> [String: Date] {
        guard let data = try? Data(contentsOf: missesURL(system: system)),
              let decoded = try? JSONCoding.decoder.decode([String: Date].self, from: data) else { return [:] }
        return decoded
    }

    public func saveMisses(_ misses: [String: Date], system: String) throws {
        try FileManager.default.createDirectory(at: systemFolder(system), withIntermediateDirectories: true)
        try JSONCoding.encoder.encode(misses).write(to: missesURL(system: system), options: .atomic)
    }

    public static func missKey(kind: MediaKind, gameName: String) -> String { kind.rawValue + "/" + gameName }

    /// Écrit une image reçue (après contrôle de signature) et renvoie son emplacement.
    public func store(_ data: Data, system: String, kind: MediaKind, gameName: String) throws -> URL {
        let ext = OnlineMediaDownloader.imageExtension(of: data) ?? "png"
        let url = fileURL(system: system, kind: kind, gameName: gameName, fileExtension: ext)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        return url
    }
}

// MARK: - Téléchargement

/// Un jeu dont il faut chercher les images.
public struct OnlineMediaJob: Sendable, Equatable, Identifiable {
    /// Nom du jeu dans le DAT (ou nom de set) : clé du cache et des métadonnées.
    public var gameName: String
    /// Nom sous lequel libretro nomme les images : le nom du jeu, ou la description pour l'arcade.
    public var libretroName: String
    /// Nom de fichier de la rom principale et empreintes, pour ScreenScraper.
    public var romFileName: String
    public var size: Int64?
    public var crc32: String?
    public var md5: String?
    public var sha1: String?

    public var id: String { gameName }

    public init(gameName: String, libretroName: String? = nil, romFileName: String, size: Int64? = nil, crc32: String? = nil, md5: String? = nil, sha1: String? = nil) {
        self.gameName = gameName
        self.libretroName = libretroName ?? gameName
        self.romFileName = romFileName
        self.size = size
        self.crc32 = crc32
        self.md5 = md5
        self.sha1 = sha1
    }
}

public enum OnlineMediaOutcome: String, Codable, Sendable {
    case downloaded
    case cached
    case notFound
    case skippedRecentMiss
    case failed
}

public struct OnlineMediaProgress: Sendable, Equatable {
    public var done = 0
    public var total = 0
    public var currentGame = ""
    public var downloaded = 0
    public var cached = 0
    public var notFound = 0
    public var failed = 0
    public var metadataFetched = 0
    public var lastError: String?
    /// Vrai quand la recherche s'est arrêtée d'elle-même faute de connexion (NF-09).
    public var interrupted = false

    public init() {}
}

/// Service réseau injectable : renvoie le corps et le code HTTP.
public typealias OnlineFetch = @Sendable (URL) async throws -> (Data, Int)

/// Télécharge les images manquantes (F-03) : libretro-thumbnails d'abord, puis ScreenScraper si des
/// identifiants sont fournis ; tout va dans le cache de l'application, rien ailleurs. Seuls
/// thumbnails.libretro.com et screenscraper.fr sont contactés (NF-10), par le garde-fou réseau.
public struct OnlineMediaDownloader: Sendable {
    public var cache: OnlineMediaCache
    public var metadataStore: MetadataStore
    public var fetch: OnlineFetch
    /// Un manqué n'est pas redemandé avant ce délai.
    public var missRetryInterval: TimeInterval = 30 * 24 * 3600
    /// Nombre de pannes de connexion d'affilée (serveur injoignable, délai dépassé) avant l'arrêt.
    public static let maxConsecutiveFailures = 3

    public init(cache: OnlineMediaCache, metadataStore: MetadataStore, fetch: @escaping OnlineFetch = OnlineMediaDownloader.urlSessionFetch) {
        self.cache = cache
        self.metadataStore = metadataStore
        self.fetch = fetch
    }

    public static let urlSessionFetch: OnlineFetch = { url in
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        request.setValue(ScreenScraperAPI.softwareName, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await NetworkGate.data(for: request)
        return (data, response.statusCode)
    }

    /// Extension d'après la signature des octets ; `nil` si ce n'est pas une image connue (page HTML…).
    public static func imageExtension(of data: Data) -> String? {
        guard data.count > 12 else { return nil }
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if bytes.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "gif" }
        if bytes.starts(with: [0x52, 0x49, 0x46, 0x46]), bytes[8...11] == [0x57, 0x45, 0x42, 0x50] { return "webp" }
        if bytes[4...7] == [0x66, 0x74, 0x79, 0x70] { return "mp4" }
        return nil
    }

    /// Lance la recherche pour tous les jeux et types demandés.
    public func run(
        jobs: [OnlineMediaJob],
        kinds: [MediaKind],
        system: String,
        datName: String,
        credentials: ScreenScraperCredentials?,
        now: Date = Date(),
        progress: @Sendable (OnlineMediaProgress) -> Void,
        isCancelled: @Sendable () -> Bool
    ) async -> OnlineMediaProgress {
        var state = OnlineMediaProgress()
        state.total = jobs.count * kinds.count
        var misses = cache.loadMisses(system: system)
        var newMetadata: [String: GameMetadata] = [:]
        let existingMetadata = metadataStore.load(system: system)
        let systemID = ScreenScraperAPI.systemID(forDatName: datName)
        var screenScraperQuotaReached = false
        // NF-09 : sans connexion, on s'arrête au lieu d'échouer jeu après jeu.
        var consecutiveFailures = 0
        func noteFailure(_ error: Error) {
            guard let network = error as? NetworkError, network.isConnectivity else { return }
            consecutiveFailures += 1
            if network == .offline || consecutiveFailures >= Self.maxConsecutiveFailures { state.interrupted = true }
        }

        for job in jobs {
            if isCancelled() || state.interrupted { break }
            state.currentGame = job.gameName
            var screenScraperGame: ScreenScraperGame??
            /// Vrai si ScreenScraper n'a pas pu répondre (panne, quota) : « introuvable » n'est alors pas certain.
            var screenScraperUncertain = false
            func lookupScreenScraper() async -> ScreenScraperGame? {
                if let cached = screenScraperGame { return cached }
                guard let credentials, !screenScraperQuotaReached else { screenScraperGame = .some(nil); return nil }
                let url = ScreenScraperAPI.gameInfoURL(credentials: credentials, systemID: systemID, romFileName: job.romFileName, size: job.size, crc32: job.crc32, md5: job.md5, sha1: job.sha1)
                do {
                    let (data, status) = try await fetch(url)
                    if status == 429 || status == 430 || status == 431 { screenScraperQuotaReached = true; screenScraperUncertain = true; screenScraperGame = .some(nil); return nil }
                    if status >= 500 { throw NetworkError.other(CoreText.text("error.network.unexpected %@", status)) }
                    let game = try ScreenScraperAPI.parseGame(data)
                    screenScraperGame = .some(game)
                    if existingMetadata[job.gameName] == nil || newMetadata[job.gameName] == nil {
                        newMetadata[job.gameName] = game.metadata
                        state.metadataFetched += 1
                    }
                    return game
                } catch ScreenScraperError.notFound {
                    // Réponse nette : le jeu n'est pas connu de ScreenScraper.
                } catch ScreenScraperError.quota {
                    screenScraperQuotaReached = true
                    screenScraperUncertain = true
                    state.lastError = ScreenScraperError.quota.localizedDescription
                } catch {
                    screenScraperUncertain = true
                    state.lastError = error.localizedDescription
                    noteFailure(error)
                }
                screenScraperGame = .some(nil)
                return nil
            }

            for kind in kinds {
                if isCancelled() || state.interrupted { break }
                defer { state.done += 1; progress(state) }
                if cache.cached(system: system, kind: kind, gameName: job.gameName) != nil {
                    state.cached += 1
                    continue
                }
                let missKey = OnlineMediaCache.missKey(kind: kind, gameName: job.gameName)
                if let missed = misses[missKey], now.timeIntervalSince(missed) < missRetryInterval, credentials == nil {
                    state.notFound += 1
                    continue
                }
                var found = false
                // Vrai dès qu'une réponse est anormale (panne, page d'un portail Wi-Fi, erreur du serveur) :
                // l'image n'est alors pas mémorisée comme « introuvable » et sera redemandée.
                var uncertain = false
                // 1. libretro-thumbnails.
                if let url = LibretroThumbnails.url(system: system, kind: kind, gameName: job.libretroName) {
                    do {
                        let (data, status) = try await fetch(url)
                        if status == 200, Self.imageExtension(of: data) != nil {
                            _ = try cache.store(data, system: system, kind: kind, gameName: job.gameName)
                            found = true
                            consecutiveFailures = 0
                        } else if status == 404 {
                            consecutiveFailures = 0
                        } else {
                            uncertain = true
                            state.lastError = CoreText.text("error.network.unexpected %@", status)
                        }
                    } catch {
                        state.lastError = error.localizedDescription
                        state.failed += 1
                        noteFailure(error)
                        continue
                    }
                }
                // 2. ScreenScraper, si identifiants.
                if !found, credentials != nil, let game = await lookupScreenScraper(), let url = ScreenScraperAPI.mediaURL(for: kind, in: game), ScreenScraperAPI.isAllowedHost(url.host) {
                    do {
                        let (data, status) = try await fetch(url)
                        if status == 200, Self.imageExtension(of: data) != nil {
                            _ = try cache.store(data, system: system, kind: kind, gameName: job.gameName)
                            found = true
                            consecutiveFailures = 0
                        } else if status != 404 {
                            uncertain = true
                            state.lastError = CoreText.text("error.network.unexpected %@", status)
                        }
                    } catch {
                        uncertain = true
                        state.lastError = error.localizedDescription
                        noteFailure(error)
                    }
                }
                if !found, credentials != nil, screenScraperUncertain { uncertain = true }
                if found {
                    state.downloaded += 1
                    misses[missKey] = nil
                } else if uncertain {
                    state.failed += 1
                } else {
                    state.notFound += 1
                    misses[missKey] = now
                }
            }
            // Métadonnées même sans image demandée à ScreenScraper : une seule requête par jeu.
            if credentials != nil, existingMetadata[job.gameName] == nil, newMetadata[job.gameName] == nil, !screenScraperQuotaReached, !state.interrupted {
                _ = await lookupScreenScraper()
            }
        }
        try? cache.saveMisses(misses, system: system)
        try? metadataStore.merge(newMetadata, system: system)
        progress(state)
        return state
    }
}
