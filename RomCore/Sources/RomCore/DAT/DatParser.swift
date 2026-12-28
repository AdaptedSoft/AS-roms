import Foundation

public enum DatParserError: Error, Equatable, LocalizedError {
    case notADatFile
    case malformed(String)
    /// Le fichier s'arrête avant sa fin : coupé à la source ou pendant le téléchargement (I8).
    case truncated

    public var errorDescription: String? {
        switch self {
        case .notADatFile: CoreText.text("error.dat.notADat")
        case .malformed(let message): CoreText.text("error.dat.malformed %@", message)
        case .truncated: CoreText.text("error.dat.truncated")
        }
    }
}

/// Lecteur des DAT au format XML Logiqx (No-Intro, Redump, TOSEC, FBNeo) et MAME `-listxml`.
/// Analyse en flux (SAX), sans charger d'arbre XML en mémoire.
public enum DatParser {
    /// Lit tout le DAT.
    public static func parse(_ data: Data) throws -> DatFile {
        let delegate = Delegate(headerOnly: false)
        return try run(delegate, data: data)
    }

    /// Lit tout le DAT depuis un fichier, en flux (un -listxml MAME pèse plusieurs centaines de Mo).
    public static func parse(contentsOf url: URL) throws -> DatFile {
        guard let parser = XMLParser(contentsOf: url) else { throw DatParserError.malformed(CoreText.text("error.dat.unreadable")) }
        return try run(Delegate(headerOnly: false), parser: parser) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? handle.close() }
            let size = (try? handle.seekToEnd()) ?? 0
            try? handle.seek(toOffset: size > tailLength ? size - tailLength : 0)
            return try? handle.readToEnd()
        }
    }

    /// Ne lit que l'en-tête, en s'arrêtant au premier jeu (utile pour inventorier un pack).
    public static func parseHeader(_ data: Data) throws -> DatFile {
        let delegate = Delegate(headerOnly: true)
        return try run(delegate, data: data)
    }

    private static func run(_ delegate: Delegate, data: Data) throws -> DatFile {
        try run(delegate, parser: XMLParser(data: data)) { data.suffix(Int(tailLength)) }
    }

    private static let tailLength: UInt64 = 4_096

    private static func run(_ delegate: Delegate, parser: XMLParser, tail: () -> Data?) throws -> DatFile {
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        let completed = parser.parse()
        if delegate.aborted {
            // Arrêt volontaire après l'en-tête.
        } else if !completed {
            if delegate.headerOnly, delegate.sawRoot, !delegate.header.name.isEmpty {
                // Données tronquées (inventaire d'un pack) : l'en-tête lu suffit.
            } else if delegate.sawRoot, let end = tail(), !String(decoding: end, as: UTF8.self).contains("</" + delegate.rootElement) {
                throw DatParserError.truncated
            } else if let error = parser.parserError {
                throw DatParserError.malformed(error.localizedDescription)
            } else {
                throw DatParserError.malformed(CoreText.text("error.dat.unknownCause"))
            }
        }
        guard delegate.sawRoot else { throw DatParserError.notADatFile }
        return DatFile(header: delegate.header, games: delegate.games, rootElement: delegate.rootElement)
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        let headerOnly: Bool
        var header = DatHeader()
        var games: [DatGame] = []
        var rootElement = ""
        var sawRoot = false
        var aborted = false

        private var path: [String] = []
        private var text = ""
        private var currentGame: DatGame?

        init(headerOnly: Bool) {
            self.headerOnly = headerOnly
        }

        func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if path.isEmpty {
                guard element == "datafile" || element == "mame" else {
                    parser.abortParsing()
                    return
                }
                sawRoot = true
                rootElement = element
                // MAME -listxml : la version est dans l'attribut `build` (« 0.261 (mame0261) »).
                if element == "mame", let build = attributes["build"], !build.isEmpty {
                    header.name = "MAME"
                    header.version = String(build.split(separator: " ").first ?? Substring(build))
                    header.description = "MAME " + build
                }
            }
            path.append(element)
            text = ""
            switch element {
            case "game", "machine":
                if path.count == 2 {
                    if headerOnly {
                        aborted = true
                        parser.abortParsing()
                        return
                    }
                    var game = DatGame(
                        name: attributes["name"] ?? "",
                        cloneOf: attributes["cloneof"],
                        romOf: attributes["romof"],
                        isBios: attributes["isbios"] == "yes"
                    )
                    game.isDevice = attributes["isdevice"] == "yes"
                    game.isMechanical = attributes["ismechanical"] == "yes"
                    game.runnable = attributes["runnable"] != "no"
                    // Ancien format (MAME 2003-Plus) : les BIOS sont les seuls sets `runnable="no"`, sans `isbios`.
                    if !game.runnable, !game.isDevice { game.isBios = true }
                    game.sampleOf = attributes["sampleof"]
                    game.sourceFile = attributes["sourcefile"]
                    currentGame = game
                }
            case "clrmamepro" where path.count == 3 && path[1] == "header":
                header.headerSkipper = attributes["header"]
            case "rom", "disk":
                guard currentGame != nil else { return }
                let status: DatRomStatus
                switch attributes["status"] {
                case "verified": status = .verified
                case "baddump": status = .baddump
                case "nodump": status = .nodump
                default: status = .good
                }
                currentGame?.roms.append(DatRom(
                    name: attributes["name"] ?? "",
                    size: attributes["size"].flatMap { Int64($0) },
                    crc32: attributes["crc"],
                    md5: attributes["md5"],
                    sha1: attributes["sha1"],
                    status: status,
                    isDisk: element == "disk",
                    merge: attributes["merge"],
                    bios: attributes["bios"],
                    isOptional: attributes["optional"] == "yes"
                ))
            case "release":
                currentGame?.releases.append(DatRelease(
                    name: attributes["name"] ?? "",
                    region: attributes["region"],
                    language: attributes["language"]
                ))
            // Arcade : périphériques, samples, écran, commandes, état du pilote.
            case "device_ref":
                if let name = attributes["name"], currentGame != nil { currentGame?.deviceRefs.append(name) }
            case "sample":
                if let name = attributes["name"], var game = currentGame {
                    game.samples.append(name)
                    if game.sampleOf == nil { game.sampleOf = game.name }
                    currentGame = game
                }
            case "video":
                if let orientation = attributes["orientation"] { currentGame?.orientation = ScreenOrientation(rawValue: orientation) }
            case "display":
                if currentGame?.orientation == nil, let rotate = attributes["rotate"].flatMap({ Int($0) }) {
                    currentGame?.orientation = (rotate == 90 || rotate == 270) ? .vertical : .horizontal
                }
            case "input":
                if let players = attributes["players"].flatMap({ Int($0) }) { currentGame?.players = players }
                if let buttons = attributes["buttons"].flatMap({ Int($0) }) { currentGame?.buttons = buttons }
            case "control":
                if let buttons = attributes["buttons"].flatMap({ Int($0) }), var game = currentGame {
                    game.buttons = max(game.buttons ?? 0, buttons)
                    currentGame = game
                }
            case "driver":
                if let status = attributes["status"] { currentGame?.driverStatus = status }
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
            defer { path.removeLast() }
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if path.count == 3, path[1] == "header" {
                switch element {
                case "name": header.name = value
                case "description": header.description = value
                case "version": header.version = value
                case "date": header.date = value
                case "author": header.author = value
                case "homepage": header.homepage = value
                case "url": header.url = value
                case "comment": header.comment = value
                default: break
                }
            } else if path.count == 3, currentGame != nil {
                switch element {
                case "description": currentGame?.description = value
                case "year": currentGame?.year = value
                case "manufacturer": currentGame?.manufacturer = value
                case "category": currentGame?.category = value
                default: break
                }
            } else if path.count == 2, element == "game" || element == "machine", let game = currentGame {
                games.append(game)
                currentGame = nil
            }
            text = ""
        }
    }
}
