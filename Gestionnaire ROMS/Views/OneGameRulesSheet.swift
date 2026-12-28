import RomCore
import SwiftUI

extension OneGameCriterion {
    var titleKey: LocalizedStringKey { dynamicKey("criterion.\(rawValue)") }
}

extension SelectionPreset {
    var titleKey: LocalizedStringKey { dynamicKey("preset.\(rawValue)") }
}

extension VideoStandard {
    var titleKey: LocalizedStringKey { dynamicKey("videoStandard.\(rawValue)") }
}

/// Feuille des règles « une version par jeu » (F-06, F-22) : préréglage, ordre des critères,
/// régions et langues préférées, standard vidéo, exceptions par nom.
struct OneGameRulesSheet: View {
    let projectID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private static let languageCodes = ["En", "Fr", "De", "Es", "It", "Nl", "Pt", "Sv", "Da", "No", "Fi", "Ja", "Ko", "Zh", "Ru", "Pl", "El", "He", "Tr", "Cs", "Hu", "Ca", "Ar"]

    private var rules: OneGameRules {
        model.project(projectID)?.selection.oneGame ?? OneGameRules()
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Text("oneGame.sheet.description")
                        .foregroundStyle(.secondary)
                    presetPicker
                }
                Section("oneGame.criteria") {
                    ForEach(Array(rules.criteria.enumerated()), id: \.element) { index, criterion in
                        orderedRow(Text(criterion.titleKey), index: index, count: rules.criteria.count, remove: nil) { from, to in
                            update { $0.criteria.swapAt(from, to) }
                        }
                    }
                }
                Section("oneGame.regions") {
                    ForEach(Array(rules.regions.enumerated()), id: \.element) { index, region in
                        orderedRow(Text(region), index: index, count: rules.regions.count, remove: {
                            customize { $0.regions.remove(at: index) }
                        }) { from, to in
                            customize { $0.regions.swapAt(from, to) }
                        }
                    }
                    addMenu(candidates: ParsedName.knownRegions.filter { !$0.contains(",") && !rules.regions.contains($0) }.sorted(), label: { Text($0) }) { region in
                        customize { $0.regions.append(region) }
                    }
                }
                Section("oneGame.languages") {
                    ForEach(Array(rules.languages.enumerated()), id: \.element) { index, code in
                        orderedRow(Text(languageName(code)), index: index, count: rules.languages.count, remove: {
                            customize { $0.languages.remove(at: index) }
                        }) { from, to in
                            customize { $0.languages.swapAt(from, to) }
                        }
                    }
                    addMenu(candidates: Self.languageCodes.filter { !rules.languages.contains($0) }, label: { Text(languageName($0)) }) { code in
                        customize { $0.languages.append(code) }
                    }
                }
                Section("oneGame.videoStandard") {
                    Picker("oneGame.videoStandard", selection: Binding(
                        get: { rules.videoStandard },
                        set: { value in customize { $0.videoStandard = value } }
                    )) {
                        ForEach(VideoStandard.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                Section("oneGame.exceptions") {
                    if rules.alwaysKeep.isEmpty, rules.alwaysExclude.isEmpty {
                        Text("oneGame.exceptions.empty").foregroundStyle(.secondary)
                    }
                    ForEach(rules.alwaysKeep.sorted(), id: \.self) { name in
                        exceptionRow(name, symbol: "pin.fill", tint: .green, key: "oneGame.alwaysKeep") {
                            update { $0.alwaysKeep.remove(name) }
                        }
                    }
                    ForEach(rules.alwaysExclude.sorted(), id: \.self) { name in
                        exceptionRow(name, symbol: "nosign", tint: .red, key: "oneGame.alwaysExclude") {
                            update { $0.alwaysExclude.remove(name) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("oneGame.done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 520, height: 640)
        .navigationTitle("oneGame.sheet.title")
    }

    private var presetPicker: some View {
        Picker("oneGame.preset", selection: Binding(
            get: { rules.preset?.rawValue ?? "custom" },
            set: { value in
                if let preset = SelectionPreset(rawValue: value) {
                    update { $0.apply(preset) }
                }
            }
        )) {
            ForEach(SelectionPreset.allCases, id: \.self) { preset in
                Text(preset.titleKey).tag(preset.rawValue)
            }
            if rules.preset == nil {
                Text("preset.custom").tag("custom")
            }
        }
    }

    private func orderedRow(_ label: Text, index: Int, count: Int, remove: (() -> Void)?, move: @escaping (Int, Int) -> Void) -> some View {
        HStack {
            Text("\(index + 1).")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 24, alignment: .trailing)
            label
            Spacer()
            Button { move(index, index - 1) } label: { Image(systemName: "chevron.up") }
                .disabled(index == 0)
                .help("oneGame.moveUp")
                .accessibilityLabel(Text("oneGame.moveUp"))
            Button { move(index, index + 1) } label: { Image(systemName: "chevron.down") }
                .disabled(index == count - 1)
                .help("oneGame.moveDown")
                .accessibilityLabel(Text("oneGame.moveDown"))
            if let remove {
                Button(role: .destructive, action: remove) { Image(systemName: "minus.circle") }
                    .help("oneGame.remove")
                    .accessibilityLabel(Text("oneGame.remove"))
            }
        }
        .accessibilityElement(children: .contain)
        .buttonStyle(.borderless)
    }

    private func addMenu<RowLabel: View>(candidates: [String], label: @escaping (String) -> RowLabel, add: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(candidates, id: \.self) { candidate in
                Button { add(candidate) } label: { label(candidate) }
            }
        } label: {
            Label("oneGame.add", systemImage: "plus.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(candidates.isEmpty)
    }

    private func exceptionRow(_ name: String, symbol: String, tint: Color, key: LocalizedStringKey, remove: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(name)
                Text(key).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive, action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .help("oneGame.remove")
                .accessibilityLabel(Text("a11y.removeException \(name)"))
        }
    }

    private func languageName(_ code: String) -> String {
        let name = Locale.current.localizedString(forLanguageCode: code.lowercased()) ?? code
        return "\(code) – \(name.capitalized)"
    }

    /// Modification des règles, enregistrée avec le projet.
    private func update(_ change: (inout OneGameRules) -> Void) {
        guard var settings = model.project(projectID)?.selection else { return }
        change(&settings.oneGame)
        model.updateSelection(settings, for: projectID)
    }

    /// Modification qui écarte du préréglage (régions, langues, standard).
    private func customize(_ change: (inout OneGameRules) -> Void) {
        update { rules in
            change(&rules)
            rules.preset = nil
        }
    }
}

/// Exception par nom d'un jeu (F-22), dans l'inspecteur.
enum GameException: String, CaseIterable {
    case auto, keep, exclude

    var titleKey: LocalizedStringKey {
        switch self {
        case .auto: "oneGame.exception.auto"
        case .keep: "oneGame.alwaysKeep"
        case .exclude: "oneGame.alwaysExclude"
        }
    }

    var symbolName: String {
        switch self {
        case .auto: "arrow.uturn.backward.circle"
        case .keep: "pin.circle.fill"
        case .exclude: "nosign"
        }
    }
}
