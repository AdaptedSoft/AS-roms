import Foundation

/// Une rom trouvée dans une source : fichier nu ou entrée d'archive, avec ses empreintes.
public struct ScannedRom: Codable, Identifiable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var sourceID: UUID
    /// Chemin absolu du fichier sur le disque (l'archive pour une entrée d'archive).
    public var containerPath: String
    /// Chemin du fichier relatif au dossier source.
    public var relativePath: String
    /// Nom de l'entrée dans l'archive, `nil` pour un fichier nu.
    public var entryName: String?
    public var container: ContainerKind
    public var level: ScanLevel
    public var hashes: RomHashes
    public var header: RomHeaderKind?
    public var headerlessHashes: RomHashes?
    /// Autre lecture possible des mêmes données (piste audio d'un .chd avec octets permutés).
    public var alternateHashes: RomHashes?
    /// Jeu disque auquel ce fichier appartient (descripteur + pistes), s'il y a lieu.
    public var groupID: UUID?
    public var groupName: String?
    public var groupKind: DiscKind?
    /// Vrai pour un fichier d'un dossier BIOS (non comparé au DAT).
    public var fromBiosFolder: Bool?
    /// SHA-1 global du .chd qui contient cette piste (empreinte des `<disk>` des DAT arcade).
    public var containerSHA1: String?

    public var isBios: Bool { fromBiosFolder ?? false }

    public init(
        id: UUID = UUID(),
        sourceID: UUID,
        containerPath: String,
        relativePath: String,
        entryName: String? = nil,
        container: ContainerKind,
        level: ScanLevel,
        hashes: RomHashes,
        header: RomHeaderKind? = nil,
        headerlessHashes: RomHashes? = nil
    ) {
        self.id = id
        self.sourceID = sourceID
        self.containerPath = containerPath
        self.relativePath = relativePath
        self.entryName = entryName
        self.container = container
        self.level = level
        self.hashes = hashes
        self.header = header
        self.headerlessHashes = headerlessHashes
    }

    /// Nom affiché : l'entrée d'archive, sinon le nom du fichier.
    public var displayName: String {
        entryName ?? (containerPath as NSString).lastPathComponent
    }

    public var size: Int64 { hashes.size }
}

/// Problème rencontré pendant l'analyse (archive corrompue, fichier illisible…), sans arrêter le scan (NF-08).
public struct ScanIssue: Codable, Identifiable, Sendable, Equatable {
    public var id: UUID
    public var containerPath: String
    public var entryName: String?
    public var message: String

    public init(id: UUID = UUID(), containerPath: String, entryName: String? = nil, message: String) {
        self.id = id
        self.containerPath = containerPath
        self.entryName = entryName
        self.message = message
    }
}

/// Avancement d'un scan, pour la barre de progression (NF-07).
public struct ScanProgress: Sendable, Equatable {
    public var filesTotal: Int
    public var filesDone: Int
    public var romsFound: Int
    public var issueCount: Int
    public var currentPath: String

    public init(filesTotal: Int = 0, filesDone: Int = 0, romsFound: Int = 0, issueCount: Int = 0, currentPath: String = "") {
        self.filesTotal = filesTotal
        self.filesDone = filesDone
        self.romsFound = romsFound
        self.issueCount = issueCount
        self.currentPath = currentPath
    }

    public var fraction: Double {
        filesTotal == 0 ? 0 : Double(filesDone) / Double(filesTotal)
    }
}

/// Résultat d'un scan.
public struct ScanResult: Sendable, Equatable {
    public var level: ScanLevel
    public var roms: [ScannedRom]
    public var issues: [ScanIssue]
    public var filesScanned: Int
    public var cacheHits: Int
    public var duration: TimeInterval
    public var wasCancelled: Bool
    /// Nouveaux enregistrements à fusionner dans le cache.
    public var newCacheRecords: [HashCache.Record]

    public init(level: ScanLevel, roms: [ScannedRom] = [], issues: [ScanIssue] = [], filesScanned: Int = 0, cacheHits: Int = 0, duration: TimeInterval = 0, wasCancelled: Bool = false, newCacheRecords: [HashCache.Record] = []) {
        self.level = level
        self.roms = roms
        self.issues = issues
        self.filesScanned = filesScanned
        self.cacheHits = cacheHits
        self.duration = duration
        self.wasCancelled = wasCancelled
        self.newCacheRecords = newCacheRecords
    }
}
