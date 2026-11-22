import Foundation

/// Origine d'un fichier DAT (SPEC point 3).
public enum DatSource: String, Codable, Sendable, CaseIterable {
    case noIntro
    case redump
    case mame
    case mame2003Plus
    case fbneo
    case tosec
    case other

    /// Devine la source d'après l'en-tête du DAT.
    public static func detect(header: DatHeader) -> DatSource {
        let haystack = [header.name, header.description, header.author, header.homepage, header.url, header.comment]
            .joined(separator: " ")
            .lowercased()
        if haystack.contains("no-intro") || haystack.contains("nointro") { return .noIntro }
        if haystack.contains("redump") { return .redump }
        if haystack.contains("tosec") { return .tosec }
        if haystack.contains("fbneo") || haystack.contains("fb neo") || haystack.contains("finalburn") { return .fbneo }
        if haystack.contains("2003-plus") || haystack.contains("2003plus") { return .mame2003Plus }
        if haystack.contains("mame") { return .mame }
        return .other
    }
}

/// En-tête d'un DAT (section `<header>`).
public struct DatHeader: Codable, Sendable, Equatable {
    public var name = ""
    public var description = ""
    public var version = ""
    public var date = ""
    public var author = ""
    public var homepage = ""
    public var url = ""
    public var comment = ""
    /// Fichier de description d'en-tête de roms (attribut `header` de `<clrmamepro>`), ex. « No-Intro_NES.xml ».
    public var headerSkipper: String?

    public init() {}
}

/// Statut d'un dump dans un DAT.
public enum DatRomStatus: String, Codable, Sendable {
    case good
    case verified
    case baddump
    case nodump
}

/// Une rom (ou un disque) décrite par un DAT.
public struct DatRom: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var size: Int64?
    /// Empreintes en hexadécimal minuscule.
    public var crc32: String?
    public var md5: String?
    public var sha1: String?
    public var status: DatRomStatus
    public var isDisk: Bool
    /// Arcade : nom de la même rom dans le set parent (ou le BIOS) ; `nil` pour une rom propre au set.
    public var merge: String?
    /// Arcade : variante de BIOS à laquelle la rom appartient (attribut `bios`).
    public var bios: String?
    /// Arcade : rom facultative (attribut `optional="yes"`), non exigée pour un set complet.
    public var isOptional: Bool

    public init(name: String, size: Int64? = nil, crc32: String? = nil, md5: String? = nil, sha1: String? = nil, status: DatRomStatus = .good, isDisk: Bool = false, merge: String? = nil, bios: String? = nil, isOptional: Bool = false) {
        self.name = name
        self.size = size
        self.crc32 = crc32?.lowercased()
        self.md5 = md5?.lowercased()
        self.sha1 = sha1?.lowercased()
        self.status = status
        self.isDisk = isDisk
        self.merge = merge
        self.bios = bios
        self.isOptional = isOptional
    }

    private enum CodingKeys: String, CodingKey {
        case name, size, crc32, md5, sha1, status, isDisk, merge, bios, isOptional
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        size = try container.decodeIfPresent(Int64.self, forKey: .size)
        crc32 = try container.decodeIfPresent(String.self, forKey: .crc32)
        md5 = try container.decodeIfPresent(String.self, forKey: .md5)
        sha1 = try container.decodeIfPresent(String.self, forKey: .sha1)
        status = try container.decode(DatRomStatus.self, forKey: .status)
        isDisk = try container.decode(Bool.self, forKey: .isDisk)
        merge = try container.decodeIfPresent(String.self, forKey: .merge)
        bios = try container.decodeIfPresent(String.self, forKey: .bios)
        isOptional = try container.decodeIfPresent(Bool.self, forKey: .isOptional) ?? false
    }

    /// Rom partagée avec le parent ou le BIOS (absente d'un set « split »).
    public var isMerged: Bool { merge != nil }
    /// Rom exigée pour qu'un set soit complet : pas un « nodump », pas facultative.
    public var isRequired: Bool { status != .nodump && !isOptional }
}

/// Orientation de l'écran d'une borne (arcade).
public enum ScreenOrientation: String, Codable, Sendable {
    case horizontal
    case vertical
}

/// Sortie régionale d'un jeu (`<release>` des DAT No-Intro).
public struct DatRelease: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var region: String?
    public var language: String?

    public init(name: String, region: String? = nil, language: String? = nil) {
        self.name = name
        self.region = region
        self.language = language
    }
}

/// Un jeu (`<game>` ou `<machine>`) d'un DAT.
public struct DatGame: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var name: String
    public var description: String
    public var cloneOf: String?
    public var romOf: String?
    public var isBios: Bool
    public var year: String?
    public var manufacturer: String?
    public var category: String?
    public var releases: [DatRelease]
    public var roms: [DatRom]
    // Arcade (MAME -listxml, MAME 2003-Plus, FBNeo).
    /// Périphérique interne de MAME (`isdevice="yes"`) : jamais un jeu, parfois porteur de roms.
    public var isDevice: Bool = false
    /// Machine mécanique (flipper, etc.) : pas un jeu vidéo.
    public var isMechanical: Bool = false
    /// Exécutable par l'émulateur (`runnable`, « no » pour un BIOS ou un périphérique).
    public var runnable: Bool = true
    /// Set de samples utilisé (`sampleof`), ou le nom du jeu lui-même s'il déclare des samples.
    public var sampleOf: String?
    /// Noms des samples déclarés.
    public var samples: [String] = []
    /// Périphériques requis (`<device_ref>`), dont certains ont leurs propres roms.
    public var deviceRefs: [String] = []
    /// Fichier source du pilote (`sourcefile`).
    public var sourceFile: String?
    public var players: Int?
    public var buttons: Int?
    public var orientation: ScreenOrientation?
    /// État du pilote (`<driver status>`) : « good », « imperfect », « preliminary »…
    public var driverStatus: String?

    public var id: String { name }

    public init(name: String, description: String = "", cloneOf: String? = nil, romOf: String? = nil, isBios: Bool = false, year: String? = nil, manufacturer: String? = nil, category: String? = nil, releases: [DatRelease] = [], roms: [DatRom] = []) {
        self.name = name
        self.description = description
        self.cloneOf = cloneOf
        self.romOf = romOf
        self.isBios = isBios
        self.year = year
        self.manufacturer = manufacturer
        self.category = category
        self.releases = releases
        self.roms = roms
    }

    private enum CodingKeys: String, CodingKey {
        case name, description, cloneOf, romOf, isBios, year, manufacturer, category, releases, roms
        case isDevice, isMechanical, runnable, sampleOf, samples, deviceRefs, sourceFile, players, buttons, orientation, driverStatus
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decode(String.self, forKey: .description)
        cloneOf = try c.decodeIfPresent(String.self, forKey: .cloneOf)
        romOf = try c.decodeIfPresent(String.self, forKey: .romOf)
        isBios = try c.decode(Bool.self, forKey: .isBios)
        year = try c.decodeIfPresent(String.self, forKey: .year)
        manufacturer = try c.decodeIfPresent(String.self, forKey: .manufacturer)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        releases = try c.decode([DatRelease].self, forKey: .releases)
        roms = try c.decode([DatRom].self, forKey: .roms)
        isDevice = try c.decodeIfPresent(Bool.self, forKey: .isDevice) ?? false
        isMechanical = try c.decodeIfPresent(Bool.self, forKey: .isMechanical) ?? false
        runnable = try c.decodeIfPresent(Bool.self, forKey: .runnable) ?? true
        sampleOf = try c.decodeIfPresent(String.self, forKey: .sampleOf)
        samples = try c.decodeIfPresent([String].self, forKey: .samples) ?? []
        deviceRefs = try c.decodeIfPresent([String].self, forKey: .deviceRefs) ?? []
        sourceFile = try c.decodeIfPresent(String.self, forKey: .sourceFile)
        players = try c.decodeIfPresent(Int.self, forKey: .players)
        buttons = try c.decodeIfPresent(Int.self, forKey: .buttons)
        orientation = try c.decodeIfPresent(ScreenOrientation.self, forKey: .orientation)
        driverStatus = try c.decodeIfPresent(String.self, forKey: .driverStatus)
    }

    public var isClone: Bool { cloneOf != nil }
    /// Set annexe : BIOS ou périphérique, jamais proposé comme jeu.
    public var isAuxiliary: Bool { isBios || isDevice }
    /// Jeu jouable : ni BIOS, ni périphérique, ni machine mécanique, exécutable.
    public var isPlayable: Bool { !isAuxiliary && !isMechanical && runnable }
    /// Roms exigées (hors disques, « nodump » et facultatives).
    public var requiredRoms: [DatRom] { roms.filter { !$0.isDisk && $0.isRequired } }
    public var disks: [DatRom] { roms.filter(\.isDisk) }
}

/// Un DAT complet en mémoire.
public struct DatFile: Sendable, Equatable {
    public var header: DatHeader
    public var games: [DatGame]
    /// Format du fichier : `datafile` (Logiqx) ou `mame` (-listxml).
    public var rootElement: String

    public init(header: DatHeader, games: [DatGame], rootElement: String = "datafile") {
        self.header = header
        self.games = games
        self.rootElement = rootElement
    }

    public var source: DatSource { DatSource.detect(header: header) }
    public var hasParentClone: Bool { games.contains { $0.cloneOf != nil } }
    public var romCount: Int { games.reduce(0) { $0 + $1.roms.count } }

    /// DAT arcade (sets MAME) : format -listxml, source arcade, ou dépendances `romof` entre sets.
    public var isArcade: Bool {
        if rootElement == "mame" { return true }
        switch source {
        case .mame, .mame2003Plus, .fbneo: return true
        default: return games.contains { $0.romOf != nil || $0.isBios || $0.isDevice }
        }
    }

    /// Jeux par nom ; en cas de nom répété, le premier est conservé.
    public func gamesByName() -> [String: DatGame] {
        Dictionary(games.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// Comparaison de versions de DAT (« 20241105-012345 », « 2023-01-23 », « 0.261 »…).
public enum DatVersion {
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = numbers(in: lhs)
        let right = numbers(in: rhs)
        for (a, b) in zip(left, right) where a != b {
            return a < b ? .orderedAscending : .orderedDescending
        }
        if left.count != right.count {
            return left.count < right.count ? .orderedAscending : .orderedDescending
        }
        return lhs == rhs ? .orderedSame : (lhs < rhs ? .orderedAscending : .orderedDescending)
    }

    public static func isNewer(_ candidate: String, than existing: String) -> Bool {
        compare(candidate, existing) == .orderedDescending
    }

    private static func numbers(in version: String) -> [Int] {
        version.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}
