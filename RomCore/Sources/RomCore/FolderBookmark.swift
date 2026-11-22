import Foundation

/// Signets sécurisés du bac à sable macOS : conservent l'accès à un dossier choisi par
/// l'utilisateur d'une session à l'autre (NF-12).
public enum FolderBookmark {
    public struct Resolved: Sendable {
        public let url: URL
        /// Le signet doit être recréé (dossier déplacé, par exemple).
        public let isStale: Bool
    }

    public static func make(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    public static func resolve(_ data: Data) throws -> Resolved {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        return Resolved(url: url, isStale: isStale)
    }

    /// Ouvre l'accès au dossier, exécute `body`, puis referme l'accès.
    public static func withAccess<T>(to url: URL, _ body: (URL) throws -> T) throws -> T {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        return try body(url)
    }

    /// Vérifie que le dossier est lisible (sans rien écrire).
    public static func isReadable(_ url: URL) -> Bool {
        (try? withAccess(to: url) { url in
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            return exists && isDirectory.boolValue && FileManager.default.isReadableFile(atPath: url.path)
        }) ?? false
    }
}
