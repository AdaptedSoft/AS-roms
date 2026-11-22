import AppKit
import Foundation
import ImageIO
import RomCore
import SwiftUI

/// Inventaire des images d'un projet (lot 6a), en mémoire ; l'accès aux dossiers reste ouvert
/// tant que l'inventaire est en vigueur, pour afficher les vignettes.
@MainActor
@Observable
final class MediaSession {
    let projectID: UUID
    var index = MediaIndex(files: [])
    var isBuilding = false
    /// Dossiers effectivement parcourus (sources « images / videos » et dossiers désignés).
    var scannedFolders: [URL] = []
    /// Empreinte des dossiers utilisés, pour savoir si l'inventaire est à refaire.
    var signature = ""
    var accessedURLs: [URL] = []

    init(projectID: UUID) {
        self.projectID = projectID
    }

    func releaseAccess() {
        for url in accessedURLs { url.stopAccessingSecurityScopedResource() }
        accessedURLs = []
    }
}

/// Taille de la vignette dans la liste des jeux.
enum ThumbnailSize: String, CaseIterable {
    case small, medium, large

    var pixels: CGFloat {
        switch self {
        case .small: 36
        case .medium: 64
        case .large: 100
        }
    }

    var titleKey: LocalizedStringKey { dynamicKey("thumbnailSize.\(rawValue)") }
}

/// Types d'images affichés (F-11), préférence de l'application.
enum MediaPreferences {
    static let shownKindsKey = "shownMediaKinds"
    static let thumbnailKindKey = "thumbnailKind"
    static let thumbnailSizeKey = "thumbnailSize"
    /// Types proposés pour la vignette de la liste.
    static let thumbnailKinds: [MediaKind] = [.screenshot, .cover, .titleScreen, .marquee, .mix, .box3d]

    /// Type montré dans la colonne Vignette ; capture en jeu par défaut (demande du 8 novembre 2026).
    static var thumbnailKind: MediaKind {
        get { UserDefaults.standard.string(forKey: thumbnailKindKey).flatMap(MediaKind.init(rawValue:)) ?? .screenshot }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: thumbnailKindKey) }
    }

    static var thumbnailSize: ThumbnailSize {
        get { UserDefaults.standard.string(forKey: thumbnailSizeKey).flatMap(ThumbnailSize.init(rawValue:)) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: thumbnailSizeKey) }
    }

    static var shownKinds: Set<MediaKind> {
        get {
            guard let raw = UserDefaults.standard.array(forKey: shownKindsKey) as? [String] else { return MediaKind.defaultShown }
            return Set(raw.compactMap(MediaKind.init(rawValue:)))
        }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: shownKindsKey) }
    }
}

extension AppModel {
    func mediaSession(for projectID: UUID) -> MediaSession? {
        mediaSessions[projectID]
    }

    /// Dossiers d'images d'un projet : « images », « videos »… de chaque source, plus les dossiers désignés.
    private func mediaSources(for project: Project) -> (sources: [MediaSource], accessed: [URL]) {
        var sources: [MediaSource] = []
        var accessed: [URL] = []
        for folder in project.sources {
            var url = folder.url
            if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data) { url = resolved.url }
            if url.startAccessingSecurityScopedResource() { accessed.append(url) }
            for companion in MediaScanner.companionFolders(of: url) {
                sources.append(MediaSource(id: folder.id, url: companion))
            }
        }
        for folder in project.mediaFolders {
            var url = folder.url
            if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data) { url = resolved.url }
            if url.startAccessingSecurityScopedResource() { accessed.append(url) }
            sources.append(MediaSource(id: folder.id, url: url))
        }
        // Images téléchargées (lot 6b), dans le dossier de l'application.
        if let cache = onlineMediaFolder(for: project) {
            sources.append(MediaSource(id: Self.onlineMediaFolderID, url: cache))
        }
        return (sources, accessed)
    }

    /// Construit (ou reconstruit si les dossiers ont changé) l'inventaire des images, en arrière-plan.
    func buildMedia(for projectID: UUID) async {
        guard let project = project(projectID) else { return }
        let session = mediaSessions[projectID] ?? MediaSession(projectID: projectID)
        mediaSessions[projectID] = session
        let signature = (project.sources + project.mediaFolders).map(\.path).joined(separator: "|") + "|" + (onlineMediaFolder(for: project)?.path ?? "")
        if session.signature == signature, !session.isBuilding { return }
        guard !session.isBuilding else { return }
        session.isBuilding = true
        session.releaseAccess()
        let (sources, accessed) = mediaSources(for: project)
        session.accessedURLs = accessed
        session.scannedFolders = sources.map(\.url)
        let index = await Task.detached { MediaIndex(files: MediaScanner.scan(sources)) }.value
        let files = index.files
        session.index = index
        session.signature = signature
        session.isBuilding = false
        if !files.isEmpty {
            log(.projectOpened, details: String(localized: "log.detail.mediaInventory \(project.name) \(files.count) \(sources.count)"), projectID: projectID)
        }
    }

    /// Les dossiers ont changé : l'inventaire sera refait à la prochaine demande.
    func invalidateMedia(for projectID: UUID) {
        guard let session = mediaSessions[projectID] else { return }
        session.signature = ""
        Task { await buildMedia(for: projectID) }
    }

    /// Images d'un jeu (toutes, triées par type), ou vide.
    func media(for entry: GameEntry, in projectID: UUID) -> [MediaFile] {
        guard let session = mediaSessions[projectID], !session.index.isEmpty else { return [] }
        let roms = scanSession(for: projectID)?.roms(withIDs: entry.romIDs) ?? []
        return session.index.media(for: entry, roms: roms)
    }
}

// MARK: - Vignettes

/// Vignettes décodées à taille réduite (ImageIO), mises en cache en mémoire ; lecture directe dans
/// les packs .zip sans extraction.
actor ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache = NSCache<NSString, NSImage>()
    private var inFlight: [String: Task<NSImage?, Never>] = [:]

    init() {
        cache.countLimit = 2000
    }

    func thumbnail(for file: MediaFile, maxPixelSize: Int) async -> NSImage? {
        let key = "\(file.id)#\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        if let task = inFlight[key as String] { return await task.value }
        let task = Task<NSImage?, Never>.detached(priority: .utility) {
            Self.decode(file, maxPixelSize: maxPixelSize)
        }
        inFlight[key as String] = task
        let image = await task.value
        inFlight[key as String] = nil
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    nonisolated private static func decode(_ file: MediaFile, maxPixelSize: Int) -> NSImage? {
        guard !file.isVideo else { return nil }
        let source: CGImageSource?
        if let entryName = file.entryName {
            guard let zip = try? ZipArchive(url: URL(fileURLWithPath: file.path)),
                  let entry = zip.entries.first(where: { $0.name == entryName }) else { return nil }
            var data = Data()
            guard (try? zip.read(entry) { data.append(contentsOf: $0) }) != nil else { return nil }
            source = CGImageSourceCreateWithData(data as CFData, nil)
        } else {
            source = CGImageSourceCreateWithURL(URL(fileURLWithPath: file.path) as CFURL, nil)
        }
        guard let source else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCache: false,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}

extension MediaKind {
    var titleKey: LocalizedStringKey { dynamicKey("mediaKind.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .cover: "book.closed"
        case .screenshot: "photo"
        case .titleScreen: "textformat"
        case .marquee: "rectangle.and.text.magnifyingglass"
        case .box3d: "cube"
        case .mix: "square.on.square"
        case .fanart: "paintpalette"
        case .physicalMedia: "opticaldisc"
        case .flyer: "doc.richtext"
        case .cabinet: "arcade.stick.console"
        case .video: "film"
        case .other: "questionmark.square.dashed"
        }
    }
}

/// Vignette d'une image de jeu, chargée en arrière-plan ; emplacement vide explicite sinon.
struct MediaThumbnailView: View {
    let file: MediaFile?
    var maxPixelSize = 256
    var cornerRadius: CGFloat = 6
    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else if let file, file.isVideo {
                Label(file.fileName, systemImage: "film")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            } else if file == nil || failed {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary.opacity(0.6))
                    .overlay {
                        Image(systemName: failed ? "exclamationmark.triangle" : "photo")
                            .foregroundStyle(.secondary)
                    }
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .task(id: file?.id) {
            image = nil
            failed = false
            guard let file, !file.isVideo else { return }
            let loaded = await ThumbnailLoader.shared.thumbnail(for: file, maxPixelSize: maxPixelSize)
            if Task.isCancelled { return }
            image = loaded
            failed = loaded == nil
        }
    }
}
