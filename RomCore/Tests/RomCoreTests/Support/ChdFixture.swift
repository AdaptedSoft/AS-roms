import CryptoKit
import Foundation
@testable import RomCore

/// Écrit un .chd version 5 non compressé (format CD : trames de 2448 octets), pour les tests.
/// Seule la lecture est implémentée dans l'application ; cet écrivain minimal ne sert qu'aux tests.
enum ChdFixture {
    struct Track {
        var type: String
        /// Données utiles de chaque secteur (2352 octets par trame pour les types bruts et l'audio).
        var sectors: [Data]
    }

    static let frameSize = 2448
    static let framesPerHunk = 8

    static func write(to url: URL, tracks: [Track], gdrom: Bool = false, corruptFirstSector: Bool = false) throws {
        // Données : chaque piste complétée à un multiple de 4 trames.
        var raw = Data()
        var metadata: [String] = []
        for (index, track) in tracks.enumerated() {
            let frames = track.sectors.count
            let padded = (frames + 3) / 4 * 4
            for sector in track.sectors {
                var frame = Data(count: frameSize)
                let range = ChdTrack(number: 0, type: track.type, subtype: "NONE", frames: 0, pregap: 0, postgap: 0, pad: 0).dataRange
                frame.replaceSubrange(range.offset..<(range.offset + sector.count), with: sector)
                raw.append(frame)
            }
            raw.append(Data(count: (padded - frames) * frameSize))
            if gdrom {
                metadata.append("TRACK:\(index + 1) TYPE:\(track.type) SUBTYPE:NONE FRAMES:\(frames) PAD:0 PREGAP:0 PGTYPE:\(track.type) PGSUB:NONE POSTGAP:0")
            } else {
                metadata.append("TRACK:\(index + 1) TYPE:\(track.type) SUBTYPE:NONE FRAMES:\(frames) PREGAP:0 PGTYPE:\(track.type) PGSUB:NONE POSTGAP:0")
            }
        }
        let hunkBytes = frameSize * framesPerHunk
        let totalHunks = (raw.count + hunkBytes - 1) / hunkBytes
        raw.append(Data(count: totalHunks * hunkBytes - raw.count))
        let logicalBytes = raw.count
        let rawSHA1 = Data(Insecure.SHA1.hash(data: raw))
        if corruptFirstSector {
            raw[100] ^= 0xFF
        }

        // Mise en page : en-tête (124) + carte, puis les blocs alignés sur leur taille, puis les métadonnées.
        let headerLength = 124
        let mapOffset = headerLength
        let mapLength = totalHunks * 4
        let dataOffset = ((mapOffset + mapLength + hunkBytes - 1) / hunkBytes) * hunkBytes
        let metaOffset = dataOffset + raw.count

        var file = Data()
        file.append(contentsOf: Array("MComprHD".utf8))
        file.append(be32(UInt32(headerLength)))
        file.append(be32(5))
        for _ in 0..<4 { file.append(be32(0)) }
        file.append(be64(UInt64(logicalBytes)))
        file.append(be64(UInt64(mapOffset)))
        file.append(be64(UInt64(metaOffset)))
        file.append(be32(UInt32(hunkBytes)))
        file.append(be32(UInt32(frameSize)))
        file.append(rawSHA1)
        file.append(rawSHA1)
        file.append(Data(count: 20))
        precondition(file.count == headerLength)
        for hunk in 0..<totalHunks {
            file.append(be32(UInt32((dataOffset + hunk * hunkBytes) / hunkBytes)))
        }
        file.append(Data(count: dataOffset - file.count))
        file.append(raw)
        let tag = gdrom ? ChdFile.gdromTrackMetadataTag : ChdFile.cdTrackMetadata2Tag
        var position = metaOffset
        for (index, text) in metadata.enumerated() {
            let payload = Data(text.utf8) + Data([0])
            let chunkLength = 4 + 4 + 8 + payload.count
            let next = index + 1 < metadata.count ? position + chunkLength : 0
            file.append(be32(tag))
            file.append(contentsOf: [0x01, UInt8((payload.count >> 16) & 0xFF), UInt8((payload.count >> 8) & 0xFF), UInt8(payload.count & 0xFF)])
            file.append(be64(UInt64(next)))
            file.append(payload)
            position += chunkLength
        }
        try file.write(to: url)
    }

    private static func be32(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)])
    }

    private static func be64(_ value: UInt64) -> Data {
        Data((0..<8).map { UInt8((value >> (56 - 8 * UInt64($0))) & 0xFF) })
    }

    /// Secteurs pseudo-aléatoires de 2352 octets.
    static func sectors(count: Int, seed: UInt64) -> [Data] {
        (0..<count).map { TestFixtures.bytes(count: 2352, seed: seed &+ UInt64($0)) }
    }

    static func swapped(_ data: Data) -> Data {
        var out = data
        var i = 0
        while i + 1 < out.count {
            out.swapAt(i, i + 1)
            i += 2
        }
        return out
    }
}
