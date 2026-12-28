import Foundation

/// Statut d'une rom trouvée, après comparaison au DAT.
public enum RomStatus: String, Codable, Sendable, CaseIterable {
    /// Empreinte et nom conformes au DAT.
    case matched
    /// Empreinte reconnue, nom différent du DAT (F-26 : identification par empreinte).
    case misnamed
    /// Empreinte absente du DAT.
    case unknown
}

/// Une rom analysée : la rom trouvée et son rapprochement au DAT.
public struct AnalyzedRom: Codable, Identifiable, Sendable, Equatable {
    public var rom: ScannedRom
    public var status: RomStatus
    /// Jeu du DAT reconnu.
    public var gameName: String?
    /// Nom officiel de la rom dans le DAT.
    public var datRomName: String?
    /// L'empreinte reconnue est celle calculée sans en-tête (F-29).
    public var matchedWithoutHeader: Bool
    /// Nombre total d'exemplaires de cette rom du DAT trouvés dans les sources (1 = unique).
    public var copies: Int
    /// Autres jeux du DAT, complets grâce à ce même contenu et sans fichier à leur nom (C6).
    public var alsoIn: [GameRomReference]?

    public var id: UUID { rom.id }

    public init(rom: ScannedRom, status: RomStatus, gameName: String? = nil, datRomName: String? = nil, matchedWithoutHeader: Bool = false, copies: Int = 1) {
        self.rom = rom
        self.status = status
        self.gameName = gameName
        self.datRomName = datRomName
        self.matchedWithoutHeader = matchedWithoutHeader
        self.copies = copies
    }

    public var isDuplicate: Bool { copies > 1 }

    /// Cette rom vue comme celle du jeu demandé : sous le nom que le DAT lui donne dans ce jeu.
    /// Plusieurs valeurs si le jeu utilise ce contenu plusieurs fois.
    public func credits(forGame game: String) -> [AnalyzedRom] {
        let others = (alsoIn ?? []).filter { $0.gameName == game }.map { reference in
            var copy = self
            copy.gameName = reference.gameName
            copy.datRomName = reference.romName
            copy.status = .misnamed
            copy.alsoIn = nil
            return copy
        }
        return (gameName == game || others.isEmpty ? [self] : []) + others
    }
}

/// Une rom d'un jeu du DAT.
public struct GameRomReference: Codable, Sendable, Equatable {
    public var gameName: String
    public var romName: String
}

/// Une rom du DAT absente des sources.
public struct MissingRom: Codable, Identifiable, Sendable, Equatable {
    public var gameName: String
    public var romName: String
    public var size: Int64?
    public var crc32: String?
    public var sha1: String?

    public var id: String { gameName + "/" + romName }

    public init(gameName: String, romName: String, size: Int64? = nil, crc32: String? = nil, sha1: String? = nil) {
        self.gameName = gameName
        self.romName = romName
        self.size = size
        self.crc32 = crc32
        self.sha1 = sha1
    }
}

/// Comptes du rapport.
public struct AnalysisSummary: Codable, Sendable, Equatable {
    public var matched = 0
    public var misnamed = 0
    public var unknown = 0
    /// Roms du DAT absentes.
    public var missing = 0
    /// Exemplaires en trop (une rom présente trois fois compte deux doublons).
    public var duplicates = 0
    public var gamesTotal = 0
    public var gamesComplete = 0
    public var gamesPartial = 0
    public var gamesMissing = 0

    public init() {}

    public var identified: Int { matched + misnamed }
}

/// Rapport d'analyse d'un projet (F-25 : produit sans aucune écriture hors du dossier de l'application).
public struct AnalysisReport: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var projectID: UUID
    public var date: Date
    public var level: ScanLevel
    public var datID: UUID?
    public var datName: String?
    public var datVersion: String?
    public var roms: [AnalyzedRom]
    public var missing: [MissingRom]
    public var issues: [ScanIssue]
    /// Contrôle des BIOS du système (F-08) ; `nil` si le système n'est pas connu de la table.
    public var bios: [BiosStatus]?
    /// Analyse des sets arcade (lot 5) ; `nil` pour un DAT de console.
    public var arcade: ArcadeAnalysis?
    /// Dossiers analysés (sources et BIOS) au moment du rapport, pour savoir s'il est périmé (avenant 1.4, P-10).
    /// `nil` pour un rapport antérieur.
    public var sourceSignature: String?
    public var summary: AnalysisSummary
    public var filesScanned: Int
    public var cacheHits: Int
    public var duration: TimeInterval
    public var wasCancelled: Bool

    public init(projectID: UUID, date: Date = Date(), level: ScanLevel, datID: UUID? = nil, datName: String? = nil, datVersion: String? = nil, roms: [AnalyzedRom], missing: [MissingRom], issues: [ScanIssue], bios: [BiosStatus]? = nil, arcade: ArcadeAnalysis? = nil, summary: AnalysisSummary, filesScanned: Int, cacheHits: Int, duration: TimeInterval, wasCancelled: Bool) {
        self.schemaVersion = Self.currentSchemaVersion
        self.projectID = projectID
        self.date = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
        self.level = level
        self.datID = datID
        self.datName = datName
        self.datVersion = datVersion
        self.roms = roms
        self.missing = missing
        self.issues = issues
        self.bios = bios
        self.arcade = arcade
        self.summary = summary
        self.filesScanned = filesScanned
        self.cacheHits = cacheHits
        self.duration = duration
        self.wasCancelled = wasCancelled
    }

    /// Le rapport a été produit avec un DAT.
    public var hasDat: Bool { datID != nil }
    public var isArcade: Bool { arcade != nil }

    /// Construit un rapport à partir d'un résultat de scan, avec ou sans DAT. Les fichiers des
    /// dossiers BIOS ne sont pas comparés au DAT ; les BIOS sont cherchés dans tous les fichiers.
    public static func make(projectID: UUID, scan: ScanResult, dat: DatFile?, datID: UUID?, date: Date = Date(), sourceSignature: String? = nil) -> AnalysisReport {
        var report = makeReport(projectID: projectID, scan: scan, dat: dat, datID: datID, date: date)
        report.sourceSignature = sourceSignature
        return report
    }

    private static func makeReport(projectID: UUID, scan: ScanResult, dat: DatFile?, datID: UUID?, date: Date) -> AnalysisReport {
        var match = RomMatcher.match(roms: scan.roms.filter { !$0.isBios }, against: dat)
        var bios: [BiosStatus]?
        if let datName = dat?.header.name, let system = BiosCatalog.system(forDatName: datName) {
            bios = BiosChecker.check(entries: BiosCatalog.entries(forSystem: system), roms: scan.roms)
        }
        // Arcade : l'état des jeux et les manquants tiennent compte des roms partagées (parent, BIOS,
        // périphériques), reconnues par empreinte dans n'importe quelle archive.
        var arcade: ArcadeAnalysis?
        if let dat, dat.isArcade {
            let analysis = ArcadeAnalyzer.analyze(dat: dat, roms: scan.roms)
            match.missing = analysis.missing
            match.summary.missing = analysis.missing.count
            match.summary.gamesTotal = analysis.summary.gamesTotal
            match.summary.gamesComplete = analysis.summary.gamesComplete
            match.summary.gamesPartial = analysis.summary.gamesPartial
            match.summary.gamesMissing = analysis.summary.gamesMissing
            arcade = analysis
        }
        return AnalysisReport(
            projectID: projectID,
            date: date,
            level: scan.level,
            datID: dat == nil ? nil : datID,
            datName: dat?.header.name,
            datVersion: dat?.header.version,
            roms: match.roms,
            missing: match.missing,
            issues: scan.issues,
            bios: bios,
            arcade: arcade,
            summary: match.summary,
            filesScanned: scan.filesScanned,
            cacheHits: scan.cacheHits,
            duration: scan.duration,
            wasCancelled: scan.wasCancelled
        )
    }
}

/// Conservation du dernier rapport de chaque projet dans le dossier de l'application (F-10).
public struct AnalysisStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileURL(for projectID: UUID) -> URL {
        directory.appendingPathComponent("\(projectID.uuidString).json")
    }

    public func save(_ report: AnalysisReport) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONCoding.lineEncoder.encode(report)
        try data.write(to: fileURL(for: report.projectID), options: [.atomic])
    }

    /// Efface le rapport d'un projet, s'il existe.
    public func delete(projectID: UUID) {
        try? FileManager.default.removeItem(at: fileURL(for: projectID))
    }

    /// Le rapport enregistré, ou `nil` s'il n'y en a pas ou s'il est illisible.
    public func load(projectID: UUID) -> AnalysisReport? {
        guard let data = try? Data(contentsOf: fileURL(for: projectID)),
              let report = try? JSONCoding.decoder.decode(AnalysisReport.self, from: data),
              report.schemaVersion <= AnalysisReport.currentSchemaVersion else { return nil }
        return report
    }
}
