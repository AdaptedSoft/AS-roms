import Foundation

/// Pages de l'aide intégrée (F-35), dans l'ordre du parcours. Chaque page est un fichier texte par
/// langue embarqué dans l'application (`help-<identifiant>.md`), lu sans connexion.
public enum HelpPage: String, CaseIterable, Sendable, Identifiable, Codable {
    case gettingStarted = "getting-started"
    case principles
    case sources
    case reference
    case analysis
    case selection
    case output
    case execution
    case arcade
    case images
    case windows
    case limits
    case glossary
    case notice

    public var id: String { rawValue }

    /// Nom du fichier embarqué, sans extension.
    public var resourceName: String { "help-" + rawValue }

    /// Page d'une étape du parcours (bouton d'aide de l'étape).
    public init(step: ProjectStep) {
        switch step {
        case .sources: self = .sources
        case .reference: self = .reference
        case .analysis: self = .analysis
        case .selection: self = .selection
        case .output: self = .output
        case .execution: self = .execution
        }
    }

    /// Regroupement dans la liste de la fenêtre d'aide.
    public enum Section: String, CaseIterable, Sendable {
        case start, steps, topics, reference
    }

    public var section: Section {
        switch self {
        case .gettingStarted, .principles: .start
        case .sources, .reference, .analysis, .selection, .output, .execution: .steps
        case .arcade, .images, .windows: .topics
        case .limits, .glossary, .notice: .reference
        }
    }
}

/// Destination d'un lien interne à l'aide : `help:<page>` ou `help:<page>#<ancre>`.
public struct HelpTarget: Sendable, Equatable, Hashable {
    public static let scheme = "help"

    public var page: HelpPage
    public var anchor: String?

    public init(page: HelpPage, anchor: String? = nil) {
        self.page = page
        self.anchor = anchor
    }

    /// Lit une destination ; `nil` si ce n'est pas un lien interne valide.
    public init?(link: String) {
        guard link.hasPrefix(Self.scheme + ":") else { return nil }
        let rest = link.dropFirst(Self.scheme.count + 1)
        let parts = rest.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, let page = HelpPage(rawValue: String(first)) else { return nil }
        self.page = page
        self.anchor = parts.count > 1 && !parts[1].isEmpty ? String(parts[1]) : nil
    }

    public var link: String { Self.scheme + ":" + page.rawValue + (anchor.map { "#" + $0 } ?? "") }
}

/// Un bloc d'une page d'aide. Le texte garde sa mise en forme « en ligne » (gras, italique, code,
/// liens) au format Markdown ; l'application la rend à l'affichage.
public enum HelpBlock: Sendable, Equatable {
    /// Titre de niveau 2 ou 3, avec son ancre éventuelle (`## Titre {#ancre}`).
    case heading(level: Int, text: String, anchor: String?)
    case paragraph(String)
    case bullets([String])
    case numbered([String])
    case table(header: [String], rows: [[String]])
    /// Encadré (« > texte ») : rappel ou mise en garde.
    case note(String)
}

/// Une page d'aide lue depuis son fichier : sous-ensemble simple de Markdown (titres, paragraphes,
/// listes, tableaux, encadrés), sans HTML ni image distante.
public struct HelpDocument: Sendable, Equatable {
    public var title: String
    public var blocks: [HelpBlock]

    public init(title: String, blocks: [HelpBlock]) {
        self.title = title
        self.blocks = blocks
    }

    /// Ancres des titres, dans l'ordre.
    public var anchors: [String] {
        blocks.compactMap { block -> String? in
            guard case .heading(_, _, let anchor) = block else { return nil }
            return anchor
        }
    }

    /// Texte d'une section : les blocs qui suivent le titre portant cette ancre, jusqu'au titre suivant
    /// de même niveau ou de niveau supérieur. Sert aux bulles du glossaire.
    public func section(anchor: String) -> (title: String, blocks: [HelpBlock])? {
        guard let start = blocks.firstIndex(where: { block in
            guard case .heading(_, _, let found) = block else { return false }
            return found == anchor
        }), case .heading(let level, let title, _) = blocks[start] else { return nil }
        var result: [HelpBlock] = []
        for block in blocks[(start + 1)...] {
            if case .heading(let other, _, _) = block, other <= level { break }
            result.append(block)
        }
        return (title, result)
    }

    /// Tous les textes de la page (pour contrôler les liens).
    public var texts: [String] {
        blocks.flatMap { block -> [String] in
            switch block {
            case .heading(_, let text, _): [text]
            case .paragraph(let text), .note(let text): [text]
            case .bullets(let items), .numbered(let items): items
            case .table(let header, let rows): header + rows.flatMap { $0 }
            }
        }
    }

    /// Destinations de tous les liens `[texte](destination)` de la page.
    public var linkDestinations: [String] {
        let pattern = try! NSRegularExpression(pattern: #"\]\(([^)\s]+)\)"#)
        return texts.flatMap { text in
            pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range(at: 1), in: text)!]) }
        }
    }

    // MARK: - Lecture

    public static func parse(_ source: String) -> HelpDocument {
        var title = ""
        var blocks: [HelpBlock] = []
        var paragraph: [String] = []
        var bullets: [String] = []
        var numbered: [String] = []
        var table: [[String]] = []
        var note: [String] = []

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))); paragraph = [] }
            if !bullets.isEmpty { blocks.append(.bullets(bullets)); bullets = [] }
            if !numbered.isEmpty { blocks.append(.numbered(numbered)); numbered = [] }
            if !note.isEmpty { blocks.append(.note(note.joined(separator: " "))); note = [] }
            if !table.isEmpty {
                // La deuxième ligne d'un tableau (« --- | --- ») sépare l'en-tête des lignes.
                let rows = table.filter { row in !row.allSatisfy { cell in !cell.isEmpty && cell.allSatisfy { $0 == "-" || $0 == ":" } } }
                if let header = rows.first { blocks.append(.table(header: header, rows: Array(rows.dropFirst()))) }
                table = []
            }
        }

        for rawLine in source.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("# ") {
                flush()
                title = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("## ") || line.hasPrefix("### ") {
                flush()
                let level = line.hasPrefix("### ") ? 3 : 2
                var text = String(line.dropFirst(level + 1)).trimmingCharacters(in: .whitespaces)
                var anchor: String?
                if text.hasSuffix("}"), let open = text.range(of: "{#", options: .backwards) {
                    anchor = String(text[open.upperBound...].dropLast())
                    text = String(text[..<open.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
                blocks.append(.heading(level: level, text: text, anchor: anchor))
            } else if line.hasPrefix("- ") {
                if bullets.isEmpty { flush() }
                bullets.append(String(line.dropFirst(2)))
            } else if let item = numberedItem(line) {
                if numbered.isEmpty { flush() }
                numbered.append(item)
            } else if line.hasPrefix("|") {
                if table.isEmpty { flush() }
                var cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
                if cells.first == "" { cells.removeFirst() }
                if cells.last == "" { cells.removeLast() }
                table.append(cells)
            } else if line.hasPrefix(">") {
                if note.isEmpty { flush() }
                note.append(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
            } else if !bullets.isEmpty {
                // Suite d'une puce sur la ligne suivante.
                bullets[bullets.count - 1] += " " + line
            } else if !numbered.isEmpty {
                numbered[numbered.count - 1] += " " + line
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return HelpDocument(title: title, blocks: blocks)
    }

    /// « 1. texte » → « texte ».
    private static func numberedItem(_ line: String) -> String? {
        guard let dot = line.firstIndex(of: "."), dot != line.startIndex,
              line[..<dot].allSatisfy(\.isNumber), line.index(after: dot) < line.endIndex,
              line[line.index(after: dot)] == " " else { return nil }
        return String(line[line.index(dot, offsetBy: 2)...])
    }
}
