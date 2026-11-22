import Foundation
import Testing
@testable import RomCore

@Suite("Lecture des .chd")
struct ChdTests {
    @Test("Métadonnées de piste")
    func metadata() throws {
        let track = try ChdTrackExtractor.parse("TRACK:2 TYPE:AUDIO SUBTYPE:NONE FRAMES:4500 PREGAP:150 PGTYPE:AUDIO PGSUB:NONE POSTGAP:0")
        #expect(track.number == 2)
        #expect(track.isAudio)
        #expect(track.frames == 4500)
        #expect(track.pregap == 150)
        #expect(track.storedFrames == 4500)
        #expect(ChdTrack(number: 1, type: "MODE1_RAW", subtype: "NONE", frames: 10, pregap: 0, postgap: 0, pad: 0).storedFrames == 12)
        #expect(throws: (any Error).self) { try ChdTrackExtractor.parse("n'importe quoi") }
    }

    @Test("Noms de pistes à la manière de Redump")
    func trackNames() {
        let track = ChdTrack(number: 3, type: "AUDIO", subtype: "NONE", frames: 1, pregap: 0, postgap: 0, pad: 0)
        #expect(ChdTrackExtractor.trackFileName(base: "Jeu", track: track, trackCount: 1) == "Jeu.bin")
        #expect(ChdTrackExtractor.trackFileName(base: "Jeu", track: track, trackCount: 4) == "Jeu (Track 3).bin")
        #expect(ChdTrackExtractor.trackFileName(base: "Jeu", track: track, trackCount: 11) == "Jeu (Track 03).bin")
    }

    @Test("Pistes reconstruites : empreintes identiques aux fichiers d'origine, intégrité vérifiée")
    func extract() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let data = ChdFixture.sectors(count: 10, seed: 100)
        let audio = ChdFixture.sectors(count: 7, seed: 200)
        let url = dir.appendingPathComponent("Jeu (Europe).chd")
        try ChdFixture.write(to: url, tracks: [.init(type: "MODE1_RAW", sectors: data), .init(type: "AUDIO", sectors: audio)])

        let chd = try ChdFile(url: url)
        #expect(chd.version == 5)
        #expect(chd.hunkBytes == 2448 * 8)
        let outcome = try ChdTrackExtractor.scan(url: url, level: .full)
        #expect(outcome.tracks.count == 2)
        #expect(!outcome.isGdrom)
        #expect(outcome.rawSHA1Matches == true)
        let track1 = Data(data.joined())
        let track2 = Data(audio.joined())
        #expect(outcome.tracks[0].hashes == StreamingHasher.hashes(of: track1))
        #expect(outcome.tracks[0].swappedHashes == nil)
        #expect(outcome.tracks[1].hashes == StreamingHasher.hashes(of: track2))
        #expect(outcome.tracks[1].swappedHashes == StreamingHasher.hashes(of: ChdFixture.swapped(track2)))

        let quick = try ChdTrackExtractor.scan(url: url, level: .quick)
        #expect(quick.rawSHA1Matches == nil)
        #expect(quick.tracks[0].hashes.crc32 == outcome.tracks[0].hashes.crc32)
        #expect(quick.tracks[0].hashes.sha1 == nil)
    }

    @Test("Un .chd altéré est détecté ; un fichier quelconque est refusé")
    func corruption() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("abime.chd")
        try ChdFixture.write(to: url, tracks: [.init(type: "MODE2_RAW", sectors: ChdFixture.sectors(count: 5, seed: 300))], corruptFirstSector: true)
        let outcome = try ChdTrackExtractor.scan(url: url, level: .full)
        #expect(outcome.rawSHA1Matches == false)
        let bogus = dir.appendingPathComponent("faux.chd")
        try TestFixtures.bytes(count: 5_000, seed: 1).write(to: bogus)
        #expect(throws: (any Error).self) { try ChdFile(url: bogus) }
    }

    @Test("GD-ROM : métadonnées CHGD lues")
    func gdrom() throws {
        let dir = try TestFixtures.makeTempDirectory()
        let url = dir.appendingPathComponent("Jeu (USA).chd")
        try ChdFixture.write(to: url, tracks: [.init(type: "MODE1_RAW", sectors: ChdFixture.sectors(count: 4, seed: 400)), .init(type: "AUDIO", sectors: ChdFixture.sectors(count: 4, seed: 401)), .init(type: "MODE1_RAW", sectors: ChdFixture.sectors(count: 6, seed: 402))], gdrom: true)
        let outcome = try ChdTrackExtractor.scan(url: url, level: .quick)
        #expect(outcome.isGdrom)
        #expect(outcome.tracks.count == 3)
        #expect(outcome.tracks[2].track.number == 3)
    }
}

@Suite("Scan et correspondance Redump d'un .chd")
struct ChdScanTests {
    @Test("Les pistes du .chd deviennent des roms, reconnues par le DAT, et le .cue absent est considéré présent")
    func scanAndMatch() async throws {
        let dir = try TestFixtures.makeTempDirectory()
        let data = ChdFixture.sectors(count: 12, seed: 500)
        let audio = ChdFixture.sectors(count: 5, seed: 501)
        try ChdFixture.write(to: dir.appendingPathComponent("Jeu (Europe).chd"), tracks: [.init(type: "MODE2_RAW", sectors: data), .init(type: "AUDIO", sectors: audio)])
        try ChdFixture.write(to: dir.appendingPathComponent("renomme.chd"), tracks: [.init(type: "MODE2_RAW", sectors: data), .init(type: "AUDIO", sectors: audio)])
        try TestFixtures.bytes(count: 3_000, seed: 9).write(to: dir.appendingPathComponent("cassee.chd"))
        let source = ScanSource(id: UUID(), url: dir)

        let scan = await SourceScanner().scan(sources: [source], level: .full, cache: HashCache()) { _ in }
        #expect(scan.roms.count == 4)
        #expect(scan.issues.count == 1)
        #expect(scan.issues[0].containerPath.hasSuffix("cassee.chd"))
        let named = scan.roms.filter { $0.containerPath.hasSuffix("Jeu (Europe).chd") }
        #expect(named.map(\.entryName) == ["Jeu (Europe) (Track 1).bin", "Jeu (Europe) (Track 2).bin"])
        #expect(named.allSatisfy { $0.container == .chd && $0.groupKind == .chd && $0.groupName == "Jeu (Europe)" })
        #expect(named[1].alternateHashes != nil)

        // DAT façon Redump : l'audio y figure avec les octets permutés (cas chdman/GDI), pour vérifier la lecture alternative.
        let h1 = StreamingHasher.hashes(of: Data(data.joined()))
        let h2 = StreamingHasher.hashes(of: ChdFixture.swapped(Data(audio.joined())))
        let games = """
        \t<game name="Jeu (Europe)">
        \t\t<description>Jeu (Europe)</description>
        \t\t<rom name="Jeu (Europe).cue" size="200" crc="12345678" sha1="0000000000000000000000000000000000000001"/>
        \t\t<rom name="Jeu (Europe) (Track 1).bin" size="\(h1.size)" crc="\(h1.crc32Hex)" sha1="\(h1.sha1!)"/>
        \t\t<rom name="Jeu (Europe) (Track 2).bin" size="\(h2.size)" crc="\(h2.crc32Hex)" sha1="\(h2.sha1!)"/>
        \t</game>
        """
        let dat = try DatParser.parse(Data(SampleDat.logiqx(name: "Sega - Saturn", games: games).utf8))
        let report = AnalysisReport.make(projectID: UUID(), scan: scan, dat: dat, datID: UUID())
        let byName = Dictionary(grouping: report.roms, by: { $0.rom.containerPath.hasSuffix("renomme.chd") ? "renomme" : "nomme" })
        #expect(byName["nomme"]?.map(\.status) == [.matched, .matched])
        #expect(byName["renomme"]?.map(\.status) == [.misnamed, .misnamed])
        #expect(report.summary.gamesComplete == 1)
        #expect(report.missing.isEmpty, "le .cue est considéré présent car les pistes viennent d'un .chd")
        #expect(report.summary.duplicates == 2)
    }
}
