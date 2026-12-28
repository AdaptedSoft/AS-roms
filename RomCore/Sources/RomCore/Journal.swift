import Foundation

/// Action journalisée (F-09). La valeur brute sert de clé de traduction dans l'interface.
public enum LogAction: String, Codable, Sendable, CaseIterable {
    case appLaunched
    case projectCreated
    case projectOpened
    case projectSaved
    case projectRenamed
    case projectDeleted
    case projectExported
    case projectImported
    case stepChanged
    case sourceAdded
    case sourceRemoved
    case biosFolderAdded
    case biosFolderRemoved
    case mediaFolderAdded
    case mediaFolderRemoved
    case imagesDownloaded
    case sourceAccessRestored
    case sourceAccessLost
    case languageChanged
    case scanStarted
    case scanFinished
    case scanCancelled
    case datImported
    case datRemoved
    case datSelected
    /// Liste de jeux arcade importée ou appliquée (F-20).
    case gameListApplied
    case analysisCompleted
    case reportExported
    case outputTargetChosen
    case outputSimulated
    case consolidationStarted
    case consolidationResumed
    case consolidationFinished
    case consolidationCancelled
    case consolidationUndone
    /// Recherche de mise à jour lancée par l'utilisateur (F-36).
    case updateChecked
    case error
}

/// Une ligne du journal : date, action, détails et fichiers concernés.
public struct LogEntry: Codable, Identifiable, Sendable, Equatable {
    public var id: UUID
    public var date: Date
    public var action: LogAction
    /// Texte libre non traduit (nom de projet, message d'erreur…).
    public var details: String
    /// Chemins des fichiers ou dossiers concernés.
    public var files: [String]
    public var projectID: UUID?

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        action: LogAction,
        details: String = "",
        files: [String] = [],
        projectID: UUID? = nil
    ) {
        self.id = id
        self.date = date
        self.action = action
        self.details = details
        self.files = files
        self.projectID = projectID
    }
}

/// Journal des opérations, stocké en « JSON Lines » (une ligne par entrée) dans le dossier
/// de l'application. Les entrées ne sont jamais modifiées ni supprimées par l'application.
public struct LogStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func append(_ entry: LogEntry) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var line = try JSONCoding.lineEncoder.encode(entry)
        line.append(0x0A)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } else {
            try line.write(to: fileURL, options: [.atomic])
        }
    }

    /// Archive des entrées anciennes, à côté du journal.
    public var archiveURL: URL {
        fileURL.deletingPathExtension().appendingPathExtension("ancien." + fileURL.pathExtension)
    }

    /// Journal devenu gros : les entrées les plus anciennes passent dans l'archive, rien n'est perdu.
    /// L'archive est écrite d'abord : une coupure entre les deux laisse au pire des lignes en double.
    @discardableResult
    public func archiveOldEntries(above limit: Int = 5_000_000, keeping: Int = 5_000) throws -> Bool {
        let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > limit else { return false }
        let lines = try Data(contentsOf: fileURL).split(separator: 0x0A)
        guard lines.count > keeping else { return false }
        func joined(_ part: ArraySlice<Data>) -> Data { part.reduce(into: Data()) { $0.append($1); $0.append(0x0A) } }
        if !FileManager.default.fileExists(atPath: archiveURL.path) { try Data().write(to: archiveURL) }
        let handle = try FileHandle(forWritingTo: archiveURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: joined(lines.dropLast(keeping)))
        try handle.synchronize()
        try joined(lines.suffix(keeping)).write(to: fileURL, options: [.atomic])
        return true
    }

    /// Toutes les entrées, de la plus ancienne à la plus récente. Les lignes illisibles sont ignorées.
    public func readAll() throws -> [LogEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONCoding.decoder
        return data.split(separator: 0x0A).compactMap { line in
            try? decoder.decode(LogEntry.self, from: line)
        }
    }

    /// Filtre par action et par texte (détails et fichiers), sans tenir compte de la casse.
    public static func filter(_ entries: [LogEntry], action: LogAction? = nil, text: String = "") -> [LogEntry] {
        let needle = text.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            if let action, entry.action != action { return false }
            if needle.isEmpty { return true }
            if entry.details.localizedCaseInsensitiveContains(needle) { return true }
            return entry.files.contains { $0.localizedCaseInsensitiveContains(needle) }
        }
    }
}
