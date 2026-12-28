import Foundation

/// Particularités des profils RetroDECK, MiSTer et Analogue Pocket (F-13).
///
/// Sources : documentation RetroDECK (« Userdata Folders ») et `es_systems.xml` d'ES-DE ; documentation
/// MiSTer (« Cores », « Paths ») et code de `Main_MiSTer` ; documentation développeur Analogue
/// (« SD Folder Structure ») et inventaire public des cœurs openFPGA.
extension FrontendProfile {
    /// Appareil qui ne connaît que ses propres cœurs : un système absent de la table n'est pas exporté.
    public var isDevice: Bool { self == .mister || self == .pocket }

    /// Dossiers des cœurs MiSTer sous « games/ », par nom de dossier RetroBat.
    static let misterFolders: [String: String] = [
        "nes": "NES", "fds": "NES", "snes": "SNES", "n64": "N64", "gb": "Gameboy", "gbc": "Gameboy", "gba": "GBA",
        "pokemini": "PokemonMini", "sg1000": "SG1000", "mastersystem": "SMS", "gamegear": "SMS",
        "megadrive": "MegaDrive", "sega32x": "S32X", "segacd": "MegaCD", "saturn": "Saturn", "psx": "PSX",
        "pcengine": "TGFX16", "supergrafx": "TGFX16", "pcenginecd": "TGFX16-CD",
        "wswan": "WonderSwan", "wswanc": "WonderSwan",
        "atari2600": "Atari7800", "atari5200": "Atari5200", "atari7800": "Atari7800", "lynx": "AtariLynx",
        "atarist": "AtariST", "atari800": "Atari800", "colecovision": "Coleco", "intellivision": "Intellivision",
        "o2em": "Odyssey2", "vectrex": "Vectrex", "amiga": "Amiga", "c64": "C64", "vic20": "VIC20",
        "msx": "MSX1", "msx2": "MSX", "zxspectrum": "Spectrum", "amstradcpc": "Amstrad",
    ]

    /// Identifiants de plateforme openFPGA sous « Assets/ », par nom de dossier RetroBat.
    static let pocketFolders: [String: String] = [
        "nes": "nes", "fds": "nes", "snes": "snes", "n64": "n64", "gb": "gb", "gbc": "gbc", "gba": "gba",
        "virtualboy": "virtualboy", "pokemini": "poke_mini", "sg1000": "sg1000", "mastersystem": "sms",
        "gamegear": "gg", "megadrive": "genesis", "sega32x": "32x", "pcengine": "pce", "supergrafx": "pce",
        "pcenginecd": "pcecd", "ngp": "ngpc", "ngpc": "ngpc", "atari2600": "2600", "atari5200": "5200",
        "atari7800": "7800", "lynx": "lynx", "jaguar": "jaguar", "3do": "3do", "wswan": "wonderswan",
        "wswanc": "wonderswan", "colecovision": "coleco", "intellivision": "intv", "o2em": "odyssey2",
        "vectrex": "vectrex", "msx": "msx", "msx2": "msx2", "amstradcpc": "amstrad", "zxspectrum": "zxspectrum",
    ]

    /// Dossier des jeux d'un système, relatif au dossier cible (« roms/nes », « Assets/nes/common »).
    public func gamesBase(systemFolder: String) -> String {
        [romsRoot, systemFolder, self == .pocket ? "common" : ""].filter { !$0.isEmpty }.joined(separator: "/")
    }

    /// Formats de sortie que la destination sait lire.
    public var supportedFormats: [OutputFormat] {
        switch self {
        case .mister: [.copy, .zip, .chd]
        case .pocket: [.copy]
        default: OutputFormat.allCases
        }
    }

    /// Système sur disque d'un appareil : un dossier par jeu, et aucune archive.
    func isDeviceDiscSystem(_ systemFolder: String) -> Bool {
        switch self {
        case .mister: ["MegaCD", "Saturn", "PSX", "TGFX16-CD"].contains(systemFolder)
        case .pocket: ["pcecd", "3do"].contains(systemFolder)
        default: false
        }
    }

    /// La destination lit-elle un jeu rangé dans ce conteneur ?
    func canRead(_ container: ContainerKind, systemFolder: String) -> Bool {
        switch self {
        case .mister:
            switch container {
            case .file: true
            case .zip: !isDeviceDiscSystem(systemFolder)
            case .chd: isDeviceDiscSystem(systemFolder)
            case .sevenZip, .rar: false
            }
        case .pocket: container == .file
        default: true
        }
    }

    /// Nom du dossier d'un jeu sur disque : les disques d'un même jeu vont ensemble.
    static func discSetName(_ gameName: String) -> String {
        gameName.replacingOccurrences(of: #" \(Dis[ck] [^)]*\)"#, with: "", options: .regularExpression)
    }

    /// Copie d'un BIOS vers un nom attendu par un cœur : le premier fichier trouvé de la liste est pris.
    struct BiosSlot: Sendable {
        var destination: String
        var candidates: [String]
        init(_ destination: String, _ candidates: String...) {
            self.destination = destination
            self.candidates = candidates
        }
    }

    /// Noms de BIOS des appareils, rangés à côté des jeux ; `nil` pour un frontend (dossier « bios/ »).
    var biosSlots: [BiosSlot]? {
        switch self {
        case .mister: [
            // PSX : ordre du README et du code du cœur (0 États-Unis, 1 Japon, 2 Europe).
            BiosSlot("boot.rom", "scph5501.bin", "scph7001.bin", "scph1001.bin", "scph101.bin"),
            BiosSlot("boot1.rom", "scph5500.bin"),
            BiosSlot("boot2.rom", "scph5502.bin"),
            BiosSlot("boot.rom", "mpr-17933.bin", "sega_101.bin", "saturn_bios.bin"),
            BiosSlot("boot.rom", "bios_CD_U.bin", "bios_CD_E.bin", "bios_CD_J.bin"),
            BiosSlot("cd_bios.rom", "syscard3.pce"),
            BiosSlot("boot.rom", "gba_bios.bin"),
            BiosSlot("boot1.rom", "gbc_bios.bin"),
            BiosSlot("boot.rom", "lynxboot.img"),
            BiosSlot("boot0.rom", "7800 BIOS (U).rom"),
            BiosSlot("A500.rom", "kick13.rom"),
            BiosSlot("A1200.rom", "kick31.rom"),
        ]
        case .pocket: [
            BiosSlot("gba_bios.bin", "gba_bios.bin"),
            BiosSlot("gbc_bios.bin", "gbc_bios.bin"),
            // Deux cœurs Game Boy, deux noms.
            BiosSlot("dmg_bios.bin", "gb_bios.bin"),
            BiosSlot("gb_bios.bin", "gb_bios.bin"),
            BiosSlot("7800bios.bin", "7800 BIOS (U).rom"),
            BiosSlot("lynxboot.img", "lynxboot.img"),
            BiosSlot("bios_3_0_jap.pce", "syscard3.pce"),
        ]
        default: nil
        }
    }

    private static let europeanRegions: Set<String> = [
        "Europe", "France", "Germany", "Spain", "Italy", "United Kingdom", "UK", "Netherlands", "Sweden",
        "Denmark", "Finland", "Norway", "Portugal", "Greece", "Poland", "Austria", "Belgium", "Switzerland", "Australia",
    ]

    /// MiSTer, consoles sur disque à BIOS régional : BIOS à placer dans le dossier du jeu (« cd_bios.rom »),
    /// quand la région du jeu n'est pas celle du BIOS commun. `nil` si le BIOS commun convient.
    func regionalBios(systemFolder: String, regions: [String], shared: String?, found: Set<String>) -> String? {
        guard self == .mister, let shared else { return nil }
        let names: (usa: String, europe: String, japan: String)
        switch systemFolder {
        case "MegaCD": names = ("bios_CD_U.bin", "bios_CD_E.bin", "bios_CD_J.bin")
        case "Saturn": names = ("mpr-17933.bin", "mpr-17933.bin", "sega_101.bin")
        default: return nil
        }
        let wanted = regions.compactMap { region -> String? in
            switch region {
            case "USA": names.usa
            case "Japan": names.japan
            default: Self.europeanRegions.contains(region) ? names.europe : nil
            }
        }
        if wanted.contains(shared) { return nil }
        return wanted.first { found.contains($0) }
    }
}
