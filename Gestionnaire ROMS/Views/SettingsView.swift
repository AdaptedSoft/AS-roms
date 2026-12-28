import AppKit
import RomCore
import SwiftUI

/// Fenêtre Réglages (⌘,) : Général et Langue. Les autres onglets arrivent avec les lots suivants.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("settings.general", systemImage: "gearshape") }
            LanguageSettingsView()
                .tabItem { Label("settings.language", systemImage: "globe") }
            MediaSettingsView()
                .tabItem { Label("settings.media", systemImage: "photo.on.rectangle") }
            ScreenScraperSettingsView()
                .tabItem { Label("settings.screenscraper", systemImage: "person.badge.key") }
        }
        .frame(width: 520)
        .padding(.bottom, 8)
    }
}

private struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            LabeledContent("settings.general.version", value: version)
            LabeledContent("settings.general.dataFolder") {
                VStack(alignment: .trailing, spacing: 6) {
                    Text(model.directories.root.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .truncationMode(.middle)
                        .lineLimit(1)
                    Button("settings.general.showInFinder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.directories.root])
                    }
                }
            }
            LabeledContent("settings.general.developerCredentials") {
                if DeveloperCredentials.screenScraper != nil {
                    Label("settings.general.credentials.present", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("settings.general.credentials.missing", systemImage: "minus.circle")
                        .foregroundStyle(.secondary)
                }
            }
            Text("settings.general.credentials.hint")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

private struct LanguageSettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppLanguage.defaultsKey) private var language = AppLanguage.system
    @State private var needsRelaunch = false

    var body: some View {
        Form {
            Picker("settings.language.picker", selection: $language) {
                Text("settings.language.system").tag(AppLanguage.system)
                Text("settings.language.french").tag(AppLanguage.french)
                Text("settings.language.english").tag(AppLanguage.english)
            }
            .pickerStyle(.radioGroup)
            .onChange(of: language) { _, newValue in
                newValue.apply()
                needsRelaunch = true
                model.log(.languageChanged, details: newValue.rawValue)
            }
            if needsRelaunch {
                LabeledContent {
                    Button("settings.language.relaunch") {
                        AppLanguage.relaunch()
                    }
                } label: {
                    Text("settings.language.restartNote")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}


/// Types d'images affichés dans l'inspecteur (F-11) ; la copie vers la sortie se règle au sous-lot 6c.
private struct MediaSettingsView: View {
    @State private var shown = MediaPreferences.shownKinds
    @AppStorage(MediaPreferences.thumbnailKindKey) private var thumbnailKind = MediaKind.screenshot.rawValue
    @AppStorage(MediaPreferences.thumbnailSizeKey) private var thumbnailSize = ThumbnailSize.medium.rawValue

    var body: some View {
        Form {
            Section("settings.media.thumbnail") {
                Picker("settings.media.thumbnail.kind", selection: $thumbnailKind) {
                    ForEach(MediaPreferences.thumbnailKinds, id: \.rawValue) { kind in
                        Label(kind.titleKey, systemImage: kind.symbolName).tag(kind.rawValue)
                    }
                }
                Picker("settings.media.thumbnail.size", selection: $thumbnailSize) {
                    ForEach(ThumbnailSize.allCases, id: \.rawValue) { size in
                        Text(size.titleKey).tag(size.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text("settings.media.thumbnail.hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("settings.media.shown") {
                ForEach(MediaKind.allCases, id: \.self) { kind in
                    Toggle(isOn: Binding(
                        get: { shown.contains(kind) },
                        set: { on in
                            if on { shown.insert(kind) } else { shown.remove(kind) }
                            MediaPreferences.shownKinds = shown
                        }
                    )) {
                        Label(kind.titleKey, systemImage: kind.symbolName)
                    }
                }
            }
            Text("settings.media.hint")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}


/// Identifiants utilisateur ScreenScraper, enregistrés dans le trousseau (NF-11) ; vérification en ligne.
/// Visible mais grisé tant que l'application est construite sans identifiants développeur (décision du
/// 25 décembre 2026) : en ajouter dans `Config/Secrets.xcconfig` suffit à le rendre utilisable.
private struct ScreenScraperSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var userID = ScreenScraperAccount.userID
    @State private var password = ScreenScraperAccount.password
    @State private var saved = false
    @State private var checking = false
    @State private var checkResult: Result<String, Error>?

    private var developerPresent: Bool { DeveloperCredentials.screenScraper != nil }

    var body: some View {
        Form {
            if !developerPresent {
                Section {
                    Label("settings.screenscraper.unavailable", systemImage: "clock")
                    Text("settings.screenscraper.unavailable.hint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Section("settings.screenscraper.account") {
                TextField("settings.screenscraper.user", text: $userID)
                    .textContentType(.username)
                    .autocorrectionDisabled()
                SecureField("settings.screenscraper.password", text: $password)
                HStack {
                    Button("settings.screenscraper.save") {
                        do {
                            try ScreenScraperAccount.save(userID: userID.trimmingCharacters(in: .whitespaces), password: password)
                            saved = true
                            checkResult = nil
                        } catch {
                            model.errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(userID == ScreenScraperAccount.userID && password == ScreenScraperAccount.password)
                    Button("settings.screenscraper.check") {
                        guard let credentials = ScreenScraperAccount.credentials else { return }
                        checking = true
                        Task {
                            checkResult = await model.checkScreenScraper(credentials)
                            checking = false
                        }
                    }
                    .disabled(!developerPresent || ScreenScraperAccount.credentials == nil || checking)
                    if checking { ProgressView().controlSize(.small) }
                    if saved { Label("settings.screenscraper.saved", systemImage: "checkmark.circle").foregroundStyle(.green) }
                }
                if let checkResult {
                    switch checkResult {
                    case .success(let info): Label("settings.screenscraper.ok \(info)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    case .failure(let error): Label(error.localizedDescription, systemImage: "xmark.circle").foregroundStyle(.red)
                    }
                }
                Text("settings.screenscraper.hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!developerPresent)
            Section("settings.screenscraper.developer") {
                if developerPresent {
                    Label("settings.general.credentials.present", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Label("settings.general.credentials.missing", systemImage: "minus.circle").foregroundStyle(.secondary)
                    Text("settings.screenscraper.developer.hint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}
