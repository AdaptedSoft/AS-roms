import Foundation
import Testing
@testable import RomCore

@Suite("Journal des opérations")
struct JournalTests {
    private func makeTempStore() -> LogStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RomCoreTests-\(UUID().uuidString)", isDirectory: true)
        return LogStore(fileURL: directory.appendingPathComponent("journal.jsonl"))
    }

    @Test("Les entrées sont relues dans l'ordre d'écriture")
    func appendAndRead() throws {
        let store = makeTempStore()
        #expect(try store.readAll().isEmpty)
        let first = LogEntry(action: .projectCreated, details: "Saturn")
        let second = LogEntry(action: .sourceAdded, details: "Saturn", files: ["/Volumes/Roms/Saturn"])
        try store.append(first)
        try store.append(second)
        let entries = try store.readAll()
        #expect(entries.count == 2)
        #expect(entries[0].id == first.id)
        #expect(entries[1].files == ["/Volumes/Roms/Saturn"])
        #expect(abs(entries[0].date.timeIntervalSince(first.date)) < 1)
    }

    @Test("Une ligne corrompue est ignorée")
    func ignoresCorruptLine() throws {
        let store = makeTempStore()
        try store.append(LogEntry(action: .appLaunched))
        let handle = try FileHandle(forWritingTo: store.fileURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{ligne cassée\n".utf8))
        try handle.close()
        try store.append(LogEntry(action: .projectOpened, details: "NES"))
        let entries = try store.readAll()
        #expect(entries.map(\.action) == [.appLaunched, .projectOpened])
    }

    @Test("Le filtre combine action et texte")
    func filter() {
        let entries = [
            LogEntry(action: .projectCreated, details: "Saturn"),
            LogEntry(action: .sourceAdded, details: "Saturn", files: ["/Volumes/Roms/saturn"]),
            LogEntry(action: .sourceAdded, details: "NES", files: ["/Volumes/Roms/nes"]),
        ]
        #expect(LogStore.filter(entries, action: .sourceAdded).count == 2)
        #expect(LogStore.filter(entries, text: "SATURN").count == 2)
        #expect(LogStore.filter(entries, action: .sourceAdded, text: "roms/nes").count == 1)
        #expect(LogStore.filter(entries, text: "   ").count == 3)
    }
}

@Suite("Entretien des données de l'application")
struct UpkeepTests {
    @Test("Journal trop gros : les entrées anciennes vont dans l'archive, aucune n'est perdue")
    func journalArchive() throws {
        let store = LogStore(fileURL: try TestFixtures.makeTempDirectory().appendingPathComponent("journal.jsonl"))
        for index in 0..<30 { try store.append(LogEntry(action: .projectSaved, details: "\(index)")) }
        #expect(try !store.archiveOldEntries(above: 1_000_000, keeping: 10))
        #expect(try store.archiveOldEntries(above: 100, keeping: 10))
        #expect(try store.readAll().map(\.details) == (20..<30).map(String.init))
        for index in 30..<35 { try store.append(LogEntry(action: .projectSaved, details: "\(index)")) }
        #expect(try store.archiveOldEntries(above: 100, keeping: 10))
        #expect(try LogStore(fileURL: store.archiveURL).readAll().map(\.details) == (0..<25).map(String.init))
    }

    @Test("Cache des empreintes : fichiers disparus retirés, disque débranché conservé")
    func cacheCleaning() throws {
        let root = try TestFixtures.makeTempDirectory()
        let present = root.appendingPathComponent("a.nes").path
        try Data([1]).write(to: URL(fileURLWithPath: present))
        func record(_ path: String) -> HashCache.Record { .init(path: path, size: 1, modified: 0, level: .quick, container: .file, roms: []) }
        let url = root.appendingPathComponent("cache.json")
        let unplugged = "/Volumes/absent-\(UUID().uuidString)"
        try HashCache.update(at: url, adding: [record(present), record(root.path + "/parti.nes"), record(unplugged + "/b.nes")], cleaning: [])
        #expect(HashCache.load(from: url).count == 3)
        try HashCache.update(at: url, adding: [], cleaning: [root.path, unplugged])
        #expect(Set(HashCache.load(from: url).records.keys) == [present, unplugged + "/b.nes"])
    }
}
