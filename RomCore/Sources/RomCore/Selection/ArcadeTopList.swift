import Foundation

/// Un classique de l'arcade : nom du set parent MAME, titre courant, année.
public struct ArcadeClassic: Sendable, Equatable, Identifiable {
    public let rank: Int
    public let name: String
    public let title: String
    public let year: Int
    /// Autres noms du même set selon la version de MAME (« sf2t » pour « sf2hf » dans MAME 2003-Plus).
    public let aliases: [String]

    public var id: String { name }
    public var allNames: [String] { [name] + aliases }
}

/// Classiques de l'arcade (F-20) : 200 titres, du plus incontournable au moins, établis d'après les
/// classements publics habituels (sondages de joueurs, rétrospectives de la presse spécialisée).
/// Les noms sont ceux des sets parents MAME ; un clone (version régionale, révision) compte comme
/// son parent. Liste soumise à relecture dans `LISTE-ARCADE.md`.
public enum ArcadeTopList {
    public static let entries: [ArcadeClassic] = raw.enumerated().map { ArcadeClassic(rank: $0.offset + 1, name: $0.element.0, title: $0.element.1, year: $0.element.2, aliases: aliases[$0.element.0] ?? []) }

    /// Noms d'anciennes versions de MAME (MAME 2003-Plus = MAME 0.78).
    private static let aliases: [String: [String]] = [
        "sf2hf": ["sf2t"],
        "rbisland": ["rainbow"],
    ]

    public static var top50: [ArcadeClassic] { Array(entries.prefix(50)) }

    /// Classiques d'une décennie (1980 → 1980-1989), dans l'ordre du classement.
    public static func decade(_ start: Int) -> [ArcadeClassic] {
        entries.filter { $0.year >= start && $0.year < start + 10 }
    }

    public static func classic(named name: String) -> ArcadeClassic? {
        let lower = name.lowercased()
        return entries.first { $0.name == lower || $0.aliases.contains(lower) }
    }

    private static let raw: [(String, String, Int)] = [
        // Top 50
        ("puckman", "Pac-Man (Puck Man)", 1980),
        ("sf2", "Street Fighter II: The World Warrior", 1991),
        ("dkong", "Donkey Kong", 1981),
        ("galaga", "Galaga", 1981),
        ("mspacman", "Ms. Pac-Man", 1981),
        ("invaders", "Space Invaders", 1978),
        ("outrun", "Out Run", 1986),
        ("mslug", "Metal Slug", 1996),
        ("asteroid", "Asteroids", 1979),
        ("defender", "Defender", 1981),
        ("frogger", "Frogger", 1981),
        ("galaxian", "Galaxian", 1979),
        ("centiped", "Centipede", 1980),
        ("robotron", "Robotron: 2084", 1982),
        ("tempest", "Tempest", 1980),
        ("digdug", "Dig Dug", 1982),
        ("qbert", "Q*bert", 1982),
        ("joust", "Joust", 1982),
        ("mk", "Mortal Kombat", 1992),
        ("mk2", "Mortal Kombat II", 1993),
        ("ssf2t", "Super Street Fighter II Turbo", 1994),
        ("sfa3", "Street Fighter Alpha 3", 1998),
        ("sfiii3", "Street Fighter III: 3rd Strike", 1999),
        ("kof98", "The King of Fighters '98", 1998),
        ("mslugx", "Metal Slug X", 1999),
        ("mslug3", "Metal Slug 3", 2000),
        ("samsho2", "Samurai Shodown II", 1994),
        ("garou", "Garou: Mark of the Wolves", 1999),
        ("mvsc", "Marvel vs. Capcom", 1998),
        ("xmvsf", "X-Men vs. Street Fighter", 1996),
        ("ffight", "Final Fight", 1989),
        ("ddragon", "Double Dragon", 1987),
        ("simpsons", "The Simpsons", 1991),
        ("tmnt", "Teenage Mutant Ninja Turtles", 1989),
        ("bublbobl", "Bubble Bobble", 1986),
        ("ghouls", "Ghouls'n Ghosts", 1988),
        ("gng", "Ghosts'n Goblins", 1985),
        ("1942", "1942", 1984),
        ("1943", "1943: The Battle of Midway", 1987),
        ("rtype", "R-Type", 1987),
        ("nemesis", "Nemesis (Gradius)", 1985),
        ("contra", "Contra", 1987),
        ("goldnaxe", "Golden Axe", 1989),
        ("shinobi", "Shinobi", 1987),
        ("altbeast", "Altered Beast", 1988),
        ("sharrier", "Space Harrier", 1985),
        ("aburner2", "After Burner II", 1987),
        ("hangon", "Hang-On", 1985),
        ("gauntlet", "Gauntlet", 1985),
        ("ddonpach", "DoDonPachi", 1997),
        // 51-100
        ("raiden", "Raiden", 1990),
        ("pang", "Pang", 1989),
        ("snowbros", "Snow Bros.", 1990),
        ("arkanoid", "Arkanoid", 1986),
        ("mario", "Mario Bros.", 1983),
        ("dkongjr", "Donkey Kong Junior", 1982),
        ("punchout", "Punch-Out!!", 1984),
        ("popeye", "Popeye", 1982),
        ("rastan", "Rastan", 1987),
        ("toki", "Toki", 1989),
        ("commando", "Commando", 1985),
        ("bionicc", "Bionic Commando", 1987),
        ("strider", "Strider", 1989),
        ("xmen", "X-Men", 1992),
        ("ssriders", "Sunset Riders", 1991),
        ("captcomm", "Captain Commando", 1991),
        ("knights", "Knights of the Round", 1991),
        ("kod", "The King of Dragons", 1991),
        ("dino", "Cadillacs and Dinosaurs", 1993),
        ("punisher", "The Punisher", 1993),
        ("avsp", "Alien vs. Predator", 1994),
        ("ddsom", "Dungeons & Dragons: Shadow over Mystara", 1996),
        ("ddtod", "Dungeons & Dragons: Tower of Doom", 1994),
        ("wof", "Warriors of Fate", 1992),
        ("sf2ce", "Street Fighter II': Champion Edition", 1992),
        ("sf2hf", "Street Fighter II': Hyper Fighting", 1992),
        ("ssf2", "Super Street Fighter II", 1993),
        ("sfa", "Street Fighter Alpha", 1995),
        ("sfa2", "Street Fighter Alpha 2", 1996),
        ("dstlk", "Darkstalkers", 1994),
        ("vsav", "Vampire Savior", 1997),
        ("msh", "Marvel Super Heroes", 1995),
        ("umk3", "Ultimate Mortal Kombat 3", 1995),
        ("kof2002", "The King of Fighters 2002", 2002),
        ("lastblad", "The Last Blade", 1997),
        ("pbobblen", "Puzzle Bobble", 1994),
        ("neobombe", "Neo Bomberman", 1997),
        ("blazstar", "Blazing Star", 1998),
        ("pulstar", "Pulstar", 1995),
        ("viewpoin", "Viewpoint", 1992),
        ("wh2", "World Heroes 2", 1993),
        ("nam1975", "NAM-1975", 1990),
        ("magdrop3", "Magical Drop III", 1997),
        ("atetris", "Tetris (Atari)", 1988),
        ("columns", "Columns", 1990),
        ("puyo", "Puyo Puyo", 1992),
        ("tekken", "Tekken", 1994),
        ("tekken3", "Tekken 3", 1997),
        ("vf2", "Virtua Fighter 2", 1994),
        ("daytona", "Daytona USA", 1994),
        // 101-150
        ("ridgerac", "Ridge Racer", 1993),
        ("vcop", "Virtua Cop", 1994),
        ("soulclbr", "Soul Calibur", 1998),
        ("nbajam", "NBA Jam", 1993),
        ("area51", "Area 51", 1995),
        ("crusnusa", "Cruis'n USA", 1994),
        ("sfrush", "San Francisco Rush", 1996),
        ("outzone", "Out Zone", 1990),
        ("truxton", "Truxton", 1988),
        ("batsugun", "Batsugun", 1993),
        ("esprade", "ESP Ra.De.", 1998),
        ("dfeveron", "Dangun Feveron", 1998),
        ("gunbird", "Gunbird", 1994),
        ("s1945", "Strikers 1945", 1995),
        ("19xx", "19XX: The War Against Destiny", 1996),
        ("progear", "Progear", 1999),
        ("gigawing", "Giga Wing", 1999),
        ("mmatrix", "Mars Matrix", 2000),
        ("batcir", "Battle Circuit", 1997),
        ("twinbee", "TwinBee", 1985),
        ("salamand", "Salamander", 1986),
        ("vulcan", "Vulcan Venture (Gradius II)", 1988),
        ("gradius3", "Gradius III", 1989),
        ("parodius", "Parodius DA!", 1990),
        ("scontra", "Super Contra", 1988),
        ("thunderx", "Thunder Cross", 1988),
        ("xexex", "Xexex", 1991),
        ("gaunt2", "Gauntlet II", 1986),
        ("paperboy", "Paperboy", 1984),
        ("marble", "Marble Madness", 1984),
        ("rampage", "Rampage", 1986),
        ("spyhunt", "Spy Hunter", 1983),
        ("tapper", "Tapper", 1983),
        ("tron", "Tron", 1982),
        ("bzone", "Battle Zone", 1980),
        ("missile", "Missile Command", 1980),
        ("starwars", "Star Wars", 1983),
        ("llander", "Lunar Lander", 1979),
        ("ikari", "Ikari Warriors", 1986),
        ("elevator", "Elevator Action", 1983),
        ("bombjack", "Bomb Jack", 1984),
        ("xevious", "Xevious", 1982),
        ("mappy", "Mappy", 1983),
        ("pacland", "Pac-Land", 1984),
        ("superpac", "Super Pac-Man", 1982),
        ("jrpacman", "Jr. Pac-Man", 1983),
        ("pooyan", "Pooyan", 1982),
        ("scramble", "Scramble", 1981),
        ("amidar", "Amidar", 1981),
        ("zaxxon", "Zaxxon", 1982),
        // 151-200
        ("pengo", "Pengo", 1982),
        ("bosco", "Bosconian", 1981),
        ("phoenix", "Phoenix", 1980),
        ("berzerk", "Berzerk", 1980),
        ("gyruss", "Gyruss", 1983),
        ("timeplt", "Time Pilot", 1982),
        ("trackfld", "Track & Field", 1983),
        ("hyperspt", "Hyper Sports", 1984),
        ("yiear", "Yie Ar Kung-Fu", 1985),
        ("kungfum", "Kung-Fu Master", 1984),
        ("kchamp", "Karate Champ", 1984),
        ("rygar", "Rygar", 1986),
        ("wboy", "Wonder Boy", 1986),
        ("wbml", "Wonder Boy in Monster Land", 1987),
        ("wb3", "Wonder Boy III: Monster Lair", 1988),
        ("fantzone", "Fantasy Zone", 1986),
        ("quartet", "Quartet", 1986),
        ("aerofgt", "Aero Fighters", 1992),
        ("terracre", "Terra Cresta", 1985),
        ("mpatrol", "Moon Patrol", 1982),
        ("ldrun", "Lode Runner", 1984),
        ("tnzs", "The NewZealand Story", 1988),
        ("rbisland", "Rainbow Islands", 1987),
        ("opwolf", "Operation Wolf", 1987),
        ("chasehq", "Chase H.Q.", 1988),
        ("contcirc", "Continental Circus", 1987),
        ("cadash", "Cadash", 1989),
        ("growl", "Growl", 1990),
        ("msword", "Magic Sword", 1990),
        ("forgottn", "Forgotten Worlds", 1988),
        ("willow", "Willow", 1989),
        ("varth", "Varth: Operation Thunderstorm", 1992),
        ("mercs", "Mercs", 1990),
        ("unsquad", "U.N. Squadron", 1989),
        ("3wonders", "Three Wonders", 1991),
        ("mtwins", "Mega Twins", 1990),
        ("nbajamte", "NBA Jam T.E.", 1994),
        ("wwfmania", "WWF WrestleMania", 1995),
        ("tekken2", "Tekken 2", 1995),
        ("vf", "Virtua Fighter", 1993),
        ("lethalen", "Lethal Enforcers", 1992),
        ("vendetta", "Vendetta", 1991),
        ("aliens", "Aliens", 1990),
        ("mystwarr", "Mystic Warriors", 1993),
        ("bucky", "Bucky O'Hare", 1992),
        ("asterix", "Asterix", 1992),
        ("qix", "Qix", 1981),
        ("ladybug", "Lady Bug", 1981),
        ("mrdo", "Mr. Do!", 1982),
        ("btime", "BurgerTime", 1982),
    ]
}

/// Import d'une liste de jeux depuis un fichier CSV ou texte (F-20) et résolution contre le DAT.
public enum ArcadeListImport {
    /// Une ligne du fichier, résolue.
    public struct Resolution: Sendable, Equatable, Identifiable {
        public enum Outcome: String, Sendable {
            /// Jeu trouvé dans la collection.
            case inCollection
            /// Set connu du DAT mais absent de la collection.
            case notInCollection
            /// Nom inconnu du DAT.
            case unknown
        }

        public var query: String
        /// Set parent retenu (clone ramené à son parent), s'il a été reconnu.
        public var setName: String?
        public var title: String?
        public var outcome: Outcome

        public var id: String { query }
    }

    /// Lit les noms : une entrée par ligne, première colonne (virgule, point-virgule ou tabulation),
    /// guillemets retirés, lignes vides et commentaires (#) ignorés, ligne d'en-tête reconnue.
    public static func names(from text: String) -> [String] {
        var result: [String] = []
        for rawLine in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{FEFF}", with: "")
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let separator: Character = line.contains("\t") ? "\t" : (line.contains(";") ? ";" : ",")
            var first = String(line.split(separator: separator, omittingEmptySubsequences: false).first ?? "")
            first = first.trimmingCharacters(in: .whitespaces)
            if first.hasPrefix("\""), first.hasSuffix("\""), first.count >= 2 {
                first = String(first.dropFirst().dropLast()).replacingOccurrences(of: "\"\"", with: "\"")
            }
            guard !first.isEmpty else { continue }
            if result.isEmpty, headerWords.contains(first.lowercased()) { continue }
            result.append(first)
        }
        return result
    }

    private static let headerWords: Set<String> = ["name", "set", "setname", "game", "title", "rom", "nom", "jeu", "titre", "description"]

    /// Résout chaque nom contre le DAT (nom de set ou titre, casse ignorée) et la collection.
    public static func resolve(_ names: [String], dat: DatFile, collection: [GameEntry]) -> [Resolution] {
        let games = dat.gamesByName()
        var byLowerName: [String: DatGame] = [:]
        var byTitle: [String: DatGame] = [:]
        for game in dat.games where !game.isAuxiliary {
            byLowerName[game.name.lowercased()] = game
            let title = ParsedName.parseArcade(game.description).title.lowercased()
            let full = game.description.lowercased()
            if byTitle[full] == nil { byTitle[full] = game }
            // Pour un titre sans précision, le parent l'emporte sur ses clones.
            if byTitle[title] == nil || (byTitle[title]?.isClone == true && !game.isClone) { byTitle[title] = game }
        }
        var present = Set<String>()
        for entry in collection {
            present.insert(entry.name.lowercased())
            if let parent = entry.cloneOf { present.insert(parent.lowercased()) }
        }
        return names.map { query in
            let key = query.lowercased().trimmingCharacters(in: .whitespaces)
            guard let game = byLowerName[key] ?? byTitle[key] ?? byTitle[ParsedName.parseArcade(query).title.lowercased()] else {
                return Resolution(query: query, setName: nil, title: nil, outcome: .unknown)
            }
            let parent = game.cloneOf.flatMap { games[$0] } ?? game
            let inCollection = present.contains(parent.name.lowercased()) || present.contains(game.name.lowercased())
            return Resolution(query: query, setName: parent.name, title: parent.description, outcome: inCollection ? .inCollection : .notInCollection)
        }
    }

    /// Liste à appliquer : les sets reconnus (présents ou non), dédoublonnés.
    public static func list(title: String, from resolutions: [Resolution]) -> ArcadeGameList {
        var seen = Set<String>()
        let names = resolutions.compactMap(\.setName).map { $0.lowercased() }.filter { seen.insert($0).inserted }
        return ArcadeGameList(kind: .custom, title: title, names: names)
    }
}

/// Bilan d'une liste (prédéfinie ou importée) par rapport à la collection (F-20 : jeux absents).
public struct ArcadeListReport: Sendable, Equatable {
    public struct Item: Sendable, Equatable, Identifiable {
        public var name: String
        public var title: String
        /// Le set figure dans le DAT choisi (`nil` si le DAT n'a pas été consulté).
        public var inDat: Bool?

        public var id: String { name }
    }

    public var total: Int
    public var present: [Item]
    public var absent: [Item]

    /// Compare une liste à la collection ; `datNames` (noms de sets en minuscules) précise si l'absent est connu du DAT.
    public static func make(list: ArcadeGameList, collection: [GameEntry], datNames: Set<String>?) -> ArcadeListReport {
        var titles: [String: String] = [:]
        for entry in collection {
            titles[entry.name.lowercased()] = entry.parsed.title
            if let parent = entry.cloneOf, titles[parent.lowercased()] == nil { titles[parent.lowercased()] = entry.parsed.title }
        }
        var present: [Item] = []
        var absent: [Item] = []
        for group in list.setNameGroups {
            let name = group[0]
            let found = group.first { titles[$0] != nil }
            let title = found.flatMap { titles[$0] } ?? ArcadeTopList.classic(named: name)?.title ?? name
            let item = Item(name: name, title: title, inDat: datNames.map { names in group.contains { names.contains($0) } })
            if found != nil { present.append(item) } else { absent.append(item) }
        }
        return ArcadeListReport(total: list.setNameGroups.count, present: present, absent: absent)
    }
}
