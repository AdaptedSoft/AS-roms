import Compression
import Foundation

/// Lecteur .zip écrit en Swift : répertoire central (noms, tailles, CRC) lu sans décompression,
/// contenu décompressé en flux (stored ou deflate) pour le calcul des empreintes.
public final class ZipArchive: ArchiveReader {
    public struct Entry: Sendable, Equatable {
        public var name: String
        public var compressedSize: Int64
        public var uncompressedSize: Int64
        public var crc32: UInt32
        public var method: Int
        public var localHeaderOffset: Int64
        public var flags: UInt16

        public var isDirectory: Bool { name.hasSuffix("/") }
        public var isEncrypted: Bool { flags & 0x1 != 0 }
    }

    public let url: URL
    public let entries: [Entry]
    private let handle: FileHandle
    private let fileSize: UInt64

    private static let chunkSize = 1 << 20

    public init(url: URL) throws {
        self.url = url
        handle = try FileHandle(forReadingFrom: url)
        fileSize = try handle.seekToEnd()
        entries = try Self.readCentralDirectory(handle: handle, fileSize: fileSize)
    }

    deinit {
        try? handle.close()
    }

    /// Entrées régulières (sans les dossiers), avec leur CRC inscrit.
    public var fileEntries: [ArchiveEntry] {
        entries.filter { !$0.isDirectory }.map {
            ArchiveEntry(name: $0.name, size: $0.uncompressedSize, storedCRC32: $0.crc32)
        }
    }

    public func enumerate(
        _ body: (ArchiveEntry, _ read: ((UnsafeRawBufferPointer) throws -> Void) throws -> Void) throws -> Void
    ) throws {
        for entry in entries where !entry.isDirectory {
            let info = ArchiveEntry(name: entry.name, size: entry.uncompressedSize, storedCRC32: entry.crc32)
            try body(info) { consumer in
                try self.read(entry, consumer: consumer)
            }
        }
    }

    // MARK: - Lecture d'une entrée

    public func read(_ entry: Entry, consumer: (UnsafeRawBufferPointer) throws -> Void) throws {
        guard !entry.isEncrypted else { throw ArchiveError.encrypted }
        let dataOffset = try dataOffset(of: entry)
        switch entry.method {
        case 0:
            try readStored(from: dataOffset, count: entry.compressedSize, consumer: consumer)
        case 8:
            try readDeflated(from: dataOffset, count: entry.compressedSize, consumer: consumer)
        default:
            throw ArchiveError.unsupportedCompression(method: entry.method)
        }
    }

    private func dataOffset(of entry: Entry) throws -> UInt64 {
        let headerOffset = UInt64(entry.localHeaderOffset)
        guard headerOffset + 30 <= fileSize else { throw ArchiveError.truncated }
        try handle.seek(toOffset: headerOffset)
        guard let header = try handle.read(upToCount: 30), header.count == 30 else { throw ArchiveError.truncated }
        let reader = ByteReader(header)
        guard reader.u32(at: 0) == 0x0403_4B50 else { throw ArchiveError.corruptData("local header") }
        let nameLength = UInt64(reader.u16(at: 26))
        let extraLength = UInt64(reader.u16(at: 28))
        let offset = headerOffset + 30 + nameLength + extraLength
        guard offset + UInt64(max(entry.compressedSize, 0)) <= fileSize else { throw ArchiveError.truncated }
        return offset
    }

    private func readStored(from offset: UInt64, count: Int64, consumer: (UnsafeRawBufferPointer) throws -> Void) throws {
        try handle.seek(toOffset: offset)
        var remaining = count
        while remaining > 0 {
            let want = Int(min(Int64(Self.chunkSize), remaining))
            guard let data = try handle.read(upToCount: want), !data.isEmpty else { throw ArchiveError.truncated }
            try data.withUnsafeBytes { try consumer($0) }
            remaining -= Int64(data.count)
        }
    }

    private func readDeflated(from offset: UInt64, count: Int64, consumer: (UnsafeRawBufferPointer) throws -> Void) throws {
        try handle.seek(toOffset: offset)
        let streamPointer = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPointer.deallocate() }
        guard compression_stream_init(streamPointer, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw ArchiveError.corruptData("deflate init")
        }
        defer { compression_stream_destroy(streamPointer) }

        let outputCapacity = Self.chunkSize
        let output = UnsafeMutablePointer<UInt8>.allocate(capacity: outputCapacity)
        defer { output.deallocate() }

        var remaining = count
        var input = Data()
        var finished = false
        var stalls = 0
        while !finished {
            if streamPointer.pointee.src_size == 0, remaining > 0 {
                let want = Int(min(Int64(Self.chunkSize), remaining))
                guard let data = try handle.read(upToCount: want), !data.isEmpty else { throw ArchiveError.truncated }
                remaining -= Int64(data.count)
                input = data
            }
            let isLast = remaining == 0
            let flags = isLast ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
            var produced = 0
            let status: compression_status = try input.withUnsafeBytes { inputBuffer in
                if streamPointer.pointee.src_size == 0 {
                    streamPointer.pointee.src_ptr = inputBuffer.baseAddress!.assumingMemoryBound(to: UInt8.self)
                    streamPointer.pointee.src_size = inputBuffer.count
                } else {
                    // Repositionne le pointeur sur le reste du bloc courant.
                    let consumed = inputBuffer.count - streamPointer.pointee.src_size
                    streamPointer.pointee.src_ptr = inputBuffer.baseAddress!.assumingMemoryBound(to: UInt8.self).advanced(by: consumed)
                }
                streamPointer.pointee.dst_ptr = output
                streamPointer.pointee.dst_size = outputCapacity
                let status = compression_stream_process(streamPointer, flags)
                produced = outputCapacity - streamPointer.pointee.dst_size
                if produced > 0 {
                    try consumer(UnsafeRawBufferPointer(start: output, count: produced))
                }
                return status
            }
            switch status {
            case COMPRESSION_STATUS_END:
                finished = true
            case COMPRESSION_STATUS_OK:
                // Le flux peut rendre OK avec toute l'entrée consommée et encore des données
                // à produire : on rappelle `process`. S'il ne produit plus rien, le flux est tronqué.
                if streamPointer.pointee.src_size == 0, remaining == 0, produced == 0 {
                    stalls += 1
                    if stalls > 1 { throw ArchiveError.corruptData("deflate stream ended early") }
                } else {
                    stalls = 0
                }
            default:
                throw ArchiveError.corruptData("deflate")
            }
        }
    }

    // MARK: - Répertoire central

    private static func readCentralDirectory(handle: FileHandle, fileSize: UInt64) throws -> [Entry] {
        guard fileSize >= 22 else { throw ArchiveError.notAZipFile }
        let tailLength = min(fileSize, 65_557)
        try handle.seek(toOffset: fileSize - tailLength)
        guard let tail = try handle.read(upToCount: Int(tailLength)), tail.count == Int(tailLength) else {
            throw ArchiveError.truncated
        }
        guard let eocdIndex = findSignature(0x0605_4B50, in: tail) else { throw ArchiveError.notAZipFile }
        let eocd = ByteReader(tail.subdata(in: eocdIndex..<tail.count))
        guard eocd.count >= 22 else { throw ArchiveError.truncated }
        var entryCount = UInt64(eocd.u16(at: 10))
        var directorySize = UInt64(eocd.u32(at: 12))
        var directoryOffset = UInt64(eocd.u32(at: 16))

        // ZIP64 : l'enregistrement de fin est précédé d'un localisateur.
        if entryCount == 0xFFFF || directorySize == 0xFFFF_FFFF || directoryOffset == 0xFFFF_FFFF {
            let eocdPosition = fileSize - tailLength + UInt64(eocdIndex)
            guard eocdPosition >= 20 else { throw ArchiveError.truncated }
            try handle.seek(toOffset: eocdPosition - 20)
            guard let locatorData = try handle.read(upToCount: 20), locatorData.count == 20 else { throw ArchiveError.truncated }
            let locator = ByteReader(locatorData)
            guard locator.u32(at: 0) == 0x0706_4B50 else { throw ArchiveError.corruptData("zip64 locator") }
            let zip64Offset = locator.u64(at: 8)
            try handle.seek(toOffset: zip64Offset)
            guard let zip64Data = try handle.read(upToCount: 56), zip64Data.count == 56 else { throw ArchiveError.truncated }
            let zip64 = ByteReader(zip64Data)
            guard zip64.u32(at: 0) == 0x0606_4B50 else { throw ArchiveError.corruptData("zip64 eocd") }
            entryCount = zip64.u64(at: 32)
            directorySize = zip64.u64(at: 40)
            directoryOffset = zip64.u64(at: 48)
        }

        guard directoryOffset + directorySize <= fileSize else { throw ArchiveError.truncated }
        try handle.seek(toOffset: directoryOffset)
        guard let directoryData = try handle.read(upToCount: Int(directorySize)), directoryData.count == Int(directorySize) else {
            throw ArchiveError.truncated
        }
        let directory = ByteReader(directoryData)
        var entries: [Entry] = []
        entries.reserveCapacity(Int(min(entryCount, 100_000)))
        var position = 0
        while position + 46 <= directory.count, entries.count < Int(entryCount) {
            guard directory.u32(at: position) == 0x0201_4B50 else { throw ArchiveError.corruptData("central directory") }
            let flags = directory.u16(at: position + 8)
            let method = Int(directory.u16(at: position + 10))
            let crc = directory.u32(at: position + 16)
            var compressedSize = UInt64(directory.u32(at: position + 20))
            var uncompressedSize = UInt64(directory.u32(at: position + 24))
            let nameLength = Int(directory.u16(at: position + 28))
            let extraLength = Int(directory.u16(at: position + 30))
            let commentLength = Int(directory.u16(at: position + 32))
            var localHeaderOffset = UInt64(directory.u32(at: position + 42))
            let nameStart = position + 46
            let extraStart = nameStart + nameLength
            let next = extraStart + extraLength + commentLength
            guard next <= directory.count else { throw ArchiveError.truncated }
            let nameData = directory.data.subdata(in: nameStart..<extraStart)
            let name = decodeName(nameData, utf8Flag: flags & 0x800 != 0)

            // Champ ZIP64 (identifiant 0x0001) : tailles et offset sur 8 octets quand les champs 32 bits débordent.
            var extraPosition = extraStart
            while extraPosition + 4 <= extraStart + extraLength {
                let id = directory.u16(at: extraPosition)
                let length = Int(directory.u16(at: extraPosition + 2))
                if id == 0x0001 {
                    var field = extraPosition + 4
                    let end = extraPosition + 4 + length
                    if uncompressedSize == 0xFFFF_FFFF, field + 8 <= end { uncompressedSize = directory.u64(at: field); field += 8 }
                    if compressedSize == 0xFFFF_FFFF, field + 8 <= end { compressedSize = directory.u64(at: field); field += 8 }
                    if localHeaderOffset == 0xFFFF_FFFF, field + 8 <= end { localHeaderOffset = directory.u64(at: field); field += 8 }
                }
                extraPosition += 4 + length
            }

            entries.append(Entry(
                name: name,
                compressedSize: Int64(compressedSize),
                uncompressedSize: Int64(uncompressedSize),
                crc32: crc,
                method: method,
                localHeaderOffset: Int64(localHeaderOffset),
                flags: flags
            ))
            position = next
        }
        guard entries.count == Int(entryCount) else { throw ArchiveError.truncated }
        return entries
    }

    private static func findSignature(_ signature: UInt32, in data: Data) -> Int? {
        let bytes = [UInt8](data)
        let pattern = [UInt8(signature & 0xFF), UInt8((signature >> 8) & 0xFF), UInt8((signature >> 16) & 0xFF), UInt8(signature >> 24)]
        guard bytes.count >= 4 else { return nil }
        var index = bytes.count - 4
        while index >= 0 {
            if bytes[index] == pattern[0], bytes[index + 1] == pattern[1], bytes[index + 2] == pattern[2], bytes[index + 3] == pattern[3] {
                return index
            }
            index -= 1
        }
        return nil
    }

    private static func decodeName(_ data: Data, utf8Flag: Bool) -> String {
        if utf8Flag, let name = String(data: data, encoding: .utf8) { return name }
        if let name = String(data: data, encoding: .utf8) { return name }
        let cp437 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosLatinUS.rawValue)))
        return String(data: data, encoding: cp437) ?? String(decoding: data, as: UTF8.self)
    }
}

/// Lecture d'entiers petit-boutistes dans un bloc de données.
struct ByteReader {
    let data: Data
    private let bytes: [UInt8]

    init(_ data: Data) {
        self.data = data
        self.bytes = [UInt8](data)
    }

    var count: Int { bytes.count }

    func u16(at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    func u32(at offset: Int) -> UInt32 {
        UInt32(u16(at: offset)) | UInt32(u16(at: offset + 2)) << 16
    }

    func u64(at offset: Int) -> UInt64 {
        UInt64(u32(at: offset)) | UInt64(u32(at: offset + 4)) << 32
    }
}
