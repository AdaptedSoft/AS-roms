import Foundation
import Testing
@testable import RomCore

@Suite("Écriture .chd et conversion (F-27)")
struct ChdWriterTests {
    private func data(sectors: Int, size: Int, seed: UInt64) -> Data {
        var result = Data()
        for index in 0..<sectors { result.append(TestFixtures.bytes(count: size, seed: seed &+ UInt64(index))) }
        return result
    }

    @Test("Lecture du .cue : index, pré-écart, modes")
    func cueParsing() throws {
        let text = """
        FILE "Jeu (Europe) (Track 1).bin" BINARY
          TRACK 01 MODE1/2352
            INDEX 01 00:00:00
        FILE "Jeu (Europe) (Track 2).bin" BINARY
          TRACK 02 AUDIO
            INDEX 00 00:00:00
            INDEX 01 00:02:00
        FILE "Jeu (Europe) (Track 3).bin" BINARY
          TRACK 03 AUDIO
            PREGAP 00:01:00
            INDEX 01 00:00:00
        """
        let cue = CueSheet.parse(text)
        #expect(cue.tracks.count == 3)
        #expect(cue.tracks[0].chdType?.type == "MODE1_RAW")
        #expect(cue.tracks[1].index00 == 0)
        #expect(cue.tracks[1].index01 == 150)
        #expect(cue.tracks[2].pregapCommand == 75)
        #expect(CueSheet.frames("01:02:03") == 4653)
        #expect(CueSheet.Track(number: 1, mode: "MODE2/2336", fileName: "", index00: nil, index01: 0, pregapCommand: 0).chdType?.sectorSize == 2336)
    }

    @Test("Cue Redump (un fichier par piste) : .chd relu par libchdr, intégrité, empreintes des pistes, pré-écart audio, déterminisme")
    func redumpCue() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let track1 = data(sectors: 10, size: 2352, seed: 500)
        let track2 = data(sectors: 7, size: 2352, seed: 600)
        try track1.write(to: dir.appendingPathComponent("Jeu (Track 1).bin"))
        try track2.write(to: dir.appendingPathComponent("Jeu (Track 2).bin"))
        let cue = """
        FILE "Jeu (Track 1).bin" BINARY
          TRACK 01 MODE1/2352
            INDEX 01 00:00:00
        FILE "Jeu (Track 2).bin" BINARY
          TRACK 02 AUDIO
            INDEX 00 00:00:00
            INDEX 01 00:00:02
        """
        let tracks = try CueSheet.parse(cue).layout { dir.appendingPathComponent($0) }
        #expect(tracks.map(\.frames) == [10, 7])
        #expect(tracks[1].pregap == 2)
        #expect(tracks[1].pregapInFile)
        let output = dir.appendingPathComponent("Jeu.chd")
        let digests = try ChdWriter.write(tracks: tracks, to: output)
        #expect(digests == [StreamingHasher.hashes(of: track1), StreamingHasher.hashes(of: track2)])

        let chd = try ChdFile(url: output)
        #expect(chd.version == 5)
        #expect(chd.hunkBytes == 19584)
        #expect(chd.logicalBytes == Int64((12 + 8) * 2448))
        #expect(chd.metadata(tag: ChdFile.cdTrackMetadata2Tag, index: 1) == "TRACK:2 TYPE:AUDIO SUBTYPE:NONE FRAMES:7 PREGAP:2 PGTYPE:VAUDIO PGSUB:NONE POSTGAP:0")
        let scan = try ChdTrackExtractor.scan(url: output, level: .full)
        #expect(scan.rawSHA1Matches == true)
        #expect(scan.tracks.count == 2)
        #expect(scan.tracks[0].hashes == StreamingHasher.hashes(of: track1))
        // Audio stocké octets permutés : l'empreinte « permutée » retrouve le fichier d'origine.
        #expect(scan.tracks[1].swappedHashes == StreamingHasher.hashes(of: track2))
        #expect(scan.tracks[1].hashes == StreamingHasher.hashes(of: ChdFixture.swapped(track2)))

        let again = dir.appendingPathComponent("Jeu2.chd")
        try ChdWriter.write(tracks: tracks, to: again)
        #expect(try Data(contentsOf: output) == Data(contentsOf: again))
    }

    @Test("Cue à fichier unique : pistes découpées par les index ; image .iso : piste MODE1")
    func singleFileCueAndIso() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let part1 = data(sectors: 6, size: 2352, seed: 700)
        let part2 = data(sectors: 9, size: 2352, seed: 800)
        try (part1 + part2).write(to: dir.appendingPathComponent("Jeu.bin"))
        let cue = """
        FILE "Jeu.bin" BINARY
          TRACK 01 MODE2/2352
            INDEX 01 00:00:00
          TRACK 02 AUDIO
            INDEX 01 00:00:06
        """
        let tracks = try CueSheet.parse(cue).layout { dir.appendingPathComponent($0) }
        #expect(tracks.map(\.frames) == [6, 9])
        #expect(tracks[1].byteOffset == 6 * 2352)
        let output = dir.appendingPathComponent("Jeu.chd")
        try ChdWriter.write(tracks: tracks, to: output)
        let scan = try ChdTrackExtractor.scan(url: output, level: .full)
        #expect(scan.rawSHA1Matches == true)
        #expect(scan.tracks[0].hashes == StreamingHasher.hashes(of: part1))
        #expect(scan.tracks[1].swappedHashes == StreamingHasher.hashes(of: part2))

        let iso = data(sectors: 5, size: 2048, seed: 900)
        let isoURL = dir.appendingPathComponent("Image.iso")
        try iso.write(to: isoURL)
        let isoChd = dir.appendingPathComponent("Image.chd")
        let digests = try ChdWriter.writeISO(isoURL, to: isoChd)
        #expect(digests == [StreamingHasher.hashes(of: iso)])
        let isoScan = try ChdTrackExtractor.scan(url: isoChd, level: .full)
        #expect(isoScan.rawSHA1Matches == true)
        #expect(isoScan.tracks[0].track.type == "MODE1")
        #expect(isoScan.tracks[0].hashes == StreamingHasher.hashes(of: iso))
        // Taille non multiple de 2048 refusée.
        try Data(count: 3000).write(to: dir.appendingPathComponent("mauvais.iso"))
        #expect(throws: ChdWriteError.badFileSize("mauvais.iso")) {
            try ChdWriter.writeISO(dir.appendingPathComponent("mauvais.iso"), to: dir.appendingPathComponent("mauvais.chd"))
        }
    }

    @Test("Carte longue : blocs compressibles et incompressibles mêlés, répétitions courtes et longues")
    func longMap() throws {
        let dir = try TestFixtures.makeTempDirectory()
        // 8 trames par bloc : 150 blocs de zéros, 300 blocs aléatoires, 2 blocs de zéros, 1 aléatoire, 40 zéros.
        var payload = Data()
        func append(hunks: Int, random: Bool, seed: UInt64) {
            for index in 0..<hunks {
                payload.append(random ? TestFixtures.bytes(count: 8 * 2352, seed: seed &+ UInt64(index)) : Data(count: 8 * 2352))
            }
        }
        append(hunks: 150, random: false, seed: 0)
        append(hunks: 300, random: true, seed: 1000)
        append(hunks: 2, random: false, seed: 0)
        append(hunks: 1, random: true, seed: 5000)
        append(hunks: 40, random: false, seed: 0)
        let bin = dir.appendingPathComponent("Long.bin")
        try payload.write(to: bin)
        let track = ChdInputTrack(number: 1, type: "MODE1_RAW", sectorSize: 2352, fileURL: bin, byteOffset: 0, frames: payload.count / 2352, pregap: 0, pregapInFile: false)
        let output = dir.appendingPathComponent("Long.chd")
        try ChdWriter.write(tracks: [track], to: output)
        let chd = try ChdFile(url: output)
        #expect(chd.totalHunks == 493)
        let scan = try ChdTrackExtractor.scan(url: output, level: .full)
        #expect(scan.rawSHA1Matches == true)
        #expect(scan.tracks[0].hashes == StreamingHasher.hashes(of: payload))
        // Les blocs de zéros sont compressés : le fichier est bien plus petit que les données.
        let size = try FileManager.default.attributesOfItem(atPath: output.path)[.size] as! Int
        #expect(size < payload.count && size > payload.count / 2)
    }

    @Test("Codes de Huffman : symboles avec répétitions et attribution canonique")
    func huffman() {
        #expect(ChdMapEncoder.symbols(types: [0, 0, 0, 0, 0, 4, 4, 0]) == [0, 7, 1, 4, 4, 0])
        #expect(ChdMapEncoder.symbols(types: [UInt8](repeating: 4, count: 300)) == [4, 8, 15, 15, 8, 0, 6])
        #expect(ChdMapEncoder.symbols(types: [UInt8](repeating: 0, count: 20)) == [0, 8, 0, 0])
        let lengths = MameHuffman.lengths(histogram: [50, 0, 0, 0, 20, 0, 0, 10, 5] + [Int](repeating: 0, count: 7))
        #expect(lengths.filter { $0 > 0 }.count == 4)
        #expect(lengths.map { $0 > 0 ? 1.0 / pow(2.0, Double($0)) : 0 }.reduce(0, +) == 1.0)
        let codes = MameHuffman.codes(lengths: [1, 2, 2] + [UInt8](repeating: 0, count: 13))
        #expect(codes[0] == 1 && codes[1] == 0 && codes[2] == 1)
        #expect(MameHuffman.lengths(histogram: [0, 0, 0, 0, 9] + [Int](repeating: 0, count: 11)).filter { $0 == 1 }.count == 2)
    }
}
