import AppKit
import RomCore

/// État de la fenêtre de mise à jour (F-36).
enum UpdateCheckState: Equatable {
    /// Aucune recherche en cours ni résultat à montrer.
    case idle
    case checking
    case upToDate(installed: String, latest: String)
    case available(installed: String, latest: String, page: URL)
    /// La recherche a abouti, mais aucune version n'est publiée : ce n'est pas une panne.
    case notPublished(installed: String)
    case failed(String)
}

extension AppModel {
    /// Version installée, telle que l'affiche la fenêtre Réglages.
    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// Recherche de mise à jour (F-36). Appelée uniquement par la commande du menu et par les
    /// boutons de la fenêtre de mise à jour : jamais au lancement, jamais à intervalles.
    func checkForUpdates() {
        guard updateCheck != .checking else { return }
        updateCheck = .checking
        let installed = Self.installedVersion
        Task {
            do {
                switch try await UpdateChecker().check(installed: installed) {
                case .upToDate(_, let latest):
                    updateCheck = .upToDate(installed: installed, latest: latest.description)
                    log(.updateChecked, details: String(localized: "log.detail.updateUpToDate \(installed) \(latest.description)"))
                case .available(_, let latest, let page):
                    updateCheck = .available(installed: installed, latest: latest.description, page: page)
                    log(.updateChecked, details: String(localized: "log.detail.updateAvailable \(installed) \(latest.description)"))
                }
            } catch is CancellationError {
                updateCheck = .idle
            } catch UpdateCheckError.notPublished {
                updateCheck = .notPublished(installed: installed)
                log(.updateChecked, details: String(localized: "log.detail.updateNotPublished \(installed)"))
            } catch {
                // Hors ligne, le message parle de « recherche » et non de « téléchargement ».
                let message = (error as? NetworkError) == .offline ? String(localized: "update.failed.offline") : error.localizedDescription
                updateCheck = .failed(message)
                log(.error, details: String(localized: "log.detail.updateFailed \(message)"))
            }
        }
    }

    /// Ouvre la page de téléchargement dans le navigateur, si elle est bien celle du dépôt de
    /// l'application. L'application elle-même ne s'y connecte pas.
    func openUpdatePage(_ page: URL) {
        guard UpdateSource.application?.isDownloadPage(page) == true else { return }
        NSWorkspace.shared.open(page)
    }
}
