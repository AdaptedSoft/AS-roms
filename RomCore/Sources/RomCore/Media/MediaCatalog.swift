import Foundation

/// Type d'une image ou vidéo de jeu (F-11). Deviné d'après le suffixe du nom (RetroBat, Skraper)
/// ou le dossier qui la contient (ES-DE, Batocera, libretro-thumbnails, Progetto-Snaps).
public enum MediaKind: String, Codable, Sendable, CaseIterable, Hashable {
    case cover
    case screenshot
    case titleScreen
    case marquee
    case box3d
    case mix
    case fanart
    case physicalMedia
    case flyer
    case cabinet
    case video
    case other

    /// Types affichés par défaut dans l'inspecteur.
    public static let defaultShown: Set<MediaKind> = [.cover, .screenshot, .titleScreen, .marquee]

    /// Ordre d'affichage.
    public var rank: Int { MediaKind.allCases.firstIndex(of: self) ?? 0 }

    /// Suffixes de nom de fichier (« Jeu-thumb.png ») : RetroBat / Batocera / Skraper.
    static let suffixes: [String: MediaKind] = [
        "image": .screenshot, "screenshot": .screenshot, "snap": .screenshot,
        "thumb": .cover, "boxart": .cover, "box": .cover, "cover": .cover, "box2d": .cover,
        "title": .titleScreen, "titleshot": .titleScreen, "titlescreen": .titleScreen,
        "marquee": .marquee, "wheel": .marquee, "logo": .marquee,
        "box3d": .box3d, "boxart3d": .box3d,
        "mix": .mix, "miximage": .mix,
        "fanart": .fanart, "background": .fanart,
        "cartridge": .physicalMedia, "disc": .physicalMedia, "media": .physicalMedia, "physicalmedia": .physicalMedia,
        "flyer": .flyer, "cabinet": .cabinet,
        "video": .video,
    ]

    /// Noms de dossiers : ES-DE / Batocera (`covers`, `screenshots`…), libretro (`Named_Boxarts`…), Progetto-Snaps (`snap`, `titles`…).
    static let folders: [String: MediaKind] = [
        "covers": .cover, "boxart": .cover, "boxarts": .cover, "named_boxarts": .cover, "box2d": .cover, "box2dfront": .cover, "thumbnails": .cover, "thumbs": .cover,
        "screenshots": .screenshot, "snap": .screenshot, "snaps": .screenshot, "named_snaps": .screenshot, "screenshot": .screenshot,
        "titlescreens": .titleScreen, "titles": .titleScreen, "named_titles": .titleScreen, "title": .titleScreen,
        "marquees": .marquee, "marquee": .marquee, "wheel": .marquee, "wheels": .marquee, "logos": .marquee,
        "3dboxes": .box3d, "box3d": .box3d,
        "miximages": .mix, "mix": .mix,
        "fanart": .fanart, "fanarts": .fanart, "backgrounds": .fanart,
        "physicalmedia": .physicalMedia, "cartridges": .physicalMedia, "media": .physicalMedia,
        "flyers": .flyer, "flyer": .flyer,
        "cabinets": .cabinet, "cabinet": .cabinet,
        "videos": .video, "video": .video,
    ]

    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "bmp", "tif", "tiff", "heic"]
    public static let videoExtensions: Set<String> = ["mp4", "mkv", "avi", "mov", "webm", "m4v"]

    /// Type d'après le suffixe du nom (après le dernier tiret) ; `nil` s'il n'y en a pas.
    public static func kind(forSuffix base: String) -> (kind: MediaKind, stem: String)? {
        guard let dash = base.lastIndex(of: "-") else { return nil }
        let suffix = base[base.index(after: dash)...].lowercased()
        guard let kind = suffixes[suffix] else { return nil }
        return (kind, String(base[..<dash]))
    }

    public static func kind(forFolder name: String) -> MediaKind? {
        folders[name.lowercased()]
    }
}

/// Une image ou vidéo trouvée dans un dossier d'images, rattachable à un jeu par son nom.
public struct MediaFile: Codable, Identifiable, Sendable, Equatable, Hashable {
    /// Dossier d'images (ou source) d'origine.
    public var folderID: UUID
    /// Fichier sur le disque (l'archive pour une image dans un pack .zip).
    public var path: String
    /// Entrée dans l'archive, `nil` pour un fichier nu.
    public var entryName: String?
    public var kind: MediaKind
    /// Nom du jeu tel que le nom de fichier le donne (sans suffixe de type ni extension).
    public var gameKey: String
    public var size: Int64

    public var id: String { path + (entryName.map { "#" + $0 } ?? "") }
    public var isVideo: Bool { kind == .video || MediaKind.videoExtensions.contains(fileExtension) }
    public var fileExtension: String { ((entryName ?? path) as NSString).pathExtension.lowercased() }
    public var fileName: String { ((entryName ?? path) as NSString).lastPathComponent }

    public init(folderID: UUID, path: String, entryName: String? = nil, kind: MediaKind, gameKey: String, size: Int64) {
        self.folderID = folderID
        self.path = path
        self.entryName = entryName
        self.kind = kind
        self.gameKey = gameKey
        self.size = size
    }

    /// Clé de rattachement : nom en minuscules, espaces et tirets bas confondus, sans espaces superflus.
    public static func normalize(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Décompose un nom de fichier (« Titan (Japan)-thumb.png », « 10yard.png ») en clé de jeu et type,
    /// le dossier parent servant de type quand le nom n'en porte pas.
    static func describe(fileName: String, parentFolder: String?, packKind: MediaKind?) -> (gameKey: String, kind: MediaKind)? {
        let ext = (fileName as NSString).pathExtension.lowercased()
        let isVideo = MediaKind.videoExtensions.contains(ext)
        guard isVideo || MediaKind.imageExtensions.contains(ext) else { return nil }
        let base = (fileName as NSString).deletingPathExtension
        guard !base.isEmpty, !base.hasPrefix(".") else { return nil }
        if let (kind, stem) = MediaKind.kind(forSuffix: base) {
            return (normalize(stem), isVideo && kind != .video ? .video : kind)
        }
        if isVideo { return (normalize(base), .video) }
        if let packKind { return (normalize(base), packKind) }
        if let parentFolder, let kind = MediaKind.kind(forFolder: parentFolder) { return (normalize(base), kind) }
        return (normalize(base), .other)
    }
}

/// Dossier d'images à inventorier.
public struct MediaSource: Sendable {
    public var id: UUID
    public var url: URL

    public init(id: UUID, url: URL) {
        self.id = id
        self.url = url
    }
}

/// Inventaire des images : dossiers parcourus récursivement, packs .zip lus sans extraction (Progetto-Snaps).
/// Aucune écriture (NF-01) ; les .tmp et fichiers cachés sont ignorés.
public enum MediaScanner {
    public static let packExtensions: Set<String> = ["zip"]
    /// Au-delà, l'inventaire d'un dossier s'arrête (protection contre un dossier hors de propos).
    public static let maxFilesPerFolder = 250_000

    public static func scan(_ sources: [MediaSource], isCancelled: () -> Bool = { false }) -> [MediaFile] {
        var result: [MediaFile] = []
        for source in sources {
            result.append(contentsOf: scan(folder: source, isCancelled: isCancelled))
        }
        return result
    }

    static func scan(folder: MediaSource, isCancelled: () -> Bool) -> [MediaFile] {
        var files: [MediaFile] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .fileSizeKey, .nameKey]
        guard let enumerator = FileManager.default.enumerator(at: folder.url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var count = 0
        for case let url as URL in enumerator {
            if isCancelled() || count > maxFilesPerFolder { break }
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            count += 1
            let name = url.lastPathComponent
            let ext = url.pathExtension.lowercased()
            if IgnoredFiles.isTemporary(name: name) { continue }
            let parent = url.deletingLastPathComponent().lastPathComponent
            if packExtensions.contains(ext) {
                files.append(contentsOf: scanPack(at: url, folderID: folder.id))
                continue
            }
            guard let described = MediaFile.describe(fileName: name, parentFolder: parent, packKind: nil) else { continue }
            files.append(MediaFile(folderID: folder.id, path: url.path, kind: described.kind, gameKey: described.gameKey, size: Int64(values.fileSize ?? 0)))
        }
        return files
    }

    /// Pack d'images (Progetto-Snaps : « snap.zip », « titles.zip »…) : le nom du pack donne le type.
    static func scanPack(at url: URL, folderID: UUID) -> [MediaFile] {
        guard let zip = try? ZipArchive(url: url) else { return [] }
        let packKind = MediaKind.kind(forFolder: (url.lastPathComponent as NSString).deletingPathExtension)
        var files: [MediaFile] = []
        for entry in zip.fileEntries {
            let name = (entry.name as NSString).lastPathComponent
            let parent = ((entry.name as NSString).deletingLastPathComponent as NSString).lastPathComponent
            guard let described = MediaFile.describe(fileName: name, parentFolder: parent.isEmpty ? nil : parent, packKind: packKind) else { continue }
            files.append(MediaFile(folderID: folderID, path: url.path, entryName: entry.name, kind: described.kind, gameKey: described.gameKey, size: entry.size))
        }
        return files
    }

    /// Sous-dossiers d'une source de roms qui contiennent ses images (convention RetroBat / Batocera).
    public static let companionFolderNames = ["images", "videos", "media", "downloaded_images", "manuals"]

    public static func companionFolders(of source: URL) -> [URL] {
        companionFolderNames.compactMap { name in
            let url = source.appendingPathComponent(name, isDirectory: true)
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue ? url : nil
        }
    }
}

/// Rattachement des images aux jeux (F-02) : par nom du jeu (DAT, set arcade), ou nom de fichier des roms.
public struct MediaIndex: Sendable, Equatable {
    private var byKey: [String: [MediaFile]]
    public let files: [MediaFile]

    public init(files: [MediaFile]) {
        self.files = files
        var byKey: [String: [MediaFile]] = [:]
        for file in files { byKey[file.gameKey, default: []].append(file) }
        for key in byKey.keys { byKey[key]?.sort { ($0.kind.rank, $0.path, $0.entryName ?? "") < ($1.kind.rank, $1.path, $1.entryName ?? "") } }
        self.byKey = byKey
    }

    public var isEmpty: Bool { files.isEmpty }

    /// Noms sous lesquels un jeu peut être cherché : son nom, celui de ses fichiers (sans extension),
    /// son titre, son parent arcade.
    public static func keys(for entry: GameEntry, roms: [AnalyzedRom]) -> [String] {
        var keys: [String] = [entry.name]
        for rom in roms {
            let container = ((rom.rom.containerPath as NSString).lastPathComponent as NSString).deletingPathExtension
            keys.append(container)
            if let group = rom.rom.groupName { keys.append(group) }
        }
        keys.append(GameFamilies.versionKey(entry.name))
        keys.append(entry.parsed.title)
        var seen = Set<String>()
        return keys.map(MediaFile.normalize).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Images d'un jeu, triées par type puis chemin ; le premier nom qui donne des images l'emporte.
    public func media(for entry: GameEntry, roms: [AnalyzedRom]) -> [MediaFile] {
        for key in Self.keys(for: entry, roms: roms) {
            if let found = byKey[key], !found.isEmpty { return found }
        }
        return []
    }

    public func media(forKey key: String) -> [MediaFile] {
        byKey[MediaFile.normalize(key)] ?? []
    }

    /// Première image d'un type donné.
    public func first(_ kind: MediaKind, in files: [MediaFile]) -> MediaFile? {
        files.first { $0.kind == kind }
    }
}
