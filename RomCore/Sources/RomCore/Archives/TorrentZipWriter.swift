import Foundation
import zlib

/// Un fichier à placer dans une archive.
public struct ArchiveMemberInput {
    public var name: String
    public var size: Int64
    /// Livre le contenu par blocs, autant de fois que nécessaire.
    public var read: (_ consumer: (UnsafeRawBufferPointer) throws -> Void) throws -> Void

    public init(name: String, size: Int64, read: @escaping (_ consumer: (UnsafeRawBufferPointer) throws -> Void) throws -> Void) {
        self.name = name
        self.size = size
        self.read = read
    }
}

/// Empreintes du contenu de chaque membre, calculées pendant l'écriture.
public struct ArchiveMemberDigest: Sendable, Equatable {
    public var name: String
    public var hashes: RomHashes
}

/// Écriture d'un .zip au format TorrentZip (F-12) : même contenu → archive identique au bit près,
/// quel que soit l'outil. Règles : entrées triées (nom en minuscules, octet par octet), deflate zlib
/// niveau 9 (fenêtre brute 32 Kio, mémoire 8), horodatage fixe 24/12/1996 23:32, aucun champ
/// supplémentaire hors zip64, commentaire « TORRENTZIPPED-<CRC32 du répertoire central> ».
public enum TorrentZipWriter {
    static let dosTime: UInt16 = 0xBC00
    static let dosDate: UInt16 = 0x2198
    static let commentPrefix = "TORRENTZIPPED-"
    private static let chunkSize = 1 << 20

    public enum WriteError: Error, LocalizedError, Equatable {
        case deflate(String)
        case sizeMismatch(name: String, expected: Int64, actual: Int64)

        public var errorDescription: String? {
            switch self {
            case .deflate(let message): CoreText.text("error.writer.deflate %@", message)
            case .sizeMismatch(let name, let expected, let actual): CoreText.text("error.writer.sizeMismatch %@ %@ %@", name, actual, expected)
            }
        }
    }

    /// Ordre TorrentZip des noms.
    public static func sortKey(_ name: String) -> [UInt8] {
        Array(name.lowercased().utf8)
    }

    /// Écrit l'archive à `url` (fichier remplacé s'il existe : c'est un temporaire de l'opération).
    @discardableResult
    public static func write(members: [ArchiveMemberInput], to url: URL) throws -> [ArchiveMemberDigest] {
        let sorted = members.sorted { sortKey($0.name).lexicographicallyPrecedes(sortKey($1.name)) }
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: 0)

        struct Written {
            var name: [UInt8]
            var crc: UInt32
            var compressed: UInt64
            var uncompressed: UInt64
            var offset: UInt64
        }
        var written: [Written] = []
        var digests: [ArchiveMemberDigest] = []
        var position: UInt64 = 0

        for member in sorted {
            let nameBytes = Array(member.name.utf8)
            let needsZip64 = member.size >= 0xFFFF_FFFF
            let headerOffset = position
            // En-tête local provisoire (CRC et tailles inscrits après compression).
            let localHeaderLength = 30 + nameBytes.count + (needsZip64 ? 20 : 0)
            try handle.write(contentsOf: Data(count: localHeaderLength))
            position += UInt64(localHeaderLength)

            let result = try deflate(member: member, into: handle)
            position += result.compressed
            let compressedNeedsZip64 = result.compressed >= 0xFFFF_FFFF || needsZip64
            if compressedNeedsZip64 != needsZip64 {
                // Compressé plus gros que 4 Gio alors que la source est plus petite : cas théorique, on réécrit l'entrée.
                throw WriteError.deflate("entrée compressée au-delà de 4 Gio")
            }
            guard result.uncompressed == UInt64(member.size) else {
                throw WriteError.sizeMismatch(name: member.name, expected: member.size, actual: Int64(result.uncompressed))
            }
            var local = ByteWriter()
            local.u32(0x0403_4B50)
            local.u16(needsZip64 ? 45 : 20)
            local.u16(2)
            local.u16(8)
            local.u16(dosTime)
            local.u16(dosDate)
            local.u32(result.crc)
            local.u32(needsZip64 ? 0xFFFF_FFFF : UInt32(result.compressed))
            local.u32(needsZip64 ? 0xFFFF_FFFF : UInt32(result.uncompressed))
            local.u16(UInt16(nameBytes.count))
            local.u16(needsZip64 ? 20 : 0)
            local.bytes(nameBytes)
            if needsZip64 {
                local.u16(0x0001)
                local.u16(16)
                local.u64(result.uncompressed)
                local.u64(result.compressed)
            }
            try handle.seek(toOffset: headerOffset)
            try handle.write(contentsOf: local.data)
            try handle.seek(toOffset: position)
            written.append(Written(name: nameBytes, crc: result.crc, compressed: result.compressed, uncompressed: result.uncompressed, offset: headerOffset))
            digests.append(ArchiveMemberDigest(name: member.name, hashes: result.hashes))
        }

        // Répertoire central.
        let centralOffset = position
        var central = ByteWriter()
        for entry in written {
            let sizeZip64 = entry.uncompressed >= 0xFFFF_FFFF || entry.compressed >= 0xFFFF_FFFF
            let offsetZip64 = entry.offset >= 0xFFFF_FFFF
            var extra = ByteWriter()
            if sizeZip64 || offsetZip64 {
                var fields = ByteWriter()
                if sizeZip64 { fields.u64(entry.uncompressed); fields.u64(entry.compressed) }
                if offsetZip64 { fields.u64(entry.offset) }
                extra.u16(0x0001)
                extra.u16(UInt16(fields.data.count))
                extra.bytes(Array(fields.data))
            }
            central.u32(0x0201_4B50)
            central.u16(0)
            central.u16(sizeZip64 || offsetZip64 ? 45 : 20)
            central.u16(2)
            central.u16(8)
            central.u16(dosTime)
            central.u16(dosDate)
            central.u32(entry.crc)
            central.u32(sizeZip64 ? 0xFFFF_FFFF : UInt32(entry.compressed))
            central.u32(sizeZip64 ? 0xFFFF_FFFF : UInt32(entry.uncompressed))
            central.u16(UInt16(entry.name.count))
            central.u16(UInt16(extra.data.count))
            central.u16(0)
            central.u16(0)
            central.u16(0)
            central.u32(0)
            central.u32(offsetZip64 ? 0xFFFF_FFFF : UInt32(entry.offset))
            central.bytes(entry.name)
            central.bytes(Array(extra.data))
        }
        let centralData = central.data
        try handle.write(contentsOf: centralData)
        position += UInt64(centralData.count)
        let centralCRC = centralData.withUnsafeBytes { buffer in
            UInt32(zlib.crc32(0, buffer.baseAddress?.assumingMemoryBound(to: Bytef.self), uInt(buffer.count)))
        }
        let comment = Array((commentPrefix + String(format: "%08X", centralCRC)).utf8)

        let needsZip64End = written.count >= 0xFFFF || centralData.count >= 0xFFFF_FFFF || centralOffset >= 0xFFFF_FFFF
        if needsZip64End {
            var record = ByteWriter()
            record.u32(0x0606_4B50)
            record.u64(44)
            record.u16(45)
            record.u16(45)
            record.u32(0)
            record.u32(0)
            record.u64(UInt64(written.count))
            record.u64(UInt64(written.count))
            record.u64(UInt64(centralData.count))
            record.u64(centralOffset)
            var locator = ByteWriter()
            locator.u32(0x0706_4B50)
            locator.u32(0)
            locator.u64(position)
            locator.u32(1)
            try handle.write(contentsOf: record.data)
            try handle.write(contentsOf: locator.data)
        }
        var end = ByteWriter()
        end.u32(0x0605_4B50)
        end.u16(0)
        end.u16(0)
        end.u16(written.count >= 0xFFFF ? 0xFFFF : UInt16(written.count))
        end.u16(written.count >= 0xFFFF ? 0xFFFF : UInt16(written.count))
        end.u32(centralData.count >= 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(centralData.count))
        end.u32(centralOffset >= 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(centralOffset))
        end.u16(UInt16(comment.count))
        end.bytes(comment)
        try handle.write(contentsOf: end.data)
        return digests
    }

    /// Un .zip est-il déjà au format TorrentZip ? Vrai si le commentaire correspond au CRC du répertoire central.
    public static func isTorrentZipped(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size >= 22 + 22 else { return false }
        let tailLength = Int(min(size, 65_557))
        try? handle.seek(toOffset: size - UInt64(tailLength))
        guard let tail = try? handle.readToEnd() else { return false }
        // Fin de répertoire central : signature puis commentaire de 22 caractères.
        guard let endIndex = tail.lastRange(of: Data([0x50, 0x4B, 0x05, 0x06]))?.lowerBound else { return false }
        let reader = ByteReader(tail.subdata(in: endIndex..<tail.count))
        guard reader.data.count >= 22 else { return false }
        let commentLength = Int(reader.u16(at: 20))
        guard commentLength == 22, reader.data.count >= 22 + 22 else { return false }
        let comment = String(decoding: reader.data[22..<44], as: UTF8.self)
        guard comment.hasPrefix(commentPrefix) else { return false }
        var centralSize = UInt64(reader.u32(at: 12))
        var centralOffset = UInt64(reader.u32(at: 16))
        if centralSize == 0xFFFF_FFFF || centralOffset == 0xFFFF_FFFF {
            guard let locatorIndex = tail.lastRange(of: Data([0x50, 0x4B, 0x06, 0x07]))?.lowerBound else { return false }
            let locator = ByteReader(tail.subdata(in: locatorIndex..<tail.count))
            let recordOffset = locator.u64(at: 8)
            try? handle.seek(toOffset: recordOffset)
            guard let record = try? handle.read(upToCount: 56), record.count == 56 else { return false }
            let r = ByteReader(record)
            centralSize = r.u64(at: 40)
            centralOffset = r.u64(at: 48)
        }
        try? handle.seek(toOffset: centralOffset)
        guard let central = try? handle.read(upToCount: Int(centralSize)), central.count == Int(centralSize) else { return false }
        let crc = central.withUnsafeBytes { buffer in
            UInt32(zlib.crc32(0, buffer.baseAddress?.assumingMemoryBound(to: Bytef.self), uInt(buffer.count)))
        }
        return comment == commentPrefix + String(format: "%08X", crc)
    }

    // MARK: - Deflate

    private struct DeflateResult {
        var crc: UInt32
        var compressed: UInt64
        var uncompressed: UInt64
        var hashes: RomHashes
    }

    private static func deflate(member: ArchiveMemberInput, into handle: FileHandle) throws -> DeflateResult {
        var stream = z_stream()
        let initStatus = deflateInit2_(&stream, 9, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else { throw WriteError.deflate("deflateInit2 \(initStatus)") }
        defer { deflateEnd(&stream) }
        var hasher = RomHasher(level: .full)
        var uncompressed: UInt64 = 0
        var compressed: UInt64 = 0
        let output = UnsafeMutablePointer<Bytef>.allocate(capacity: chunkSize)
        defer { output.deallocate() }

        func drain(flush: Int32) throws {
            repeat {
                stream.next_out = output
                stream.avail_out = uInt(chunkSize)
                let status = zlib.deflate(&stream, flush)
                guard status == Z_OK || status == Z_STREAM_END || status == Z_BUF_ERROR else {
                    throw WriteError.deflate("deflate \(status)")
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    try handle.write(contentsOf: Data(bytes: output, count: produced))
                    compressed += UInt64(produced)
                }
                if status == Z_STREAM_END { return }
            } while stream.avail_out == 0
        }

        try member.read { buffer in
            hasher.update(buffer)
            uncompressed += UInt64(buffer.count)
            guard let base = buffer.baseAddress else { return }
            var offset = 0
            while offset < buffer.count {
                let count = min(chunkSize, buffer.count - offset)
                stream.next_in = UnsafeMutablePointer(mutating: (base + offset).assumingMemoryBound(to: Bytef.self))
                stream.avail_in = uInt(count)
                try drain(flush: Z_NO_FLUSH)
                offset += count
            }
        }
        stream.next_in = nil
        stream.avail_in = 0
        try drain(flush: Z_FINISH)
        let hashes = hasher.finalize().hashes
        return DeflateResult(crc: hashes.crc32, compressed: compressed, uncompressed: uncompressed, hashes: hashes)
    }
}

/// Assemblage d'octets petit-boutiste.
struct ByteWriter {
    private(set) var data = Data()

    mutating func u16(_ value: UInt16) { data.append(contentsOf: [UInt8(value & 0xFF), UInt8(value >> 8)]) }
    mutating func u32(_ value: UInt32) { for shift in stride(from: 0, to: 32, by: 8) { data.append(UInt8((value >> UInt32(shift)) & 0xFF)) } }
    mutating func u64(_ value: UInt64) { for shift in stride(from: 0, to: 64, by: 8) { data.append(UInt8((value >> UInt64(shift)) & 0xFF)) } }
    mutating func bytes(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }
}
