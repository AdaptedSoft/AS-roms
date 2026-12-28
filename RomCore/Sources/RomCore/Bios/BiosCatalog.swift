import Foundation

/// Un fichier BIOS attendu par un système (F-08).
public struct BiosEntry: Codable, Sendable, Equatable, Hashable, Identifiable {
    /// Préfixe du nom des DAT du système (No-Intro / Redump), ex. « Sony - PlayStation ».
    public var system: String
    public var fileName: String
    public var description: String
    /// Empreinte MD5 attendue (hexadécimal minuscule) ; `nil` si seule la présence peut être contrôlée.
    public var md5: String?
    /// Faux pour un BIOS facultatif (variante régionale supplémentaire, amélioration…).
    public var required: Bool

    public var id: String { system + "/" + fileName }

    /// Description dans la langue de l'application : la table est écrite en français.
    public var localizedDescription: String {
        [("BIOS PlayStation extrait de la PSP (toutes régions)", "bios.psp"), ("Japon", "bios.japan"), ("réglages", "bios.settings")]
            .reduce(description) { $0.replacingOccurrences(of: $1.0, with: CoreText.text($1.1)) }
    }

    public init(system: String, fileName: String, description: String, md5: String?, required: Bool = true) {
        self.system = system
        self.fileName = fileName
        self.description = description
        self.md5 = md5?.lowercased()
        self.required = required
    }
}

/// Table de référence des BIOS par système. Empreintes MD5 issues des listes publiques des
/// frontends (RetroBat, Batocera) et de la base libretro ; aucun fichier BIOS n'est inclus.
public enum BiosCatalog {
    public static let entries: [BiosEntry] = [
        // Sony - PlayStation : un BIOS par région suffit ; les trois sont listés.
        BiosEntry(system: "Sony - PlayStation", fileName: "scph5500.bin", description: "PlayStation BIOS (Japon, SCPH-5500)", md5: "8dd7d5296a650fac7319bce665a6a53c"),
        BiosEntry(system: "Sony - PlayStation", fileName: "scph5501.bin", description: "PlayStation BIOS (USA, SCPH-5501)", md5: "490f666e1afb15b7362b406ed1cea246"),
        BiosEntry(system: "Sony - PlayStation", fileName: "scph5502.bin", description: "PlayStation BIOS (Europe, SCPH-5502)", md5: "32736f17079d0b2b7024407c39bd3050"),
        BiosEntry(system: "Sony - PlayStation", fileName: "scph1001.bin", description: "PlayStation BIOS (USA, SCPH-1001)", md5: "924e392ed05558ffdb115408c263dccf", required: false),
        BiosEntry(system: "Sony - PlayStation", fileName: "scph7001.bin", description: "PlayStation BIOS (USA, SCPH-7001)", md5: "1e68c231d0896b7eadcad1d7d8e76129", required: false),
        BiosEntry(system: "Sony - PlayStation", fileName: "scph101.bin", description: "PSone BIOS (USA, SCPH-101)", md5: "6e3735ff4c7dc899ee98981385f6f3d0", required: false),
        BiosEntry(system: "Sony - PlayStation", fileName: "psxonpsp660.bin", description: "BIOS PlayStation extrait de la PSP (toutes régions)", md5: "c53ca5908936d412331790f4426c6c33", required: false),
        // Sega - Saturn
        BiosEntry(system: "Sega - Saturn", fileName: "sega_101.bin", description: "Saturn BIOS (Japon, v1.01)", md5: "85ec9ca47d8f6807718151cbcca8b964"),
        BiosEntry(system: "Sega - Saturn", fileName: "mpr-17933.bin", description: "Saturn BIOS (USA / Europe, v1.00a)", md5: "3240872c70984b6cbfda1586cab68dbe"),
        BiosEntry(system: "Sega - Saturn", fileName: "saturn_bios.bin", description: "Saturn BIOS (Europe, v1.00)", md5: "af5828fdff51384f99b3c4926be27762", required: false),
        // Sega - Dreamcast
        BiosEntry(system: "Sega - Dreamcast", fileName: "dc_boot.bin", description: "Dreamcast BIOS", md5: "e10c53c2f8b90bab96ead2d368858623"),
        BiosEntry(system: "Sega - Dreamcast", fileName: "dc_flash.bin", description: "Dreamcast flash (réglages)", md5: "0a93f7940c455905bea6e392dfde92a4"),
        // Sega - Mega CD
        BiosEntry(system: "Sega - Mega CD & Sega CD", fileName: "bios_CD_E.bin", description: "Mega CD BIOS (Europe)", md5: "e66fa1dc5820d254611fdcdba0662372"),
        BiosEntry(system: "Sega - Mega CD & Sega CD", fileName: "bios_CD_U.bin", description: "Sega CD BIOS (USA)", md5: "2efd74e3232ff260e371b99f84024f7f"),
        BiosEntry(system: "Sega - Mega CD & Sega CD", fileName: "bios_CD_J.bin", description: "Mega CD BIOS (Japon)", md5: "278a9397d192149e84e820ac621a8edd"),
        // NEC - PC Engine CD
        BiosEntry(system: "NEC - PC Engine CD & TurboGrafx CD", fileName: "syscard3.pce", description: "PC Engine CD System Card 3.0", md5: "38179df8f4ac870017db21ebcbf53114"),
        // NEC - PC-FX
        BiosEntry(system: "NEC - PC-FX", fileName: "pcfx.rom", description: "PC-FX BIOS", md5: "08e36edbea28a017f79f8d4f7ff9b6d7"),
        // Panasonic - 3DO
        BiosEntry(system: "Panasonic - 3DO", fileName: "panafz10.bin", description: "3DO BIOS (Panasonic FZ-10)", md5: "51f2f43ae2f3508a14d9f56597e2d3ce"),
        // Nintendo - Game Boy / Color / Advance (facultatifs pour Game Boy)
        BiosEntry(system: "Nintendo - Game Boy Advance", fileName: "gba_bios.bin", description: "Game Boy Advance BIOS", md5: "a860e8c0b6d573d191e4ec7db1b1e4f6"),
        BiosEntry(system: "Nintendo - Game Boy Color", fileName: "gbc_bios.bin", description: "Game Boy Color boot ROM", md5: "dbfce9db9deaa2567f6a84fde55f9680", required: false),
        BiosEntry(system: "Nintendo - Game Boy", fileName: "gb_bios.bin", description: "Game Boy boot ROM", md5: "32fbbd84168d3482956eb3c5051637f5", required: false),
        // Atari
        BiosEntry(system: "Atari - 7800", fileName: "7800 BIOS (U).rom", description: "Atari 7800 BIOS (USA)", md5: "0763f1ffb006ddbe32e52d497ee848ae"),
        BiosEntry(system: "Atari - Lynx", fileName: "lynxboot.img", description: "Atari Lynx boot ROM", md5: "fcd403db69f54290b51035d82f835e7b"),
        // Commodore - Amiga (Kickstart)
        BiosEntry(system: "Commodore - Amiga", fileName: "kick13.rom", description: "Kickstart 1.3 (A500)", md5: "82a21c1890cae844b3df741f2762d48d"),
        BiosEntry(system: "Commodore - Amiga", fileName: "kick12.rom", description: "Kickstart 1.2 (A500)", md5: "85ad74194e87c08904327de1a9443b7a", required: false),
        BiosEntry(system: "Commodore - Amiga", fileName: "kick20.rom", description: "Kickstart 2.04 (A500+)", md5: "dc10d7bdd1b6f450773dfb558477c230", required: false),
        BiosEntry(system: "Commodore - Amiga", fileName: "kick31.rom", description: "Kickstart 3.1 (A1200)", md5: "e40a5dfb3d017ba8779faba30cbd1c8e", required: false),
    ]

    /// Systèmes connus, dans l'ordre de la table.
    public static var systems: [String] {
        var seen = Set<String>()
        return entries.compactMap { seen.insert($0.system).inserted ? $0.system : nil }
    }

    /// Système correspondant à un nom de DAT (préfixe le plus long), ex. « Sega - Saturn » pour « Sega - Saturn ».
    public static func system(forDatName name: String) -> String? {
        // Après le nom du système, seulement une précision : « (Parent-Clone) » ou « - … ». Sinon c'est une autre
        // console : « Sony - PlayStation 2 » n'est pas « Sony - PlayStation ».
        systems.filter { system in
            guard name.hasPrefix(system) else { return false }
            let rest = name.dropFirst(system.count)
            return rest.isEmpty || rest.hasPrefix(" (") || rest.hasPrefix(" - ")
        }.max { $0.count < $1.count }
    }

    public static func entries(forSystem system: String) -> [BiosEntry] {
        entries.filter { $0.system == system }
    }
}

/// État d'un BIOS attendu.
public enum BiosState: String, Codable, Sendable {
    case present
    /// Fichier du bon nom, mais empreinte différente.
    case invalid
    case missing
    /// Fichier du bon nom, empreinte de référence inconnue ou non calculée.
    case presentUnverified
}

public struct BiosStatus: Codable, Identifiable, Sendable, Equatable {
    public var entry: BiosEntry
    public var state: BiosState
    public var foundPath: String?
    public var foundMD5: String?
    /// BIOS rangé dans une archive : son nom dans l'archive, sa taille et ses empreintes.
    public var foundEntry: String?
    public var foundSize: Int64?
    public var foundCRC32: String?
    public var foundSHA1: String?

    /// Trouvé dans une archive par une analyse antérieure à `foundEntry` : on ne sait pas quoi en extraire.
    public var needsReanalysis: Bool {
        guard state == .present || state == .presentUnverified, foundEntry == nil, let foundPath else { return false }
        return ContainerKind(fileExtension: (foundPath as NSString).pathExtension).isArchive
            && !ContainerKind(fileExtension: (entry.fileName as NSString).pathExtension).isArchive
    }

    public var id: String { entry.id }

    public init(entry: BiosEntry, state: BiosState, foundPath: String? = nil, foundMD5: String? = nil) {
        self.entry = entry
        self.state = state
        self.foundPath = foundPath
        self.foundMD5 = foundMD5
    }

    /// BIOS trouvé, avec sa place dans l'archive s'il y a lieu.
    init(entry: BiosEntry, state: BiosState, rom: ScannedRom, md5: String?) {
        self.init(entry: entry, state: state, foundPath: rom.containerPath, foundMD5: md5)
        guard rom.container.isArchive else { return }
        foundEntry = rom.entryName
        foundSize = rom.size
        foundCRC32 = rom.hashes.crc32Hex
        foundSHA1 = rom.level == .full ? rom.hashes.sha1 : nil
    }
}

/// Contrôle des BIOS : par empreinte MD5 d'abord (quel que soit le nom), puis par nom.
public enum BiosChecker {
    public static func check(entries: [BiosEntry], roms: [ScannedRom]) -> [BiosStatus] {
        var byMD5: [String: ScannedRom] = [:]
        var byName: [String: ScannedRom] = [:]
        for rom in roms {
            if let md5 = rom.hashes.md5, byMD5[md5] == nil { byMD5[md5] = rom }
            let name = rom.displayName.lowercased()
            if byName[name] == nil { byName[name] = rom }
        }
        return entries.map { entry in
            if let md5 = entry.md5, let rom = byMD5[md5] {
                return BiosStatus(entry: entry, state: .present, rom: rom, md5: md5)
            }
            if let rom = byName[entry.fileName.lowercased()] {
                if let expected = entry.md5, let actual = rom.hashes.md5 {
                    return BiosStatus(entry: entry, state: actual == expected ? .present : .invalid, rom: rom, md5: actual)
                }
                return BiosStatus(entry: entry, state: .presentUnverified, rom: rom, md5: rom.hashes.md5)
            }
            return BiosStatus(entry: entry, state: .missing)
        }
    }
}
