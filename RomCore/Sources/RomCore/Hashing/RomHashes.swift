import CryptoKit
import Foundation
import zlib

/// Niveau d'analyse (NF-06) : rapide (CRC seulement) ou complet (CRC, MD5, SHA-1).
public enum ScanLevel: String, Codable, Sendable, CaseIterable, Comparable {
    case quick
    case full

    public static func < (lhs: ScanLevel, rhs: ScanLevel) -> Bool {
        lhs == .quick && rhs == .full
    }
}

/// Empreintes d'un fichier ou d'une entrée d'archive.
public struct RomHashes: Codable, Sendable, Equatable, Hashable {
    public var size: Int64
    public var crc32: UInt32
    /// Hexadécimal minuscule, absent en analyse rapide.
    public var md5: String?
    public var sha1: String?

    public init(size: Int64, crc32: UInt32, md5: String? = nil, sha1: String? = nil) {
        self.size = size
        self.crc32 = crc32
        self.md5 = md5
        self.sha1 = sha1
    }

    public var crc32Hex: String {
        String(format: "%08x", crc32)
    }
}

/// Calcul en flux de CRC32 (zlib), MD5 et SHA-1 (CryptoKit).
public struct StreamingHasher: Sendable {
    public let level: ScanLevel
    private var size: Int64 = 0
    private var crc: uLong = 0
    private var md5: Insecure.MD5?
    private var sha1: Insecure.SHA1?

    public init(level: ScanLevel) {
        self.level = level
        if level == .full {
            md5 = Insecure.MD5()
            sha1 = Insecure.SHA1()
        }
    }

    public mutating func update(_ buffer: UnsafeRawBufferPointer) {
        guard !buffer.isEmpty, let base = buffer.baseAddress else { return }
        size += Int64(buffer.count)
        // zlib limite chaque appel à UInt32 octets ; on découpe par sécurité.
        var offset = 0
        while offset < buffer.count {
            let chunk = min(buffer.count - offset, 1 << 30)
            crc = zlib.crc32(crc, base.advanced(by: offset).assumingMemoryBound(to: Bytef.self), uInt(chunk))
            offset += chunk
        }
        md5?.update(bufferPointer: buffer)
        sha1?.update(bufferPointer: buffer)
    }

    public mutating func update(_ data: Data) {
        data.withUnsafeBytes { update($0) }
    }

    public func finalize() -> RomHashes {
        RomHashes(
            size: size,
            crc32: UInt32(truncatingIfNeeded: crc),
            md5: md5.map { Self.hex($0.finalize()) },
            sha1: sha1.map { Self.hex($0.finalize()) }
        )
    }

    private static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Empreintes d'un bloc de données en mémoire (tests, petits fichiers).
    public static func hashes(of data: Data, level: ScanLevel = .full) -> RomHashes {
        var hasher = StreamingHasher(level: level)
        hasher.update(data)
        return hasher.finalize()
    }
}
