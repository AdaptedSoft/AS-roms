import Foundation

/// DAT désigné sans être joint (F-37) : source, nom, version et empreinte du fichier.
public struct DatReference: Codable, Sendable, Equatable {
    public var source: DatSource
    public var name: String
    public var version: String
    public var sha1: String?

    public init(source: DatSource, name: String, version: String, sha1: String?) {
        self.source = source
        self.name = name
        self.version = version
        self.sha1 = sha1
    }
}

public enum ProjectExportError: Error, Equatable, LocalizedError {
    case notAnExport
    case newerVersion
    case damaged

    public var errorDescription: String? {
        switch self {
        case .notAnExport: CoreText.text("error.projectExport.notAnExport")
        case .newerVersion: CoreText.text("error.projectExport.newer")
        case .damaged: CoreText.text("error.projectExport.damaged")
        }
    }
}

/// Projet dans un fichier (F-37) : ce qui le définit, sans rom, rapport, journal, autorisation d'accès ni identifiant.
public struct ProjectExport: Codable, Sendable, Equatable {
    public static let formatName = "gestionnaire-roms.projet"
    public static let currentVersion = 1
    /// Un export pèse quelques Ko ; au-delà, le fichier n'est pas lu.
    static let maximumSize = 20_000_000

    public struct Folders: Codable, Sendable, Equatable {
        public var sources: [String]
        public var bios: [String]
        public var media: [String]
    }

    public var format: String
    public var formatVersion: Int
    public var name: String
    public var group: String?
    public var dat: DatReference?
    public var selection: SelectionSettings
    /// Réglages de sortie, sans le dossier cible : il se choisit sur chaque Mac.
    public var output: OutputSettings
    /// `nil` : exporté « sans l'emplacement des dossiers ».
    public var folders: Folders?

    public init(project: Project, dat: DatReference?, includeFolders: Bool) {
        format = Self.formatName
        formatVersion = Self.currentVersion
        name = project.name
        group = project.group
        self.dat = dat
        selection = project.selection
        output = project.output
        output.targetPath = nil
        output.targetBookmark = nil
        folders = includeFolders ? Folders(sources: project.sources.map(\.path), bios: project.biosFolders.map(\.path), media: project.mediaFolders.map(\.path)) : nil
    }

    public func encoded() throws -> Data {
        try JSONCoding.encoder.encode(self)
    }

    private struct Header: Decodable {
        let format: String
        let formatVersion: Int
    }

    public static func decode(_ data: Data) throws -> ProjectExport {
        guard data.count <= maximumSize, let header = try? JSONCoding.decoder.decode(Header.self, from: data) else {
            // Coupé en route, le fichier porte encore la marque d'un export.
            throw data.count <= maximumSize && data.range(of: Data(formatName.utf8)) != nil ? ProjectExportError.damaged : .notAnExport
        }
        guard header.format == formatName else { throw ProjectExportError.notAnExport }
        guard header.formatVersion <= currentVersion else { throw ProjectExportError.newerVersion }
        guard header.formatVersion >= 1, var export = try? JSONCoding.decoder.decode(ProjectExport.self, from: data),
              !export.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ProjectExportError.damaged }
        // Un fichier modifié à la main ne peut pas imposer de dossier cible.
        export.output.targetPath = nil
        export.output.targetBookmark = nil
        return export
    }

    public static func read(from url: URL) throws -> ProjectExport {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= maximumSize else { throw ProjectExportError.notAnExport }
        return try decode(Data(contentsOf: url))
    }

    /// Nouveau projet, au nom distinct des projets existants ; ses dossiers sont à désigner de nouveau.
    public func makeProject(existingNames: [String]) -> Project {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = Set(existingNames.map { $0.lowercased() })
        var distinct = base
        var number = 2
        while taken.contains(distinct.lowercased()) {
            distinct = "\(base) \(number)"
            number += 1
        }
        var project = Project(name: distinct)
        project.group = group
        project.selection = selection
        project.output = output
        project.sources = (folders?.sources ?? []).map { SourceFolder(path: $0) }
        project.biosFolders = (folders?.bios ?? []).map { SourceFolder(path: $0) }
        project.mediaFolders = (folders?.media ?? []).map { SourceFolder(path: $0) }
        project.expectedDat = dat
        return project
    }
}

extension DatLibrary {
    public func reference(for record: DatRecord) -> DatReference {
        DatReference(source: record.source, name: record.name, version: record.version, sha1: sha1(of: record))
    }

    /// DAT de la bibliothèque dont le fichier est identique à celui désigné.
    public func record(matching reference: DatReference) -> DatRecord? {
        guard let expected = reference.sha1 else { return nil }
        return records().first { $0.name == reference.name && sha1(of: $0) == expected }
    }

    private func sha1(of record: DatRecord) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL(for: record)) else { return nil }
        defer { try? handle.close() }
        var hasher = StreamingHasher(level: .full)
        while let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty { hasher.update(chunk) }
        return hasher.finalize().sha1
    }
}
