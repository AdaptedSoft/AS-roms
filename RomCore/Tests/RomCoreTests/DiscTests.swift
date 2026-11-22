import Foundation
import Testing
@testable import RomCore

@Suite("Descripteurs de disques (.cue, .gdi, .ccd)")
struct DiscDescriptorTests {
    @Test("Un .cue multi-pistes avec noms entre guillemets et sans")
    func cue() {
        let text = """
        FILE "Jeu (Europe) (Track 1).bin" BINARY
          TRACK 01 MODE2/2352
            INDEX 01 00:00:00
        FILE "Jeu (Europe) (Track 2).bin" BINARY
          TRACK 02 AUDIO
            INDEX 00 00:00:00
            INDEX 01 00:02:00
        FILE piste3.bin BINARY
          TRACK 03 AUDIO
            INDEX 01 00:00:00
        """
        let parsed = DiscDescriptor.parse(text, kind: .cue, baseName: "Jeu (Europe)")
        #expect(parsed.tracks.count == 3)
        #expect(parsed.fileNames == ["Jeu (Europe) (Track 1).bin", "Jeu (Europe) (Track 2).bin", "piste3.bin"])
        #expect(parsed.tracks[0].mode == "MODE2/2352")
        #expect(parsed.tracks[1].mode == "AUDIO")
    }

    @Test("Un .gdi Dreamcast avec noms entre guillemets et sans")
    func gdi() {
        let text = """
        3
        1 0 4 2352 "track01.bin" 0
        2 600 0 2352 track02.raw 0
        3 45000 4 2352 "Jeu (USA) (Track 3).bin" 0
        """
        let parsed = DiscDescriptor.parse(text, kind: .gdi, baseName: "Jeu (USA)")
        #expect(parsed.fileNames == ["track01.bin", "track02.raw", "Jeu (USA) (Track 3).bin"])
        #expect(parsed.tracks[1].mode == "0/2352")
        #expect(parsed.tracks[2].number == 3)
    }

    @Test("Un .ccd désigne l'image et le sous-canal de même nom")
    func ccd() {
        let parsed = DiscDescriptor.parse("[CloneCD]\nVersion=3\n", kind: .ccd, baseName: "Jeu")
        #expect(parsed.fileNames == ["Jeu.img", "Jeu.sub"])
    }
}

@Suite("Regroupement des jeux disques")
struct DiscGroupingTests {
    private func found(_ path: String, source: UUID = UUID()) -> FoundFile {
        FoundFile(sourceID: source, url: URL(fileURLWithPath: "/src/" + path), relativePath: path, size: 10, modified: 0)
    }

    @Test("Descripteur et pistes regroupés, casse ignorée, piste manquante signalée")
    func grouping() {
        let files = [
            found("PS1/Jeu (Europe).cue"), found("PS1/Jeu (Europe) (Track 1).BIN"), found("PS1/Jeu (Europe) (Track 2).bin"),
            found("PS1/Autre.cue"), found("PS1/orphelin.bin"), found("ISO/Disque.iso"), found("PS1/lisez-moi.txt"),
        ]
        let texts: [String: String] = [
            "Jeu (Europe).cue": "FILE \"Jeu (Europe) (Track 1).bin\" BINARY\n TRACK 01 MODE2/2352\nFILE \"Jeu (Europe) (Track 2).bin\" BINARY\n TRACK 02 AUDIO\n",
            "Autre.cue": "FILE \"Autre.bin\" BINARY\n TRACK 01 MODE1/2352\n",
        ]
        let result = DiscGrouping.groups(in: files) { texts[$0.lastPathComponent] }
        #expect(result.groups.count == 3)
        let jeu = result.groups.first { $0.name == "Jeu (Europe)" }
        #expect(jeu?.kind == .cue)
        #expect(jeu?.files == ["PS1/Jeu (Europe).cue", "PS1/Jeu (Europe) (Track 1).BIN", "PS1/Jeu (Europe) (Track 2).bin"])
        #expect(jeu?.missingFiles.isEmpty == true)
        let autre = result.groups.first { $0.name == "Autre" }
        #expect(autre?.missingFiles == ["Autre.bin"])
        #expect(result.issues.count == 1)
        #expect(result.issues[0].entryName == "Autre.bin")
        let iso = result.groups.first { $0.name == "Disque" }
        #expect(iso?.kind == .iso)
        #expect(result.groupByPath["PS1/orphelin.bin"] == nil)
        #expect(result.groupByPath["PS1/lisez-moi.txt"] == nil)
        #expect(result.groupByPath["PS1/Jeu (Europe) (Track 1).BIN"] == jeu?.id)
    }

    @Test("Un .ccd rejoint le groupe du .cue de même base ; le .sub est facultatif")
    func ccdJoinsCue() {
        let files = [found("Jeu.cue"), found("Jeu.ccd"), found("Jeu.img"), found("Seul.ccd"), found("Seul.img")]
        let texts = ["Jeu.cue": "FILE \"Jeu.img\" BINARY\n TRACK 01 MODE1/2352\n", "Jeu.ccd": "[CloneCD]\n", "Seul.ccd": "[CloneCD]\n"]
        let result = DiscGrouping.groups(in: files) { texts[$0.lastPathComponent] }
        #expect(result.groups.count == 2)
        let jeu = result.groups.first { $0.name == "Jeu" }
        #expect(Set(jeu?.files ?? []) == ["Jeu.cue", "Jeu.img", "Jeu.ccd"])
        let seul = result.groups.first { $0.name == "Seul" }
        #expect(seul?.files == ["Seul.ccd", "Seul.img"])
        #expect(seul?.missingFiles.isEmpty == true)
        #expect(result.issues.isEmpty)
    }
}

@Suite("Scan et correspondance d'un jeu disque")
struct DiscScanTests {
    @Test("Le scanner attribue le groupe aux pistes, même depuis le cache, et le DAT Redump reconnaît le jeu")
    func scanAndMatch() async throws {
        let dir = try TestFixtures.makeTempDirectory()
        let track1 = TestFixtures.bytes(count: 2352 * 10, seed: 51)
        let track2 = TestFixtures.bytes(count: 2352 * 4, seed: 52)
        let cue = "FILE \"Jeu (Europe) (Track 1).bin\" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\nFILE \"Jeu (Europe) (Track 2).bin\" BINARY\n  TRACK 02 AUDIO\n    INDEX 01 00:00:00\n"
        try Data(cue.utf8).write(to: dir.appendingPathComponent("Jeu (Europe).cue"))
        try track1.write(to: dir.appendingPathComponent("Jeu (Europe) (Track 1).bin"))
        try track2.write(to: dir.appendingPathComponent("Jeu (Europe) (Track 2).bin"))
        let source = ScanSource(id: UUID(), url: dir)

        var cache = HashCache()
        let first = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        #expect(first.issues.isEmpty)
        #expect(first.roms.count == 3)
        let ids = Set(first.roms.compactMap(\.groupID))
        #expect(ids.count == 1)
        #expect(first.roms.allSatisfy { $0.groupName == "Jeu (Europe)" && $0.groupKind == .cue })
        cache.merge(first.newCacheRecords)
        #expect(first.newCacheRecords.allSatisfy { $0.roms.allSatisfy { $0.groupID == nil } }, "le cache ne mémorise pas le groupe")

        let second = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        #expect(second.cacheHits == 3)
        #expect(second.roms.allSatisfy { $0.groupName == "Jeu (Europe)" })

        // DAT façon Redump : le .cue et chaque piste sont des roms du jeu.
        let cueHashes = StreamingHasher.hashes(of: Data(cue.utf8))
        let h1 = StreamingHasher.hashes(of: track1)
        let h2 = StreamingHasher.hashes(of: track2)
        let games = """
        \t<game name="Jeu (Europe)">
        \t\t<description>Jeu (Europe)</description>
        \t\t<rom name="Jeu (Europe).cue" size="\(cue.utf8.count)" crc="\(cueHashes.crc32Hex)" sha1="\(cueHashes.sha1!)"/>
        \t\t<rom name="Jeu (Europe) (Track 1).bin" size="\(track1.count)" crc="\(h1.crc32Hex)" sha1="\(h1.sha1!)"/>
        \t\t<rom name="Jeu (Europe) (Track 2).bin" size="\(track2.count)" crc="\(h2.crc32Hex)" sha1="\(h2.sha1!)"/>
        \t</game>
        """
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: "Sony - PlayStation", games: games).utf8))
        let report = AnalysisReport.make(projectID: UUID(), scan: second, dat: dat, datID: UUID())
        #expect(report.summary.matched == 3)
        #expect(report.summary.gamesComplete == 1)
        #expect(report.missing.isEmpty)
    }
}
