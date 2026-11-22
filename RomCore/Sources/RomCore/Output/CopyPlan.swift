import Foundation

/// Ce qui sera fait d'un fichier lors de la consolidation.
public enum PlannedAction: String, Codable, Sendable, CaseIterable, Hashable {
    /// Copie à l'identique (fichier nu, archive ou .chd), sous le nom du DAT.
    case copy
    /// Mise en archive (.zip / .7z) de roms nues, ou réécriture d'une archive existante (sous-lot 4c).
    case compress
    /// Conversion .cue/.bin ou .iso vers .chd (sous-lot 4c).
    case convert
    /// Extraction d'un fichier (image) depuis une archive source, sans toucher à l'archive (lot 6c).
    case extract
}

/// État de la destination au moment de la simulation.
public enum PlannedStatus: String, Codable, Sendable, CaseIterable, Hashable {
    /// Rien à cet emplacement : le fichier sera écrit.
    case new
    /// Un fichier de même taille existe déjà : ignoré sauf « remplacer ».
    case exists
    /// Un fichier de taille différente existe déjà : ignoré sauf « remplacer » (NF-04).
    case conflict
}

/// Remarque sur un élément du plan.
public enum PlannedNote: String, Codable, Sendable, Hashable {
    /// L'archive est copiée telle quelle alors qu'une entrée y est mal nommée (renommage interne au 4c).
    case misnamedEntryInsideArchive
    /// Le jeu est présent dans plusieurs sources ; un seul exemplaire est copié.
    case duplicateSkipped
    /// Fichier inconnu du DAT, copié sous son nom d'origine.
    case unknownFile
    // Arcade (F-18, F-19).
    /// Set reconstruit avec les roms trouvées, mais il en manque (« sets complets uniquement » décoché).
    case incompleteSet
    /// Archive de BIOS requise par un jeu retenu.
    case arcadeBios
    /// Archive d'un périphérique MAME requis par un jeu retenu.
    case arcadeDevice
    /// Samples requis par un jeu retenu.
    case arcadeSamples
    /// Disque .chd d'un jeu retenu.
    case arcadeDisk
    /// Set parent exporté parce qu'un clone retenu en dépend (organisation « split »).
    case parentForClone
    /// Image ou vidéo d'un jeu retenu (lot 6c).
    case media
    /// BIOS exporté avec les roms trouvées : il lui manque des variantes facultatives, il reste utilisable.
    case partialBios
}

/// Un fichier source qui entre dans une archive ou une conversion (plusieurs par destination).
public struct PlannedMember: Codable, Sendable, Equatable, Hashable {
    /// Fichier sur le disque (l'archive pour une entrée d'archive).
    public var sourcePath: String
    public var entryName: String?
    public var container: ContainerKind
    /// Nom que prendra le fichier dans l'archive ou l'image produite (nom du DAT).
    public var name: String
    public var size: Int64
    public var crc32: String?
    public var sha1: String?

    public init(sourcePath: String, entryName: String?, container: ContainerKind, name: String, size: Int64, crc32: String? = nil, sha1: String? = nil) {
        self.sourcePath = sourcePath
        self.entryName = entryName
        self.container = container
        self.name = name
        self.size = size
        self.crc32 = crc32
        self.sha1 = sha1
    }
}

/// Un fichier du plan de copie.
public struct PlannedItem: Codable, Identifiable, Sendable, Equatable, Hashable {
    /// Chemin de destination relatif au dossier cible : unique dans le plan.
    public var destination: String
    public var gameName: String?
    public var sourceID: UUID?
    /// Fichier source sur le disque (l'archive pour une entrée d'archive).
    public var sourcePath: String
    public var action: PlannedAction
    public var status: PlannedStatus
    /// Taille estimée à écrire (taille du fichier source).
    public var size: Int64
    public var isBios: Bool
    public var notes: [PlannedNote]
    /// Empreintes attendues du fichier écrit (copie d'un fichier nu dont le rapport connaît les empreintes).
    public var expectedCRC32: String?
    public var expectedSHA1: String?
    /// Fichiers sources d'une compression ou d'une conversion ; vide pour une copie.
    public var members: [PlannedMember] = []

    public var id: String { destination }

    public init(destination: String, gameName: String?, sourceID: UUID?, sourcePath: String, action: PlannedAction, status: PlannedStatus, size: Int64, isBios: Bool = false, notes: [PlannedNote] = [], expectedCRC32: String? = nil, expectedSHA1: String? = nil, members: [PlannedMember] = []) {
        self.destination = destination
        self.gameName = gameName
        self.sourceID = sourceID
        self.sourcePath = sourcePath
        self.action = action
        self.status = status
        self.size = size
        self.isBios = isBios
        self.notes = notes
        self.expectedCRC32 = expectedCRC32
        self.expectedSHA1 = expectedSHA1
        self.members = members
    }
}

/// Avertissement global du plan.
public enum PlanWarning: String, Codable, Sendable, Hashable {
    /// Le DAT n'est pas dans la table des profils : dossier système déduit du nom du DAT.
    case unknownSystemFolder
    /// Le format choisi n'est pas encore exécutable (sous-lot 4c) : copie à l'identique à l'exécution.
    case formatNotYetAvailable
    /// Collection arcade dont le DAT n'a pas pu être relu : plan impossible.
    case datUnavailable
}

/// Plan de copie (F-30) : la simulation n'écrit rien ; l'exécution suit exactement ce plan.
public struct CopyPlan: Codable, Sendable, Equatable {
    public var targetPath: String
    public var systemFolder: String
    public var items: [PlannedItem]
    public var warnings: [PlanWarning]
    public var settings: OutputSettings
    /// Arcade : sets retenus mais non exportés parce qu'incomplets (F-18 « sets complets uniquement »).
    public var skippedSets: [String] = []

    public var gameCount: Int { Set(items.filter { !$0.isBios }.compactMap(\.gameName)).count }
    public var filesToWrite: Int { items.filter { willWrite($0) }.count }
    public var bytesToWrite: Int64 { items.filter { willWrite($0) }.reduce(0) { $0 + $1.size } }
    public var skippedCount: Int { items.count - filesToWrite }

    public func willWrite(_ item: PlannedItem) -> Bool {
        item.status == .new || settings.replaceExisting
    }

    private enum CodingKeys: String, CodingKey { case targetPath, systemFolder, items, warnings, settings, skippedSets }

    public init(targetPath: String, systemFolder: String, items: [PlannedItem], warnings: [PlanWarning], settings: OutputSettings, skippedSets: [String] = []) {
        self.targetPath = targetPath
        self.systemFolder = systemFolder
        self.items = items
        self.warnings = warnings
        self.settings = settings
        self.skippedSets = skippedSets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetPath = try c.decode(String.self, forKey: .targetPath)
        systemFolder = try c.decode(String.self, forKey: .systemFolder)
        items = try c.decode([PlannedItem].self, forKey: .items)
        warnings = try c.decode([PlanWarning].self, forKey: .warnings)
        settings = try c.decode(OutputSettings.self, forKey: .settings)
        skippedSets = try c.decodeIfPresent([String].self, forKey: .skippedSets) ?? []
    }
}

/// Accès au disque dont le planificateur a besoin, injecté pour rester testable et sans effet.
public struct PlanningEnvironment: Sendable {
    /// Taille d'un fichier source, `nil` s'il est illisible.
    public var sourceSize: @Sendable (String) -> Int64?
    /// Taille d'un fichier déjà présent dans la cible (chemin absolu), `nil` s'il n'existe pas.
    public var destinationSize: @Sendable (String) -> Int64?

    public init(sourceSize: @escaping @Sendable (String) -> Int64?, destinationSize: @escaping @Sendable (String) -> Int64?) {
        self.sourceSize = sourceSize
        self.destinationSize = destinationSize
    }

    /// Lecture réelle par FileManager.
    public static let fileSystem = PlanningEnvironment(
        sourceSize: { path in (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value },
        destinationSize: { path in (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value }
    )
}

/// Construit le plan de copie à partir du rapport, de la sélection et des réglages. Déterministe (NF-16).
public enum CopyPlanner {
    public static func plan(
        report: AnalysisReport,
        entries: [GameEntry],
        selection: SelectionResult,
        settings: OutputSettings,
        datName: String,
        environment: PlanningEnvironment,
        dat: DatFile? = nil,
        media: [String: [MediaFile]] = [:]
    ) -> CopyPlan? {
        guard let target = settings.targetPath else { return nil }
        // Arcade (lot 5c) : sets reconstruits d'après le DAT, fichiers annexes compris.
        if report.arcade != nil {
            guard let dat else {
                return CopyPlan(targetPath: target, systemFolder: "", items: [], warnings: [.datUnavailable], settings: settings)
            }
            return ArcadeCopyPlanner.plan(report: report, entries: entries, selection: selection, settings: settings, dat: dat, environment: environment, media: media)
        }
        var warnings: [PlanWarning] = []
        let systemFolder: String
        if settings.profile == .none {
            systemFolder = ""
        } else if let known = settings.profile.systemFolder(forDatName: datName) {
            systemFolder = known
        } else {
            systemFolder = FrontendProfile.fallbackSystemFolder(forDatName: datName)
            warnings.append(.unknownSystemFolder)
        }
        let base = [settings.profile.romsRoot, systemFolder].filter { !$0.isEmpty }.joined(separator: "/")

        let romsByID = Dictionary(report.roms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let included = Set(selection.decisions.filter(\.included).map(\.name))
        var items: [String: PlannedItem] = [:]

        func add(_ item: PlannedItem) {
            guard let existing = items[item.destination] else {
                items[item.destination] = item
                return
            }
            // Même destination : une compression ou conversion réunit ses fichiers ; sinon le premier gagne.
            if existing.action != .copy, item.action == existing.action, existing.gameName == item.gameName {
                var merged = existing
                for member in item.members where !merged.members.contains(where: { $0.name == member.name }) {
                    merged.members.append(member)
                }
                merged.members.sort { $0.name < $1.name }
                merged.size = merged.members.reduce(0) { $0 + $1.size }
                merged.status = Self.status(forDestination: merged.destination, size: merged.size, target: target, environment: environment)
                items[item.destination] = merged
            }
        }

        func member(_ rom: AnalyzedRom, name: String) -> PlannedMember {
            PlannedMember(
                sourcePath: rom.rom.containerPath, entryName: rom.rom.entryName, container: rom.rom.container, name: name,
                size: rom.rom.size, crc32: rom.rom.hashes.crc32Hex, sha1: rom.rom.level == .full ? rom.rom.hashes.sha1 : nil
            )
        }

        for entry in entries.sorted(by: { $0.name < $1.name }) where included.contains(entry.name) {
            let folder = [base, subfolder(for: entry, components: settings.folderComponents)].filter { !$0.isEmpty }.joined(separator: "/")
            let prefix = folder.isEmpty ? "" : folder + "/"
            let roms = entry.romIDs.compactMap { romsByID[$0] }
                .sorted { ($0.rom.containerPath, $0.rom.entryName ?? "") < ($1.rom.containerPath, $1.rom.entryName ?? "") }
            // Un exemplaire par rom du DAT (ou par fichier inconnu).
            var seenRomNames = Set<String>()
            var chosen: [AnalyzedRom] = []
            var skippedDuplicate = false
            for rom in roms {
                let key = rom.datRomName ?? rom.rom.containerPath + "#" + (rom.rom.entryName ?? "")
                if seenRomNames.insert(key).inserted { chosen.append(rom) } else { skippedDuplicate = true }
            }
            // Regroupement par fichier sur le disque.
            var byContainer: [String: [AnalyzedRom]] = [:]
            var containerOrder: [String] = []
            for rom in chosen {
                if byContainer[rom.rom.containerPath] == nil { containerOrder.append(rom.rom.containerPath) }
                byContainer[rom.rom.containerPath, default: []].append(rom)
            }
            for path in containerOrder {
                let group = byContainer[path]!
                let first = group[0]
                let kind = first.rom.container
                var notes: [PlannedNote] = []
                if skippedDuplicate { notes.append(.duplicateSkipped) }
                if entry.isUnknown { notes.append(.unknownFile) }
                let size = environment.sourceSize(path) ?? group.reduce(0) { $0 + $1.rom.size }
                let gameFile = sanitize(entry.name)
                switch kind {
                case .zip, .sevenZip, .rar:
                    let ext = (path as NSString).pathExtension.lowercased()
                    if group.contains(where: { $0.status == .misnamed }) { notes.append(.misnamedEntryInsideArchive) }
                    let action: PlannedAction
                    let destinationExt: String
                    switch settings.format {
                    case .copy: action = .copy; destinationExt = ext
                    case .zip: action = entry.isUnknown ? .copy : .compress; destinationExt = "zip"
                    case .sevenZip: action = (ext == "7z" || entry.isUnknown) ? .copy : .compress; destinationExt = "7z"
                    case .chd: action = .copy; destinationExt = ext
                    }
                    let name = entry.isUnknown ? (path as NSString).lastPathComponent : gameFile + "." + destinationExt
                    var planned = item(destination: prefix + name, entry: entry, rom: first, path: path, action: action, size: size, notes: notes, target: target, environment: environment)
                    if action == .compress {
                        planned.members = group.map { member($0, name: sanitize($0.datRomName ?? $0.rom.entryName ?? "")) }.sorted { $0.name < $1.name }
                        planned.size = planned.members.reduce(0) { $0 + $1.size }
                        planned.status = Self.status(forDestination: planned.destination, size: planned.size, target: target, environment: environment)
                    }
                    add(planned)
                case .chd:
                    let name = entry.isUnknown ? (path as NSString).lastPathComponent : gameFile + ".chd"
                    add(item(destination: prefix + name, entry: entry, rom: first, path: path, action: .copy, size: size, notes: notes, target: target, environment: environment))
                case .file:
                    let isDisc = first.rom.groupID != nil
                    let convertible = first.rom.groupKind == .cue || first.rom.groupKind == .iso
                    if settings.format == .chd, isDisc, convertible, !entry.isUnknown {
                        // Toutes les pistes d'un jeu disque deviennent un seul .chd ; une ligne par fichier source.
                        for rom in group {
                            let romSize = environment.sourceSize(rom.rom.containerPath) ?? rom.rom.size
                            var planned = item(destination: prefix + gameFile + ".chd", entry: entry, rom: rom, path: rom.rom.containerPath, action: .convert, size: romSize, notes: notes, target: target, environment: environment)
                            planned.members = [member(rom, name: sanitize(rom.datRomName ?? (rom.rom.containerPath as NSString).lastPathComponent))]
                            add(planned)
                        }
                    } else if settings.format == .zip || settings.format == .sevenZip, !entry.isUnknown, !isDisc {
                        let ext = settings.format == .zip ? "zip" : "7z"
                        for rom in group {
                            let romSize = environment.sourceSize(rom.rom.containerPath) ?? rom.rom.size
                            var planned = item(destination: prefix + gameFile + "." + ext, entry: entry, rom: rom, path: rom.rom.containerPath, action: .compress, size: romSize, notes: notes, target: target, environment: environment)
                            planned.members = [member(rom, name: sanitize(rom.datRomName ?? (rom.rom.containerPath as NSString).lastPathComponent))]
                            add(planned)
                        }
                    } else {
                        for rom in group {
                            let name = sanitize(rom.datRomName ?? (rom.rom.containerPath as NSString).lastPathComponent)
                            let romSize = environment.sourceSize(rom.rom.containerPath) ?? rom.rom.size
                            var planned = item(destination: prefix + name, entry: entry, rom: rom, path: rom.rom.containerPath, action: .copy, size: romSize, notes: notes, target: target, environment: environment)
                            if rom.rom.level == .full, romSize == rom.rom.size {
                                planned.expectedCRC32 = rom.rom.hashes.crc32Hex
                                planned.expectedSHA1 = rom.rom.hashes.sha1
                            }
                            add(planned)
                        }
                    }
                }
            }
        }

        // Images des jeux retenus (F-11, F-13), dans la disposition du profil.
        for entry in entries.sorted(by: { $0.name < $1.name }) where included.contains(entry.name) && !entry.isUnknown {
            for item in mediaItems(for: entry, gameFile: sanitize(entry.name), files: media[entry.name] ?? [], settings: settings, base: base, systemFolder: systemFolder, target: target, environment: environment) {
                add(item)
            }
        }

        // BIOS trouvés (F-15), sous leur nom attendu.
        if settings.copyBios, let bios = report.bios {
            for status in bios where status.state == .present || status.state == .presentUnverified {
                guard let path = status.foundPath else { continue }
                let destination = settings.profile.biosRoot + "/" + status.entry.fileName
                let size = environment.sourceSize(path) ?? 0
                let state = Self.status(forDestination: destination, size: size, target: target, environment: environment)
                add(PlannedItem(destination: destination, gameName: nil, sourceID: nil, sourcePath: path, action: .copy, status: state, size: size, isBios: true))
            }
        }

        let sorted = items.values.sorted { $0.destination < $1.destination }
        return CopyPlan(targetPath: target, systemFolder: systemFolder, items: sorted, warnings: warnings, settings: settings)
    }

    /// Une image par type copié : la première de ce type (sources locales avant le cache, par ordre de chemin).
    static func mediaItems(for entry: GameEntry, gameFile: String, files: [MediaFile], settings: OutputSettings, base: String, systemFolder: String, target: String, environment: PlanningEnvironment) -> [PlannedItem] {
        guard settings.copyMedia, !files.isEmpty else { return [] }
        var items: [PlannedItem] = []
        for kind in MediaKind.allCases where settings.mediaKinds.contains(kind) {
            guard let file = files.first(where: { $0.kind == kind }),
                  let destination = settings.profile.mediaDestination(kind: kind, base: base, systemFolder: systemFolder, gameFile: gameFile, fileExtension: file.fileExtension) else { continue }
            let size = file.entryName == nil ? (environment.sourceSize(file.path) ?? file.size) : file.size
            items.append(PlannedItem(
                destination: destination, gameName: entry.name, sourceID: file.folderID, sourcePath: file.path,
                action: file.entryName == nil ? .copy : .extract,
                status: status(forDestination: destination, size: size, target: target, environment: environment),
                size: size, notes: [.media],
                members: file.entryName.map { [PlannedMember(sourcePath: file.path, entryName: $0, container: .zip, name: (destination as NSString).lastPathComponent, size: file.size)] } ?? []
            ))
        }
        return items
    }

    private static func item(destination: String, entry: GameEntry, rom: AnalyzedRom, path: String, action: PlannedAction, size: Int64, notes: [PlannedNote], target: String, environment: PlanningEnvironment) -> PlannedItem {
        PlannedItem(
            destination: destination,
            gameName: entry.name,
            sourceID: rom.rom.sourceID,
            sourcePath: path,
            action: action,
            status: status(forDestination: destination, size: size, target: target, environment: environment),
            size: size,
            notes: notes
        )
    }

    static func status(forDestination destination: String, size: Int64, target: String, environment: PlanningEnvironment) -> PlannedStatus {
        guard let existing = environment.destinationSize((target as NSString).appendingPathComponent(destination)) else { return .new }
        return existing == size ? .exists : .conflict
    }

    /// Sous-dossiers de classement (F-33) : lettre du titre (« # » hors lettres), région principale.
    static func subfolder(for entry: GameEntry, components: [FolderComponent]) -> String {
        components.map { component in
            switch component {
            case .letter:
                let first = entry.parsed.title.trimmingCharacters(in: .whitespaces).first
                if let first, first.isLetter { return String(first).uppercased().folding(options: .diacriticInsensitive, locale: nil) }
                return "#"
            case .region:
                return entry.parsed.regions.first ?? "Other"
            case .publisher:
                return sanitize(entry.publisher ?? "Other")
            case .year:
                return entry.year.map { String($0.prefix(4)) } ?? "Other"
            }
        }.joined(separator: "/")
    }

    /// Nom de fichier sûr : « / » et « : » remplacés (seuls caractères interdits ou ambigus sur macOS).
    static func sanitize(_ name: String) -> String {
        name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }
}
