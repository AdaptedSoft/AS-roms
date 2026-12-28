import Foundation
import Testing
@testable import RomCore

@Suite("Exécution de la consolidation (lot 4b)")
struct ConsolidationTests {
    let projectID = UUID()

    private struct Fixture {
        var source: URL
        var target: URL
        var store: ConsolidationStore
        var plan: CopyPlan
        var contents: [String: Data]
    }

    /// Trois roms nues dans une source, un plan vers une cible vide.
    private func makeFixture(replaceExisting: Bool = false, existing: [String: Data] = [:]) throws -> Fixture {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let contents = [
            "a.nes": TestFixtures.bytes(count: 50_000, seed: 1),
            "b.nes": TestFixtures.bytes(count: 70_000, seed: 2),
            "c.zip": TestFixtures.bytes(count: 30_000, seed: 3),
        ]
        for (name, data) in contents { try data.write(to: source.appendingPathComponent(name)) }
        for (relative, data) in existing {
            let url = target.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        let settings = OutputSettings(targetPath: target.path, replaceExisting: replaceExisting)
        let hashesA = StreamingHasher.hashes(of: contents["a.nes"]!)
        let items = [
            PlannedItem(destination: "roms/nes/Alpha (USA).nes", gameName: "Alpha (USA)", sourceID: nil, sourcePath: source.appendingPathComponent("a.nes").path, action: .copy, status: existing["roms/nes/Alpha (USA).nes"] == nil ? .new : .conflict, size: 50_000, expectedCRC32: hashesA.crc32Hex, expectedSHA1: hashesA.sha1),
            PlannedItem(destination: "roms/nes/Beta (Europe).nes", gameName: "Beta (Europe)", sourceID: nil, sourcePath: source.appendingPathComponent("b.nes").path, action: .copy, status: .new, size: 70_000),
            PlannedItem(destination: "roms/nes/Gamma (Japan).zip", gameName: "Gamma (Japan)", sourceID: nil, sourcePath: source.appendingPathComponent("c.zip").path, action: .copy, status: .new, size: 30_000),
        ]
        let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: items, warnings: [], settings: settings)
        let store = ConsolidationStore(directory: root.appendingPathComponent("Consolidations", isDirectory: true))
        return Fixture(source: source, target: target, store: store, plan: plan, contents: contents)
    }

    private func sourceSnapshot(_ source: URL) throws -> [String: (Data, Date)] {
        var result: [String: (Data, Date)] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: source.path) {
            let url = source.appendingPathComponent(name)
            let date = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as! Date
            result[name] = (try Data(contentsOf: url), date)
        }
        return result
    }

    private func run(_ fixture: Fixture, manifest: ConsolidationManifest, environment: ConsolidationEnvironment = .fileSystem, cancelAfter: Int? = nil) -> ConsolidationManifest {
        final class Counter: @unchecked Sendable { var copied = 0 }
        let counter = Counter()
        let store = fixture.store
        return ConsolidationRunner.run(
            manifest: manifest, plan: fixture.plan, environment: environment,
            save: { try? store.save($0) },
            progress: { _ in },
            isCancelled: {
                guard let cancelAfter else { return false }
                defer { counter.copied += 1 }
                return counter.copied >= cancelAfter
            }
        )
    }

    @Test("NF-01, NF-02, F-32 : copie vérifiée, sources intactes, manifeste enregistré")
    func copyAndVerify() throws {
        let fixture = try makeFixture()
        let before = try sourceSnapshot(fixture.source)
        let manifest = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: .fileSystem)
        #expect(manifest.records.count == 3)
        #expect(manifest.skippedExisting == 0)
        let result = run(fixture, manifest: manifest)
        #expect(result.isFinished)
        #expect(result.doneCount == 3)
        #expect(result.failedCount == 0)
        for (name, destination) in [("a.nes", "roms/nes/Alpha (USA).nes"), ("b.nes", "roms/nes/Beta (Europe).nes"), ("c.zip", "roms/nes/Gamma (Japan).zip")] {
            #expect(try Data(contentsOf: fixture.target.appendingPathComponent(destination)) == fixture.contents[name])
        }
        let alpha = result.records[0]
        #expect(alpha.crc32 == StreamingHasher.hashes(of: fixture.contents["a.nes"]!).crc32Hex)
        #expect(alpha.sha1 != nil)
        #expect(!FileManager.default.fileExists(atPath: fixture.target.appendingPathComponent("roms/nes/Alpha (USA).nes.partiel").path))
        // Sources identiques, octet pour octet et date comprise.
        let after = try sourceSnapshot(fixture.source)
        #expect(before.keys == after.keys)
        for (name, (data, date)) in before { #expect(after[name]?.0 == data); #expect(after[name]?.1 == date) }
        // Manifeste relu depuis le disque.
        let stored = fixture.store.load(projectID: projectID)
        #expect(stored.count == 1)
        #expect(stored.first?.doneCount == 3)
        #expect(stored.first?.isFinished == true)
    }

    @Test("NF-05 : interruption après un fichier, puis reprise sans recopier ce fichier")
    func resume() throws {
        let fixture = try makeFixture()
        let manifest = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: .fileSystem)
        let interrupted = run(fixture, manifest: manifest, cancelAfter: 1)
        #expect(interrupted.wasCancelled)
        #expect(!interrupted.isFinished)
        #expect(interrupted.doneCount == 1)
        #expect(interrupted.pendingCount == 2)
        let firstDate = try FileManager.default.attributesOfItem(atPath: fixture.target.appendingPathComponent(interrupted.records[0].destination).path)[.modificationDate] as! Date
        // Un fichier temporaire oublié d'une copie interrompue est remplacé sans erreur.
        try Data("partiel".utf8).write(to: fixture.target.appendingPathComponent(interrupted.records[1].destination + ".partiel"))
        let resumed = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, resuming: fixture.store.load(projectID: projectID).first, environment: .fileSystem)
        #expect(resumed.id == interrupted.id)
        #expect(resumed.pendingCount == 2)
        let finished = run(fixture, manifest: resumed)
        #expect(finished.isFinished)
        #expect(finished.doneCount == 3)
        let dateAfter = try FileManager.default.attributesOfItem(atPath: fixture.target.appendingPathComponent(finished.records[0].destination).path)[.modificationDate] as! Date
        #expect(dateAfter == firstDate)
        #expect(fixture.store.load(projectID: projectID).count == 1)
    }

    @Test("NF-04 et F-31 : remplacement vers « _annulé », puis annulation qui remet tout en place")
    func replaceAndUndo() throws {
        let old = Data("ancienne version".utf8)
        let fixture = try makeFixture(replaceExisting: true, existing: ["roms/nes/Alpha (USA).nes": old])
        let manifest = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: .fileSystem)
        let result = run(fixture, manifest: manifest)
        #expect(result.doneCount == 3)
        let alpha = result.records[0]
        #expect(alpha.replacedBackup == result.undoFolder + "/remplacés/roms/nes/Alpha (USA).nes")
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent(alpha.destination)) == fixture.contents["a.nes"])
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent(alpha.replacedBackup!)) == old)

        let undone = try ConsolidationRunner.undo(manifest: result) { try? fixture.store.save($0) }
        #expect(undone.isUndone)
        // Fichier remplacé revenu à sa place, fichiers copiés dans _annulé, rien d'effacé.
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent(alpha.destination)) == old)
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent(undone.undoFolder + "/roms/nes/Alpha (USA).nes")) == fixture.contents["a.nes"])
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent(undone.undoFolder + "/roms/nes/Beta (Europe).nes")) == fixture.contents["b.nes"])
        #expect(!FileManager.default.fileExists(atPath: fixture.target.appendingPathComponent("roms/nes/Beta (Europe).nes").path))
        #expect(fixture.store.load(projectID: projectID).first?.isUndone == true)
    }

    @Test("NF-04 : sans « remplacer », un fichier déjà présent n'est pas touché")
    func keepExisting() throws {
        let old = Data("ancienne version".utf8)
        let fixture = try makeFixture(replaceExisting: false, existing: ["roms/nes/Alpha (USA).nes": old])
        let manifest = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: .fileSystem)
        #expect(manifest.records.count == 2)
        #expect(manifest.skippedExisting == 1)
        let result = run(fixture, manifest: manifest)
        #expect(result.doneCount == 2)
        #expect(try Data(contentsOf: fixture.target.appendingPathComponent("roms/nes/Alpha (USA).nes")) == old)
    }

    @Test("NF-02 : un fichier altéré pendant la copie est détecté, signalé, et la destination reste vide")
    func corruptedCopy() throws {
        let fixture = try makeFixture()
        let environment = ConsolidationEnvironment(freeSpace: { _ in nil }, afterCopy: { temporary in
            if temporary.path.contains("Beta") {
                var data = try! Data(contentsOf: temporary)
                data[100] ^= 0xFF
                try! data.write(to: temporary)
            }
        })
        let manifest = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: environment)
        let result = run(fixture, manifest: manifest, environment: environment)
        #expect(result.doneCount == 2)
        #expect(result.failedCount == 1)
        let beta = result.records[1]
        #expect(beta.state == .failed)
        #expect(beta.error?.contains("rification") == true)
        #expect(!FileManager.default.fileExists(atPath: fixture.target.appendingPathComponent(beta.destination).path))
        #expect(!FileManager.default.fileExists(atPath: fixture.target.appendingPathComponent(beta.destination + ".partiel").path))
        // Une reprise retente le fichier en échec.
        let retry = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, resuming: result, environment: .fileSystem)
        #expect(retry.pendingCount == 1)
        #expect(run(fixture, manifest: retry).doneCount == 3)
    }

    @Test("NF-03 : espace insuffisant refusé avant toute écriture ; cible absente refusée ; rien à faire")
    func preconditions() throws {
        let fixture = try makeFixture()
        let tight = ConsolidationEnvironment(freeSpace: { _ in 1000 })
        #expect(throws: ConsolidationError.insufficientSpace(needed: 100_150_000, available: 1000)) {
            try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: tight)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.target.path).isEmpty)
        var missing = fixture.plan
        missing.targetPath = fixture.target.path + "/absent"
        #expect(throws: ConsolidationError.targetUnreachable(missing.targetPath)) {
            try ConsolidationRunner.prepare(plan: missing, projectID: projectID, environment: .fileSystem)
        }
        var done = try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, environment: .fileSystem)
        done = run(fixture, manifest: done)
        #expect(throws: ConsolidationError.nothingToDo) {
            try ConsolidationRunner.prepare(plan: fixture.plan, projectID: projectID, resuming: done, environment: .fileSystem)
        }
    }

    @Test("F-12 : compression TorrentZip depuis des fichiers nus, un zip mal nommé et un 7z, vérifiée ; zip déjà conforme copié tel quel")
    func compressToTorrentZip() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let a = TestFixtures.bytes(count: 40_000, seed: 21)
        let b = TestFixtures.bytes(count: 30_000, seed: 22)
        let c = TestFixtures.bytes(count: 20_000, seed: 23)
        let d = TestFixtures.bytes(count: 10_000, seed: 24)
        try a.write(to: source.appendingPathComponent("alpha.nes"))
        try TestFixtures.makeZip(at: source.appendingPathComponent("beta.zip"), files: ["mal nomme.nes": b, "lisez-moi.txt": Data("x".utf8)])
        try TestFixtures.make7z(at: source.appendingPathComponent("gamma.7z"), files: ["Gamma (Japan).nes": c])
        let already = source.appendingPathComponent("Delta (World).zip")
        try TorrentZipWriter.write(members: [ArchiveMemberInput(name: "Delta (World).nes", size: Int64(d.count)) { consumer in try d.withUnsafeBytes { try consumer($0) } }], to: already)
        func hashes(_ data: Data) -> RomHashes { StreamingHasher.hashes(of: data) }
        let items = [
            PlannedItem(destination: "roms/nes/Alpha (USA).zip", gameName: "Alpha (USA)", sourceID: nil, sourcePath: source.appendingPathComponent("alpha.nes").path, action: .compress, status: .new, size: 40_000,
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("alpha.nes").path, entryName: nil, container: .file, name: "Alpha (USA).nes", size: 40_000, crc32: hashes(a).crc32Hex, sha1: hashes(a).sha1)]),
            PlannedItem(destination: "roms/nes/Beta (Europe).zip", gameName: "Beta (Europe)", sourceID: nil, sourcePath: source.appendingPathComponent("beta.zip").path, action: .compress, status: .new, size: 30_000,
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("beta.zip").path, entryName: "mal nomme.nes", container: .zip, name: "Beta (Europe).nes", size: 30_000, crc32: hashes(b).crc32Hex)]),
            PlannedItem(destination: "roms/nes/Gamma (Japan).zip", gameName: "Gamma (Japan)", sourceID: nil, sourcePath: source.appendingPathComponent("gamma.7z").path, action: .compress, status: .new, size: 20_000,
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("gamma.7z").path, entryName: "Gamma (Japan).nes", container: .sevenZip, name: "Gamma (Japan).nes", size: 20_000)]),
            PlannedItem(destination: "roms/nes/Delta (World).zip", gameName: "Delta (World)", sourceID: nil, sourcePath: already.path, action: .compress, status: .new, size: 10_000,
                        members: [PlannedMember(sourcePath: already.path, entryName: "Delta (World).nes", container: .zip, name: "Delta (World).nes", size: 10_000)]),
        ]
        let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: items, warnings: [], settings: OutputSettings(targetPath: target.path, format: .zip))
        let store = ConsolidationStore(directory: root.appendingPathComponent("Consolidations", isDirectory: true))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, environment: .fileSystem)
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { try? store.save($0) }, progress: { _ in }, isCancelled: { false })
        #expect(result.failedCount == 0, "\(result.records.compactMap { $0.error })")
        #expect(result.doneCount == 4)
        for (destination, name, content) in [("roms/nes/Alpha (USA).zip", "Alpha (USA).nes", a), ("roms/nes/Beta (Europe).zip", "Beta (Europe).nes", b), ("roms/nes/Gamma (Japan).zip", "Gamma (Japan).nes", c), ("roms/nes/Delta (World).zip", "Delta (World).nes", d)] {
            let url = target.appendingPathComponent(destination)
            #expect(TorrentZipWriter.isTorrentZipped(url))
            let zip = try ZipArchive(url: url)
            #expect(zip.fileEntries.map(\.name) == [name])
            var read = Data()
            try zip.read(zip.entries[0]) { read.append(contentsOf: $0) }
            #expect(read == content)
        }
        // Le zip déjà conforme a été copié à l'identique (même octets).
        #expect(try Data(contentsOf: target.appendingPathComponent("roms/nes/Delta (World).zip")) == Data(contentsOf: already))
        // Déterminisme : une nouvelle compression de Beta donne les mêmes octets.
        let again = root.appendingPathComponent("again.zip")
        try TorrentZipWriter.write(members: [ArchiveMemberInput(name: "Beta (Europe).nes", size: Int64(b.count)) { consumer in try b.withUnsafeBytes { try consumer($0) } }], to: again)
        #expect(try Data(contentsOf: again) == Data(contentsOf: target.appendingPathComponent("roms/nes/Beta (Europe).zip")))
        // Une archive altérée après écriture est rejetée.
        let corrupting = ConsolidationEnvironment(freeSpace: { _ in nil }, afterCopy: { temporary in
            var data = try! Data(contentsOf: temporary); data[60] ^= 0xFF; try! data.write(to: temporary)
        })
        var replace = plan; replace.settings.replaceExisting = true
        let retry = try ConsolidationRunner.prepare(plan: replace, projectID: projectID, environment: corrupting)
        let corrupted = ConsolidationRunner.run(manifest: retry, plan: replace, environment: corrupting, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(corrupted.failedCount == 4)
        #expect(!FileManager.default.fileExists(atPath: target.appendingPathComponent("roms/nes/Alpha (USA).zip.partiel").path))
    }

    @Test("F-12 : compression .7z vérifiée, lisible par bsdtar")
    func compressToSevenZip() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let a = TestFixtures.bytes(count: 40_000, seed: 31)
        let b = Data(repeating: 7, count: 100_000)
        try a.write(to: source.appendingPathComponent("alpha.nes"))
        try TestFixtures.makeZip(at: source.appendingPathComponent("beta.zip"), files: ["beta.nes": b])
        let items = [
            PlannedItem(destination: "roms/nes/Alpha (USA).7z", gameName: "Alpha (USA)", sourceID: nil, sourcePath: source.appendingPathComponent("alpha.nes").path, action: .compress, status: .new, size: 40_000,
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("alpha.nes").path, entryName: nil, container: .file, name: "Alpha (USA).nes", size: 40_000, crc32: StreamingHasher.hashes(of: a).crc32Hex)]),
            PlannedItem(destination: "roms/nes/Beta (Europe).7z", gameName: "Beta (Europe)", sourceID: nil, sourcePath: source.appendingPathComponent("beta.zip").path, action: .compress, status: .new, size: 100_000,
                        members: [PlannedMember(sourcePath: source.appendingPathComponent("beta.zip").path, entryName: "beta.nes", container: .zip, name: "Beta (Europe).nes", size: 100_000)]),
        ]
        let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: items, warnings: [], settings: OutputSettings(targetPath: target.path, format: .sevenZip))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, environment: .fileSystem)
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(result.failedCount == 0, "\(result.records.compactMap { $0.error })")
        let beta = target.appendingPathComponent("roms/nes/Beta (Europe).7z")
        var names: [String] = []
        var content = Data()
        try LibArchiveReader(url: beta).enumerate { entry, read in
            names.append(entry.name)
            try read { content.append(contentsOf: $0) }
        }
        #expect(names == ["Beta (Europe).nes"])
        #expect(content == b)
        let size = try FileManager.default.attributesOfItem(atPath: beta.path)[.size] as! Int
        #expect(size < 5_000)  // 100 000 octets identiques compressés
        let listing = try TestFixtures.run("/usr/bin/bsdtar", ["-tf", beta.path], in: root)
        #expect(listing.contains("Beta (Europe).nes"))
    }

    @Test("F-27 : conversion .cue/.bin → .chd vérifiée à l'exécution ; un .chd altéré est rejeté")
    func convertToChd() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        var track1 = Data(); var track2 = Data()
        for index in 0..<12 { track1.append(TestFixtures.bytes(count: 2352, seed: 2000 + UInt64(index))) }
        for index in 0..<5 { track2.append(TestFixtures.bytes(count: 2352, seed: 3000 + UInt64(index))) }
        let cue = "FILE \"Jeu (Europe) (Track 1).bin\" BINARY\n  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\nFILE \"Jeu (Europe) (Track 2).bin\" BINARY\n  TRACK 02 AUDIO\n    INDEX 00 00:00:00\n    INDEX 01 00:00:02\n"
        try Data(cue.utf8).write(to: source.appendingPathComponent("Jeu (Europe).cue"))
        try track1.write(to: source.appendingPathComponent("Jeu (Europe) (Track 1).bin"))
        try track2.write(to: source.appendingPathComponent("Jeu (Europe) (Track 2).bin"))
        let members = [
            PlannedMember(sourcePath: source.appendingPathComponent("Jeu (Europe) (Track 1).bin").path, entryName: nil, container: .file, name: "Jeu (Europe) (Track 1).bin", size: Int64(track1.count), crc32: StreamingHasher.hashes(of: track1).crc32Hex),
            PlannedMember(sourcePath: source.appendingPathComponent("Jeu (Europe) (Track 2).bin").path, entryName: nil, container: .file, name: "Jeu (Europe) (Track 2).bin", size: Int64(track2.count), crc32: StreamingHasher.hashes(of: track2).crc32Hex),
            PlannedMember(sourcePath: source.appendingPathComponent("Jeu (Europe).cue").path, entryName: nil, container: .file, name: "Jeu (Europe).cue", size: Int64(cue.utf8.count)),
        ]
        let item = PlannedItem(destination: "roms/psx/Jeu (Europe).chd", gameName: "Jeu (Europe)", sourceID: nil, sourcePath: members[0].sourcePath, action: .convert, status: .new, size: members.reduce(0) { $0 + $1.size }, members: members)
        let plan = CopyPlan(targetPath: target.path, systemFolder: "psx", items: [item], warnings: [], settings: OutputSettings(targetPath: target.path, format: .chd))
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, environment: .fileSystem)
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(result.failedCount == 0, "\(result.records.compactMap { $0.error })")
        let chd = target.appendingPathComponent("roms/psx/Jeu (Europe).chd")
        let scan = try ChdTrackExtractor.scan(url: chd, level: .full)
        #expect(scan.rawSHA1Matches == true)
        #expect(scan.tracks[0].hashes == StreamingHasher.hashes(of: track1))
        #expect(scan.tracks[1].swappedHashes == StreamingHasher.hashes(of: track2))

        let corrupting = ConsolidationEnvironment(freeSpace: { _ in nil }, afterCopy: { temporary in
            var data = try! Data(contentsOf: temporary); data[min(200, data.count - 1)] ^= 0xFF; try! data.write(to: temporary)
        })
        var replace = plan; replace.settings.replaceExisting = true
        let retry = try ConsolidationRunner.prepare(plan: replace, projectID: projectID, environment: corrupting)
        let corrupted = ConsolidationRunner.run(manifest: retry, plan: replace, environment: corrupting, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(corrupted.failedCount == 1)
        #expect(try Data(contentsOf: chd).count > 0)  // l'original est resté en place
    }

    @Test("F-09 : rapport CSV de consolidation")
    func csvReport() {
        let manifest = ConsolidationManifest(
            schemaVersion: 1, id: UUID(), projectID: projectID, targetPath: "/cible", startedAt: Date(), finishedAt: Date(), wasCancelled: false, undoneAt: nil, skippedExisting: 2,
            records: [
                ConsolidationRecord(destination: "roms/nes/A, B.nes", sourcePath: "/src/a.nes", size: 10, state: .done, error: nil, crc32: "0000abcd", sha1: "ff", replacedBackup: nil, cloned: true, isBios: false),
                ConsolidationRecord(destination: "bios/x.bin", sourcePath: "/src/x.bin", size: 5, state: .failed, error: "Vérification échouée", crc32: nil, sha1: nil, replacedBackup: "_annulé/op/remplacés/bios/x.bin", cloned: false, isBios: true),
            ]
        )
        let text = CsvExport.consolidationReport(manifest, headers: ["État", "Destination", "Source", "Taille", "CRC32", "SHA-1", "Clone", "Remplacé", "BIOS", "Erreur"], stateLabel: { $0 == .done ? "copié" : "échec" }, yes: "oui", no: "non")
        let lines = text.split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines[1] == "copié,\"roms/nes/A, B.nes\",/src/a.nes,10,0000abcd,ff,oui,,non,")
        #expect(lines[2] == "échec,bios/x.bin,/src/x.bin,5,,,non,_annulé/op/remplacés/bios/x.bin,oui,Vérification échouée")
    }
}
