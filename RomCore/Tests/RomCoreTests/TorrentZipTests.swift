import Foundation
import Testing
@testable import RomCore

@Suite("Écriture TorrentZip (F-12)")
struct TorrentZipTests {
    private func member(_ name: String, _ data: Data) -> ArchiveMemberInput {
        ArchiveMemberInput(name: name, size: Int64(data.count)) { consumer in
            try data.withUnsafeBytes { try consumer($0) }
        }
    }

    private var files: [(String, Data)] {
        [
            ("Zeta (Europe).nes", TestFixtures.bytes(count: 70_000, seed: 11)),
            ("alpha (USA).nes", TestFixtures.bytes(count: 50_000, seed: 12)),
            ("Beta (Japan).nes", Data(repeating: 0x42, count: 120_000)),
            ("vide.txt", Data()),
        ]
    }

    @Test("Même contenu, ordre d'entrée différent : archive identique au bit près ; commentaire CRC ; lisible")
    func deterministic() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let first = dir.appendingPathComponent("a.zip")
        let second = dir.appendingPathComponent("b.zip")
        let digests = try TorrentZipWriter.write(members: files.map { member($0.0, $0.1) }, to: first)
        try TorrentZipWriter.write(members: files.reversed().map { member($0.0, $0.1) }, to: second)
        let data = try Data(contentsOf: first)
        #expect(data == (try Data(contentsOf: second)))
        // Ordre TorrentZip : minuscules, octet par octet.
        #expect(digests.map(\.name) == ["alpha (USA).nes", "Beta (Japan).nes", "vide.txt", "Zeta (Europe).nes"])
        #expect(digests[0].hashes == StreamingHasher.hashes(of: files[1].1))
        // Commentaire : TORRENTZIPPED-<CRC32 du répertoire central>.
        let comment = String(decoding: data.suffix(22), as: UTF8.self)
        #expect(comment.hasPrefix("TORRENTZIPPED-"))
        #expect(TorrentZipWriter.isTorrentZipped(first))
        // Relecture par notre lecteur : noms, CRC, contenu.
        let zip = try ZipArchive(url: first)
        #expect(zip.entries.map(\.name) == ["alpha (USA).nes", "Beta (Japan).nes", "vide.txt", "Zeta (Europe).nes"])
        #expect(zip.entries.allSatisfy { $0.method == 8 && $0.flags == 2 })
        for (name, content) in files {
            let entry = zip.entries.first { $0.name == name }!
            var read = Data()
            try zip.read(entry) { read.append(contentsOf: $0) }
            #expect(read == content)
            #expect(entry.crc32 == StreamingHasher.hashes(of: content).crc32)
        }
        // Et par l'outil système.
        let output = try TestFixtures.run("/usr/bin/unzip", ["-t", first.path], in: dir)
        #expect(output.contains("No errors detected"))
        // Un zip ordinaire n'est pas reconnu comme TorrentZip.
        let ordinary = dir.appendingPathComponent("ordinaire.zip")
        try TestFixtures.makeZip(at: ordinary, files: ["x.nes": files[0].1])
        #expect(!TorrentZipWriter.isTorrentZipped(ordinary))
        // Un commentaire falsifié non plus.
        var tampered = data
        tampered[tampered.count - 1] = UInt8(ascii: "0")
        tampered[tampered.count - 2] = UInt8(ascii: "0")
        let tamperedURL = dir.appendingPathComponent("faux.zip")
        try tampered.write(to: tamperedURL)
        #expect(!TorrentZipWriter.isTorrentZipped(tamperedURL) || comment.hasSuffix("00"))
    }

    @Test("Horodatage fixe et en-têtes conformes")
    func headers() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("h.zip")
        try TorrentZipWriter.write(members: [member("a.bin", Data([1, 2, 3]))], to: url)
        let data = try Data(contentsOf: url)
        let reader = ByteReader(data)
        #expect(reader.u32(at: 0) == 0x0403_4B50)
        #expect(reader.u16(at: 4) == 20)   // version nécessaire
        #expect(reader.u16(at: 6) == 2)    // drapeau « compression maximale »
        #expect(reader.u16(at: 8) == 8)    // deflate
        #expect(reader.u16(at: 10) == 0xBC00)
        #expect(reader.u16(at: 12) == 0x2198)
        #expect(reader.u16(at: 28) == 0)   // aucun champ supplémentaire
    }
}
