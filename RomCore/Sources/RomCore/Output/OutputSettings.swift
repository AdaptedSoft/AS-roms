import Foundation

/// Profil de frontend (F-13) : arborescence et noms de dossiers système attendus par la cible.
public enum FrontendProfile: String, Codable, Sendable, CaseIterable, Hashable {
    case retrobat
    case batocera
    case esde
    /// Dossier « retrodeck » : roms/, bios/ et ES-DE/downloaded_media/.
    case retrodeck
    /// Carte SD d'un MiSTer FPGA : « games/<cœur>/ ».
    case mister
    /// Carte SD d'une Analogue Pocket (openFPGA) : « Assets/<plateforme>/common/ ».
    case pocket
    /// Aucun profil : les roms vont directement dans le dossier cible.
    case none

    /// Dossier des roms sous le dossier cible (« roms/<système>/… »).
    public var romsRoot: String {
        switch self {
        case .retrobat, .batocera, .retrodeck: "roms"
        case .esde: "ROMs"
        case .mister: "games"
        case .pocket: "Assets"
        case .none: ""
        }
    }

    /// Dossier des BIOS sous le dossier cible (F-15) ; les appareils les rangent avec les jeux (`biosSlots`).
    public var biosRoot: String { "bios" }

    /// Noms de dossiers système RetroBat / Batocera (EmulationStation), par préfixe de nom de DAT.
    static let systemFolders: [String: String] = [
        "Nintendo - Nintendo Entertainment System": "nes",
        "Nintendo - Family Computer Disk System": "fds",
        "Nintendo - Super Nintendo Entertainment System": "snes",
        "Nintendo - Nintendo 64": "n64",
        "Nintendo - GameCube": "gamecube",
        "Nintendo - Wii": "wii",
        "Nintendo - Game Boy": "gb",
        "Nintendo - Game Boy Color": "gbc",
        "Nintendo - Game Boy Advance": "gba",
        "Nintendo - Nintendo DS": "nds",
        "Nintendo - Nintendo 3DS": "3ds",
        "Nintendo - Virtual Boy": "virtualboy",
        "Nintendo - Pokemon Mini": "pokemini",
        "Sega - SG-1000": "sg1000",
        "Sega - Master System - Mark III": "mastersystem",
        "Sega - Mega Drive - Genesis": "megadrive",
        "Sega - 32X": "sega32x",
        "Sega - Mega CD & Sega CD": "segacd",
        "Sega - Game Gear": "gamegear",
        "Sega - Saturn": "saturn",
        "Sega - Dreamcast": "dreamcast",
        "Sony - PlayStation": "psx",
        "Sony - PlayStation 2": "ps2",
        "Sony - PlayStation 3": "ps3",
        "Sony - PlayStation Portable": "psp",
        "NEC - PC Engine - TurboGrafx-16": "pcengine",
        "NEC - PC Engine SuperGrafx": "supergrafx",
        "NEC - PC Engine CD & TurboGrafx CD": "pcenginecd",
        "NEC - PC-FX": "pcfx",
        "SNK - Neo Geo Pocket": "ngp",
        "SNK - Neo Geo Pocket Color": "ngpc",
        "SNK - Neo Geo CD": "neogeocd",
        "Atari - 2600": "atari2600",
        "Atari - 5200": "atari5200",
        "Atari - 7800": "atari7800",
        "Atari - Lynx": "lynx",
        "Atari - Jaguar": "jaguar",
        "Atari - ST": "atarist",
        "Atari - 8-bit Family": "atari800",
        "Bandai - WonderSwan": "wswan",
        "Bandai - WonderSwan Color": "wswanc",
        "Panasonic - 3DO": "3do",
        "Philips - CD-i": "cdi",
        "Commodore - Amiga": "amiga",
        "Commodore - 64": "c64",
        "Commodore - VIC-20": "vic20",
        "Coleco - ColecoVision": "colecovision",
        "Mattel - Intellivision": "intellivision",
        "Magnavox - Odyssey2": "o2em",
        "Microsoft - MSX": "msx",
        "Microsoft - MSX2": "msx2",
        "Sinclair - ZX Spectrum": "zxspectrum",
        "Amstrad - CPC": "amstradcpc",
        "GCE - Vectrex": "vectrex",
    ]

    /// Différences ES-DE et RetroDECK par rapport aux noms RetroBat (noms d'`es_systems.xml` d'ES-DE).
    static let esdeOverrides: [String: String] = [
        "gamecube": "gc", "wswan": "wonderswan", "wswanc": "wonderswancolor", "o2em": "odyssey2", "3ds": "n3ds",
        "sg1000": "sg-1000", "lynx": "atarilynx", "jaguar": "atarijaguar", "cdi": "cdimono1",
    ]

    /// Nom du dossier système pour un nom de DAT (préfixe le plus long connu), `nil` si inconnu.
    public func systemFolder(forDatName datName: String) -> String? {
        guard self != .none else { return nil }
        let key = Self.systemFolders.keys.filter { datName.hasPrefix($0) }.max { $0.count < $1.count }
        guard let key, let folder = Self.systemFolders[key] else { return nil }
        switch self {
        case .esde, .retrodeck: return Self.esdeOverrides[folder] ?? folder
        case .mister: return Self.misterFolders[folder]
        case .pocket: return Self.pocketFolders[folder]
        case .retrobat, .batocera, .none: return folder
        }
    }

    /// Dossier système de repli quand le DAT n'est pas dans la table : nom du DAT nettoyé.
    public static func fallbackSystemFolder(forDatName datName: String) -> String {
        var name = datName
        if let range = name.range(of: " (") { name = String(name[..<range.lowerBound]) }
        let allowed = name.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
        return allowed.split(separator: " ").joined(separator: "-")
    }
}

/// Format de sortie (F-12). `copy` est le seul exécuté au sous-lot 4b ; zip, 7z et chd arrivent au 4c.
public enum OutputFormat: String, Codable, Sendable, CaseIterable, Hashable {
    case copy
    case zip
    case sevenZip
    case chd
}

/// Composant d'un modèle de dossiers (F-33) : lettre, région, éditeur et année (métadonnées, lot 6).
public enum FolderComponent: String, Codable, Sendable, CaseIterable, Hashable {
    case letter
    case region
    case publisher
    case year
}

/// Où un profil range les images d'un jeu (F-13).
public enum MediaLayout: Sendable, Equatable {
    /// EmulationStation / RetroBat / Batocera : `<système>/images/<jeu>-image.png`, vidéos dans `videos/`.
    case emulationStation
    /// ES-DE : `ES-DE/downloaded_media/<système>/<dossier du type>/<jeu>.png`.
    case esde
    /// Sans profil : `images/<jeu>-<type>.png` sous le dossier cible.
    case flat
    /// La destination n'affiche pas d'images de jeux (MiSTer, Analogue Pocket).
    case unsupported
}

extension FrontendProfile {
    public var mediaLayout: MediaLayout {
        switch self {
        case .retrobat, .batocera: .emulationStation
        case .esde, .retrodeck: .esde
        case .mister, .pocket: .unsupported
        case .none: .flat
        }
    }

    /// Suffixe EmulationStation d'un type d'image (`Jeu-image.png`) ; `nil` pour un type sans place.
    public static func emulationStationSuffix(for kind: MediaKind) -> String? {
        switch kind {
        case .screenshot: "image"
        case .cover: "thumb"
        case .titleScreen: "title"
        case .marquee: "marquee"
        case .box3d: "box3d"
        case .mix: "mix"
        case .fanart: "fanart"
        case .physicalMedia: "cartridge"
        case .flyer: "flyer"
        case .cabinet: "cabinet"
        case .video: "video"
        case .other: nil
        }
    }

    /// Dossier ES-DE d'un type d'image.
    public static func esdeFolder(for kind: MediaKind) -> String? {
        switch kind {
        case .screenshot: "screenshots"
        case .cover: "covers"
        case .titleScreen: "titlescreens"
        case .marquee: "marquees"
        case .box3d: "3dboxes"
        case .mix: "miximages"
        case .fanart: "fanart"
        case .physicalMedia: "physicalmedia"
        case .video: "videos"
        case .flyer, .cabinet, .other: nil
        }
    }

    /// Chemin relatif (au dossier cible) d'une image d'un jeu : `base` est le dossier des roms du système
    /// (« roms/nes »), `systemFolder` son nom (« nes »), `gameFile` le nom de fichier du jeu sans extension.
    public func mediaDestination(kind: MediaKind, base: String, systemFolder: String, gameFile: String, fileExtension: String) -> String? {
        switch mediaLayout {
        case .unsupported:
            return nil
        case .emulationStation:
            guard let suffix = Self.emulationStationSuffix(for: kind) else { return nil }
            let folder = kind == .video ? "videos" : "images"
            return [base, folder].filter { !$0.isEmpty }.joined(separator: "/") + "/" + gameFile + "-" + suffix + "." + fileExtension
        case .esde:
            guard let folder = Self.esdeFolder(for: kind) else { return nil }
            return "ES-DE/downloaded_media/" + (systemFolder.isEmpty ? "roms" : systemFolder) + "/" + folder + "/" + gameFile + "." + fileExtension
        case .flat:
            guard let suffix = Self.emulationStationSuffix(for: kind) else { return nil }
            return [base, kind == .video ? "videos" : "images"].filter { !$0.isEmpty }.joined(separator: "/") + "/" + gameFile + "-" + suffix + "." + fileExtension
        }
    }
}

/// Organisation des sets arcade produits (F-18).
public enum ArcadeSetLayout: String, Codable, Sendable, CaseIterable, Hashable {
    /// Chaque jeu autonome : son archive contient toutes ses roms, celles du parent comprises (défaut).
    case nonMerged
    /// Les roms communes restent dans l'archive du parent, exportée avec le clone.
    case split
    /// Les clones retenus sont rangés dans l'archive du parent.
    case merged
}

/// Réglages de sortie propres à l'arcade (F-18, F-19).
public struct ArcadeOutputSettings: Codable, Sendable, Equatable {
    public var layout: ArcadeSetLayout
    /// Un set incomplet n'est pas exporté (F-18).
    public var completeSetsOnly: Bool

    public init(layout: ArcadeSetLayout = .nonMerged, completeSetsOnly: Bool = true) {
        self.layout = layout
        self.completeSetsOnly = completeSetsOnly
    }

    private enum CodingKeys: String, CodingKey { case layout, completeSetsOnly }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layout = try c.decodeIfPresent(ArcadeSetLayout.self, forKey: .layout) ?? .nonMerged
        completeSetsOnly = try c.decodeIfPresent(Bool.self, forKey: .completeSetsOnly) ?? true
    }
}

extension FrontendProfile {
    /// Dossier système d'une collection arcade, d'après le cœur du DAT (F-17) : « mame » ou « fbneo ».
    /// MiSTer ne lit que les archives MAME (« games/mame ») ; la Pocket n'en lit aucune.
    public func arcadeSystemFolder(for source: DatSource) -> String? {
        guard self != .none else { return nil }
        if self == .pocket || (self == .mister && source == .fbneo) { return nil }
        return source == .fbneo ? "fbneo" : "mame"
    }

    /// Dossier du cœur sous « bios/ », où les cœurs libretro cherchent leurs samples (« bios/mame/samples »).
    public static func arcadeCoreFolder(for source: DatSource) -> String {
        switch source {
        case .fbneo: "fbneo"
        case .mame2003Plus: "mame2003-plus"
        default: "mame"
        }
    }
}

/// Réglages de sortie d'un projet (étape 5), enregistrés avec lui.
public struct OutputSettings: Codable, Sendable, Equatable {
    /// Dossier cible choisi par l'utilisateur ; tout ce qui est écrit va sous ce dossier.
    public var targetPath: String?
    public var targetBookmark: Data?
    public var profile: FrontendProfile
    public var format: OutputFormat
    /// Sous-dossiers de classement, dans l'ordre (ex. [.region, .letter] → « Europe/S/ »).
    public var folderComponents: [FolderComponent]
    /// Copier les BIOS trouvés dans le dossier bios du profil (F-15).
    public var copyBios: Bool
    /// Remplacer les fichiers déjà présents dans la cible (NF-04 : faux par défaut, confirmation à l'exécution).
    public var replaceExisting: Bool
    /// Réglages arcade (lot 5c).
    public var arcade: ArcadeOutputSettings
    /// Copier les images des jeux retenus (F-11, lot 6c) et types copiés.
    public var copyMedia: Bool = true
    public var mediaKinds: Set<MediaKind> = [.screenshot, .cover]

    public init(targetPath: String? = nil, targetBookmark: Data? = nil, profile: FrontendProfile = .retrobat, format: OutputFormat = .copy, folderComponents: [FolderComponent] = [], copyBios: Bool = true, replaceExisting: Bool = false, arcade: ArcadeOutputSettings = ArcadeOutputSettings()) {
        self.targetPath = targetPath
        self.targetBookmark = targetBookmark
        self.profile = profile
        self.format = format
        self.folderComponents = folderComponents
        self.copyBios = copyBios
        self.replaceExisting = replaceExisting
        self.arcade = arcade
    }

    public var targetURL: URL? {
        targetPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private enum CodingKeys: String, CodingKey {
        case targetPath, targetBookmark, profile, format, folderComponents, copyBios, replaceExisting, arcade, copyMedia, mediaKinds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        targetPath = try container.decodeIfPresent(String.self, forKey: .targetPath)
        targetBookmark = try container.decodeIfPresent(Data.self, forKey: .targetBookmark)
        profile = try container.decodeIfPresent(FrontendProfile.self, forKey: .profile) ?? .retrobat
        format = try container.decodeIfPresent(OutputFormat.self, forKey: .format) ?? .copy
        folderComponents = try container.decodeIfPresent([FolderComponent].self, forKey: .folderComponents) ?? []
        copyBios = try container.decodeIfPresent(Bool.self, forKey: .copyBios) ?? true
        replaceExisting = try container.decodeIfPresent(Bool.self, forKey: .replaceExisting) ?? false
        arcade = try container.decodeIfPresent(ArcadeOutputSettings.self, forKey: .arcade) ?? ArcadeOutputSettings()
        copyMedia = try container.decodeIfPresent(Bool.self, forKey: .copyMedia) ?? true
        mediaKinds = try container.decodeIfPresent(Set<MediaKind>.self, forKey: .mediaKinds) ?? [.screenshot, .cover]
    }
}
