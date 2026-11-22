import Foundation
import Testing
@testable import RomCore

@Suite("Aide intégrée (7e, F-35)")
struct HelpTests {
    /// Dossier des ressources de l'application, dans le dépôt.
    private static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Gestionnaire ROMS/Resources")
    private static let languages = ["fr", "en"]

    /// Toutes les pages de l'aide sont exigées, dans les deux langues.
    private static let required = Set(HelpPage.allCases)

    private static func pages(_ language: String) throws -> [HelpPage: HelpDocument] {
        let folder = resources.appendingPathComponent(language + ".lproj")
        var result: [HelpPage: HelpDocument] = [:]
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.lastPathComponent.hasPrefix("help-") {
            let name = String(file.deletingPathExtension().lastPathComponent.dropFirst("help-".count))
            let page = try #require(HelpPage(rawValue: name), "fichier d'aide sans page : \(file.lastPathComponent)")
            result[page] = HelpDocument.parse(try String(contentsOf: file, encoding: .utf8))
        }
        return result
    }

    @Test("Lecture d'une page : titre, titres avec ancre, paragraphes, listes, tableau, encadré")
    func parse() {
        let source = """
        # Titre de la page

        Première ligne
        suite de la **même** phrase.

        > Un encadré
        > sur deux lignes.

        ## Section {#section}

        - une puce
          qui continue
        - une [autre](help:sources)

        1. un
        2. deux

        ### Sous-section

        | A | B |
        | --- | --- |
        | 1 | 2 |
        | 3 | [4](help:glossary#dat) |

        ## Fin {#fin}

        Dernier paragraphe.
        """
        let document = HelpDocument.parse(source)
        #expect(document.title == "Titre de la page")
        #expect(document.blocks == [
            .paragraph("Première ligne suite de la **même** phrase."),
            .note("Un encadré sur deux lignes."),
            .heading(level: 2, text: "Section", anchor: "section"),
            .bullets(["une puce qui continue", "une [autre](help:sources)"]),
            .numbered(["un", "deux"]),
            .heading(level: 3, text: "Sous-section", anchor: nil),
            .table(header: ["A", "B"], rows: [["1", "2"], ["3", "[4](help:glossary#dat)"]]),
            .heading(level: 2, text: "Fin", anchor: "fin"),
            .paragraph("Dernier paragraphe."),
        ])
        #expect(document.anchors == ["section", "fin"])
        #expect(document.linkDestinations == ["help:sources", "help:glossary#dat"])
        let section = document.section(anchor: "section")
        #expect(section?.title == "Section")
        #expect(section?.blocks.count == 4) // jusqu'au titre « Fin », sous-section comprise
        #expect(document.section(anchor: "absente") == nil)
    }

    @Test("Liens internes et page de chaque étape")
    func targets() {
        #expect(HelpTarget(link: "help:sources") == HelpTarget(page: .sources))
        #expect(HelpTarget(link: "help:glossary#dat") == HelpTarget(page: .glossary, anchor: "dat"))
        #expect(HelpTarget(page: .glossary, anchor: "dat").link == "help:glossary#dat")
        #expect(HelpTarget(link: "https://example.com") == nil)
        #expect(HelpTarget(link: "help:inconnue") == nil)
        // Chacune des six étapes a sa propre page.
        #expect(Set(ProjectStep.allCases.map { HelpPage(step: $0) }).count == 6)
        for step in ProjectStep.allCases { #expect(HelpPage(step: step).section == .steps) }
        for page in HelpPage.allCases { #expect(page.resourceName == "help-" + page.rawValue) }
    }

    @Test("Pages d'aide : les mêmes en français et en anglais, même plan, mêmes ancres")
    func sameInBothLanguages() throws {
        let french = try Self.pages("fr")
        let english = try Self.pages("en")
        #expect(Set(french.keys) == Set(english.keys))
        #expect(Set(french.keys) == Self.required)
        for (page, fr) in french {
            let en = try #require(english[page])
            #expect(!fr.title.isEmpty && !en.title.isEmpty, "\(page)")
            #expect(fr.anchors == en.anchors, "\(page) : ancres")
            #expect(fr.blocks.count == en.blocks.count, "\(page) : nombre de blocs")
            // Tout titre de section porte une ancre (liens stables d'une langue à l'autre).
            for block in fr.blocks + en.blocks {
                if case .heading(2, let text, let anchor) = block { #expect(anchor != nil, "\(page) : « \(text) » sans ancre") }
            }
            #expect(Set(fr.anchors).count == fr.anchors.count, "\(page) : ancre en double")
        }
    }

    @Test("Glossaire : chaque terme appelé depuis un écran existe dans les deux langues ; définitions sans lien")
    func glossaryTermsUsedInScreens() throws {
        let views = Self.resources.deletingLastPathComponent().appendingPathComponent("Views")
        let pattern = try NSRegularExpression(pattern: #"term: "([^"]+)""#)
        var terms: Set<String> = []
        for file in try FileManager.default.contentsOfDirectory(at: views, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                terms.insert(String(text[Range(match.range(at: 1), in: text)!]))
            }
        }
        #expect(terms.count >= 6, "\(terms)")
        for language in Self.languages {
            let glossary = try #require(try Self.pages(language)[.glossary])
            #expect(glossary.linkDestinations.isEmpty, "\(language) : le glossaire ne doit pas contenir de lien")
            for term in terms {
                let entry = try #require(glossary.section(anchor: term), "\(language) : terme absent du glossaire « \(term) »")
                #expect(!entry.title.isEmpty && !entry.blocks.isEmpty, "\(language) : définition vide « \(term) »")
            }
        }
    }

    @Test("Pages d'aide : aucun lien cassé, aucun lien vers Internet (NF-09, NF-10)")
    func linksStayInside() throws {
        for language in Self.languages {
            let pages = try Self.pages(language)
            for (page, document) in pages {
                for destination in document.linkDestinations {
                    let target = try #require(HelpTarget(link: destination), "\(language)/\(page) : lien externe ou inconnu « \(destination) »")
                    let targetDocument = try #require(pages[target.page], "\(language)/\(page) : page absente « \(destination) »")
                    if let anchor = target.anchor {
                        #expect(targetDocument.anchors.contains(anchor), "\(language)/\(page) : ancre absente « \(destination) »")
                    }
                }
                for text in document.texts {
                    #expect(!text.contains("http://") && !text.contains("https://"), "\(language)/\(page) : adresse Internet dans le texte")
                    // Aucun identifiant technique d'application (il peut contenir le nom de l'auteur) ni dossier personnel.
                    #expect(text.range(of: #"\bcom\.[A-Za-z0-9-]+\.[A-Za-z]"#, options: .regularExpression) == nil, "\(language)/\(page) : identifiant d'application dans le texte")
                    #expect(!text.contains("/Users/"), "\(language)/\(page) : chemin personnel dans le texte")
                }
            }
        }
    }
}
