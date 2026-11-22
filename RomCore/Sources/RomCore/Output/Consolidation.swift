import Darwin
import Foundation

/// État d'un fichier dans une opération de consolidation.
public enum ConsolidationState: String, Codable, Sendable, CaseIterable, Hashable {
    case pending
    case done
    case failed
}

/// Un fichier d'une opération : ce qui a été fait, vérifié, et où est parti un éventuel fichier remplacé.
public struct ConsolidationRecord: Codable, Identifiable, Sendable, Equatable {
    public var destination: String
    public var sourcePath: String
    public var size: Int64
    public var state: ConsolidationState
    public var error: String?
    /// Empreintes du fichier écrit, relu après copie (NF-02).
    public var crc32: String?
    public var sha1: String?
    /// Fichier qui occupait la destination, déplacé dans « _annulé » avant remplacement (jamais effacé).
    public var replacedBackup: String?
    /// Copie par clone APFS (F-32) plutôt que par lecture / écriture.
    public var cloned: Bool
    public var isBios: Bool

    public var id: String { destination }
}

/// Journal d'une consolidation, écrit après chaque fichier dans le dossier de l'application :
/// permet la reprise (NF-05) et l'annulation (F-31).
public struct ConsolidationManifest: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: UUID
    public var projectID: UUID
    public var targetPath: String
    public var startedAt: Date
    public var finishedAt: Date?
    public var wasCancelled: Bool
    public var undoneAt: Date?
    /// Fichiers du plan non écrits car déjà présents (sans « remplacer »).
    public var skippedExisting: Int
    public var records: [ConsolidationRecord]

    public var isFinished: Bool { finishedAt != nil }
    public var isUndone: Bool { undoneAt != nil }
    public var doneCount: Int { records.filter { $0.state == .done }.count }
    public var failedCount: Int { records.filter { $0.state == .failed }.count }
    public var pendingCount: Int { records.filter { $0.state == .pending }.count }
    public var bytesDone: Int64 { records.filter { $0.state == .done }.reduce(0) { $0 + $1.size } }
    public var bytesTotal: Int64 { records.reduce(0) { $0 + $1.size } }
    public var clonedCount: Int { records.filter { $0.state == .done && $0.cloned }.count }

    /// Sous-dossier de « _annulé » propre à cette opération.
    public var undoFolder: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "_annulé/" + formatter.string(from: startedAt) + " " + String(id.uuidString.prefix(4))
    }
}

/// Stockage des manifestes : un fichier par opération, dans « Consolidations/<projet>/ ».
public struct ConsolidationStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileURL(for manifest: ConsolidationManifest) -> URL {
        directory.appendingPathComponent(manifest.projectID.uuidString, isDirectory: true)
            .appendingPathComponent("\(manifest.id.uuidString).json")
    }

    public func save(_ manifest: ConsolidationManifest) throws {
        let url = fileURL(for: manifest)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONCoding.encoder.encode(manifest).write(to: url, options: [.atomic])
    }

    /// Opérations d'un projet, la plus récente d'abord.
    public func load(projectID: UUID) -> [ConsolidationManifest] {
        let folder = directory.appendingPathComponent(projectID.uuidString, isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.compactMap { url -> ConsolidationManifest? in
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url),
                  let manifest = try? JSONCoding.decoder.decode(ConsolidationManifest.self, from: data),
                  manifest.schemaVersion <= ConsolidationManifest.currentSchemaVersion else { return nil }
            return manifest
        }.sorted { $0.startedAt > $1.startedAt }
    }

    /// Efface les manifestes d'un projet (fichiers propres à l'application).
    public func delete(projectID: UUID) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(projectID.uuidString, isDirectory: true))
    }
}

public struct ConsolidationProgress: Sendable, Equatable {
    public var filesDone = 0
    public var filesTotal = 0
    public var bytesDone: Int64 = 0
    public var bytesTotal: Int64 = 0
    public var currentDestination: String?

    public init() {}
}

public enum ConsolidationError: Error, Equatable {
    case insufficientSpace(needed: Int64, available: Int64)
    case targetUnreachable(String)
    case nothingToDo
}

/// Accès au disque injectable (espace libre, point d'altération pour les tests de vérification).
public struct ConsolidationEnvironment: Sendable {
    public var freeSpace: @Sendable (URL) -> Int64?
    /// Appelé après la copie temporaire et avant la vérification (tests NF-02).
    public var afterCopy: (@Sendable (URL) -> Void)?

    public init(freeSpace: @escaping @Sendable (URL) -> Int64?, afterCopy: (@Sendable (URL) -> Void)? = nil) {
        self.freeSpace = freeSpace
        self.afterCopy = afterCopy
    }

    public static let fileSystem = ConsolidationEnvironment(freeSpace: { url in
        (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    })
}

/// Exécution d'un plan de copie (lot 4b). Règles : sources jamais touchées (NF-01) ; chaque fichier
/// relu et comparé (NF-02) ; espace vérifié avant de commencer (NF-03) ; un fichier existant n'est
/// remplacé que si le plan le dit, et il est alors déplacé dans « _annulé », jamais effacé (NF-04,
/// F-31) ; le manifeste enregistré après chaque fichier permet la reprise (NF-05) ; clone APFS quand
/// c'est possible (F-32). Les seuls fichiers effacés sont les copies temporaires de l'opération elle-même.
public enum ConsolidationRunner {
    static let partialSuffix = ".partiel"

    /// Prépare le manifeste à partir du plan (ou reprend un manifeste inachevé) et contrôle l'espace libre.
    public static func prepare(plan: CopyPlan, projectID: UUID, resuming: ConsolidationManifest? = nil, environment: ConsolidationEnvironment) throws -> ConsolidationManifest {
        let target = URL(fileURLWithPath: plan.targetPath, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ConsolidationError.targetUnreachable(plan.targetPath)
        }
        var manifest = resuming ?? ConsolidationManifest(
            schemaVersion: ConsolidationManifest.currentSchemaVersion, id: UUID(), projectID: projectID, targetPath: plan.targetPath,
            startedAt: Date(), finishedAt: nil, wasCancelled: false, undoneAt: nil, skippedExisting: 0, records: []
        )
        manifest.wasCancelled = false
        manifest.finishedAt = nil
        let known = Set(manifest.records.map(\.destination))
        for item in plan.items where plan.willWrite(item) && !known.contains(item.destination) {
            manifest.records.append(ConsolidationRecord(
                destination: item.destination, sourcePath: item.sourcePath, size: item.size, state: .pending,
                error: nil, crc32: nil, sha1: nil, replacedBackup: nil, cloned: false, isBios: item.isBios
            ))
        }
        // Un fichier en échec lors d'une tentative précédente est retenté.
        for index in manifest.records.indices where manifest.records[index].state == .failed {
            manifest.records[index].state = .pending
            manifest.records[index].error = nil
        }
        manifest.skippedExisting = plan.items.count - plan.filesToWrite
        guard manifest.pendingCount > 0 else { throw ConsolidationError.nothingToDo }
        let needed = manifest.records.filter { $0.state == .pending }.reduce(0) { $0 + $1.size }
        if let available = environment.freeSpace(target), available < needed {
            throw ConsolidationError.insufficientSpace(needed: needed, available: available)
        }
        return manifest
    }

    /// Copie les fichiers en attente. `save` est appelé après chaque fichier ; `isCancelled` est consulté entre deux fichiers.
    public static func run(
        manifest initial: ConsolidationManifest,
        plan: CopyPlan,
        environment: ConsolidationEnvironment,
        save: @Sendable (ConsolidationManifest) -> Void,
        progress: @Sendable (ConsolidationProgress) -> Void,
        isCancelled: @Sendable () -> Bool
    ) -> ConsolidationManifest {
        var manifest = initial
        let target = URL(fileURLWithPath: manifest.targetPath, isDirectory: true)
        let expected = Dictionary(plan.items.map { ($0.destination, $0) }, uniquingKeysWith: { first, _ in first })
        var state = ConsolidationProgress()
        state.filesTotal = manifest.records.count
        state.bytesTotal = manifest.bytesTotal
        state.filesDone = manifest.records.filter { $0.state == .done }.count
        state.bytesDone = manifest.bytesDone
        progress(state)

        for index in manifest.records.indices where manifest.records[index].state == .pending {
            if isCancelled() {
                manifest.wasCancelled = true
                save(manifest)
                return manifest
            }
            let record = manifest.records[index]
            state.currentDestination = record.destination
            progress(state)
            do {
                let result = try copyOne(record: record, item: expected[record.destination], target: target, undoFolder: manifest.undoFolder, environment: environment)
                manifest.records[index].state = .done
                manifest.records[index].crc32 = result.crc32
                manifest.records[index].sha1 = result.sha1
                manifest.records[index].cloned = result.cloned
                manifest.records[index].replacedBackup = result.replacedBackup
            } catch {
                manifest.records[index].state = .failed
                manifest.records[index].error = error.localizedDescription
            }
            state.filesDone += 1
            state.bytesDone += record.size
            save(manifest)
            progress(state)
        }
        manifest.finishedAt = Date()
        state.currentDestination = nil
        save(manifest)
        progress(state)
        return manifest
    }

    private struct CopyOutcome {
        var crc32: String
        var sha1: String?
        var cloned: Bool
        var replacedBackup: String?
    }

    enum CopyFailure: LocalizedError {
        case sourceUnreadable(String)
        case copy(String)
        case verification(expected: String, actual: String)
        case archiveVerification(String)
        case entryMissing(String)
        case formatUnavailable(String)

        var errorDescription: String? {
            switch self {
            case .sourceUnreadable(let path): CoreText.text("error.copy.sourceUnreadable %@", path)
            case .copy(let message): CoreText.text("error.copy.failed %@", message)
            case .verification(let expected, let actual): CoreText.text("error.copy.verification %@ %@", expected, actual)
            case .archiveVerification(let message): CoreText.text("error.copy.archiveVerification %@", message)
            case .entryMissing(let name): CoreText.text("error.copy.entryMissing %@", name)
            case .formatUnavailable(let name): CoreText.text("error.copy.formatUnavailable %@", name)
            }
        }
    }

    private static func copyOne(record: ConsolidationRecord, item: PlannedItem?, target: URL, undoFolder: String, environment: ConsolidationEnvironment) throws -> CopyOutcome {
        let destination = target.appendingPathComponent(record.destination)
        let temporary = URL(fileURLWithPath: destination.path + partialSuffix)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Reste d'une copie interrompue de cette même opération : fichier temporaire à nous.
        if FileManager.default.fileExists(atPath: temporary.path) {
            try FileManager.default.removeItem(at: temporary)
        }
        switch item?.action ?? .copy {
        case .copy:
            return try copyFile(record: record, item: item, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
        case .compress:
            guard let item else { throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noPlan")) }
            switch destination.pathExtension.lowercased() {
            case "zip":
                return try compressArchive(kind: .zip, record: record, item: item, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
            case "7z":
                return try compressArchive(kind: .sevenZip, record: record, item: item, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
            default:
                throw CopyFailure.formatUnavailable(destination.pathExtension)
            }
        case .convert:
            guard let item else { throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noPlan")) }
            return try convertToChd(record: record, item: item, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
        case .extract:
            guard let item else { throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noPlan")) }
            return try extractEntry(record: record, item: item, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
        }
    }

    // MARK: Extraction d'une entrée d'archive (images des packs, lot 6c)

    /// Écrit une entrée d'archive telle quelle, puis relit le fichier écrit et le compare aux octets lus.
    private static func extractEntry(record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, target: URL, undoFolder: String, environment: ConsolidationEnvironment) throws -> CopyOutcome {
        guard let member = item.members.first, let entryName = member.entryName else { throw CopyFailure.entryMissing(record.destination) }
        let source = URL(fileURLWithPath: member.sourcePath)
        guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
        let kind = ContainerKind(fileExtension: source.pathExtension)
        let reader = try ArchiveReaders.reader(for: source, kind: kind)
        var hasher = RomHasher(level: .full)
        var found = false
        FileManager.default.createFile(atPath: temporary.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temporary)
        do {
            try reader.enumerate { entry, read in
                guard entry.name == entryName, !found else { return }
                found = true
                try read { buffer in
                    hasher.update(buffer)
                    try handle.write(contentsOf: Data(buffer))
                }
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        guard found else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.entryMissing(entryName)
        }
        environment.afterCopy?(temporary)
        let expected = hasher.finalize().hashes
        let written = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        guard written.crc32 == expected.crc32, written.sha1 == expected.sha1 else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: expected.crc32Hex, actual: written.crc32Hex)
        }
        let replacedBackup = try deliver(temporary: temporary, destination: destination, target: target, undoFolder: undoFolder, relative: record.destination)
        return CopyOutcome(crc32: written.crc32Hex, sha1: written.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    /// Le fichier vérifié prend sa place ; l'ancien occupant part dans « _annulé » (jamais effacé).
    private static func deliver(temporary: URL, destination: URL, target: URL, undoFolder: String, relative: String) throws -> String? {
        var replacedBackup: String?
        if FileManager.default.fileExists(atPath: destination.path) {
            let backup = target.appendingPathComponent(undoFolder + "/remplacés/" + relative)
            try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: destination, to: backup)
            replacedBackup = undoFolder + "/remplacés/" + relative
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        return replacedBackup
    }

    // MARK: Compression .zip (TorrentZip) et .7z

    private static func compressArchive(kind: ContainerKind, record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, target: URL, undoFolder: String, environment: ConsolidationEnvironment) throws -> CopyOutcome {
        let members = item.members
        // Source déjà au format TorrentZip avec exactement les bons noms : copie directe.
        if kind == .zip, members.count > 0, Set(members.map(\.sourcePath)).count == 1, members.allSatisfy({ $0.container == .zip }),
           let path = members.first?.sourcePath, TorrentZipWriter.isTorrentZipped(URL(fileURLWithPath: path)),
           let zip = try? ZipArchive(url: URL(fileURLWithPath: path)),
           zip.fileEntries.map(\.name).sorted() == members.map(\.name).sorted(),
           zip.fileEntries.allSatisfy({ entry in members.contains { $0.name == entry.name && ($0.entryName == entry.name) } }) {
            var passthrough = record
            passthrough.sourcePath = path
            return try copyFile(record: passthrough, item: nil, destination: destination, temporary: temporary, target: target, undoFolder: undoFolder, environment: environment)
        }

        // Entrées des .7z / .rar extraites dans un dossier temporaire à nous (lecture séquentielle seulement).
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("GestionnaireROMS-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var inputs: [ArchiveMemberInput] = []
        for member in members {
            let source = URL(fileURLWithPath: member.sourcePath)
            guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
            switch (member.entryName, member.container) {
            case (nil, _):
                inputs.append(ArchiveMemberInput(name: member.name, size: member.size) { consumer in
                    try readFile(source, consumer: consumer)
                })
            case (let entryName?, .zip):
                let zip = try ZipArchive(url: source)
                guard let entry = zip.entries.first(where: { $0.name == entryName }) else { throw CopyFailure.entryMissing(entryName) }
                inputs.append(ArchiveMemberInput(name: member.name, size: entry.uncompressedSize) { consumer in
                    try zip.read(entry, consumer: consumer)
                })
            case (let entryName?, _):
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let extracted = scratch.appendingPathComponent(UUID().uuidString)
                var found = false
                let reader = try ArchiveReaders.reader(for: source, kind: member.container)
                try reader.enumerate { entry, read in
                    guard entry.name == entryName, !found else { return }
                    found = true
                    FileManager.default.createFile(atPath: extracted.path, contents: nil)
                    let handle = try FileHandle(forWritingTo: extracted)
                    defer { try? handle.close() }
                    try read { buffer in try handle.write(contentsOf: Data(buffer)) }
                }
                guard found else { throw CopyFailure.entryMissing(entryName) }
                let size = (try? FileManager.default.attributesOfItem(atPath: extracted.path)[.size] as? NSNumber)?.int64Value ?? member.size
                inputs.append(ArchiveMemberInput(name: member.name, size: size) { consumer in
                    try readFile(extracted, consumer: consumer)
                })
            }
        }
        let digests = kind == .zip ? try TorrentZipWriter.write(members: inputs, to: temporary) : try SevenZipWriter.write(members: inputs, to: temporary)
        environment.afterCopy?(temporary)

        // Vérification (NF-02) : chaque entrée relue et comparée au contenu source (et au rapport quand il le connaît).
        do {
            let reader = try ArchiveReaders.reader(for: temporary, kind: kind)
            var seen: [String] = []
            try reader.enumerate { entry, read in
                var hasher = RomHasher(level: .full)
                try read { hasher.update($0) }
                let actual = hasher.finalize().hashes
                seen.append(entry.name)
                guard let digest = digests.first(where: { $0.name == entry.name }), digest.hashes == actual else {
                    throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.content %@", entry.name))
                }
                if let member = members.first(where: { $0.name == entry.name }) {
                    if let crc = member.crc32, crc != actual.crc32Hex { throw CopyFailure.verification(expected: crc, actual: actual.crc32Hex) }
                    if let sha1 = member.sha1, let actualSHA1 = actual.sha1, sha1 != actualSHA1 { throw CopyFailure.verification(expected: sha1, actual: actualSHA1) }
                }
            }
            guard seen.sorted() == members.map(\.name).sorted() else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.entries %@", seen)) }
            if kind == .zip, !TorrentZipWriter.isTorrentZipped(temporary) { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.torrentZip")) }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        let archiveHashes = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let replacedBackup = try deliver(temporary: temporary, destination: destination, target: target, undoFolder: undoFolder, relative: record.destination)
        return CopyOutcome(crc32: archiveHashes.crc32Hex, sha1: archiveHashes.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    // MARK: Conversion .cue/.bin et .iso → .chd (F-27)

    private static func convertToChd(record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, target: URL, undoFolder: String, environment: ConsolidationEnvironment) throws -> CopyOutcome {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("GestionnaireROMS-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        // Fichiers sources sur le disque ; les entrées d'archives sont d'abord extraites (temporaires à nous).
        var files: [(name: String, url: URL, member: PlannedMember)] = []
        for member in item.members {
            let source = URL(fileURLWithPath: member.sourcePath)
            guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
            if let entryName = member.entryName {
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let extracted = scratch.appendingPathComponent((entryName as NSString).lastPathComponent)
                var found = false
                let reader = try ArchiveReaders.reader(for: source, kind: member.container)
                try reader.enumerate { entry, read in
                    guard entry.name == entryName, !found else { return }
                    found = true
                    FileManager.default.createFile(atPath: extracted.path, contents: nil)
                    let handle = try FileHandle(forWritingTo: extracted)
                    defer { try? handle.close() }
                    try read { buffer in try handle.write(contentsOf: Data(buffer)) }
                }
                guard found else { throw CopyFailure.entryMissing(entryName) }
                files.append(((entryName as NSString).lastPathComponent, extracted, member))
            } else {
                files.append((source.lastPathComponent, source, member))
            }
        }
        func resolve(_ name: String) -> URL? {
            let wanted = (name as NSString).lastPathComponent.lowercased()
            return files.first { $0.name.lowercased() == wanted }?.url
                ?? files.first { ($0.member.name as NSString).lastPathComponent.lowercased() == wanted }?.url
        }

        let tracks: [ChdInputTrack]
        if let cue = files.first(where: { $0.name.lowercased().hasSuffix(".cue") }) {
            let data = try Data(contentsOf: cue.url)
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            tracks = try CueSheet.parse(text).layout(resolve: resolve)
        } else if let iso = files.first(where: { $0.name.lowercased().hasSuffix(".iso") }) {
            guard let size = (try? FileManager.default.attributesOfItem(atPath: iso.url.path)[.size] as? NSNumber)?.int64Value, size > 0, size % 2048 == 0 else {
                throw ChdWriteError.badFileSize(iso.name)
            }
            tracks = [ChdInputTrack(number: 1, type: "MODE1", sectorSize: 2048, fileURL: iso.url, byteOffset: 0, frames: Int(size / 2048), pregap: 0, pregapInFile: false)]
        } else {
            throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noCue"))
        }
        let digests = try ChdWriter.write(tracks: tracks, to: temporary)
        environment.afterCopy?(temporary)

        // Vérification (NF-02, F-27) : le .chd est relu par notre lecteur ; intégrité et empreinte de chaque piste.
        do {
            let scan = try ChdTrackExtractor.scan(url: temporary, level: .full)
            guard scan.rawSHA1Matches == true else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.dataSHA1")) }
            guard scan.tracks.count == tracks.count else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.trackCount")) }
            for (index, track) in tracks.enumerated() {
                let read = scan.tracks[index]
                let actual = track.isAudio ? read.swappedHashes : read.hashes
                guard let actual, actual == digests[index] else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.track %@", track.number)) }
                // Fichier d'une seule piste (Redump) : le rapport connaît son empreinte.
                let sharing = tracks.filter { $0.fileURL == track.fileURL }.count
                if sharing == 1, let file = files.first(where: { $0.url == track.fileURL }), let crc = file.member.crc32, crc != actual.crc32Hex {
                    throw CopyFailure.verification(expected: crc, actual: actual.crc32Hex)
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        let fileHashes = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let replacedBackup = try deliver(temporary: temporary, destination: destination, target: target, undoFolder: undoFolder, relative: record.destination)
        return CopyOutcome(crc32: fileHashes.crc32Hex, sha1: fileHashes.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    private static func readFile(_ url: URL, consumer: (UnsafeRawBufferPointer) throws -> Void) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty {
            try data.withUnsafeBytes { try consumer($0) }
        }
    }

    // MARK: Copie d'un fichier

    private static func copyFile(record: ConsolidationRecord, item: PlannedItem?, destination: URL, temporary: URL, target: URL, undoFolder: String, environment: ConsolidationEnvironment) throws -> CopyOutcome {
        let source = URL(fileURLWithPath: record.sourcePath)
        guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(record.sourcePath) }
        let cloned = clonefile(source.path, temporary.path, 0) == 0
        if !cloned {
            let status = copyfile(source.path, temporary.path, nil, copyfile_flags_t(COPYFILE_ALL))
            if status != 0 {
                let message = String(cString: strerror(errno))
                try? FileManager.default.removeItem(at: temporary)
                throw CopyFailure.copy(message)
            }
        }
        environment.afterCopy?(temporary)

        // Vérification (NF-02) : empreinte attendue du rapport, sinon celle de la source relue maintenant.
        let expectedCRC: String
        let expectedSHA1: String?
        if let item, let crc = item.expectedCRC32 {
            expectedCRC = crc
            expectedSHA1 = item.expectedSHA1
        } else {
            let sourceHashes = try SourceScanner.hashFile(at: source, level: .full).hashes
            expectedCRC = sourceHashes.crc32Hex
            expectedSHA1 = sourceHashes.sha1
        }
        let written = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let matches = written.crc32Hex == expectedCRC && (expectedSHA1 == nil || written.sha1 == expectedSHA1)
        guard matches else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: expectedCRC, actual: written.crc32Hex)
        }

        let replacedBackup = try deliver(temporary: temporary, destination: destination, target: target, undoFolder: undoFolder, relative: record.destination)
        return CopyOutcome(crc32: written.crc32Hex, sha1: written.sha1, cloned: cloned, replacedBackup: replacedBackup)
    }

    /// Annulation (F-31) : les fichiers écrits par l'opération sont déplacés dans « _annulé/<opération>/ » ;
    /// les fichiers qu'elle avait remplacés reprennent leur place. Rien n'est effacé.
    public static func undo(manifest initial: ConsolidationManifest, save: (ConsolidationManifest) -> Void) throws -> ConsolidationManifest {
        var manifest = initial
        let target = URL(fileURLWithPath: manifest.targetPath, isDirectory: true)
        for index in manifest.records.indices where manifest.records[index].state == .done {
            let record = manifest.records[index]
            let destination = target.appendingPathComponent(record.destination)
            if FileManager.default.fileExists(atPath: destination.path) {
                let parked = target.appendingPathComponent(manifest.undoFolder + "/" + record.destination)
                try FileManager.default.createDirectory(at: parked.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: destination, to: parked)
            }
            if let backup = record.replacedBackup {
                let backupURL = target.appendingPathComponent(backup)
                if FileManager.default.fileExists(atPath: backupURL.path), !FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.moveItem(at: backupURL, to: destination)
                    manifest.records[index].replacedBackup = nil
                }
            }
        }
        manifest.undoneAt = Date()
        save(manifest)
        return manifest
    }
}
