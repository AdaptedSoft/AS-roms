import Foundation
import Testing
@testable import RomCore

@Suite("Scanner de sources")
struct SourceScannerTests {
    let bare = TestFixtures.bytes(count: 40_000, seed: 31)
    let inZip = TestFixtures.bytes(count: 30_000, seed: 32)
    let in7z = TestFixtures.bytes(count: 20_000, seed: 33)

    private func makeSource() throws -> (ScanSource, URL) {
        let dir = try TestFixtures.makeTempDirectory()
        try bare.write(to: dir.appendingPathComponent("jeu1.sfc"))
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sous"), withIntermediateDirectories: true)
        try TestFixtures.makeZip(at: dir.appendingPathComponent("sous/pack.zip"), files: ["jeu2.nes": inZip])
        try TestFixtures.make7z(at: dir.appendingPathComponent("pack3.7z"), files: ["jeu3.bin": in7z])
        try Data("caché".utf8).write(to: dir.appendingPathComponent(".DS_Store"))
        return (ScanSource(id: UUID(), url: dir), dir)
    }

    @Test("Analyse complète : fichier nu, zip et 7z")
    func fullScan() async throws {
        let (source, _) = try makeSource()
        let result = await SourceScanner().scan(sources: [source], level: .full, cache: HashCache()) { _ in }
        #expect(result.issues.isEmpty)
        #expect(result.filesScanned == 3)
        #expect(result.roms.count == 3)
        let byName = Dictionary(uniqueKeysWithValues: result.roms.map { ($0.displayName, $0) })
        #expect(byName["jeu1.sfc"]?.hashes == StreamingHasher.hashes(of: bare))
        #expect(byName["jeu1.sfc"]?.container == .file)
        #expect(byName["jeu2.nes"]?.hashes == StreamingHasher.hashes(of: inZip))
        #expect(byName["jeu2.nes"]?.container == .zip)
        #expect(byName["jeu2.nes"]?.relativePath == "sous/pack.zip")
        #expect(byName["jeu3.bin"]?.hashes == StreamingHasher.hashes(of: in7z))
        #expect(byName["jeu3.bin"]?.container == .sevenZip)
        #expect(result.newCacheRecords.count == 3)
    }

    @Test("Images, vidéos, manuels et configurations sont ignorés, sur disque comme dans les archives")
    func ignoredFiles() async throws {
        let dir = try TestFixtures.makeTempDirectory()
        try bare.write(to: dir.appendingPathComponent("jeu.sfc"))
        for name in ["jeu-image.png", "jeu-video.MP4", "jeu-manual.pdf", "gamelist.txt", "retrobat.ini"] {
            try Data("media".utf8).write(to: dir.appendingPathComponent(name))
        }
        try TestFixtures.makeZip(at: dir.appendingPathComponent("pack.zip"), files: ["jeu2.nes": inZip, "lisez-moi.txt": Data("x".utf8), "boite.jpg": Data("y".utf8)])
        try TestFixtures.make7z(at: dir.appendingPathComponent("pack3.7z"), files: ["jeu3.bin": in7z, "capture.png": Data("z".utf8)])
        let source = ScanSource(id: UUID(), url: dir)
        for level in [ScanLevel.full, .quick] {
            let result = await SourceScanner().scan(sources: [source], level: level, cache: HashCache()) { _ in }
            #expect(result.issues.isEmpty)
            #expect(result.filesScanned == 3)
            #expect(Set(result.roms.map(\.displayName)) == ["jeu.sfc", "jeu2.nes", "jeu3.bin"])
        }
        // Les pistes audio de jeux disques et les .dat ne sont pas ignorés.
        #expect(!IgnoredFiles.isIgnored(name: "Jeu (Track 02).wav"))
        #expect(!IgnoredFiles.isIgnored(name: "liste.dat"))
        #expect(IgnoredFiles.isIgnored(name: "Jeu.PNG"))
        #expect(IgnoredFiles.isIgnored(name: "Jeu-fanart.jpg.tmp"))
    }

    @Test("Analyse rapide : CRC du zip lu sans décompression")
    func quickScan() async throws {
        let (source, _) = try makeSource()
        let result = await SourceScanner().scan(sources: [source], level: .quick, cache: HashCache()) { _ in }
        #expect(result.issues.isEmpty)
        let byName = Dictionary(uniqueKeysWithValues: result.roms.map { ($0.displayName, $0) })
        #expect(byName["jeu2.nes"]?.hashes.crc32 == StreamingHasher.hashes(of: inZip, level: .quick).crc32)
        #expect(byName["jeu2.nes"]?.hashes.sha1 == nil)
        #expect(byName["jeu3.bin"]?.hashes.crc32 == StreamingHasher.hashes(of: in7z, level: .quick).crc32)
    }

    @Test("Le cache évite de recalculer ; un fichier modifié est recalculé")
    func cache() async throws {
        let (source, dir) = try makeSource()
        var cache = HashCache()
        let first = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        cache.merge(first.newCacheRecords)
        let second = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        #expect(second.cacheHits == 3)
        #expect(second.roms == first.roms)

        // Un cache rapide ne satisfait pas une analyse complète.
        var quickCache = HashCache()
        let quick = await SourceScanner().scan(sources: [source], level: .quick, cache: quickCache) { _ in }
        quickCache.merge(quick.newCacheRecords)
        let fullAfterQuick = await SourceScanner().scan(sources: [source], level: .full, cache: quickCache) { _ in }
        #expect(fullAfterQuick.cacheHits == 0)

        // Fichier modifié : recalcul.
        try TestFixtures.bytes(count: 40_000, seed: 99).write(to: dir.appendingPathComponent("jeu1.sfc"))
        let third = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        #expect(third.cacheHits == 2)
        #expect(third.roms.first { $0.displayName == "jeu1.sfc" }?.hashes != first.roms.first { $0.displayName == "jeu1.sfc" }?.hashes)
    }

    @Test("Le cache survit à un enregistrement sur disque")
    func cachePersistence() async throws {
        let (source, dir) = try makeSource()
        var cache = HashCache()
        let first = await SourceScanner().scan(sources: [source], level: .full, cache: cache) { _ in }
        cache.merge(first.newCacheRecords)
        let cacheURL = dir.appendingPathComponent("cache/hashes.json")
        try cache.save(to: cacheURL)
        let reloaded = HashCache.load(from: cacheURL)
        #expect(reloaded == cache)
        #expect(HashCache.load(from: dir.appendingPathComponent("absent.json")).count == 0)

        // Un cache d'une version antérieure est ignoré.
        var old = cache
        old.schemaVersion = 1
        let oldURL = dir.appendingPathComponent("cache/ancien.json")
        try JSONCoding.lineEncoder.encode(old).write(to: oldURL)
        #expect(HashCache.load(from: oldURL).count == 0)

        // Un enregistrement fait avec une autre lecture du fichier (ex. .chd traité comme fichier nu) ne sert pas.
        let record = cache.records.values.first!
        #expect(cache.lookup(path: record.path, size: record.size, modified: record.modified, level: .full, container: record.container) != nil)
        #expect(cache.lookup(path: record.path, size: record.size, modified: record.modified, level: .full, container: .chd) == nil)
    }

    @Test("Une archive corrompue est signalée sans arrêter l'analyse (NF-08)")
    func corruptArchive() async throws {
        let (source, dir) = try makeSource()
        try TestFixtures.bytes(count: 3_000, seed: 77).write(to: dir.appendingPathComponent("cassee.zip"))
        try TestFixtures.bytes(count: 3_000, seed: 78).write(to: dir.appendingPathComponent("cassee.7z"))
        let result = await SourceScanner().scan(sources: [source], level: .full, cache: HashCache()) { _ in }
        #expect(result.roms.count == 3)
        #expect(result.issues.count == 2)
        #expect(result.issues.allSatisfy { $0.containerPath.hasSuffix("cassee.zip") || $0.containerPath.hasSuffix("cassee.7z") })
        // Les fichiers en erreur ne sont pas mis en cache, pour être réessayés.
        #expect(result.newCacheRecords.count == 3)
    }

    @Test("La progression est rapportée jusqu'au dernier fichier")
    func progress() async throws {
        let (source, _) = try makeSource()
        let reports = Reports()
        _ = await SourceScanner(maxConcurrency: 1).scan(sources: [source], level: .quick, cache: HashCache()) { progress in
            reports.append(progress)
        }
        let all = reports.all
        #expect(all.first?.filesTotal == 3)
        #expect(all.last?.filesDone == 3)
        #expect(all.last?.fraction == 1)
    }

    @Test("L'annulation rend un résultat partiel marqué annulé")
    func cancellation() async throws {
        let (source, _) = try makeSource()
        let task = Task {
            await SourceScanner(maxConcurrency: 1).scan(sources: [source], level: .full, cache: HashCache()) { _ in }
        }
        task.cancel()
        let result = await task.value
        #expect(result.wasCancelled)
        #expect(result.roms.count <= 3)
    }
}

/// Collecte thread-safe des rapports de progression.
final class Reports: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [ScanProgress] = []

    func append(_ progress: ScanProgress) {
        lock.lock()
        items.append(progress)
        lock.unlock()
    }

    var all: [ScanProgress] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}
