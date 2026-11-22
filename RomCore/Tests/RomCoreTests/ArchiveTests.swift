import Foundation
import Testing
@testable import RomCore

@Suite("Lecteur .zip")
struct ZipArchiveTests {
    let files: [String: Data] = [
        "jeu1.sfc": TestFixtures.bytes(count: 70_000, seed: 11),
        "dossier/jeu2.nes": TestFixtures.bytes(count: 24_592, seed: 12),
        "vide.bin": Data(),
    ]

    private func readAll(_ reader: any ArchiveReader) throws -> [String: (Data, ArchiveEntry)] {
        var result: [String: (Data, ArchiveEntry)] = [:]
        try reader.enumerate { entry, read in
            var data = Data()
            try read { data.append(contentsOf: $0) }
            result[entry.name] = (data, entry)
        }
        return result
    }

    @Test("Répertoire central : noms, tailles et CRC sans décompression")
    func centralDirectory() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let zipURL = dir.appendingPathComponent("test.zip")
        try TestFixtures.makeZip(at: zipURL, files: files)
        let zip = try ZipArchive(url: zipURL)
        let entries = Dictionary(uniqueKeysWithValues: zip.fileEntries.map { ($0.name, $0) })
        #expect(entries.count == 3)
        for (name, data) in files {
            #expect(entries[name]?.size == Int64(data.count))
            #expect(entries[name]?.storedCRC32 == StreamingHasher.hashes(of: data, level: .quick).crc32)
        }
    }

    @Test("Contenu décompressé identique (deflate et stored)")
    func contents() throws {
        let dir = try TestFixtures.makeTempDirectory()
        for stored in [false, true] {
            let zipURL = dir.appendingPathComponent(stored ? "stored.zip" : "deflate.zip")
            try TestFixtures.makeZip(at: zipURL, files: files, stored: stored)
            let zip = try ZipArchive(url: zipURL)
            if !stored {
                #expect(zip.entries.contains { $0.method == 8 })
            }
            let read = try readAll(zip)
            for (name, data) in files {
                #expect(read[name]?.0 == data, "\(name) stored=\(stored)")
            }
        }
    }

    @Test("Gros fichiers compressés (plusieurs Mo, compressibles ou non)")
    func largeEntries() throws {
        let dir = try TestFixtures.makeTempDirectory()
        var text = Data()
        for i in 0..<120_000 {
            text.append(contentsOf: Array("<rom name=\"Jeu \(i) (Europe).nes\" size=\"40976\" crc=\"1a2b3c4d\"/>\n".utf8))
        }
        let large: [String: Data] = [
            "texte.dat": text,                                    // très compressible, ~6 Mo
            "aleatoire.bin": TestFixtures.bytes(count: 2_500_000, seed: 42),  // incompressible
            "moyen.sfc": TestFixtures.bytes(count: 1_048_576, seed: 43),      // exactement 1 Mio
        ]
        let zipURL = dir.appendingPathComponent("gros.zip")
        try TestFixtures.makeZip(at: zipURL, files: large)
        let zip = try ZipArchive(url: zipURL)
        let read = try readAll(zip)
        for (name, data) in large {
            #expect(read[name]?.0.count == data.count, Comment(rawValue: name))
            #expect(read[name]?.0 == data, Comment(rawValue: name))
            #expect(StreamingHasher.hashes(of: read[name]!.0, level: .quick).crc32 == read[name]!.1.storedCRC32, Comment(rawValue: name))
        }
    }

    @Test("Un fichier qui n'est pas un zip est refusé")
    func notAZip() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("faux.zip")
        try TestFixtures.bytes(count: 500, seed: 9).write(to: url)
        #expect(throws: ArchiveError.notAZipFile) { try ZipArchive(url: url) }
    }

    @Test("Un zip tronqué est signalé")
    func truncated() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let zipURL = dir.appendingPathComponent("test.zip")
        try TestFixtures.makeZip(at: zipURL, files: files)
        let data = try Data(contentsOf: zipURL)
        let truncatedURL = dir.appendingPathComponent("tronque.zip")
        try data.prefix(data.count / 2).write(to: truncatedURL)
        #expect(throws: (any Error).self) { try ZipArchive(url: truncatedURL) }
    }

    @Test("Des données altérées donnent un CRC différent de celui inscrit")
    func corruptedData() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let zipURL = dir.appendingPathComponent("test.zip")
        try TestFixtures.makeZip(at: zipURL, files: ["jeu.bin": files["jeu1.sfc"]!], stored: true)
        var data = try Data(contentsOf: zipURL)
        let zip = try ZipArchive(url: zipURL)
        let entry = zip.entries[0]
        data[Int(entry.localHeaderOffset) + 30 + entry.name.utf8.count + 100] ^= 0xFF
        let corruptURL = dir.appendingPathComponent("altere.zip")
        try data.write(to: corruptURL)
        let corrupt = try ZipArchive(url: corruptURL)
        let read = try readAll(corrupt)
        let computed = StreamingHasher.hashes(of: read["jeu.bin"]!.0, level: .quick).crc32
        #expect(computed != read["jeu.bin"]!.1.storedCRC32)
    }
}

@Suite("Lecteur libarchive (.7z, .rar)")
struct LibArchiveTests {
    let files: [String: Data] = [
        "jeu1.sfc": TestFixtures.bytes(count: 70_000, seed: 21),
        "dossier/jeu2.nes": TestFixtures.bytes(count: 24_592, seed: 22),
    ]

    @Test("Un .7z est lu entrée par entrée sans extraction")
    func sevenZip() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("test.7z")
        try TestFixtures.make7z(at: url, files: files)
        var read: [String: Data] = [:]
        var sizes: [String: Int64] = [:]
        try LibArchiveReader(url: url).enumerate { entry, readEntry in
            var data = Data()
            try readEntry { data.append(contentsOf: $0) }
            read[entry.name] = data
            sizes[entry.name] = entry.size
        }
        #expect(read.count == 2)
        for (name, data) in files {
            #expect(read[name] == data)
            #expect(sizes[name] == Int64(data.count))
        }
        let listing = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(listing.count == 1, "rien n'a été extrait")
    }

    @Test("Un fichier qui n'est pas une archive est refusé")
    func notAnArchive() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("faux.7z")
        try TestFixtures.bytes(count: 500, seed: 9).write(to: url)
        #expect(throws: (any Error).self) {
            try LibArchiveReader(url: url).enumerate { _, _ in }
        }
    }
}
