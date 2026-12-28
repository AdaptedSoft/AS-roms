import Foundation

/// Catégorie reconnue dans le nom d'une rom (convention No-Intro / Redump), pour les exclusions (F-21).
public enum NameFlag: String, Codable, Sendable, CaseIterable, Hashable {
    case beta
    case proto
    case demo
    case sample
    case unlicensed
    case pirate
    case promo
    case bonusDisc
    case program
    case hack
    case badDump
    case aftermarket
    case homebrew
    case virtualConsole
    case kiosk
    case alternate
}

/// Genre deviné d'après le titre (F-21 : cartes, mahjong, casino, quiz…), faute de genre dans les DAT.
public enum GameGenre: String, Codable, Sendable, CaseIterable, Hashable {
    case cards
    case mahjong
    case casino
    case quiz
    case pachinko
    case board
}

/// Nom de rom décomposé : titre, régions, langues, révision, numéro de disque, étiquettes.
public struct ParsedName: Codable, Sendable, Equatable, Hashable {
    public var title: String
    public var regions: [String]
    public var languages: [String]
    public var revision: String?
    public var discNumber: Int?
    /// Groupes entre parenthèses non interprétés, dans l'ordre (ex. « Virtual Console », « SGB Enhanced »).
    public var tags: [String]
    public var flags: Set<NameFlag>
    public var genres: Set<GameGenre>

    public static let knownRegions: Set<String> = [
        "USA", "Europe", "Japan", "World", "Asia", "Australia", "Brazil", "Canada", "China", "France", "Germany",
        "Hong Kong", "Italy", "Korea", "Netherlands", "Spain", "Sweden", "Taiwan", "UK", "Russia", "Scandinavia",
        "Denmark", "Finland", "Norway", "Portugal", "Belgium", "Austria", "Switzerland", "Poland", "Greece",
        "Latin America", "Mexico", "Argentina", "New Zealand", "Israel", "Turkey", "India", "Unknown", "Export",
        "Japan, USA", "USA, Europe",
    ]

    private static let genreKeywords: [GameGenre: [String]] = [
        .cards: ["card game", "cards", "poker", "blackjack", "solitaire", "trump", "hanafuda", "koi-koi", "daifugou"],
        .mahjong: ["mahjong", "mah-jong", "jong"],
        .casino: ["casino", "trump castle", "slot machine", "slots", "roulette", "keno", "bingo"],
        .quiz: ["quiz", "trivia", "jeopardy", "wheel of fortune", "millionaire"],
        .pachinko: ["pachinko", "pachi-slot", "pachislot", "pachislo"],
        .board: ["shogi", "igo", "othello", "reversi", "chess", "backgammon", "sugoroku", "monopoly", "checkers"],
    ]

    /// Mots assez particuliers pour être reconnus à l'intérieur d'un mot composé (« Pachinkoland »).
    private static let distinctiveKeywords: Set<String> = [
        "mahjong", "mah-jong", "pachinko", "pachi-slot", "pachislo", "pachislot", "hanafuda", "koi-koi", "blackjack", "backgammon", "sugoroku",
    ]
    /// Noms propres où « Trump » n'est pas le jeu de cartes.
    private static let cardExceptions = ["trump castle", "donald trump"]

    /// Mot ou groupe de mots entier, pluriel accepté : « igo » n'est pas dans « Amigo ».
    private static func contains(_ keyword: String, in title: String) -> Bool {
        if distinctiveKeywords.contains(keyword) { return title.contains(keyword) }
        var search = title.startIndex..<title.endIndex
        while let range = title.range(of: keyword, range: search) {
            let before = range.lowerBound == title.startIndex ? nil : title[title.index(before: range.lowerBound)]
            var rest = title[range.upperBound...]
            if rest.first == "s" { rest = rest.dropFirst() }
            let startsWord = !(before.map { $0.isLetter || $0.isNumber } ?? false)
            let endsWord = !(rest.first.map { $0.isLetter || $0.isNumber } ?? false)
            if startsWord, endsWord { return true }
            search = range.upperBound..<title.endIndex
        }
        return false
    }

    /// Décompose « Titre (Région) (Langues) (Rev 1) (Beta) [b] ».
    public static func parse(_ name: String) -> ParsedName {
        // Extension retirée seulement si c'en est une (courte, alphanumérique, en fin de nom) :
        // « Jeu (v1.1) » n'en a pas, « Jeu (Europe).nes » si.
        var base = name
        let ext = (name as NSString).pathExtension
        if !ext.isEmpty, ext.count <= 4, ext.allSatisfy({ $0.isLetter || $0.isNumber }), !name.hasSuffix(")"), !name.hasSuffix("]") {
            base = (name as NSString).deletingPathExtension
        }
        if base.isEmpty { base = name }
        var isBadDump = false
        // Crochets : [b] mauvais dump, [!] vérifié (GoodTools / TOSEC)
        var bracketTags: [String] = []
        base = extract(from: base, open: "[", close: "]") { bracketTags.append($0) }
        if bracketTags.contains(where: isBadDumpTag) { isBadDump = true }
        var groups: [String] = []
        let title = extract(from: base, open: "(", close: ")") { groups.append($0) }.trimmingCharacters(in: .whitespaces)

        var parsed = ParsedName(title: title, regions: [], languages: [], revision: nil, discNumber: nil, tags: [], flags: [], genres: [])
        if isBadDump { parsed.flags.insert(.badDump) }
        for group in groups {
            let trimmed = group.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if parsed.regions.isEmpty, !parts.isEmpty, parts.allSatisfy({ knownRegions.contains($0) }) {
                parsed.regions = parts
                continue
            }
            if parsed.languages.isEmpty, !parts.isEmpty, parts.allSatisfy({ isLanguageCode($0) }), parts.count > 1 || parts[0].count == 2 && parts[0] != parsed.regions.first {
                // Langues : codes à deux lettres « En,Fr,De » ; une seule langue n'est écrite que si distincte de la région.
                parsed.languages = parts.map { String($0.prefix(2)) }
                continue
            }
            let lower = trimmed.lowercased()
            if lower.hasPrefix("rev ") || lower.hasPrefix("rev") && trimmed.count <= 6 || (lower.hasPrefix("v") && trimmed.dropFirst().first?.isNumber == true) {
                parsed.revision = trimmed
                continue
            }
            if lower.hasPrefix("disc ") || lower.hasPrefix("disk ") {
                parsed.discNumber = Int(trimmed.split(separator: " ").last.flatMap { String($0) } ?? "")
                continue
            }
            if let flag = flag(for: lower) {
                parsed.flags.insert(flag)
                continue
            }
            parsed.tags.append(trimmed)
        }
        parsed.genres = genres(in: title)
        return parsed
    }

    /// Décompose une description MAME : « Street Fighter II: The World Warrior (World 910522) »,
    /// « Metal Slug (NGM-2003 ~ NGH-2003) », « Pac-Man (Midway, bootleg) ». Les régions (« US » → « USA »,
    /// « Euro » → « Europe »…) et quelques étiquettes (bootleg, prototype, hack) sont reconnues ; une date
    /// de version (910522) devient la révision ; le reste va dans les étiquettes.
    public static func parseArcade(_ description: String) -> ParsedName {
        var groups: [String] = []
        let title = extract(from: description, open: "(", close: ")") { groups.append($0) }.trimmingCharacters(in: .whitespaces)
        var parsed = ParsedName(title: title, regions: [], languages: [], revision: nil, discNumber: nil, tags: [], flags: [], genres: [])
        for group in groups {
            let parts = group.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var leftovers: [String] = []
            for part in parts {
                let lower = part.lowercased()
                if let flag = arcadeFlag(for: lower) {
                    parsed.flags.insert(flag)
                    continue
                }
                var words = part.split(separator: " ").map(String.init)
                // Région en tête, éventuellement suivie d'une date ou d'une version (« World 910522 », « Japan v1.1 »).
                var region: String?
                for length in stride(from: min(2, words.count), through: 1, by: -1) {
                    let candidate = words.prefix(length).joined(separator: " ")
                    if let known = arcadeRegion(candidate) {
                        region = known
                        words.removeFirst(length)
                        break
                    }
                }
                if let region {
                    if !parsed.regions.contains(region) { parsed.regions.append(region) }
                }
                let rest = words.joined(separator: " ")
                if rest.isEmpty { continue }
                let restLower = rest.lowercased()
                if parsed.revision == nil, isArcadeRevision(restLower) {
                    parsed.revision = rest
                } else if region == nil, isArcadeRevision(lower) {
                    parsed.revision = part
                } else {
                    leftovers.append(rest)
                }
            }
            if !leftovers.isEmpty { parsed.tags.append(leftovers.joined(separator: ", ")) }
        }
        parsed.genres = genres(in: title)
        return parsed
    }

    private static let arcadeRegionAliases: [String: String] = [
        "us": "USA", "usa": "USA", "u.s.": "USA", "euro": "Europe", "europe": "Europe", "japan": "Japan", "jpn": "Japan",
        "world": "World", "asia": "Asia", "korea": "Korea", "hispanic": "Latin America", "brazil": "Brazil", "italy": "Italy",
        "germany": "Germany", "german": "Germany", "france": "France", "french": "France", "spain": "Spain", "spanish": "Spain",
        "uk": "UK", "taiwan": "Taiwan", "china": "China", "hong kong": "Hong Kong", "export": "Export", "oceania": "Australia",
        "australia": "Australia", "canada": "Canada", "netherlands": "Netherlands", "sweden": "Sweden", "russia": "Russia",
        "italian": "Italy", "japanese": "Japan", "english": "World", "south america": "Latin America", "mexico": "Mexico",
    ]

    private static func arcadeRegion(_ text: String) -> String? {
        arcadeRegionAliases[text.lowercased()]
    }

    private static func arcadeFlag(for part: String) -> NameFlag? {
        if part.hasPrefix("bootleg") || part.hasSuffix(" bootleg") || part.contains("bootleg ") { return .pirate }
        if part.hasPrefix("prototype") || part.hasPrefix("proto") { return .proto }
        if part.hasPrefix("hack") || part.hasSuffix(" hack") { return .hack }
        if part.hasPrefix("demo") { return .demo }
        if part.hasPrefix("location test") || part.hasPrefix("beta") { return .beta }
        if part.hasPrefix("homebrew") { return .homebrew }
        return nil
    }

    /// « 910522 », « v1.1 », « ver 1.3 », « rev a », « version 2 », « 1.0 ».
    private static func isArcadeRevision(_ text: String) -> Bool {
        if text.allSatisfy({ $0.isNumber }), text.count >= 4 { return true }
        if text.hasPrefix("rev ") || text.hasPrefix("rev.") || text.hasPrefix("ver ") || text.hasPrefix("ver.") || text.hasPrefix("version ") { return true }
        if text.hasPrefix("v"), let second = text.dropFirst().first, second.isNumber { return true }
        if let first = text.first, first.isNumber, text.contains(".") { return true }
        return false
    }

    private static func flag(for group: String) -> NameFlag? {
        if group.hasPrefix("beta") { return .beta }
        if group.hasPrefix("proto") { return .proto }
        if group.hasPrefix("demo") || group.contains("demo ") || group.hasSuffix(" demo") { return .demo }
        if group.hasPrefix("sample") { return .sample }
        if group == "unl" || group.hasPrefix("unlicensed") { return .unlicensed }
        if group.hasPrefix("pirate") { return .pirate }
        if group.hasPrefix("promo") { return .promo }
        if group.contains("bonus disc") || group.contains("bonus cd") { return .bonusDisc }
        if group.hasPrefix("program") || group == "test program" || group.hasSuffix(" program") || group == "utility" { return .program }
        if group.hasPrefix("hack") { return .hack }
        if group.hasPrefix("aftermarket") { return .aftermarket }
        if group.hasPrefix("homebrew") { return .homebrew }
        if group.contains("virtual console") { return .virtualConsole }
        if group.hasPrefix("kiosk") { return .kiosk }
        if group == "alt" || group.hasPrefix("alt ") || group.hasPrefix("alt)") { return .alternate }
        return nil
    }

    private static func isLanguageCode(_ value: String) -> Bool {
        // « En », « Fr », « Zh-Hans », « Pt-BR »
        let main = value.split(separator: "-").first.map(String.init) ?? value
        guard main.count == 2, let first = main.first, let second = main.last else { return false }
        return first.isUppercase && second.isLowercase
    }

    /// « [b] », « [b1] » ; pas « [BIOS] ».
    private static func isBadDumpTag(_ tag: String) -> Bool {
        tag.first?.lowercased() == "b" && tag.dropFirst().allSatisfy(\.isNumber)
    }

    private static func genres(in title: String) -> Set<GameGenre> {
        let lower = title.lowercased()
        let withoutNames = cardExceptions.reduce(lower) { $0.replacingOccurrences(of: $1, with: "") }
        var result = Set<GameGenre>()
        for (genre, keywords) in genreKeywords where keywords.contains(where: { contains($0, in: genre == .cards ? withoutNames : lower) }) {
            result.insert(genre)
        }
        return result
    }

    /// Retire les groupes délimités et les transmet ; renvoie le texte restant.
    private static func extract(from text: String, open: Character, close: Character, _ handler: (String) -> Void) -> String {
        var remaining = ""
        var depth = 0
        var current = ""
        for character in text {
            if character == open {
                depth += 1
                if depth == 1 { current = ""; continue }
            } else if character == close, depth > 0 {
                depth -= 1
                if depth == 0 { handler(current); continue }
            }
            if depth > 0 { current.append(character) } else { remaining.append(character) }
        }
        return remaining.replacingOccurrences(of: "  ", with: " ")
    }
}
