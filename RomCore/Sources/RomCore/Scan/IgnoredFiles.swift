import Foundation

/// Fichiers qui ne sont jamais des roms et que l'analyse ignore : images, vidéos, manuels,
/// textes et fichiers de configuration déposés par les frontends à côté des roms.
/// Décision du 5 novembre 2026 (validée par l'utilisateur) ; les images restent disponibles
/// pour le lot 6. Les formats audio pouvant servir de pistes CD (.wav, .ogg, .flac) ne sont
/// pas ignorés, ni les .xml et .dat.
public enum IgnoredFiles {
    public static let extensions: Set<String> = [
        // Images
        "png", "jpg", "jpeg", "gif", "bmp", "webp", "tif", "tiff", "svg", "ico", "heic",
        // Vidéos et musique de présentation
        "mp4", "m4v", "mkv", "avi", "mov", "webm", "mpg", "mpeg", "wmv", "flv", "mp3",
        // Manuels et textes
        "pdf", "txt", "nfo", "md", "rtf", "doc", "docx", "html", "htm", "diz",
        // Configuration et bases des frontends
        "ini", "cfg", "json", "plist", "lpl", "db", "sqlite", "log", "url", "lnk",
        // Téléchargements inachevés
        "tmp", "part", "crdownload",
    ]

    /// Téléchargement inachevé ou fichier de travail (« image.png.tmp », « .DS_Store »).
    public static func isTemporary(name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return name.hasPrefix(".") || ["tmp", "part", "crdownload", "download"].contains(ext)
    }

    /// Vrai si le nom de fichier (ou d'entrée d'archive) porte une extension ignorée.
    public static func isIgnored(name: String) -> Bool {
        extensions.contains((name as NSString).pathExtension.lowercased())
    }
}
