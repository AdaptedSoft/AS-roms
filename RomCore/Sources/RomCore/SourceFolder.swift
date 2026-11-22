import Foundation

/// Un répertoire source choisi par l'utilisateur (NF-01 : lecture seule, jamais modifié).
public struct SourceFolder: Codable, Identifiable, Sendable, Equatable, Hashable {
    public var id: UUID
    /// Chemin tel qu'affiché à l'utilisateur.
    public var path: String
    /// Signet sécurisé du bac à sable permettant de retrouver l'accès au redémarrage (NF-12).
    public var bookmark: Data?
    public var addedAt: Date

    public init(id: UUID = UUID(), path: String, bookmark: Data? = nil, addedAt: Date = Date()) {
        self.id = id
        self.path = path
        self.bookmark = bookmark
        self.addedAt = addedAt
    }

    public var url: URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Nom du dossier, pour l'affichage.
    public var displayName: String {
        url.lastPathComponent
    }

    /// Noms d'affichage qui distinguent des dossiers de même nom : le plus court bout de chemin
    /// (en partant de la fin) propre à chacun. « …/ROMS_old/nes » et « …/ROMS 2024/nes »
    /// deviennent « ROMS_old/nes » et « ROMS 2024/nes » ; un dossier au nom unique garde son nom.
    public static func distinctNames(_ folders: [SourceFolder]) -> [UUID: String] {
        let components = folders.map { folder in
            folder.url.standardizedFileURL.pathComponents.filter { $0 != "/" }
        }
        var names: [UUID: String] = [:]
        for (index, folder) in folders.enumerated() {
            let own = components[index]
            var depth = 1
            while depth < own.count {
                let suffix = own.suffix(depth)
                let clash = components.enumerated().contains { other in
                    other.offset != index && other.element.suffix(depth).elementsEqual(suffix)
                }
                if !clash { break }
                depth += 1
            }
            names[folder.id] = own.suffix(depth).joined(separator: "/")
        }
        return names
    }
}
