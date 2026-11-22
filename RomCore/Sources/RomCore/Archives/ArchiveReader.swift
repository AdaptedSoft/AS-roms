import Foundation

/// Erreurs de lecture d'archive.
public enum ArchiveError: Error, Equatable, Sendable {
    case notAZipFile
    case truncated
    case unsupportedCompression(method: Int)
    case encrypted
    case corruptData(String)
    case libarchive(String)
}

extension ArchiveError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notAZipFile: CoreText.text("error.archive.notAZip")
        case .truncated: CoreText.text("error.archive.truncated")
        case .unsupportedCompression(let method): CoreText.text("error.archive.unsupportedCompression %@", method)
        case .encrypted: CoreText.text("error.archive.encrypted")
        case .corruptData(let message): CoreText.text("error.archive.corruptData %@", message)
        case .libarchive(let message): message
        }
    }
}

/// Une entrée d'archive (fichier contenu).
public struct ArchiveEntry: Sendable, Equatable {
    public var name: String
    /// Taille décompressée, ou -1 si inconnue.
    public var size: Int64
    /// CRC32 inscrit dans l'archive, quand le format le donne sans décompresser (.zip).
    public var storedCRC32: UInt32?

    public init(name: String, size: Int64, storedCRC32: UInt32? = nil) {
        self.name = name
        self.size = size
        self.storedCRC32 = storedCRC32
    }
}

/// Lecture séquentielle d'une archive sans extraction sur disque. Pour chaque entrée régulière,
/// `body` reçoit l'entrée et une fonction `read` qui livre son contenu par blocs.
public protocol ArchiveReader {
    func enumerate(
        _ body: (ArchiveEntry, _ read: ((UnsafeRawBufferPointer) throws -> Void) throws -> Void) throws -> Void
    ) throws
}

/// Format de conteneur d'une rom.
public enum ContainerKind: String, Codable, Sendable, CaseIterable {
    case file
    case zip
    case sevenZip
    case rar
    /// Image disque compressée .chd : ses pistes sont reconstruites et hachées sans extraction.
    case chd

    public init(fileExtension: String) {
        switch fileExtension.lowercased() {
        case "zip": self = .zip
        case "7z": self = .sevenZip
        case "rar": self = .rar
        case "chd": self = .chd
        default: self = .file
        }
    }

    public var isArchive: Bool { self != .file }
}

/// Fabrique le lecteur adapté au format.
public enum ArchiveReaders {
    public static func reader(for url: URL, kind: ContainerKind) throws -> any ArchiveReader {
        switch kind {
        case .zip: try ZipArchive(url: url)
        case .sevenZip, .rar: LibArchiveReader(url: url)
        case .file, .chd: throw ArchiveError.notAZipFile
        }
    }
}
