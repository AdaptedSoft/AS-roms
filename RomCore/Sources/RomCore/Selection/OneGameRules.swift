import Foundation

/// Critère de la règle « une version par jeu » (F-06, F-22), classés dans l'ordre choisi.
public enum OneGameCriterion: String, Codable, Sendable, CaseIterable, Hashable {
    case region
    case language
    case videoStandard
    case verified
    case complete
    case revision
}

/// Standard vidéo préféré, déduit des régions (F-22).
public enum VideoStandard: String, Codable, Sendable, CaseIterable, Hashable {
    case pal
    case ntsc

    /// Régions diffusées en PAL (hors « World » et « Unknown », compatibles avec les deux).
    public static let palRegions: Set<String> = [
        "Europe", "France", "Germany", "Italy", "Spain", "UK", "Netherlands", "Sweden", "Scandinavia", "Denmark",
        "Finland", "Norway", "Portugal", "Belgium", "Austria", "Switzerland", "Poland", "Greece", "Australia",
        "New Zealand", "Russia", "India", "Israel", "Turkey", "China", "Hong Kong", "Argentina",
    ]
    public static let ntscRegions: Set<String> = ["USA", "Japan", "Canada", "Korea", "Taiwan", "Mexico", "Latin America", "Brazil", "Asia"]

    /// Standard d'une rom d'après ses régions ; `nil` si indéterminé ou compatible avec les deux.
    public static func standard(forRegions regions: [String]) -> VideoStandard? {
        let pal = regions.contains { palRegions.contains($0) }
        let ntsc = regions.contains { ntscRegions.contains($0) }
        switch (pal, ntsc) {
        case (true, false): return .pal
        case (false, true): return .ntsc
        default: return nil
        }
    }
}

/// Préréglages (F-22) : ordre des régions, des langues et standard vidéo.
public enum SelectionPreset: String, Codable, Sendable, CaseIterable, Hashable {
    case france
    case europe
    case usa
    case japan

    public var regions: [String] {
        switch self {
        case .france: ["France", "Europe", "World", "USA", "Japan"]
        case .europe: ["Europe", "World", "USA", "Japan"]
        case .usa: ["USA", "World", "Europe", "Japan"]
        case .japan: ["Japan", "World", "USA", "Europe"]
        }
    }

    public var languages: [String] {
        switch self {
        case .france: ["Fr", "En"]
        case .europe: ["En", "Fr", "De", "Es", "It"]
        case .usa: ["En"]
        case .japan: ["Ja", "En"]
        }
    }

    public var videoStandard: VideoStandard {
        switch self {
        case .france, .europe: .pal
        case .usa, .japan: .ntsc
        }
    }
}

/// Règles « une version par jeu » d'un projet (F-06, F-22), enregistrées avec lui.
public struct OneGameRules: Codable, Sendable, Equatable {
    public var enabled: Bool
    /// Préréglage appliqué ; `nil` dès que l'utilisateur modifie régions, langues ou standard.
    public var preset: SelectionPreset?
    /// Critères dans l'ordre d'importance.
    public var criteria: [OneGameCriterion]
    /// Régions préférées, de la plus à la moins souhaitée.
    public var regions: [String]
    /// Langues préférées (codes « Fr », « En »…), de la plus à la moins souhaitée.
    public var languages: [String]
    public var videoStandard: VideoStandard
    /// Noms de jeux (sans numéro de disque) toujours gardés, quelles que soient les règles.
    public var alwaysKeep: Set<String>
    /// Noms de jeux toujours exclus ; l'emporte sur « toujours garder ».
    public var alwaysExclude: Set<String>

    public static let defaultCriteria: [OneGameCriterion] = [.region, .language, .videoStandard, .verified, .complete, .revision]

    public init(enabled: Bool = true, preset: SelectionPreset? = .france, criteria: [OneGameCriterion] = OneGameRules.defaultCriteria, regions: [String]? = nil, languages: [String]? = nil, videoStandard: VideoStandard? = nil, alwaysKeep: Set<String> = [], alwaysExclude: Set<String> = []) {
        let base = preset ?? .france
        self.enabled = enabled
        self.preset = preset
        self.criteria = criteria
        self.regions = regions ?? base.regions
        self.languages = languages ?? base.languages
        self.videoStandard = videoStandard ?? base.videoStandard
        self.alwaysKeep = alwaysKeep
        self.alwaysExclude = alwaysExclude
    }

    /// Applique un préréglage (régions, langues, standard) en conservant critères et exceptions.
    public mutating func apply(_ preset: SelectionPreset) {
        self.preset = preset
        regions = preset.regions
        languages = preset.languages
        videoStandard = preset.videoStandard
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, preset, criteria, regions, languages, videoStandard, alwaysKeep, alwaysExclude
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let preset = try container.decodeIfPresent(SelectionPreset.self, forKey: .preset)
        let base = preset ?? .france
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.preset = preset
        var criteria = try container.decodeIfPresent([OneGameCriterion].self, forKey: .criteria) ?? Self.defaultCriteria
        // Un critère manquant (ajouté après coup) est replacé en fin de liste.
        for criterion in Self.defaultCriteria where !criteria.contains(criterion) { criteria.append(criterion) }
        self.criteria = criteria
        regions = try container.decodeIfPresent([String].self, forKey: .regions) ?? base.regions
        languages = try container.decodeIfPresent([String].self, forKey: .languages) ?? base.languages
        videoStandard = try container.decodeIfPresent(VideoStandard.self, forKey: .videoStandard) ?? base.videoStandard
        alwaysKeep = try container.decodeIfPresent(Set<String>.self, forKey: .alwaysKeep) ?? []
        alwaysExclude = try container.decodeIfPresent(Set<String>.self, forKey: .alwaysExclude) ?? []
    }
}

/// Regroupement des jeux en familles et versions pour la règle 1G1R.
public enum GameFamilies {
    /// Nom d'un jeu sans son numéro de disque : « Jeu (Europe) (Disc 2) » → « Jeu (Europe) ».
    public static func versionKey(_ name: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\s*\((Disc|Disk|CD|Side|Tape|Cart|Cartridge)\s+[^)]*\)"#, options: [.caseInsensitive]) else { return name }
        let range = NSRange(name.startIndex..., in: name)
        return regex.stringByReplacingMatches(in: name, range: range, withTemplate: "")
    }

    /// Titre normalisé pour regrouper sans lien parent/clone (DAT Redump, par exemple).
    public static func normalizedTitle(_ parsed: ParsedName) -> String {
        parsed.title.lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Clé de famille d'un jeu : le parent du DAT quand le DAT en fournit, sinon le titre normalisé.
    public static func familyKey(_ entry: GameEntry, datHasCloneLinks: Bool) -> String {
        if datHasCloneLinks {
            return versionKey(entry.cloneOf ?? entry.name)
        }
        return normalizedTitle(entry.parsed)
    }
}

/// Classement d'une version selon les critères (plus petit = préféré).
struct VersionScore: Comparable {
    var components: [Int]
    var tieBreaker: String

    static func < (lhs: VersionScore, rhs: VersionScore) -> Bool {
        if lhs.components != rhs.components {
            return lhs.components.lexicographicallyPrecedes(rhs.components)
        }
        return lhs.tieBreaker < rhs.tieBreaker
    }
}

extension OneGameRules {
    /// Langue implicite d'une région quand le nom n'en précise aucune (convention No-Intro).
    static let impliedLanguage: [String: String] = [
        "USA": "En", "UK": "En", "Australia": "En", "Canada": "En", "New Zealand": "En", "World": "En", "Europe": "En",
        "Japan": "Ja", "France": "Fr", "Germany": "De", "Spain": "Es", "Italy": "It", "Netherlands": "Nl", "Brazil": "Pt",
        "Portugal": "Pt", "Sweden": "Sv", "Denmark": "Da", "Norway": "No", "Finland": "Fi", "Korea": "Ko", "China": "Zh",
        "Taiwan": "Zh", "Hong Kong": "Zh", "Russia": "Ru", "Poland": "Pl", "Greece": "El", "Mexico": "Es", "Latin America": "Es",
        "Argentina": "Es", "Israel": "He", "Turkey": "Tr",
    ]

    func regionScore(_ parsed: ParsedName) -> Int {
        parsed.regions.compactMap { regions.firstIndex(of: $0) }.min() ?? regions.count
    }

    func languageScore(_ parsed: ParsedName) -> Int {
        let explicit = parsed.languages.compactMap { languages.firstIndex(of: $0) }.min()
        if let explicit { return explicit }
        if !parsed.languages.isEmpty { return languages.count }
        let implied = parsed.regions.compactMap { Self.impliedLanguage[$0] }.compactMap { languages.firstIndex(of: $0) }.min()
        return implied ?? languages.count
    }

    func videoScore(_ parsed: ParsedName) -> Int {
        guard let standard = VideoStandard.standard(forRegions: parsed.regions) else { return 0 }
        return standard == videoStandard ? 0 : 1
    }

    /// Révision sous forme comparable : « Rev 2 » → [2], « v1.1 » → [1, 1], « Rev B » → [2], aucune → [0].
    static func revisionNumbers(_ revision: String?) -> [Int] {
        guard let revision else { return [0] }
        let lower = revision.lowercased()
        let body: Substring = lower.hasPrefix("rev") ? revision.dropFirst(3) : (lower.hasPrefix("v") ? revision.dropFirst(1) : Substring(revision))
        let trimmed = body.trimmingCharacters(in: .whitespaces)
        var numbers: [Int] = []
        var current = ""
        for character in trimmed {
            if character.isNumber {
                current.append(character)
            } else {
                if !current.isEmpty { numbers.append(Int(current) ?? 0); current = "" }
                // Lettre seule après « Rev » : A = 1, B = 2…
                if character.isLetter, trimmed.count == 1, let scalar = character.uppercased().unicodeScalars.first?.value {
                    numbers.append(Int(scalar) - 64)
                }
            }
        }
        if !current.isEmpty { numbers.append(Int(current) ?? 0) }
        return numbers.isEmpty ? [0] : numbers
    }
}
