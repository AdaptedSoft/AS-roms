import Foundation

/// Type de descripteur d'un jeu disque.
public enum DiscKind: String, Codable, Sendable, CaseIterable {
    case cue
    case gdi
    case ccd
    case iso
    case chd

    public init?(fileExtension: String) {
        self.init(rawValue: fileExtension.lowercased())
    }
}

/// Une piste décrite par un .cue ou un .gdi.
public struct DiscTrack: Sendable, Equatable {
    public var number: Int
    public var fileName: String
    /// Mode (« MODE1/2352 », « AUDIO ») ou taille de secteur pour le .gdi.
    public var mode: String

    public init(number: Int, fileName: String, mode: String) {
        self.number = number
        self.fileName = fileName
        self.mode = mode
    }
}

/// Contenu d'un descripteur : les fichiers qu'il référence.
public struct DiscDescriptor: Sendable, Equatable {
    public var kind: DiscKind
    public var tracks: [DiscTrack]

    /// Noms de fichiers référencés, sans doublon, dans l'ordre.
    public var fileNames: [String] {
        var seen = Set<String>()
        return tracks.compactMap { seen.insert($0.fileName).inserted ? $0.fileName : nil }
    }

    // MARK: - Lecture

    /// Lit un .cue ou un .gdi ; pour un .ccd, les fichiers sont déduits du nom (`.img`, `.sub`).
    public static func parse(_ text: String, kind: DiscKind, baseName: String) -> DiscDescriptor {
        switch kind {
        case .cue: parseCue(text)
        case .gdi: parseGdi(text)
        case .ccd: DiscDescriptor(kind: .ccd, tracks: [
            DiscTrack(number: 1, fileName: baseName + ".img", mode: "IMG"),
            DiscTrack(number: 1, fileName: baseName + ".sub", mode: "SUB"),
        ])
        case .iso, .chd: DiscDescriptor(kind: kind, tracks: [])
        }
    }

    /// Format .cue : lignes `FILE "nom" BINARY` suivies de `TRACK nn MODE`.
    static func parseCue(_ text: String) -> DiscDescriptor {
        var tracks: [DiscTrack] = []
        var currentFile: String?
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let upper = line.uppercased()
            if upper.hasPrefix("FILE ") {
                currentFile = unquote(String(line.dropFirst(5)), droppingLastWord: true)
            } else if upper.hasPrefix("TRACK ") {
                let parts = line.split(separator: " ", omittingEmptySubsequences: true)
                guard parts.count >= 2, let number = Int(parts[1]), let file = currentFile else { continue }
                let mode = parts.count >= 3 ? String(parts[2]) : ""
                tracks.append(DiscTrack(number: number, fileName: file, mode: mode))
            }
        }
        return DiscDescriptor(kind: .cue, tracks: tracks)
    }

    /// Format .gdi : première ligne = nombre de pistes, puis `n lba type taille "fichier" offset`.
    static func parseGdi(_ text: String) -> DiscDescriptor {
        var tracks: [DiscTrack] = []
        for rawLine in text.components(separatedBy: .newlines).dropFirst() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let fileName: String
            let head: [Substring]
            if let quoteStart = line.firstIndex(of: "\""), let quoteEnd = line[line.index(after: quoteStart)...].firstIndex(of: "\"") {
                fileName = String(line[line.index(after: quoteStart)..<quoteEnd])
                head = line[..<quoteStart].split(separator: " ", omittingEmptySubsequences: true)
            } else {
                let parts = line.split(separator: " ", omittingEmptySubsequences: true)
                guard parts.count >= 5 else { continue }
                fileName = String(parts[parts.count - 2])
                head = Array(parts.prefix(4))
            }
            guard head.count >= 4, let number = Int(head[0]) else { continue }
            tracks.append(DiscTrack(number: number, fileName: fileName, mode: "\(head[2])/\(head[3])"))
        }
        return DiscDescriptor(kind: .gdi, tracks: tracks)
    }

    /// Retire les guillemets d'un nom ; sinon, retire le dernier mot (le type BINARY/WAVE du .cue).
    private static func unquote(_ value: String, droppingLastWord: Bool) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if let first = trimmed.firstIndex(of: "\""), let last = trimmed.lastIndex(of: "\""), first < last {
            return String(trimmed[trimmed.index(after: first)..<last])
        }
        guard droppingLastWord else { return trimmed }
        var words = trimmed.split(separator: " ", omittingEmptySubsequences: true)
        if words.count > 1 { words.removeLast() }
        return words.joined(separator: " ")
    }
}
