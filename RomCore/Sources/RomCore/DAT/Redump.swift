import Foundation

/// Systèmes Redump téléchargeables (redump.org/datfile/<slug>/). Certains sont réservés aux membres.
public struct RedumpSystem: Identifiable, Sendable, Equatable, Hashable {
    public let slug: String
    /// Nom tel qu'il figure dans l'en-tête du DAT (`<name>`), ex. « Sega - Saturn ».
    public let name: String

    public var id: String { slug }

    public init(slug: String, name: String) {
        self.slug = slug
        self.name = name
    }
}

public enum RedumpCatalog {
    public static let baseURL = URL(string: "http://redump.org/datfile/")!

    /// Liste établie depuis la page Downloads de redump.org ; les noms suivent l'en-tête des DAT.
    public static let systems: [RedumpSystem] = [
        RedumpSystem(slug: "psx", name: "Sony - PlayStation"),
        RedumpSystem(slug: "ps2", name: "Sony - PlayStation 2"),
        RedumpSystem(slug: "psp", name: "Sony - PlayStation Portable"),
        RedumpSystem(slug: "ps3", name: "Sony - PlayStation 3"),
        RedumpSystem(slug: "ss", name: "Sega - Saturn"),
        RedumpSystem(slug: "dc", name: "Sega - Dreamcast"),
        RedumpSystem(slug: "mcd", name: "Sega - Mega CD & Sega CD"),
        RedumpSystem(slug: "chihiro", name: "Sega - Chihiro"),
        RedumpSystem(slug: "naomi", name: "Sega - Naomi"),
        RedumpSystem(slug: "naomi2", name: "Sega - Naomi 2"),
        RedumpSystem(slug: "pce", name: "NEC - PC Engine CD & TurboGrafx CD"),
        RedumpSystem(slug: "pc-fx", name: "NEC - PC-FX & PC-FXGA"),
        RedumpSystem(slug: "ngcd", name: "SNK - Neo Geo CD"),
        RedumpSystem(slug: "gc", name: "Nintendo - GameCube"),
        RedumpSystem(slug: "wii", name: "Nintendo - Wii"),
        RedumpSystem(slug: "3do", name: "Panasonic - 3DO Interactive Multiplayer"),
        RedumpSystem(slug: "cdi", name: "Philips - CD-i"),
        RedumpSystem(slug: "ajcd", name: "Atari - Jaguar CD Interactive Multimedia System"),
        RedumpSystem(slug: "cd32", name: "Commodore - Amiga CD32"),
        RedumpSystem(slug: "cdtv", name: "Commodore - Amiga CDTV"),
        RedumpSystem(slug: "acd", name: "Commodore - Amiga CD"),
        RedumpSystem(slug: "fmt", name: "Fujitsu - FM-Towns"),
        RedumpSystem(slug: "x68k", name: "Sharp - X68000"),
        RedumpSystem(slug: "pc-88", name: "NEC - PC-88 series"),
        RedumpSystem(slug: "pc-98", name: "NEC - PC-98 series"),
        RedumpSystem(slug: "xbox", name: "Microsoft - Xbox"),
        RedumpSystem(slug: "xbox360", name: "Microsoft - Xbox 360"),
        RedumpSystem(slug: "pippin", name: "Bandai / Apple - Pippin"),
        RedumpSystem(slug: "qis", name: "Bandai - Playdia Quick Interactive System"),
        RedumpSystem(slug: "vflash", name: "VTech - V.Flash & V.Smile Pro"),
        RedumpSystem(slug: "gamewave", name: "ZAPiT Games - Game Wave Family Entertainment System"),
        RedumpSystem(slug: "mac", name: "Apple - Macintosh"),
        RedumpSystem(slug: "pc", name: "IBM - PC compatible"),
    ]

    public static func url(for system: RedumpSystem) -> URL {
        baseURL.appendingPathComponent(system.slug + "/")
    }

    public static func system(named name: String) -> RedumpSystem? {
        systems.first { $0.name == name }
    }
}

public enum RedumpError: Error, Equatable, LocalizedError {
    case membersOnly
    case unavailable(Int)
    case notAnArchive

    public var errorDescription: String? {
        switch self {
        case .membersOnly: CoreText.text("error.redump.membersOnly")
        case .unavailable(let code): CoreText.text("error.redump.status %@", code)
        case .notAnArchive: CoreText.text("error.redump.notAnArchive")
        }
    }
}

/// Téléchargement d'un DAT Redump (NF-10 : seule redump.org est contactée, par le garde-fou réseau).
public struct RedumpDownloader: Sendable {
    public var transport: NetworkGate.Transport?

    public init(transport: NetworkGate.Transport? = nil) {
        self.transport = transport
    }

    public struct Download: Sendable {
        public var data: Data
        public var fileName: String
    }

    public func download(_ system: RedumpSystem) async throws -> Download {
        var request = URLRequest(url: RedumpCatalog.url(for: system))
        request.timeoutInterval = 120
        request.setValue("Gestionnaire ROMS", forHTTPHeaderField: "User-Agent")
        let (data, http) = try await NetworkGate.data(for: request, transport: transport)
        switch http.statusCode {
        case 200: break
        case 401, 403: throw RedumpError.membersOnly
        default: throw RedumpError.unavailable(http.statusCode)
        }
        var fileName = system.slug + ".zip"
        if let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           let range = disposition.range(of: "filename=\"") {
            let rest = disposition[range.upperBound...]
            if let end = rest.firstIndex(of: "\"") { fileName = String(rest[..<end]) }
        }
        // Un zip commence par « PK » ; sinon, c'est une page HTML (connexion requise, par exemple).
        guard data.count > 4, data[data.startIndex] == 0x50, data[data.startIndex + 1] == 0x4B else {
            throw RedumpError.notAnArchive
        }
        return Download(data: data, fileName: fileName)
    }
}

extension DatLibrary {
    /// Importe tous les DAT d'un pack reçu en mémoire (écrit dans un fichier temporaire du dossier de l'application).
    public func importPack(data: Data, fileName: String, now: Date = Date()) throws -> [String: Result<DatImportOutcome, Error>] {
        let tempDirectory = directory.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        let ext = (fileName as NSString).pathExtension.isEmpty ? "zip" : (fileName as NSString).pathExtension
        let tempURL = tempDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try data.write(to: tempURL, options: [.atomic])
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let entries = try DatLibrary.listPack(at: tempURL)
        let names = Set(entries.filter { $0.header != nil }.map(\.entryName))
        return try importFromPack(at: tempURL, entryNames: names, now: now)
    }
}
