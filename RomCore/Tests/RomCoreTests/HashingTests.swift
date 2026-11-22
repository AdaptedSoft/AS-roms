import Foundation
import Testing
@testable import RomCore

@Suite("Empreintes CRC32, MD5, SHA-1")
struct HashingTests {
    @Test("Valeurs connues pour « abc »")
    func knownVectors() {
        let hashes = StreamingHasher.hashes(of: Data("abc".utf8))
        #expect(hashes.size == 3)
        #expect(hashes.crc32Hex == "352441c2")
        #expect(hashes.md5 == "900150983cd24fb0d6963f7d28e17f72")
        #expect(hashes.sha1 == "a9993e364706816aba3e25717850c26c9cd0d89d")
    }

    @Test("Fichier vide")
    func empty() {
        let hashes = StreamingHasher.hashes(of: Data())
        #expect(hashes.crc32 == 0)
        #expect(hashes.md5 == "d41d8cd98f00b204e9800998ecf8427e")
        #expect(hashes.sha1 == "da39a3ee5e6b4b0d3255bfef95601890afd80709")
    }

    @Test("Le découpage en blocs ne change pas le résultat")
    func chunking() {
        let data = TestFixtures.bytes(count: 100_000, seed: 7)
        let whole = StreamingHasher.hashes(of: data)
        var hasher = StreamingHasher(level: .full)
        var offset = 0
        while offset < data.count {
            let end = min(offset + 777, data.count)
            hasher.update(data.subdata(in: offset..<end))
            offset = end
        }
        #expect(hasher.finalize() == whole)
    }

    @Test("Le niveau rapide ne calcule que le CRC")
    func quickLevel() {
        let hashes = StreamingHasher.hashes(of: Data("abc".utf8), level: .quick)
        #expect(hashes.crc32Hex == "352441c2")
        #expect(hashes.md5 == nil)
        #expect(hashes.sha1 == nil)
    }
}

@Suite("En-têtes de roms (F-29)")
struct RomHeaderTests {
    private func ines(body: Data) -> Data {
        var header = Data("NES\u{1A}".utf8)
        header.append(contentsOf: [2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        return header + body
    }

    @Test("Une rom iNES est reconnue et hachée sans son en-tête")
    func inesDetected() {
        let body = TestFixtures.bytes(count: 32_768, seed: 1)
        var hasher = RomHasher(level: .full)
        hasher.update(ines(body: body))
        let result = hasher.finalize()
        #expect(result.header == .ines)
        #expect(result.headerlessHashes == StreamingHasher.hashes(of: body))
        #expect(result.hashes.size == Int64(body.count + 16))
    }

    @Test("Détection identique quel que soit le découpage des blocs")
    func inesChunked() {
        let data = ines(body: TestFixtures.bytes(count: 5_000, seed: 2))
        var hasher = RomHasher(level: .full)
        for chunk in stride(from: 0, to: data.count, by: 7) {
            hasher.update(data.subdata(in: chunk..<min(chunk + 7, data.count)))
        }
        let result = hasher.finalize()
        #expect(result.header == .ines)
        #expect(result.headerlessHashes == StreamingHasher.hashes(of: data.subdata(in: 16..<data.count)))
    }

    @Test("Sans en-tête, pas d'empreinte sans en-tête")
    func noHeader() {
        var hasher = RomHasher(level: .full)
        hasher.update(TestFixtures.bytes(count: 1_000, seed: 3))
        let result = hasher.finalize()
        #expect(result.header == nil)
        #expect(result.headerlessHashes == nil)
    }

    @Test("Atari 7800, Lynx et FDS")
    func otherHeaders() {
        var a7800 = Data([0x01]) + Data("ATARI7800".utf8)
        a7800.append(Data(repeating: 0, count: 128 - a7800.count))
        #expect(RomHeaderKind.detect(in: a7800 + Data([1, 2, 3])) == .atari7800)
        let lynx = Data("LYNX".utf8) + Data(repeating: 0, count: 60)
        #expect(RomHeaderKind.detect(in: lynx) == .lynx)
        #expect(RomHeaderKind.detect(in: Data("FDS\u{1A}".utf8) + Data(repeating: 0, count: 12)) == .fds)
        // Trop court pour contenir l'en-tête entier : pas d'en-tête.
        #expect(RomHeaderKind.detect(in: Data("LYNX".utf8)) == nil)
    }
}
