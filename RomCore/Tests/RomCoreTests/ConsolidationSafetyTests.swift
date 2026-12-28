import Foundation
import Testing
@testable import RomCore

/// Copie et annulation sûres (audit de décembre 2026, avenants 1.8 et 1.11).
@Suite("Copie et annulation sûres")
struct ConsolidationSafetyTests {
    private let files = FileManager.default

    private struct Fixture {
        var source: URL
        var target: URL
        var store: ConsolidationStore
        var plan: CopyPlan
        var projectID = UUID()

        func url(_ relative: String) -> URL { target.appendingPathComponent(relative) }

        func prepare(resuming: ConsolidationManifest? = nil) throws -> ConsolidationManifest {
            let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, resuming: resuming, environment: .fileSystem)
            try store.save(manifest)
            return manifest
        }

        func run(_ manifest: ConsolidationManifest, environment: ConsolidationEnvironment = .fileSystem) -> ConsolidationManifest {
            let store = store
            return ConsolidationRunner.run(
                manifest: manifest, plan: plan, environment: environment,
                save: { try store.save($0) }, update: { try store.append($0, index: $1) }, progress: { _ in }, isCancelled: { false }
            )
        }

        func undo(_ manifest: ConsolidationManifest) throws -> ConsolidationManifest {
            try ConsolidationRunner.undo(manifest: manifest, save: { try store.save($0) }, update: { try store.append($0, index: $1) })
        }
    }

    private func makeFixture(count: Int = 3, replaceExisting: Bool = false) throws -> Fixture {
        let root = try TestFixtures.makeTempDirectory()
        let source = root.appendingPathComponent("source", isDirectory: true)
        let target = root.appendingPathComponent("cible", isDirectory: true)
        for folder in [source, target] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        let items = try (0..<count).map { index in
            let data = TestFixtures.bytes(count: 4_000, seed: 100 + UInt64(index))
            let url = source.appendingPathComponent("\(index).nes")
            try data.write(to: url)
            return PlannedItem(destination: "roms/nes/Jeu \(index).nes", gameName: "Jeu \(index)", sourceID: nil, sourcePath: url.path, action: .copy, status: .new, size: 4_000)
        }
        let plan = CopyPlan(targetPath: target.path, systemFolder: "nes", items: items, warnings: [], settings: OutputSettings(targetPath: target.path, replaceExisting: replaceExisting))
        return Fixture(source: source, target: target, store: ConsolidationStore(directory: root.appendingPathComponent("suivi", isDirectory: true)), plan: plan)
    }

    private func leftovers(in target: URL) -> [String] {
        (files.enumerator(atPath: target.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".partiel") }
    }

    // MARK: Annulation

    @Test("Annulation, cible débranchée : erreur claire, rien n'est marqué annulé, et l'annulation peut être relancée")
    func undoWithoutTarget() throws {
        let fixture = try makeFixture()
        let done = fixture.run(try fixture.prepare())
        let away = fixture.target.deletingLastPathComponent().appendingPathComponent("débranché")
        try files.moveItem(at: fixture.target, to: away)
        #expect(throws: ConsolidationError.targetUnreachable(fixture.target.path)) { try fixture.undo(done) }
        let stored = try #require(fixture.store.load(projectID: fixture.projectID).first)
        #expect(!stored.isUndoStarted)
        try files.moveItem(at: away, to: fixture.target)
        let undone = try fixture.undo(stored)
        #expect(undone.isUndone)
        #expect(undone.records.allSatisfy { $0.undo == .moved })
    }

    @Test("Annulation : un fichier modifié depuis la copie reste en place et est signalé ; un fichier absent aussi")
    func undoKeepsModifiedFiles() throws {
        let fixture = try makeFixture()
        let done = fixture.run(try fixture.prepare())
        let changed = Data("sauvegarde du joueur".utf8)
        try changed.write(to: fixture.url("roms/nes/Jeu 0.nes"))
        try files.moveItem(at: fixture.url("roms/nes/Jeu 1.nes"), to: fixture.url("ailleurs.nes"))
        // Date changée, contenu identique : ce n'est pas une modification.
        try files.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 3_600)], ofItemAtPath: fixture.url("roms/nes/Jeu 2.nes").path)
        let undone = try fixture.undo(done)
        #expect(undone.records.map(\.undo) == [.modified, .missing, .moved])
        #expect(undone.undoLeftovers.count == 2)
        #expect(undone.isUndone)
        #expect(try Data(contentsOf: fixture.url("roms/nes/Jeu 0.nes")) == changed)
        #expect(files.fileExists(atPath: fixture.url(undone.undoFolder + "/roms/nes/Jeu 2.nes").path))
    }

    @Test("Annulation : un échec n'empêche pas les autres fichiers ; elle se relance, et la copie ne reprend plus")
    func undoRetry() throws {
        var fixture = try makeFixture()
        fixture.plan.items[2].destination = "roms/snes/Jeu 2.nes"
        let done = fixture.run(try fixture.prepare())
        let locked = fixture.url("roms/nes").path
        try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked)
        defer { try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }
        let partial = try fixture.undo(done)
        #expect(partial.records.map(\.undo) == [.failed, .failed, .moved])
        #expect(partial.records[0].undoError != nil)
        #expect(!partial.isUndone)
        #expect(throws: ConsolidationError.alreadyUndone) { try fixture.prepare(resuming: partial) }
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
        let undone = try fixture.undo(partial)
        #expect(undone.isUndone)
        #expect(undone.records.allSatisfy { $0.undo == .moved && $0.undoError == nil })
    }

    // MARK: Suivi

    @Test("Suivi : les lignes ajoutées complètent le manifeste ; ligne tronquée ou d'un enregistrement périmé ignorée")
    func journal() throws {
        let fixture = try makeFixture()
        var manifest = try fixture.prepare()
        let before = manifest
        manifest.records[0].state = .done
        try fixture.store.append(manifest, index: 0)
        manifest.records[1].state = .failed
        manifest.records[1].error = "lecture"
        try fixture.store.append(manifest, index: 1)
        let folder = fixture.store.directory.appendingPathComponent(fixture.projectID.uuidString)
        let log = try #require(try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first { $0.pathExtension == "suivi" })
        let handle = try FileHandle(forWritingTo: log)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"revision\":1,\"index\":2,\"rec".utf8))
        try handle.close()
        let loaded = try #require(fixture.store.load(projectID: fixture.projectID).first)
        #expect(loaded.records.map(\.state) == [.done, .failed, .pending])
        // Lignes restées après un enregistrement complet plus récent : elles ne le défont pas.
        let lines = try Data(contentsOf: log)
        var newer = before
        newer.revision = (before.revision ?? 0) + 1
        try fixture.store.save(newer)
        #expect(!files.fileExists(atPath: log.path))
        try lines.write(to: log)
        #expect(try #require(fixture.store.load(projectID: fixture.projectID).first).records.allSatisfy { $0.state == .pending })
    }

    @Test("Suivi impossible à écrire : la copie s'arrête avant de poser le fichier, sans reste ni remplacement")
    func journalFailure() throws {
        let fixture = try makeFixture()
        let result = ConsolidationRunner.run(
            manifest: try fixture.prepare(), plan: fixture.plan, environment: .fileSystem,
            save: { _ in }, update: { _, _ in throw CocoaError(.fileWriteOutOfSpace) }, progress: { _ in }, isCancelled: { false }
        )
        #expect(result.interruption != nil)
        #expect(!result.isFinished)
        #expect(result.pendingCount == 3)
        #expect(!files.fileExists(atPath: fixture.url("roms/nes/Jeu 0.nes").path))
        #expect(leftovers(in: fixture.target).isEmpty)
    }

    @Test("Coupure pendant la mise en place : le fichier posé est reconnu, l'ancien fichier écarté revient")
    func crashDuringDelivery() throws {
        let fixture = try makeFixture(replaceExisting: true)
        var manifest = try fixture.prepare()
        // Fichier 0 : posé, mais le résultat n'a pas été enregistré.
        let data = try Data(contentsOf: fixture.source.appendingPathComponent("0.nes"))
        try files.createDirectory(at: fixture.url("roms/nes"), withIntermediateDirectories: true)
        try data.write(to: fixture.url("roms/nes/Jeu 0.nes"))
        let hashes = StreamingHasher.hashes(of: data)
        manifest.records[0].delivering = true
        manifest.records[0].crc32 = hashes.crc32Hex
        manifest.records[0].sha1 = hashes.sha1
        // Fichier 1 : l'ancien est déjà dans « _annulé », le nouveau pas encore posé.
        let old = Data("ancien".utf8)
        let backup = manifest.undoFolder + "/remplacés/roms/nes/Jeu 1.nes"
        try files.createDirectory(at: fixture.url(backup).deletingLastPathComponent(), withIntermediateDirectories: true)
        try old.write(to: fixture.url(backup))
        manifest.records[1].delivering = true
        manifest.records[1].crc32 = "00000000"
        manifest.records[1].sha1 = "0"
        manifest.records[1].replacedBackup = backup

        let resumed = try fixture.prepare(resuming: manifest)
        #expect(resumed.records.map(\.state) == [.done, .pending, .pending])
        #expect(try Data(contentsOf: fixture.url("roms/nes/Jeu 1.nes")) == old)
        let result = fixture.run(resumed)
        #expect(result.failedCount == 0)
        let undone = try fixture.undo(result)
        #expect(undone.isUndone)
        #expect(try Data(contentsOf: fixture.url("roms/nes/Jeu 1.nes")) == old)
        #expect(!files.fileExists(atPath: fixture.url("roms/nes/Jeu 0.nes").path))
    }

    @Test("Grande collection : une ligne de suivi par changement, le manifeste entier n'est écrit qu'à la fin")
    func journalScales() throws {
        final class Count: @unchecked Sendable { var saves = 0; var updates = 0 }
        let fixture = try makeFixture(count: 200)
        let count = Count()
        let store = fixture.store
        let result = ConsolidationRunner.run(
            manifest: try fixture.prepare(), plan: fixture.plan, environment: .fileSystem,
            save: { count.saves += 1; try store.save($0) }, update: { count.updates += 1; try store.append($0, index: $1) }, progress: { _ in }, isCancelled: { false }
        )
        #expect(result.doneCount == 200)
        #expect(count.saves == 1)
        #expect(count.updates == 400)
        let loaded = try #require(store.load(projectID: fixture.projectID).first)
        #expect(loaded.doneCount == 200 && loaded.isFinished)
    }

    /// Mesure : `RECETTE_GRANDE=10000 swift test --filter largeCollection`.
    @Test("I3 : rythme constant sur une grande collection (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["RECETTE_GRANDE"] != nil))
    func largeCollection() throws {
        let count = Int(ProcessInfo.processInfo.environment["RECETTE_GRANDE"] ?? "") ?? 10_000
        let fixture = try makeFixture(count: count)
        let manifest = try fixture.prepare()
        let clock = ContinuousClock()
        var result = manifest
        let copy = clock.measure { result = fixture.run(manifest) }
        #expect(result.doneCount == count)
        let undo = try clock.measure { result = try fixture.undo(result) }
        #expect(result.isUndone)
        print("I3 : \(count) fichiers, copie \(copy), annulation \(undo)")
    }

    // MARK: Arrêt, fichiers verrouillés, place occupée

    @Test("Arrêt pendant un fichier : il reste à copier et sa copie temporaire est retirée")
    func cancelInsideFile() async throws {
        let fixture = try makeFixture()
        let manifest = try fixture.prepare()
        let environment = ConsolidationEnvironment(freeSpace: { _ in nil }, afterCopy: { _ in withUnsafeCurrentTask { $0?.cancel() } })
        let result = await Task.detached { fixture.run(manifest, environment: environment) }.value
        #expect(result.wasCancelled)
        #expect(result.pendingCount == 3)
        #expect(result.failedCount == 0)
        #expect(leftovers(in: fixture.target).isEmpty)
        #expect(fixture.run(try fixture.prepare(resuming: result)).doneCount == 3)
    }

    @Test("Un original verrouillé dans le Finder est copié, et reste verrouillé dans la source")
    func lockedSource() throws {
        let fixture = try makeFixture()
        let locked = fixture.source.appendingPathComponent("0.nes").path
        chflags(locked, UInt32(UF_IMMUTABLE))
        defer { chflags(locked, 0) }
        let result = fixture.run(try fixture.prepare())
        #expect(result.doneCount == 3, "\(result.records.compactMap(\.error))")
        #expect(try files.attributesOfItem(atPath: locked)[.immutable] as? Bool == true)
        #expect(try fixture.undo(result).isUndone)
    }

    @Test("Un fichier apparu dans la cible après la simulation n'est pas remplacé ; aucun reste après un échec")
    func occupiedAfterSimulation() throws {
        let fixture = try makeFixture()
        let manifest = try fixture.prepare()
        try files.createDirectory(at: fixture.url("roms/nes"), withIntermediateDirectories: true)
        let other = Data("autre".utf8)
        try other.write(to: fixture.url("roms/nes/Jeu 1.nes"))
        try files.removeItem(at: fixture.source.appendingPathComponent("2.nes"))
        let result = fixture.run(manifest)
        #expect(result.records.map(\.state) == [.done, .failed, .failed])
        #expect(try Data(contentsOf: fixture.url("roms/nes/Jeu 1.nes")) == other)
        #expect(leftovers(in: fixture.target).isEmpty)
    }

    // MARK: Conversion en échec

    @Test("F-27 : conversion en échec, les fichiers d'origine sont copiés à la place et la raison est donnée")
    func conversionFallback() throws {
        var fixture = try makeFixture()
        let track = TestFixtures.bytes(count: 2352 * 4, seed: 7)
        // Description d'un disque que la conversion ne sait pas lire.
        let cue = Data("FILE \"absent.bin\" BINARY\n  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\n".utf8)
        try track.write(to: fixture.source.appendingPathComponent("d.bin"))
        try cue.write(to: fixture.source.appendingPathComponent("d.cue"))
        let members = [("d.bin", "Disque.bin", track), ("d.cue", "Disque.cue", cue)].map { file, name, data in
            PlannedMember(sourcePath: fixture.source.appendingPathComponent(file).path, entryName: nil, container: .file, name: name, size: Int64(data.count), crc32: StreamingHasher.hashes(of: data).crc32Hex)
        }
        fixture.plan.items = [PlannedItem(destination: "roms/psx/Disque.chd", gameName: "Disque", sourceID: nil, sourcePath: members[0].sourcePath, action: .convert, status: .new, size: members.reduce(0) { $0 + $1.size }, members: members)]
        let result = fixture.run(try fixture.prepare())
        #expect(result.records.map(\.destination) == ["roms/psx/Disque.bin", "roms/psx/Disque.cue"])
        #expect(result.failedCount == 0 && result.doneCount == 2 && result.isFinished)
        #expect(result.conversionFallbacks.map(\.destination) == ["roms/psx/Disque.chd"])
        #expect(result.conversionFallbacks.first?.reason.isEmpty == false)
        #expect(try Data(contentsOf: fixture.url("roms/psx/Disque.bin")) == track)
        #expect(!files.fileExists(atPath: fixture.url("roms/psx/Disque.chd").path))
        #expect(leftovers(in: fixture.target).isEmpty)
        #expect(try #require(fixture.store.load(projectID: fixture.projectID).first) .doneCount == 2)
        #expect(try fixture.undo(result).records.allSatisfy { $0.undo == .moved })

        // Un original illisible : la conversion reste en échec, et sera retentée à la reprise.
        try files.removeItem(at: fixture.source.appendingPathComponent("d.cue"))
        fixture.projectID = UUID()
        let failed = fixture.run(try fixture.prepare())
        #expect(failed.failedCount == 1)
        #expect(failed.records.contains { $0.destination == "roms/psx/Disque.chd" && $0.state == .failed })
    }

    @Test("NF-03 : marge de 1 %, 100 Mo au moins ; place temporaire des archives comptée")
    func requiredSpace() throws {
        #expect(FreeSpace.required(for: 0) == 100_000_000)
        #expect(FreeSpace.required(for: 50_000_000_000) == 50_500_000_000)
        var fixture = try makeFixture(count: 1)
        fixture.plan.items[0].action = .compress
        fixture.plan.items[0].members = [PlannedMember(sourcePath: fixture.plan.items[0].sourcePath, entryName: "a.nes", container: .sevenZip, name: "a.nes", size: 700, crc32: nil)]
        #expect(fixture.plan.items[0].temporaryBytes == 700)
        let tight = ConsolidationEnvironment(freeSpace: { _ in 100_004_000 })
        #expect(throws: ConsolidationError.insufficientSpace(needed: 100_004_700, available: 100_004_000)) {
            try ConsolidationRunner.prepare(plan: fixture.plan, projectID: fixture.projectID, environment: tight)
        }
    }
}
