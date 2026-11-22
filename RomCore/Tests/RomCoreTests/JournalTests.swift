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
