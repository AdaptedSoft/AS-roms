import CryptoKit
import Foundation
import zlib

// MARK: - Feuille .cue

/// Lecture d'un .cue pour la conversion (F-27) : fichiers, modes, index, pré-écarts.
public struct CueSheet: Sendable, Equatable {
    public struct Track: Sendable, Equatable {
        public var number: Int
        /// Mode du .cue (« MODE1/2352 », « AUDIO »).
        public var mode: String
        public var fileName: String
        /// Index 00 et 01 en trames (75 par seconde) depuis le début du fichier.
        public var index00: Int?
        public var index01: Int
        /// Commande PREGAP (pré-écart virtuel, absent du fichier), en trames.
        public var pregapCommand: Int

        /// Type de piste au sens du .chd et taille d'un secteur dans le fichier.
        public var chdType: (type: String, sectorSize: Int)? {
            switch mode.uppercased() {
            case "AUDIO": ("AUDIO", 2352)
            case "MODE1/2352": ("MODE1_RAW", 2352)
            case "MODE1/2048": ("MODE1", 2048)
            case "MODE2/2352": ("MODE2_RAW", 2352)
            case "MODE2/2336": ("MODE2_FORM_MIX", 2336)
            case "MODE2/2048": ("MODE2_FORM1", 2048)
            case "MODE2/2324": ("MODE2_FORM2", 2324)
            default: nil
            }
        }
    }

    public var tracks: [Track]

    public static func parse(_ text: String) -> CueSheet {
        var tracks: [Track] = []
        var currentFile: String?
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard let keyword = words.first?.uppercased() else { continue }
            switch keyword {
            case "FILE":
                if let first = line.firstIndex(of: "\""), let last = line.lastIndex(of: "\""), first < last {
                    currentFile = String(line[line.index(after: first)..<last])
                } else if words.count >= 3 {
                    currentFile = words[1..<(words.count - 1)].joined(separator: " ")
                }
            case "TRACK":
                guard words.count >= 3, let number = Int(words[1]), let file = currentFile else { continue }
                tracks.append(Track(number: number, mode: words[2], fileName: file, index00: nil, index01: 0, pregapCommand: 0))
            case "INDEX":
                guard words.count >= 3, let index = Int(words[1]), let frames = frames(words[2]), !tracks.isEmpty else { continue }
                if index == 0 { tracks[tracks.count - 1].index00 = frames } else if index == 1 { tracks[tracks.count - 1].index01 = frames }
            case "PREGAP":
                guard words.count >= 2, let frames = frames(words[1]), !tracks.isEmpty else { continue }
                tracks[tracks.count - 1].pregapCommand = frames
            default:
                continue
            }
        }
        return CueSheet(tracks: tracks)
    }

    /// « mm:ss:ff » → trames.
    static func frames(_ text: String) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return parts[0] * 60 * 75 + parts[1] * 75 + parts[2]
    }
}

/// Une piste prête à être écrite dans un .chd.
public struct ChdInputTrack: Sendable, Equatable {
    public var number: Int
    public var type: String
    public var sectorSize: Int
    public var fileURL: URL
    public var byteOffset: Int64
    public var frames: Int
    public var pregap: Int
    /// Le pré-écart est contenu dans le fichier (INDEX 00) : type préfixé « V » dans les métadonnées.
    public var pregapInFile: Bool

    public var isAudio: Bool { type == "AUDIO" }

    public var storedFrames: Int {
        (frames + ChdTrackExtractor.trackPadding - 1) / ChdTrackExtractor.trackPadding * ChdTrackExtractor.trackPadding
    }
}

public enum ChdWriteError: Error, LocalizedError, Equatable {
    case unsupportedMode(String)
    case fileMissing(String)
    case badFileSize(String)
    case noTracks
    case deflate(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedMode(let mode): CoreText.text("error.chdWriter.unsupportedMode %@", mode)
        case .fileMissing(let name): CoreText.text("error.chdWriter.fileMissing %@", name)
        case .badFileSize(let name): CoreText.text("error.chdWriter.badFileSize %@", name)
        case .noTracks: CoreText.text("error.chdWriter.noTracks")
        case .deflate(let message): CoreText.text("error.writer.deflate %@", message)
        }
    }
}

extension CueSheet {
    /// Disposition des pistes dans leurs fichiers, comme chdman : un fichier par piste (Redump) ou
    /// plusieurs pistes dans un même fichier (index cumulés).
    public func layout(resolve: (String) -> URL?) throws -> [ChdInputTrack] {
        guard !tracks.isEmpty else { throw ChdWriteError.noTracks }
        var result: [ChdInputTrack] = []
        var byFile: [String: [Track]] = [:]
        var fileOrder: [String] = []
        for track in tracks {
            if byFile[track.fileName] == nil { fileOrder.append(track.fileName) }
            byFile[track.fileName, default: []].append(track)
        }
        for fileName in fileOrder {
            guard let url = resolve(fileName) else { throw ChdWriteError.fileMissing(fileName) }
            guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value else {
                throw ChdWriteError.fileMissing(fileName)
            }
            let group = byFile[fileName]!
            var byteOffset: Int64 = 0
            for (index, track) in group.enumerated() {
                guard let (type, sectorSize) = track.chdType else { throw ChdWriteError.unsupportedMode(track.mode) }
                let start = track.index00 ?? track.index01
                let frames: Int
                if index + 1 < group.count {
                    let next = group[index + 1]
                    frames = (next.index00 ?? next.index01) - start
                } else {
                    let remaining = size - byteOffset
                    guard remaining >= 0, remaining % Int64(sectorSize) == 0 else { throw ChdWriteError.badFileSize(fileName) }
                    frames = Int(remaining / Int64(sectorSize))
                }
                guard frames > 0 else { throw ChdWriteError.badFileSize(fileName) }
                let pregapInFile = track.index00 != nil
                let pregap = pregapInFile ? track.index01 - (track.index00 ?? 0) : track.pregapCommand
                result.append(ChdInputTrack(number: track.number, type: type, sectorSize: sectorSize, fileURL: url, byteOffset: byteOffset, frames: frames, pregap: max(0, pregap), pregapInFile: pregapInFile && pregap > 0))
                byteOffset += Int64(frames) * Int64(sectorSize)
            }
        }
        return result.sorted { $0.number < $1.number }
    }
}

// MARK: - Écriture .chd

/// Écriture d'un .chd version 5 tel que chdman le produit pour un CD : trames de 2448 octets
/// (données + sous-canal), pistes complétées à 4 trames, blocs de 8 trames compressés avec le
/// codec « zlib », carte compressée (codes de Huffman), métadonnées CHT2, SHA-1 des données
/// brutes et SHA-1 global. L'audio est stocké octets permutés (gros-boutiste), comme chdman.
public enum ChdWriter {
    public static let framesPerHunk = 8
    public static let frameSize = ChdTrackExtractor.frameSize
    public static let hunkBytes = framesPerHunk * ChdTrackExtractor.frameSize
    static let compressionNone: UInt8 = 4
    static let codecZlib: UInt32 = 0x7A6C_6962  // 'zlib'

    /// Écrit le .chd et renvoie, par piste, les empreintes des données telles qu'elles sont dans le fichier source.
    @discardableResult
    public static func write(tracks: [ChdInputTrack], to url: URL) throws -> [RomHashes] {
        guard !tracks.isEmpty else { throw ChdWriteError.noTracks }
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data(count: 124))
        var position: UInt64 = 124

        var hunk = [UInt8](repeating: 0, count: hunkBytes)
        var frameInHunk = 0
        var mapEntries: [(type: UInt8, length: UInt32, crc: UInt16)] = []
        var rawSHA1 = Insecure.SHA1()
        var logicalBytes: UInt64 = 0
        let compressed = UnsafeMutablePointer<Bytef>.allocate(capacity: hunkBytes)
        defer { compressed.deallocate() }
        var digests: [RomHashes] = []

        func flushHunk() throws {
            let crc = CRC16.compute(hunk)
            let produced = try hunk.withUnsafeBytes { try compressHunk($0, into: compressed, capacity: hunkBytes - 1) }
            if let produced {
                try handle.write(contentsOf: Data(bytes: compressed, count: produced))
                mapEntries.append((0, UInt32(produced), crc))
                position += UInt64(produced)
            } else {
                try handle.write(contentsOf: Data(hunk))
                mapEntries.append((compressionNone, UInt32(hunkBytes), crc))
                position += UInt64(hunkBytes)
            }
            for index in hunk.indices { hunk[index] = 0 }
            frameInHunk = 0
        }

        func appendFrame(_ body: (UnsafeMutableRawBufferPointer) -> Void) throws {
            try hunk.withUnsafeMutableBytes { buffer in
                let frame = UnsafeMutableRawBufferPointer(rebasing: buffer[(frameInHunk * frameSize)..<((frameInHunk + 1) * frameSize)])
                body(frame)
                rawSHA1.update(bufferPointer: UnsafeRawBufferPointer(frame))
            }
            logicalBytes += UInt64(frameSize)
            frameInHunk += 1
            if frameInHunk == framesPerHunk { try flushHunk() }
        }

        for track in tracks {
            let source = try FileHandle(forReadingFrom: track.fileURL)
            defer { try? source.close() }
            try source.seek(toOffset: UInt64(track.byteOffset))
            var hasher = RomHasher(level: .full)
            let sectorsPerRead = 64
            var remaining = track.frames
            while remaining > 0 {
                try Task.checkCancellation()
                let count = min(sectorsPerRead, remaining)
                guard let data = try source.read(upToCount: count * track.sectorSize), data.count == count * track.sectorSize else {
                    throw ChdWriteError.badFileSize(track.fileURL.lastPathComponent)
                }
                data.withUnsafeBytes { hasher.update($0) }
                for sector in 0..<count {
                    try appendFrame { frame in
                        data.withUnsafeBytes { bytes in
                            let start = sector * track.sectorSize
                            if track.isAudio {
                                var i = 0
                                while i + 1 < track.sectorSize {
                                    frame[i] = bytes[start + i + 1]
                                    frame[i + 1] = bytes[start + i]
                                    i += 2
                                }
                            } else {
                                frame.copyMemory(from: UnsafeRawBufferPointer(rebasing: bytes[start..<(start + track.sectorSize)]))
                            }
                        }
                    }
                }
                remaining -= count
            }
            for _ in track.frames..<track.storedFrames {
                try appendFrame { _ in }
            }
            digests.append(hasher.finalize().hashes)
        }
        if frameInHunk > 0 { try flushHunk() }

        // Métadonnées de pistes (CHT2), avec somme de contrôle.
        let metaOffset = position
        var metadataHashes: [Data] = []
        let texts = tracks.map { track in
            let pgType = (track.pregapInFile ? "V" : "") + track.type
            return "TRACK:\(track.number) TYPE:\(track.type) SUBTYPE:NONE FRAMES:\(track.frames) PREGAP:\(track.pregap) PGTYPE:\(pgType) PGSUB:NONE POSTGAP:0"
        }
        for (index, text) in texts.enumerated() {
            let payload = Data(text.utf8) + Data([0])
            let chunkLength = UInt64(16 + payload.count)
            let next: UInt64 = index + 1 < texts.count ? position + chunkLength : 0
            var chunk = BigEndianWriter()
            chunk.u32(ChdFile.cdTrackMetadata2Tag)
            chunk.bytes([0x01, UInt8((payload.count >> 16) & 0xFF), UInt8((payload.count >> 8) & 0xFF), UInt8(payload.count & 0xFF)])
            chunk.u64(next)
            chunk.bytes(Array(payload))
            try handle.write(contentsOf: chunk.data)
            position += chunkLength
            var entry = BigEndianWriter()
            entry.u32(ChdFile.cdTrackMetadata2Tag)
            entry.bytes(Array(Insecure.SHA1.hash(data: payload)))
            metadataHashes.append(entry.data)
        }

        // Carte compressée.
        let mapOffset = position
        let map = ChdMapEncoder.encode(entries: mapEntries, firstOffset: 124, hunkBytes: hunkBytes)
        try handle.write(contentsOf: map)
        position += UInt64(map.count)

        // En-tête.
        let rawDigest = Data(rawSHA1.finalize())
        var overall = Insecure.SHA1()
        overall.update(data: rawDigest)
        for entry in metadataHashes.sorted(by: { $0.lexicographicallyPrecedes($1) }) { overall.update(data: entry) }
        var header = BigEndianWriter()
        header.bytes(Array("MComprHD".utf8))
        header.u32(124)
        header.u32(5)
        header.u32(codecZlib)
        header.u32(0)
        header.u32(0)
        header.u32(0)
        header.u64(logicalBytes)
        header.u64(mapOffset)
        header.u64(metaOffset)
        header.u32(UInt32(hunkBytes))
        header.u32(UInt32(frameSize))
        header.bytes(Array(rawDigest))
        header.bytes(Array(overall.finalize()))
        header.bytes([UInt8](repeating: 0, count: 20))
        precondition(header.data.count == 124)
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: header.data)
        return digests
    }

    /// Image .iso : une seule piste MODE1 de secteurs de 2048 octets.
    public static func writeISO(_ iso: URL, to url: URL) throws -> [RomHashes] {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: iso.path)[.size] as? NSNumber)?.int64Value, size > 0, size % 2048 == 0 else {
            throw ChdWriteError.badFileSize(iso.lastPathComponent)
        }
        let track = ChdInputTrack(number: 1, type: "MODE1", sectorSize: 2048, fileURL: iso, byteOffset: 0, frames: Int(size / 2048), pregap: 0, pregapInFile: false)
        return try write(tracks: [track], to: url)
    }

    /// Deflate brut niveau 9 d'un bloc ; `nil` si le résultat ne tient pas dans `capacity` (bloc stocké tel quel).
    private static func compressHunk(_ input: UnsafeRawBufferPointer, into output: UnsafeMutablePointer<Bytef>, capacity: Int) throws -> Int? {
        var stream = z_stream()
        let status = deflateInit2_(&stream, 9, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { throw ChdWriteError.deflate("deflateInit2 \(status)") }
        defer { deflateEnd(&stream) }
        stream.next_in = UnsafeMutablePointer(mutating: input.baseAddress!.assumingMemoryBound(to: Bytef.self))
        stream.avail_in = uInt(input.count)
        stream.next_out = output
        stream.avail_out = uInt(capacity)
        let result = zlib.deflate(&stream, Z_FINISH)
        guard result == Z_STREAM_END else { return nil }
        return capacity - Int(stream.avail_out)
    }
}

/// CRC-16/CCITT (polynôme 0x1021, valeur initiale 0xFFFF), comme libchdr.
enum CRC16 {
    static let table: [UInt16] = (0..<256).map { index -> UInt16 in
        var crc = UInt16(index) << 8
        for _ in 0..<8 { crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1 }
        return crc
    }

    static func compute(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes { crc = (crc << 8) ^ table[Int((crc >> 8) ^ UInt16(byte))] }
        return crc
    }
}

/// Assemblage d'octets gros-boutiste.
struct BigEndianWriter {
    private(set) var data = Data()
    mutating func u16(_ value: UInt16) { data.append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xFF)]) }
    mutating func u32(_ value: UInt32) { for shift in stride(from: 24, through: 0, by: -8) { data.append(UInt8((value >> UInt32(shift)) & 0xFF)) } }
    mutating func u48(_ value: UInt64) { for shift in stride(from: 40, through: 0, by: -8) { data.append(UInt8((value >> UInt64(shift)) & 0xFF)) } }
    mutating func u64(_ value: UInt64) { for shift in stride(from: 56, through: 0, by: -8) { data.append(UInt8((value >> UInt64(shift)) & 0xFF)) } }
    mutating func bytes(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }
}

/// Flux de bits, bit de poids fort d'abord (lecture `bitstream_read` de libchdr).
struct BitWriter {
    private(set) var data = Data()
    private var accumulator: UInt32 = 0
    private var bits = 0

    mutating func write(_ value: UInt32, bits count: Int) {
        guard count > 0 else { return }
        for shift in stride(from: count - 1, through: 0, by: -1) {
            accumulator = (accumulator << 1) | ((value >> UInt32(shift)) & 1)
            bits += 1
            if bits == 8 { data.append(UInt8(accumulator & 0xFF)); accumulator = 0; bits = 0 }
        }
    }

    mutating func flush() {
        if bits > 0 { data.append(UInt8((accumulator << UInt32(8 - bits)) & 0xFF)); accumulator = 0; bits = 0 }
    }
}

/// Codes de Huffman canoniques à la manière de MAME (16 symboles, 8 bits au plus).
enum MameHuffman {
    static let symbolCount = 16
    static let maxBits = 8

    /// Longueurs de code par symbole (0 = inutilisé), arbre complet, longueur limitée par réduction de l'histogramme.
    static func lengths(histogram: [Int]) -> [UInt8] {
        var counts = histogram
        let used = counts.indices.filter { counts[$0] > 0 }
        if used.isEmpty { return [UInt8](repeating: 0, count: symbolCount) }
        if used.count == 1 {
            var lengths = [UInt8](repeating: 0, count: symbolCount)
            lengths[used[0]] = 1
            lengths[(used[0] + 1) % symbolCount] = 1
            return lengths
        }
        while true {
            let lengths = huffmanLengths(counts)
            if lengths.max()! <= UInt8(maxBits) { return lengths }
            counts = counts.map { $0 > 0 ? max(1, $0 / 2) : 0 }
        }
    }

    private static func huffmanLengths(_ counts: [Int]) -> [UInt8] {
        struct Node { var weight: Int; var symbols: [Int] }
        var nodes = counts.indices.filter { counts[$0] > 0 }.map { Node(weight: counts[$0], symbols: [$0]) }
        var lengths = [UInt8](repeating: 0, count: symbolCount)
        while nodes.count > 1 {
            nodes.sort { ($0.weight, $0.symbols[0]) < ($1.weight, $1.symbols[0]) }
            let a = nodes.removeFirst()
            let b = nodes.removeFirst()
            for symbol in a.symbols + b.symbols { lengths[symbol] += 1 }
            nodes.append(Node(weight: a.weight + b.weight, symbols: a.symbols + b.symbols))
        }
        return lengths
    }

    /// Attribution canonique de `huffman_assign_canonical_codes` : les codes longs d'abord.
    static func codes(lengths: [UInt8]) -> [UInt32] {
        var histogram = [Int](repeating: 0, count: 33)
        for length in lengths where length > 0 { histogram[Int(length)] += 1 }
        var start = 0
        for length in stride(from: 32, through: 1, by: -1) {
            let next = (start + histogram[length]) >> 1
            histogram[length] = start
            start = next
        }
        var codes = [UInt32](repeating: 0, count: lengths.count)
        for (symbol, length) in lengths.enumerated() where length > 0 {
            codes[symbol] = UInt32(histogram[Int(length)])
            histogram[Int(length)] += 1
        }
        return codes
    }

    /// Arbre exporté comme `huffman_import_tree_rle` l'attend (4 bits par longueur, 1 échappé en « 1 1 »).
    static func writeTree(lengths: [UInt8], into writer: inout BitWriter) {
        for length in lengths {
            if length == 1 { writer.write(1, bits: 4); writer.write(1, bits: 4) } else { writer.write(UInt32(length), bits: 4) }
        }
    }
}

/// Carte compressée v5 : types codés par Huffman avec répétitions, puis longueur et CRC de chaque bloc.
enum ChdMapEncoder {
    static let rleSmall: UInt8 = 7
    static let rleLarge: UInt8 = 8

    static func bitsNeeded(_ value: UInt64) -> Int {
        var value = value
        var result = 0
        while value != 0 { value >>= 1; result += 1 }
        return result
    }

    /// Symboles des types avec codes de répétition, tels que le décodeur les consomme.
    static func symbols(types: [UInt8]) -> [UInt8] {
        var symbols: [UInt8] = []
        var index = 0
        while index < types.count {
            let type = types[index]
            var run = 1
            while index + run < types.count, types[index + run] == type { run += 1 }
            symbols.append(type)
            var remaining = run - 1
            while remaining > 0 {
                if remaining < 3 {
                    symbols.append(type)
                    remaining -= 1
                } else if remaining <= 18 {
                    symbols.append(rleSmall)
                    symbols.append(UInt8(remaining - 3))
                    remaining = 0
                } else if remaining <= 274 {
                    let value = remaining - 19
                    symbols.append(rleLarge)
                    symbols.append(UInt8(value >> 4))
                    symbols.append(UInt8(value & 15))
                    remaining = 0
                } else {
                    symbols.append(rleLarge)
                    symbols.append(15)
                    symbols.append(15)
                    remaining -= 274
                }
            }
            index += run
        }
        return symbols
    }

    static func encode(entries: [(type: UInt8, length: UInt32, crc: UInt16)], firstOffset: UInt64, hunkBytes: Int) -> Data {
        // Carte brute (12 octets par bloc) pour la somme de contrôle.
        var raw: [UInt8] = []
        var offset = firstOffset
        var maxLength: UInt64 = 0
        for entry in entries {
            var writer = BigEndianWriter()
            writer.bytes([entry.type])
            writer.bytes([UInt8((entry.length >> 16) & 0xFF), UInt8((entry.length >> 8) & 0xFF), UInt8(entry.length & 0xFF)])
            writer.u48(offset)
            writer.u16(entry.crc)
            raw.append(contentsOf: writer.data)
            offset += UInt64(entry.length)
            if entry.type != ChdWriter.compressionNone { maxLength = max(maxLength, UInt64(entry.length)) }
        }
        let mapCRC = CRC16.compute(raw)
        let lengthBits = bitsNeeded(maxLength)
        let selfBits = bitsNeeded(UInt64(entries.count))

        let symbols = symbols(types: entries.map(\.type))
        var histogram = [Int](repeating: 0, count: MameHuffman.symbolCount)
        for symbol in symbols { histogram[Int(symbol)] += 1 }
        let lengths = MameHuffman.lengths(histogram: histogram)
        let codes = MameHuffman.codes(lengths: lengths)

        var bits = BitWriter()
        MameHuffman.writeTree(lengths: lengths, into: &bits)
        for symbol in symbols { bits.write(codes[Int(symbol)], bits: Int(lengths[Int(symbol)])) }
        for entry in entries {
            if entry.type != ChdWriter.compressionNone { bits.write(entry.length, bits: lengthBits) }
            bits.write(UInt32(entry.crc), bits: 16)
        }
        bits.flush()

        var header = BigEndianWriter()
        header.u32(UInt32(bits.data.count))
        header.u48(firstOffset)
        header.u16(mapCRC)
        header.bytes([UInt8(lengthBits), UInt8(selfBits), 0, 0])
        return header.data + bits.data
    }
}
