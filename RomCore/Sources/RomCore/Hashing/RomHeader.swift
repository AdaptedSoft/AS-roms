import Foundation

/// En-têtes de roms reconnus (F-29). Les DAT No-Intro décrivent les roms sans cet en-tête.
public enum RomHeaderKind: String, Codable, Sendable, CaseIterable {
    case ines
    case fds
    case atari7800
    case lynx

    /// Longueur de l'en-tête en octets.
    public var length: Int {
        switch self {
        case .ines: 16
        case .fds: 16
        case .atari7800: 128
        case .lynx: 64
        }
    }

    /// Nombre d'octets nécessaires pour décider de la présence d'un en-tête.
    public static let detectionPrefixLength = 128

    /// Détecte un en-tête d'après les premiers octets. Renvoie `nil` si aucun n'est reconnu
    /// ou si le fichier est trop court pour contenir l'en-tête entier.
    public static func detect(in prefix: Data) -> RomHeaderKind? {
        let bytes = [UInt8](prefix.prefix(detectionPrefixLength))
        func matches(_ magic: String, at offset: Int) -> Bool {
            let magicBytes = Array(magic.utf8)
            guard bytes.count >= offset + magicBytes.count else { return false }
            return Array(bytes[offset..<(offset + magicBytes.count)]) == magicBytes
        }
        let kind: RomHeaderKind?
        if matches("NES\u{1A}", at: 0) {
            kind = .ines
        } else if matches("FDS\u{1A}", at: 0) {
            kind = .fds
        } else if matches("LYNX", at: 0) {
            kind = .lynx
        } else if matches("ATARI7800", at: 1) {
            kind = .atari7800
        } else {
            kind = nil
        }
        guard let kind, bytes.count >= kind.length else { return nil }
        return kind
    }
}

/// Résultat du hachage d'une rom : empreintes complètes, et sans en-tête si un en-tête est reconnu.
public struct RomHashResult: Sendable, Equatable {
    public var hashes: RomHashes
    public var header: RomHeaderKind?
    public var headerlessHashes: RomHashes?
}

/// Hacheur qui détecte l'en-tête au passage et calcule aussi l'empreinte sans en-tête.
public struct RomHasher: Sendable {
    private var full: StreamingHasher
    private var headerless: StreamingHasher?
    private var header: RomHeaderKind?
    private var prefix = Data()
    private var decided = false
    private let level: ScanLevel

    public init(level: ScanLevel) {
        self.level = level
        self.full = StreamingHasher(level: level)
    }

    public mutating func update(_ buffer: UnsafeRawBufferPointer) {
        full.update(buffer)
        guard let base = buffer.baseAddress, !buffer.isEmpty else { return }
        var offset = 0
        if !decided {
            let needed = RomHeaderKind.detectionPrefixLength - prefix.count
            let take = min(needed, buffer.count)
            prefix.append(base.assumingMemoryBound(to: UInt8.self), count: take)
            offset = take
            if prefix.count >= RomHeaderKind.detectionPrefixLength {
                decide()
            } else {
                return
            }
        }
        if offset < buffer.count {
            let rest = UnsafeRawBufferPointer(rebasing: buffer[offset...])
            headerless?.update(rest)
        }
    }

    public mutating func update(_ data: Data) {
        data.withUnsafeBytes { update($0) }
    }

    private mutating func decide() {
        decided = true
        guard let kind = RomHeaderKind.detect(in: prefix) else { return }
        header = kind
        var hasher = StreamingHasher(level: level)
        hasher.update(prefix.subdata(in: kind.length..<prefix.count))
        headerless = hasher
    }

    public mutating func finalize() -> RomHashResult {
        if !decided { decide() }
        return RomHashResult(
            hashes: full.finalize(),
            header: header,
            headerlessHashes: headerless?.finalize()
        )
    }
}
