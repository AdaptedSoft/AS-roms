import Foundation

/// Cache des empreintes (NF-06) : un enregistrement par fichier, invalidé si la taille ou la date change.
public struct HashCache: Codable, Sendable, Equatable {
    public struct Record: Codable, Sendable, Equatable {
        public var path: String
        public var size: Int64
        /// Date de modification en secondes depuis 1970.
        public var modified: Double
        public var level: ScanLevel
        /// Façon dont le fichier a été lu (fichier nu, zip, 7z, rar, chd) : si elle change, l'enregistrement est périmé.
        public var container: ContainerKind
        public var roms: [ScannedRom]

        public init(path: String, size: Int64, modified: Double, level: ScanLevel, container: ContainerKind, roms: [ScannedRom]) {
            self.path = path
            self.size = size
            self.modified = modified
            self.level = level
            self.container = container
            self.roms = roms
        }
    }

    /// Version 2 : ajout du type de conteneur (les .chd sont lus piste par piste depuis le lot 2b).
    /// Version 3 : SHA-1 global des .chd (disques des DAT arcade, lot 5a).
    public static let currentSchemaVersion = 3

    public var schemaVersion: Int
    public var records: [String: Record]

    public init(records: [String: Record] = [:]) {
        self.schemaVersion = Self.currentSchemaVersion
        self.records = records
    }

    public var count: Int { records.count }

    /// Un enregistrement est valable si taille et date correspondent et si son niveau couvre le niveau demandé.
    public func lookup(path: String, size: Int64, modified: Double, level: ScanLevel, container: ContainerKind) -> Record? {
        guard let record = records[path], record.size == size, abs(record.modified - modified) < 0.001,
              record.level >= level, record.container == container else {
            return nil
        }
        return record
    }

    public mutating func merge(_ newRecords: [Record]) {
        for record in newRecords {
            records[record.path] = record
        }
    }

    /// Charge le cache ; un fichier absent ou illisible donne un cache vide.
    public static func load(from url: URL) -> HashCache {
        guard let data = try? Data(contentsOf: url),
              let cache = try? JSONCoding.decoder.decode(HashCache.self, from: data),
              cache.schemaVersion == currentSchemaVersion else {
            return HashCache()
        }
        return cache
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONCoding.lineEncoder.encode(self)
        try data.write(to: url, options: [.atomic])
    }
}
