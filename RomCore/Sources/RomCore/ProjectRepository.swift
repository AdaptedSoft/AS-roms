import Foundation

/// Erreurs du stockage des projets.
public enum ProjectRepositoryError: Error, Equatable {
    case notFound(UUID)
    case unsupportedSchema(Int)
}

/// Stockage des projets : un fichier JSON par projet dans le dossier de l'application.
/// Les écritures sont atomiques ; aucun fichier utilisateur n'est jamais touché.
public struct ProjectRepository: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json", isDirectory: false)
    }

    /// Charge tous les projets lisibles, du plus récemment modifié au plus ancien.
    /// Les fichiers illisibles sont ignorés et listés dans `skipped`.
    public func loadAll() throws -> (projects: [Project], skipped: [URL]) {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension.lowercased() == "json" }

        var projects: [Project] = []
        var skipped: [URL] = []
        for file in files {
            if let project = try? load(from: file) {
                projects.append(project)
            } else {
                skipped.append(file)
            }
        }
        projects.sort { $0.updatedAt > $1.updatedAt }
        return (projects, skipped)
    }

    public func load(id: UUID) throws -> Project {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ProjectRepositoryError.notFound(id)
        }
        return try load(from: url)
    }

    private func load(from url: URL) throws -> Project {
        let data = try Data(contentsOf: url)
        let project = try JSONCoding.decoder.decode(Project.self, from: data)
        guard project.schemaVersion <= Project.currentSchemaVersion else {
            throw ProjectRepositoryError.unsupportedSchema(project.schemaVersion)
        }
        return project
    }

    /// Efface la fiche d'un projet (fichier propre à l'application). Aucun fichier utilisateur n'est touché.
    public func delete(id: UUID) throws {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { throw ProjectRepositoryError.notFound(id) }
        try FileManager.default.removeItem(at: url)
    }

    /// Enregistre le projet en mettant à jour sa date de modification, et renvoie la version écrite.
    @discardableResult
    public func save(_ project: Project, at date: Date = Date()) throws -> Project {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var saved = project
        saved.updatedAt = date
        saved.schemaVersion = Project.currentSchemaVersion
        let data = try JSONCoding.encoder.encode(saved)
        try data.write(to: fileURL(for: saved.id), options: [.atomic])
        return saved
    }
}

/// Encodeur et décodeur communs : dates ISO 8601, clés triées (sortie stable, NF-16).
enum JSONCoding {
    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static var lineEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
