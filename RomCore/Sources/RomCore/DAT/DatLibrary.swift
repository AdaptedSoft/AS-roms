import Foundation

/// Fiche d'un DAT importé (index de la bibliothèque).
public struct DatRecord: Codable, Identifiable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var name: String
    public var description: String
    public var version: String
    public var date: String
    public var author: String
    public var source: DatSource
    public var gameCount: Int
    public var romCount: Int
    public var hasParentClone: Bool
    public var headerSkipper: String?
    /// Nom du fichier conservé dans la bibliothèque.
    public var fileName: String
    public var originalFileName: String
    public var importedAt: Date

    public init(id: UUID = UUID(), dat: DatFile, fileName: String, originalFileName: String, importedAt: Date) {
        self.id = id
        self.name = dat.header.name
        self.description = dat.header.description
        self.version = dat.header.version
        self.date = dat.header.date
        self.author = dat.header.author
        self.source = dat.source
        self.gameCount = dat.games.count
        self.romCount = dat.romCount
        self.hasParentClone = dat.hasParentClone
        self.headerSkipper = dat.header.headerSkipper
        self.fileName = fileName
        self.originalFileName = originalFileName
        // Arrondi à la seconde : le JSON (ISO 8601) ne conserve pas les fractions.
        self.importedAt = Date(timeIntervalSince1970: importedAt.timeIntervalSince1970.rounded(.down))
    }
}

/// Compléments d'en-tête fournis à l'import : nom quand le fichier n'en a pas (XML MAME 2003-Plus),
/// version et date tirées du dépôt de publication (GitHub).
public struct DatHeaderOverrides: Sendable, Equatable {
    public var name: String?
    public var version: String?
    public var date: String?

    public init(name: String? = nil, version: String? = nil, date: String? = nil) {
        self.name = name
        self.version = version
        self.date = date
    }

    public func apply(to header: inout DatHeader) {
        if let name, header.name.isEmpty { header.name = name }
        if let version { header.version = version }
        if let date { header.date = date }
    }
}

/// Résultat d'un import.
public enum DatImportOutcome: Sendable, Equatable {
    case added(DatRecord)
    case replaced(old: DatRecord, new: DatRecord)
}

/// Situation d'un DAT candidat par rapport à la bibliothèque.
public enum DatCandidateStatus: Sendable, Equatable {
    case new
    case sameVersion(DatRecord)
    case newer(than: DatRecord)
    case older(than: DatRecord)
}

/// Un DAT trouvé dans un pack (.zip ou .7z), avec son en-tête s'il a pu être lu.
public struct DatPackEntry: Identifiable, Sendable, Equatable {
    public var entryName: String
    public var size: Int64
    public var header: DatHeader?
    public var error: String?

    public var id: String { entryName }
}

public enum DatLibraryError: Error, Equatable, LocalizedError {
    case recordNotFound
    case entryNotFound(String)
    /// L'exemplaire de la bibliothèque est plus récent : remplacement à confirmer (I14).
    case olderVersion(name: String, existing: String, candidate: String)

    public var errorDescription: String? {
        switch self {
        case .recordNotFound: CoreText.text("error.datLibrary.recordNotFound")
        case .entryNotFound(let name): CoreText.text("error.datLibrary.entryNotFound %@", name)
        case .olderVersion(let name, let existing, let candidate): CoreText.text("error.datLibrary.older %@ %@ %@", name, existing, candidate)
        }
    }
}

/// Bibliothèque des DAT importés : copie de chaque fichier et index JSON dans le dossier de l'application.
public struct DatLibrary: Sendable {
    public let directory: URL

    private struct Index: Codable {
        var schemaVersion = 1
        var records: [DatRecord]
    }

    public init(directory: URL) {
        self.directory = directory
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    public func fileURL(for record: DatRecord) -> URL {
        directory.appendingPathComponent(record.fileName)
    }

    // MARK: - Index

    /// Copie de l'index précédent, relue si l'index est illisible.
    private var previousIndexURL: URL { directory.appendingPathComponent("index.precedent.json") }

    private func readIndex(at url: URL) -> Index? {
        (try? Data(contentsOf: url)).flatMap { try? JSONCoding.decoder.decode(Index.self, from: $0) }
    }

    /// L'index existe mais ne se lit pas : la liste vient alors de sa copie.
    public var isIndexDamaged: Bool {
        FileManager.default.fileExists(atPath: indexURL.path) && readIndex(at: indexURL) == nil
    }

    public func records() -> [DatRecord] {
        guard let index = readIndex(at: indexURL) ?? readIndex(at: previousIndexURL) else { return [] }
        return index.records.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func save(_ records: [DatRecord]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONCoding.encoder.encode(Index(records: records))
        if let current = try? Data(contentsOf: indexURL) {
            if readIndex(at: indexURL) != nil {
                try current.write(to: previousIndexURL, options: [.atomic])
            } else {
                // Index abîmé : mis de côté, jamais écrasé.
                try current.write(to: directory.appendingPathComponent("index.illisible.json"), options: [.atomic])
            }
        }
        try data.write(to: indexURL, options: [.atomic])
    }

    /// Situation d'un DAT candidat : nouveau, déjà présent, plus récent ou plus ancien que l'exemplaire importé.
    public func status(of header: DatHeader, in records: [DatRecord]? = nil) -> DatCandidateStatus {
        let records = records ?? self.records()
        guard let existing = records.first(where: { $0.name == header.name }) else { return .new }
        switch DatVersion.compare(header.version, existing.version) {
        case .orderedSame: return .sameVersion(existing)
        case .orderedDescending: return .newer(than: existing)
        case .orderedAscending: return .older(than: existing)
        }
    }

    // MARK: - Import

    /// Nom donné à un DAT sans en-tête, d'après son nom de fichier (« mame2003-plus.xml » → « MAME 2003-Plus »).
    public static func fallbackName(forFileName fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let lower = base.lowercased()
        if lower.contains("2003") && lower.contains("plus") { return "MAME 2003-Plus" }
        if lower == "mame" || lower.hasPrefix("mame0") || lower.hasPrefix("mame ") || lower.hasPrefix("listxml") { return "MAME" }
        return base
    }

    /// Importe un DAT depuis ses données. Un DAT de même nom déjà présent est remplacé ; s'il est plus récent
    /// et que `allowOlder` est faux, l'import est refusé (`olderVersion`).
    @discardableResult
    public func importDat(data: Data, originalFileName: String, now: Date = Date(), overrides: DatHeaderOverrides? = nil, allowOlder: Bool = true) throws -> DatImportOutcome {
        var dat = try DatParser.parse(data)
        overrides?.apply(to: &dat.header)
        if dat.header.name.isEmpty {
            dat.header.name = Self.fallbackName(forFileName: originalFileName)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var records = self.records()
        let existing = records.first { $0.name == dat.header.name }
        if let existing, !allowOlder, DatVersion.compare(dat.header.version, existing.version) == .orderedAscending {
            throw DatLibraryError.olderVersion(name: existing.name, existing: existing.version, candidate: dat.header.version)
        }
        let id = existing?.id ?? UUID()
        let fileName = "\(id.uuidString).dat"
        try data.write(to: directory.appendingPathComponent(fileName), options: [.atomic])
        let record = DatRecord(id: id, dat: dat, fileName: fileName, originalFileName: originalFileName, importedAt: now)
        records.removeAll { $0.id == id }
        records.append(record)
        try save(records)
        if let existing {
            return .replaced(old: existing, new: record)
        }
        return .added(record)
    }

    public func importDat(from url: URL, now: Date = Date(), allowOlder: Bool = true) throws -> DatImportOutcome {
        let data = try Data(contentsOf: url)
        return try importDat(data: data, originalFileName: url.lastPathComponent, now: now, allowOlder: allowOlder)
    }

    /// Retire un DAT de la bibliothèque (copie interne à l'application, pas un fichier utilisateur).
    public func remove(_ record: DatRecord) throws {
        var records = self.records()
        guard records.contains(where: { $0.id == record.id }) else { throw DatLibraryError.recordNotFound }
        records.removeAll { $0.id == record.id }
        try save(records)
        try? FileManager.default.removeItem(at: fileURL(for: record))
    }

    /// Charge le DAT complet d'une fiche. Les champs d'en-tête absents du fichier (XML sans
    /// en-tête, version tirée du dépôt) sont repris de la fiche.
    public func load(_ record: DatRecord) throws -> DatFile {
        var dat = try DatParser.parse(contentsOf: fileURL(for: record))
        if dat.header.name.isEmpty { dat.header.name = record.name }
        if dat.header.version != record.version { dat.header.version = record.version }
        if dat.header.date.isEmpty { dat.header.date = record.date }
        if dat.header.description.isEmpty { dat.header.description = record.description }
        return dat
    }

    // MARK: - Packs

    public static let datExtensions: Set<String> = ["dat", "xml"]
    private static let inspectionPrefix = 64 * 1024

    private struct StopReading: Error {}

    /// Inventaire d'un pack : chaque .dat/.xml avec son en-tête (lu sur les premiers Ko seulement).
    public static func listPack(at url: URL) throws -> [DatPackEntry] {
        let kind = ContainerKind(fileExtension: url.pathExtension)
        let reader = try ArchiveReaders.reader(for: url, kind: kind)
        var entries: [DatPackEntry] = []
        try reader.enumerate { entry, read in
            let ext = (entry.name as NSString).pathExtension.lowercased()
            guard datExtensions.contains(ext) else { return }
            var prefix = Data()
            do {
                try read { buffer in
                    prefix.append(contentsOf: buffer)
                    if prefix.count >= inspectionPrefix { throw StopReading() }
                }
            } catch is StopReading {
                // Lecture volontairement interrompue.
            }
            var packEntry = DatPackEntry(entryName: entry.name, size: entry.size)
            do {
                packEntry.header = try DatParser.parseHeader(prefix).header
            } catch {
                packEntry.error = error.localizedDescription
            }
            entries.append(packEntry)
        }
        return entries.sorted { $0.entryName.localizedCaseInsensitiveCompare($1.entryName) == .orderedAscending }
    }

    /// Importe les entrées choisies d'un pack. `progress` reçoit le nom de chaque entrée traitée.
    public func importFromPack(at url: URL, entryNames: Set<String>, now: Date = Date(), progress: (String) -> Void = { _ in }) throws -> [String: Result<DatImportOutcome, Error>] {
        let kind = ContainerKind(fileExtension: url.pathExtension)
        let reader = try ArchiveReaders.reader(for: url, kind: kind)
        var results: [String: Result<DatImportOutcome, Error>] = [:]
        try reader.enumerate { entry, read in
            guard entryNames.contains(entry.name) else { return }
            progress(entry.name)
            do {
                var data = Data()
                try read { data.append(contentsOf: $0) }
                let fileName = (entry.name as NSString).lastPathComponent
                results[entry.name] = .success(try importDat(data: data, originalFileName: fileName, now: now))
            } catch {
                results[entry.name] = .failure(error)
            }
        }
        for name in entryNames where results[name] == nil {
            results[name] = .failure(DatLibraryError.entryNotFound(name))
        }
        return results
    }
}
