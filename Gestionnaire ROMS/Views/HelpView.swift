import RomCore
import SwiftUI

/// Pages d'aide embarquées (F-35) : un fichier par page et par langue (`fr.lproj`, `en.lproj`), lu dans
/// l'application elle-même, sans connexion. La langue suit celle de l'interface.
enum HelpLibrary {
    static func document(_ page: HelpPage) -> HelpDocument? {
        guard let url = Bundle.main.url(forResource: page.resourceName, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return HelpDocument.parse(text)
    }

    /// Pages présentes dans l'application, dans l'ordre du parcours.
    static let availablePages: [HelpPage] = HelpPage.allCases.filter {
        Bundle.main.url(forResource: $0.resourceName, withExtension: "md") != nil
    }

    static let titles: [HelpPage: String] = Dictionary(uniqueKeysWithValues: availablePages.map { ($0, document($0)?.title ?? $0.rawValue) })

    /// La page demandée si elle existe, sinon la première page.
    static func resolve(_ target: HelpTarget) -> HelpTarget {
        availablePages.contains(target.page) ? target : HelpTarget(page: availablePages.first ?? .gettingStarted)
    }
}

extension HelpPage {
    var symbolName: String {
        switch self {
        case .gettingStarted: "flag"
        case .principles: "checkmark.shield"
        case .sources: ProjectStep.sources.symbolName
        case .reference: ProjectStep.reference.symbolName
        case .analysis: ProjectStep.analysis.symbolName
        case .selection: ProjectStep.selection.symbolName
        case .output: ProjectStep.output.symbolName
        case .execution: ProjectStep.execution.symbolName
        case .arcade: "gamecontroller"
        case .images: "photo.on.rectangle"
        case .windows: "macwindow.on.rectangle"
        case .limits: "exclamationmark.triangle"
        case .glossary: "character.book.closed"
        case .notice: "shippingbox"
        }
    }
}

/// Fenêtre d'aide : la liste des pages à gauche, dans l'ordre du parcours, la page à droite.
struct HelpWindowView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<HelpPage?>(
                get: { model.helpTarget.page },
                set: { page in
                    if let page, page != model.helpTarget.page { model.helpTarget = HelpTarget(page: page) }
                }
            )) {
                ForEach(HelpPage.Section.allCases, id: \.self) { section in
                    let pages = HelpLibrary.availablePages.filter { $0.section == section }
                    if !pages.isEmpty {
                        Section(dynamicKey("help.section.\(section.rawValue)")) {
                            ForEach(pages) { page in
                                Label(HelpLibrary.titles[page] ?? page.rawValue, systemImage: page.symbolName)
                                    .tag(page)
                            }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 320)
        } detail: {
            HelpPageView(target: model.helpTarget)
        }
        .navigationTitle("help.windowTitle")
        // Les liens d'une page mènent à une autre page de l'aide ; tout autre lien est ignoré (aucune connexion).
        .environment(\.openURL, OpenURLAction { url in
            if let target = HelpTarget(link: url.absoluteString) {
                model.helpTarget = HelpLibrary.resolve(target)
                return .handled
            }
            return .discarded
        })
        .frame(minWidth: 720, minHeight: 440)
    }
}

/// Une page d'aide, rendue avec les vues de macOS (pas de navigateur intégré).
struct HelpPageView: View {
    let target: HelpTarget

    var body: some View {
        if let document = HelpLibrary.document(target.page) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(document.title)
                            .font(.largeTitle)
                            .bold()
                            .padding(.bottom, 4)
                        HelpBlocksView(blocks: document.blocks)
                    }
                    .textSelection(.enabled)
                    .padding(28)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(Self.topID)
                }
                .onChange(of: target, initial: true) { _, new in
                    proxy.scrollTo(new.anchor ?? Self.topID, anchor: .top)
                }
            }
        } else {
            ContentUnavailableView("help.missing", systemImage: "questionmark.circle")
        }
    }

    private static let topID = "help.top"
}

/// Les blocs d'une page (ou d'une définition du glossaire).
struct HelpBlocksView: View {
    let blocks: [HelpBlock]

    var body: some View {
        ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
            switch block {
            case .heading(let level, let text, let anchor):
                Text(Self.inline(text))
                    .font(level == 2 ? .title2 : .title3)
                    .bold()
                    .padding(.top, level == 2 ? 14 : 6)
                    .id(anchor ?? text)
            case .paragraph(let text):
                Text(Self.inline(text))
                    .fixedSize(horizontal: false, vertical: true)
            case .bullets(let items):
                list(items) { _ in Self.bullet }
            case .numbered(let items):
                list(items) { index in String(index + 1) + Self.numberSuffix }
            case .table(let header, let rows):
                table(header: header, rows: rows)
            case .note(let text):
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.tint)
                    Text(Self.inline(text))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private static let bullet = String("\u{2022}")
    private static let numberSuffix = String(".")

    private func list(_ items: [String], marker: @escaping (Int) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(marker(index))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 18, alignment: .trailing)
                    Text(Self.inline(item))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func table(header: [String], rows: [[String]]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 18, verticalSpacing: 8) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { _, cell in
                    Text(Self.inline(cell))
                        .font(.callout)
                        .bold()
                        .foregroundStyle(.secondary)
                }
            }
            Divider()
                .gridCellColumns(max(1, header.count))
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        Text(Self.inline(cell))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    /// Mise en forme « en ligne » : gras, italique, code, liens internes.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// Entrées du menu Aide (F-35).
struct HelpCommands: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("help.menu.guide") { show(model.contextualHelpPage) }
            .keyboardShortcut("?", modifiers: .command)
        Divider()
        entry("help.menu.gettingStarted", page: .gettingStarted)
        entry("help.menu.glossary", page: .glossary)
        entry("help.menu.notice", page: .notice)
    }

    private func entry(_ titleKey: LocalizedStringKey, page: HelpPage) -> some View {
        Button(titleKey) { show(page) }
            .disabled(!HelpLibrary.availablePages.contains(page))
    }

    private func show(_ page: HelpPage) {
        model.helpTarget = HelpLibrary.resolve(HelpTarget(page: page))
        openWindow(id: WindowID.help)
    }
}

// MARK: - Glossaire dans les écrans

extension HelpLibrary {
    private static let glossary = document(.glossary)

    /// Définition d'un terme du glossaire, par son ancre.
    static func glossaryEntry(_ term: String) -> (title: String, blocks: [HelpBlock])? {
        glossary?.section(anchor: term)
    }
}

/// Petit bouton « i » placé à côté d'un terme technique : affiche sa définition, tirée du glossaire de
/// l'aide, avec un lien vers le glossaire complet (F-35).
struct GlossaryButton: View {
    let term: String
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var isShown = false

    var body: some View {
        if let entry = HelpLibrary.glossaryEntry(term) {
            Button {
                isShown = true
            } label: {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("glossary.button.help")
            .accessibilityLabel(Text("glossary.button.help"))
            .popover(isPresented: $isShown, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(entry.title)
                        .font(.headline)
                    HelpBlocksView(blocks: entry.blocks)
                    Button("glossary.open") {
                        isShown = false
                        model.helpTarget = HelpTarget(page: .glossary, anchor: term)
                        openWindow(id: WindowID.help)
                    }
                    .buttonStyle(.link)
                }
                .padding(14)
                .frame(width: 340, alignment: .leading)
                .environment(\.openURL, OpenURLAction { _ in .discarded })
            }
        }
    }
}

/// En-tête de section suivi du bouton de glossaire de son terme.
struct GlossaryHeader: View {
    let titleKey: LocalizedStringKey
    let term: String

    var body: some View {
        HStack(spacing: 6) {
            Text(titleKey)
            GlossaryButton(term: term)
        }
    }
}
