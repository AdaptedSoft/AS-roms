import Foundation
import Testing
@testable import RomCore

@Suite("Séparation source et cible (avenant 1.7) et place libre (NF-03)")
struct TargetGuardTests {
    private func folder(_ root: URL, _ path: String) throws -> URL {
        let url = root.appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func relation(_ target: URL, _ folders: URL...) -> TargetGuard.Relation? {
        TargetGuard.conflict(target: target, protected: folders)?.relation
    }

    @Test("Cible identique, dedans ou au-dessus : refusée ; dossier voisin : accepté")
    func relations() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = try folder(root, "roms")
        let inside = try folder(root, "roms/a/b")
        let neighbour = try folder(root, "roms 2")
        #expect(relation(source, source) == .same)
        #expect(relation(inside, source) == .inside)
        #expect(relation(root, source) == .above)
        #expect(relation(neighbour, source) == nil)
        #expect(relation(source, neighbour) == nil)
        #expect(relation(source) == nil)
        // Le dossier en cause est nommé, même s'il n'est pas le premier.
        #expect(TargetGuard.conflict(target: inside, protected: [neighbour, source]) == .init(relation: .inside, folder: source.path))
    }

    @Test("Chemins écrits autrement : « .. », lien symbolique, majuscules, dossier absent")
    func disguisedPaths() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = try folder(root, "Roms NES")
        _ = try folder(root, "autre")
        #expect(relation(URL(fileURLWithPath: root.path + "/autre/../Roms NES"), source) == .same)
        let link = root.appendingPathComponent("lien")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        #expect(relation(link, source) == .same)
        #expect(relation(source, link) == .same)
        #expect(relation(link.appendingPathComponent("sous-dossier"), source) == .inside)
        let shouting = root.appendingPathComponent("ROMS nes", isDirectory: true)
        if FileManager.default.fileExists(atPath: shouting.path) { #expect(relation(shouting, source) == .same) }
        // Disque débranché : la comparaison se fait sur les chemins.
        let absent = URL(fileURLWithPath: "/Volumes/Absent-\(UUID().uuidString)/roms", isDirectory: true)
        #expect(relation(absent, absent) == .same)
        #expect(relation(absent.appendingPathComponent("x"), absent) == .inside)
    }

    /// Un plan d'un fichier, dont la source est dans `source`.
    private func plan(source: URL, target: URL) throws -> CopyPlan {
        let data = TestFixtures.bytes(count: 5000, seed: 4)
        let file = source.appendingPathComponent("a.nes")
        try data.write(to: file)
        let item = PlannedItem(destination: "roms/nes/A.nes", gameName: "A", sourceID: nil, sourcePath: file.path, action: .copy, status: .new, size: 5000)
        return CopyPlan(targetPath: target.path, systemFolder: "nes", items: [item], warnings: [], settings: OutputSettings(targetPath: target.path))
    }

    @Test("B1 : juste avant la copie, une cible qui touche un dossier du projet est refusée et rien n'est écrit")
    func refusedBeforeCopy() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = try folder(root, "source")
        let bios = try folder(root, "bios")
        let plan = try plan(source: source, target: bios)
        #expect(throws: ConsolidationError.targetOverlapsSource(.init(relation: .same, folder: bios.path))) {
            try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), protectedFolders: [source, bios], environment: .fileSystem)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: bios.path).isEmpty)
        // La même copie vers un dossier à part est acceptée.
        let target = try folder(root, "cible")
        var allowed = plan
        allowed.targetPath = target.path
        #expect(try ConsolidationRunner.prepare(plan: allowed, projectID: UUID(), protectedFolders: [source, bios], environment: .fileSystem).pendingCount == 1)
    }

    @Test("B1 : reprise d'une opération dont la cible d'origine est devenue un dossier du projet")
    func refusedOnResume() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = try folder(root, "source")
        let old = try folder(root, "ancienne cible")
        let plan = try plan(source: source, target: old)
        let interrupted = try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), protectedFolders: [source], environment: .fileSystem)
        var moved = plan
        moved.targetPath = try folder(root, "nouvelle cible").path
        #expect(throws: ConsolidationError.targetOverlapsSource(.init(relation: .same, folder: old.path))) {
            try ConsolidationRunner.prepare(plan: moved, projectID: UUID(), resuming: interrupted, protectedFolders: [source, old], environment: .fileSystem)
        }
    }

    @Test("B1 : un lien symbolique dans la cible qui mène à une source est refusé")
    func symbolicLinkInsideTarget() throws {
        let root = try TestFixtures.makeTempDirectory()
        let source = try folder(root, "source")
        let target = try folder(root, "cible")
        try FileManager.default.createSymbolicLink(at: target.appendingPathComponent("roms"), withDestinationURL: source)
        let plan = try plan(source: source, target: target)
        #expect(throws: ConsolidationError.targetOverlapsSource(.init(relation: .inside, folder: source.path))) {
            try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), protectedFolders: [source], environment: .fileSystem)
        }
    }

    @Test("B2 : la mesure ordinaire prend le relais quand la première répond 0 ou rien")
    func freeSpaceFallback() {
        #expect(FreeSpace.choose(importantUsage: 0, ordinary: 200) == 200)
        #expect(FreeSpace.choose(importantUsage: nil, ordinary: 200) == 200)
        #expect(FreeSpace.choose(importantUsage: 500, ordinary: 200) == 500)
        // Disque réellement plein : 0, donc copie refusée. Aucune réponse : inconnu.
        #expect(FreeSpace.choose(importantUsage: 0, ordinary: 0) == 0)
        #expect(FreeSpace.choose(importantUsage: nil, ordinary: nil) == nil)
    }

    /// Essai réel : `RECETTE_VOLUME=/chemin/du/volume swift test --filter externalVolume`.
    @Test("B2 : copie réelle vers un volume externe (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["RECETTE_VOLUME"] != nil))
    func externalVolume() async throws {
        let volume = URL(fileURLWithPath: ProcessInfo.processInfo.environment["RECETTE_VOLUME"] ?? "", isDirectory: true)
        let source = try folder(try TestFixtures.makeTempDirectory(), "source")
        let target = try folder(volume, "cible-\(UUID().uuidString)")
        let important = (try? volume.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        let available = try #require(FreeSpace.available(at: target))
        print("B2 \(volume.lastPathComponent) : ancienne mesure \(important ?? -1), nouvelle mesure \(available)")
        #expect(available > 0)
        let plan = try plan(source: source, target: target)
        let manifest = try ConsolidationRunner.prepare(plan: plan, projectID: UUID(), protectedFolders: [source], environment: .fileSystem)
        let result = ConsolidationRunner.run(manifest: manifest, plan: plan, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false })
        #expect(result.doneCount == 1 && result.failedCount == 0)
        #expect(try Data(contentsOf: target.appendingPathComponent("roms/nes/A.nes")) == Data(contentsOf: source.appendingPathComponent("a.nes")))
        // Arrêt au milieu d'un gros fichier : la vraie copie entre disques s'interrompt, sans reste.
        let big = source.appendingPathComponent("gros.bin")
        try Data(count: 300_000_000).write(to: big)
        var long = plan
        long.items = [PlannedItem(destination: "roms/nes/Gros.nes", gameName: "Gros", sourceID: nil, sourcePath: big.path, action: .copy, status: .new, size: 300_000_000)]
        let toCancel = long
        let pending = try ConsolidationRunner.prepare(plan: toCancel, projectID: UUID(), environment: .fileSystem)
        let task = Task.detached { ConsolidationRunner.run(manifest: pending, plan: toCancel, environment: .fileSystem, save: { _ in }, progress: { _ in }, isCancelled: { false }) }
        try await Task.sleep(for: .milliseconds(40))
        task.cancel()
        let stopped = await task.value
        #expect(stopped.wasCancelled && stopped.pendingCount == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.appendingPathComponent("roms/nes").path).filter { !$0.hasPrefix("._") } == ["A.nes"])
        // Trop gros pour le volume : toujours refusé.
        var huge = plan
        huge.items[0].size = .max / 2
        #expect(throws: ConsolidationError.self) { try ConsolidationRunner.prepare(plan: huge, projectID: UUID(), environment: .fileSystem) }
    }
}
