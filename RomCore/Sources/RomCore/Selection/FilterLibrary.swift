import Foundation

/// Filtre enregistré (F-23) : un jeu de réglages de sélection réutilisable d'un projet à l'autre.
/// Les exceptions par nom (« toujours garder / exclure ») restent propres à chaque projet.
public struct SavedFilter: Codable, Identifiable, Sendable, Equatable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var settings: SelectionSettings

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), settings: SelectionSettings) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.settings = settings.portable
    }
}

extension SelectionSettings {
    /// Réglages sans les exceptions par nom : ce qu'un filtre enregistré conserve.
    public var portable: SelectionSettings {
        var copy = self
        copy.oneGame.alwaysKeep = []
        copy.oneGame.alwaysExclude = []
        return copy
    }

    /// Applique un filtre enregistré en gardant les exceptions du projet.
    public func applying(_ filter: SavedFilter) -> SelectionSettings {
        var result = filter.settings.portable
        result.oneGame.alwaysKeep = oneGame.alwaysKeep
        result.oneGame.alwaysExclude = oneGame.alwaysExclude
        return result
    }
}

/// Stockage des filtres enregistrés : un fichier JSON dans le dossier de l'application.
public struct FilterLibrary: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Filtres triés par nom ; fichier absent ou illisible = aucun filtre.
    public func load() -> [SavedFilter] {
        guard let data = try? Data(contentsOf: fileURL),
              let filters = try? JSONCoding.decoder.decode([SavedFilter].self, from: data) else { return [] }
        return filters.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func save(_ filters: [SavedFilter]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONCoding.encoder.encode(filters.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        try data.write(to: fileURL, options: .atomic)
    }
}
