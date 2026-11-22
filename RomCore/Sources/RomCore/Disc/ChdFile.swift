import CLibChdr
import Foundation

public enum ChdError: Error, Equatable, LocalizedError {
    case open(String)
    case read(hunk: Int, message: String)
    case noTrackMetadata
    case invalidMetadata(String)

    public var errorDescription: String? {
        switch self {
        case .open(let message): CoreText.text("error.chd.open %@", message)
        case .read(let hunk, let message): CoreText.text("error.chd.read %@ %@", hunk, message)
        case .noTrackMetadata: CoreText.text("error.chd.noTrackMetadata")
        case .invalidMetadata(let text): CoreText.text("error.chd.invalidMetadata %@", text)
        }
    }
}

/// Fichier .chd ouvert en lecture par libchdr (aucune écriture, aucune extraction sur disque).
public final class ChdFile {
    public let url: URL
    public let version: Int
    public let hunkBytes: Int
    public let totalHunks: Int
    public let logicalBytes: Int64
    public let unitBytes: Int
    /// SHA-1 des données brutes décompressées, inscrit dans l'en-tête (hexadécimal minuscule).
    public let rawSHA1: String
    /// SHA-1 global du .chd (données et métadonnées) : c'est l'empreinte des `<disk>` des DAT MAME.
    public let sha1: String
    public let hasParent: Bool

    private let handle: OpaquePointer

    /// Étiquette de métadonnées sur 4 caractères (« CHT2 », « CHGD »…).
    public static func tag(_ text: String) -> UInt32 {
        text.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    public static let cdTrackMetadataTag = tag("CHTR")
    public static let cdTrackMetadata2Tag = tag("CHT2")
    public static let gdromTrackMetadataTag = tag("CHGD")
    public static let gdromOldMetadataTag = tag("CHGT")

    public init(url: URL) throws {
        self.url = url
        var chd: OpaquePointer?
        let error = url.withUnsafeFileSystemRepresentation { path in
            chd_open(path, Int32(CHD_OPEN_READ), nil, &chd)
        }
        guard error == CHDERR_NONE, let chd else {
            throw ChdError.open(String(cString: chd_error_string(error)))
        }
        handle = chd
        let header = chd_get_header(chd).pointee
        version = Int(header.version)
        hunkBytes = Int(header.hunkbytes)
        totalHunks = Int(header.totalhunks)
        logicalBytes = Int64(header.logicalbytes)
        unitBytes = Int(header.unitbytes)
        rawSHA1 = withUnsafeBytes(of: header.rawsha1) { $0.map { String(format: "%02x", $0) }.joined() }
        sha1 = withUnsafeBytes(of: header.sha1) { $0.map { String(format: "%02x", $0) }.joined() }
        hasParent = withUnsafeBytes(of: header.parentsha1) { $0.contains { $0 != 0 } }
    }

    deinit {
        chd_close(handle)
    }

    /// Métadonnée texte d'une étiquette et d'un index, ou `nil` s'il n'y en a pas.
    public func metadata(tag: UInt32, index: Int) -> String? {
        var buffer = [UInt8](repeating: 0, count: 1024)
        var resultLength: UInt32 = 0
        var resultTag: UInt32 = 0
        var resultFlags: UInt8 = 0
        let error = buffer.withUnsafeMutableBytes { raw in
            chd_get_metadata(handle, tag, UInt32(index), raw.baseAddress, UInt32(raw.count), &resultLength, &resultTag, &resultFlags)
        }
        guard error == CHDERR_NONE else { return nil }
        let length = min(Int(resultLength), buffer.count)
        let bytes = buffer.prefix(length).prefix { $0 != 0 }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Lit un bloc décompressé dans `buffer` (au moins `hunkBytes` octets).
    public func readHunk(_ index: Int, into buffer: UnsafeMutableRawPointer) throws {
        let error = chd_read(handle, UInt32(index), buffer)
        guard error == CHDERR_NONE else {
            throw ChdError.read(hunk: index, message: String(cString: chd_error_string(error)))
        }
    }
}
