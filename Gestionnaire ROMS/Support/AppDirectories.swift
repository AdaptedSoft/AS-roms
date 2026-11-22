import Foundation

/// Dossier de l'application (bac à sable) : projets et journal. Aucune donnée utilisateur n'y est copiée.
struct AppDirectories: Sendable {
    let root: URL

    var projectsDirectory: URL { root.appendingPathComponent("Projets", isDirectory: true) }
    var journalFile: URL { root.appendingPathComponent("journal.jsonl", isDirectory: false) }
    var analysesDirectory: URL { root.appendingPathComponent("Analyses", isDirectory: true) }
    var datDirectory: URL { root.appendingPathComponent("DAT", isDirectory: true) }
    var hashCacheFile: URL { root.appendingPathComponent("Cache/hashes.json", isDirectory: false) }
    var filtersFile: URL { root.appendingPathComponent("Filtres/filters.json", isDirectory: false) }
    var consolidationsDirectory: URL { root.appendingPathComponent("Consolidations", isDirectory: true) }
    /// Images téléchargées (lot 6b), par système puis par type.
    var imagesDirectory: URL { root.appendingPathComponent("Images", isDirectory: true) }
    var metadataDirectory: URL { root.appendingPathComponent("Metadonnees", isDirectory: true) }

    static var standard: AppDirectories {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return AppDirectories(root: base.appendingPathComponent("Gestionnaire ROMS", isDirectory: true))
    }
}
