import Foundation

/// Identifiants développeur ScreenScraper, injectés à la compilation depuis Config/Secrets.xcconfig
/// (fichier local exclu de Git, NF-11). Vides si le fichier n'existe pas.
enum DeveloperCredentials {
    struct ScreenScraper: Sendable {
        let id: String
        let password: String
    }

    static var screenScraper: ScreenScraper? {
        let info = Bundle.main.infoDictionary ?? [:]
        let id = (info["ScreenScraperDevID"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let password = (info["ScreenScraperDevPassword"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, !password.isEmpty else { return nil }
        return ScreenScraper(id: id, password: password)
    }
}
