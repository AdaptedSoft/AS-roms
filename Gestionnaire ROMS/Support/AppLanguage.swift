import AppKit
import Foundation

/// Langue de l'interface : réglage macOS, ou forcée en français ou en anglais (NF-14).
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case french = "fr"
    case english = "en"

    static let defaultsKey = "appLanguage"
    private static let appleLanguagesKey = "AppleLanguages"

    var id: String { rawValue }

    /// Applique le choix pour le prochain lancement (macOS lit `AppleLanguages` au démarrage).
    func apply() {
        let defaults = UserDefaults.standard
        switch self {
        case .system:
            defaults.removeObject(forKey: Self.appleLanguagesKey)
        case .french, .english:
            defaults.set([rawValue], forKey: Self.appleLanguagesKey)
        }
    }

    /// Relance l'application pour prendre en compte la nouvelle langue.
    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in
                NSApp.terminate(nil)
            }
        }
    }
}
