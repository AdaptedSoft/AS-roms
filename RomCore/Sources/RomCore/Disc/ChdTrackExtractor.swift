import CryptoKit
import Foundation

/// Une piste décrite par les métadonnées du .chd.
public struct ChdTrack: Sendable, Equatable {
    public var number: Int
    public var type: String
    public var subtype: String
    public var frames: Int
    public var pregap: Int
    public var postgap: Int
    public var pad: Int

    public var isAudio: Bool { type == "AUDIO" }

    /// Position et taille des données utiles dans une trame de 2448 octets : chdman place les
    /// données du fichier d'origine au début de la trame, quelle que soit leur taille de secteur.
    public var dataRange: (offset: Int, length: Int) {
        switch type {
        case "MODE1", "MODE2_FORM1": (0, 2048)
        case "MODE2", "MODE2_FORM_MIX": (0, 2336)
        case "MODE2_FORM2": (0, 2324)
        default: (0, 2352)
        }
    }

    /// Nombre de trames stockées, arrondi au multiple de 4 (CD_TRACK_PADDING).
    public var storedFrames: Int {
        (frames + ChdTrackExtractor.trackPadding - 1) / ChdTrackExtractor.trackPadding * ChdTrackExtractor.trackPadding
    }
}

/// Empreintes d'une piste reconstruite.
public struct ChdTrackHashes: Sendable, Equatable {
    public var track: ChdTrack
    /// Données telles que stockées dans le .chd.
    public var hashes: RomHashes
    /// Pour l'audio, données avec les octets permutés deux à deux (l'ordre des octets diffère
    /// selon l'outil et le format d'origine) ; le DAT tranche.
    public var swappedHashes: RomHashes?
}

/// Résultat de la lecture d'un .chd.
public struct ChdScanOutcome: Sendable, Equatable {
    public var tracks: [ChdTrackHashes]
    public var isGdrom: Bool
    /// `nil` si l'intégrité n'a pas été vérifiée (analyse rapide).
    public var rawSHA1Matches: Bool?
    public var rawSHA1: String
    /// SHA-1 global de l'en-tête (empreinte `<disk>` des DAT MAME).
    public var sha1: String = ""
}

/// Reconstruit les pistes d'un .chd créé par chdman à partir d'un .cue/.bin ou d'un .gdi :
/// chaque trame fait 2448 octets (2352 de données + 96 de sous-canal), les pistes se suivent,
/// chacune complétée à un multiple de 4 trames.
public enum ChdTrackExtractor {
    public static let frameSize = 2448
    public static let sectorData = 2352
    public static let trackPadding = 4

    // MARK: - Métadonnées

    public static func tracks(in chd: ChdFile) throws -> (tracks: [ChdTrack], isGdrom: Bool) {
        for (tag, isGdrom) in [(ChdFile.cdTrackMetadata2Tag, false), (ChdFile.cdTrackMetadataTag, false), (ChdFile.gdromTrackMetadataTag, true), (ChdFile.gdromOldMetadataTag, true)] {
            var tracks: [ChdTrack] = []
            var index = 0
            while let text = chd.metadata(tag: tag, index: index) {
                tracks.append(try parse(text))
                index += 1
            }
            if !tracks.isEmpty {
                return (tracks.sorted { $0.number < $1.number }, isGdrom)
            }
        }
        throw ChdError.noTrackMetadata
    }

    /// « TRACK:1 TYPE:MODE1_RAW SUBTYPE:NONE FRAMES:1234 PREGAP:0 PGTYPE:MODE1 PGSUB:NONE POSTGAP:0 »
    static func parse(_ text: String) throws -> ChdTrack {
        var values: [String: String] = [:]
        for token in text.split(separator: " ") {
            let parts = token.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            values[String(parts[0])] = String(parts[1])
        }
        guard let number = values["TRACK"].flatMap(Int.init), let type = values["TYPE"], let frames = values["FRAMES"].flatMap(Int.init) else {
            throw ChdError.invalidMetadata(text)
        }
        return ChdTrack(
            number: number,
            type: type,
            subtype: values["SUBTYPE"] ?? "NONE",
            frames: frames,
            pregap: values["PREGAP"].flatMap(Int.init) ?? 0,
            postgap: values["POSTGAP"].flatMap(Int.init) ?? 0,
            pad: values["PAD"].flatMap(Int.init) ?? 0
        )
    }

    // MARK: - Lecture

    /// Lit tout le .chd une seule fois : empreintes de chaque piste, et contrôle d'intégrité
    /// (SHA-1 des données brutes comparé à l'en-tête) en analyse complète.
    public static func scan(url: URL, level: ScanLevel, isCancelled: () -> Bool = { false }) throws -> ChdScanOutcome {
        let chd = try ChdFile(url: url)
        let (tracks, isGdrom) = try tracks(in: chd)
        guard chd.hunkBytes % frameSize == 0 else {
            throw ChdError.invalidMetadata("hunk size \(chd.hunkBytes) is not a multiple of a CD frame")
        }
        let framesPerHunk = chd.hunkBytes / frameSize

        // Bornes de chaque piste en trames stockées.
        struct Region { let track: Int; let start: Int; let end: Int }
        var regions: [Region] = []
        var offset = 0
        for (index, track) in tracks.enumerated() {
            regions.append(Region(track: index, start: offset, end: offset + track.frames))
            offset += track.storedFrames
        }

        var hashers = tracks.map { _ in RomHasher(level: level) }
        var swappedHashers: [StreamingHasher?] = tracks.map { $0.isAudio ? StreamingHasher(level: level) : nil }
        var integrity = level == .full ? Insecure.SHA1() : nil
        var remainingBytes = chd.logicalBytes

        let hunk = UnsafeMutableRawPointer.allocate(byteCount: chd.hunkBytes, alignment: 16)
        defer { hunk.deallocate() }
        let swapBuffer = UnsafeMutableRawPointer.allocate(byteCount: sectorData, alignment: 16)
        defer { swapBuffer.deallocate() }

        var regionIndex = 0
        var frame = 0
        for hunkIndex in 0..<chd.totalHunks {
            if isCancelled() { throw CancellationError() }
            try chd.readHunk(hunkIndex, into: hunk)
            if remainingBytes > 0 {
                let count = Int(min(Int64(chd.hunkBytes), remainingBytes))
                integrity?.update(bufferPointer: UnsafeRawBufferPointer(start: hunk, count: count))
                remainingBytes -= Int64(count)
            }
            for frameInHunk in 0..<framesPerHunk {
                defer { frame += 1 }
                while regionIndex < regions.count, frame >= regions[regionIndex].end, frame >= regions[regionIndex].start + tracks[regions[regionIndex].track].storedFrames {
                    regionIndex += 1
                }
                guard regionIndex < regions.count else { break }
                let region = regions[regionIndex]
                guard frame >= region.start, frame < region.end else { continue }
                let track = tracks[region.track]
                let range = track.dataRange
                let sector = hunk.advanced(by: frameInHunk * frameSize + range.offset)
                hashers[region.track].update(UnsafeRawBufferPointer(start: sector, count: range.length))
                if swappedHashers[region.track] != nil {
                    let source = sector.assumingMemoryBound(to: UInt8.self)
                    let target = swapBuffer.assumingMemoryBound(to: UInt8.self)
                    var i = 0
                    while i + 1 < range.length {
                        target[i] = source[i + 1]
                        target[i + 1] = source[i]
                        i += 2
                    }
                    swappedHashers[region.track]?.update(UnsafeRawBufferPointer(start: swapBuffer, count: range.length))
                }
            }
        }

        let results = tracks.indices.map { index in
            ChdTrackHashes(track: tracks[index], hashes: hashers[index].finalize().hashes, swappedHashes: swappedHashers[index]?.finalize())
        }
        var matches: Bool?
        if let integrity {
            let digest = integrity.finalize().map { String(format: "%02x", $0) }.joined()
            matches = digest == chd.rawSHA1
        }
        return ChdScanOutcome(tracks: results, isGdrom: isGdrom, rawSHA1Matches: matches, rawSHA1: chd.rawSHA1, sha1: chd.sha1)
    }

    /// Nom de fichier de piste à la manière de Redump : « Jeu (Track 1).bin », « Jeu (Track 01).bin »
    /// à partir de dix pistes, ou « Jeu.bin » pour une piste unique.
    public static func trackFileName(base: String, track: ChdTrack, trackCount: Int) -> String {
        guard trackCount > 1 else { return "\(base).bin" }
        let number = trackCount >= 10 ? String(format: "%02d", track.number) : String(track.number)
        return "\(base) (Track \(number)).bin"
    }
}
