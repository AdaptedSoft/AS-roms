import Foundation
import RomCore
import SwiftUI

/// Téléchargement d'images en cours pour un projet (F-03), en mémoire.
@MainActor
@Observable
final class OnlineMediaSession {
    let projectID: UUID
    var progress = OnlineMediaProgress()
    var isRunning = false
    var task: Task<Void, Never>?
    /// Tâche détachée qui fait les téléchargements : c'est elle qu'il faut annuler.
    var worker: Task<OnlineMediaProgress, Never>?
    /// Résultat de la dernière recherche, pour le bilan affiché.
    var lastResult: OnlineMediaProgress?

    init(projectID: UUID) {
        self.projectID = projectID
    }
}

/// Identifiants utilisateur ScreenScraper dans le trousseau (NF-11).
enum ScreenScraperAccount {
    static let keychain = KeychainStore(service: "Gestionnaire ROMS")
    static let userAccount = "screenscraper.user"
    static let passwordAccount = "screenscraper.password"

    static var userID: String { (try? keychain.get(account: userAccount)) ?? "" }
    static var password: String { (try? keychain.get(account: passwordAccount)) ?? "" }

    static func save(userID: String, password: String) throws {
        if userID.isEmpty { try? keychain.delete(account: userAccount) } else { try keychain.set(userID, account: userAccount) }
        if password.isEmpty { try? keychain.delete(account: passwordAccount) } else { try keychain.set(password, account: passwordAccount) }
    }

    /// Identifiants complets (développeur + utilisateur), ou `nil` si l'un manque.
    static var credentials: ScreenScraperCredentials? {
        guard let dev = DeveloperCredentials.screenScraper else { return nil }
        let user = userID, password = password
        guard !user.isEmpty, !password.isEmpty else { return nil }
        return ScreenScraperCredentials(devID: dev.id, devPassword: dev.password, userID: user, userPassword: password)
    }
}

extension AppModel {
    /// Identifiant du « dossier » des images téléchargées dans l'inventaire des images.
    static let onlineMediaFolderID = UUID(uuidString: "00000000-0000-0000-0000-00000000CACE")!

    func onlineMediaSession(for projectID: UUID) -> OnlineMediaSession? {
        onlineMediaSessions[projectID]
    }

    var onlineMediaCache: OnlineMediaCache { OnlineMediaCache(directory: directories.imagesDirectory) }
    var metadataStore: MetadataStore { MetadataStore(directory: directories.metadataDirectory) }

    /// Système libretro d'un projet, d'après son DAT.
    func libretroSystem(for project: Project) -> String? {
        guard let record = project.datID.flatMap({ datRecord($0) }) else { return nil }
        return LibretroThumbnails.systemName(forDatName: record.name, source: record.source)
    }

    /// Dossier du cache d'images du projet (images téléchargées), s'il existe.
    func onlineMediaFolder(for project: Project) -> URL? {
        guard let system = libretroSystem(for: project) else { return nil }
        let folder = onlineMediaCache.systemFolder(system)
        return FileManager.default.fileExists(atPath: folder.path) ? folder : nil
    }

    /// Jeux à traiter : retenus par la sélection, ou tous les jeux connus du DAT.
    private func jobs(for project: Project, includedOnly: Bool) -> [OnlineMediaJob] {
        guard let session = selectionSessions[project.id], let result = session.result else { return [] }
        let included = Set(result.decisions.filter(\.included).map(\.name))
        let scan = scanSession(for: project.id)
        return session.entries.filter { !$0.isUnknown && (!includedOnly || included.contains($0.name)) }.map { entry in
            // Rom principale : la plus grosse (pour ScreenScraper, qui identifie par empreinte).
            let main = scan?.roms(withIDs: entry.romIDs).max { $0.rom.size < $1.rom.size }
            let fileName = main.map { ($0.datRomName ?? $0.rom.displayName) } ?? entry.name
            return OnlineMediaJob(
                gameName: entry.name,
                libretroName: entry.arcade?.description ?? entry.name,
                romFileName: entry.arcade != nil ? entry.name + ".zip" : fileName,
                size: main?.rom.size,
                crc32: main?.rom.hashes.crc32Hex,
                md5: main?.rom.hashes.md5,
                sha1: main?.rom.hashes.sha1
            )
        }
    }

    /// Lance la recherche des images manquantes (NF-10 : libretro, puis ScreenScraper si identifiants).
    func startOnlineMedia(for projectID: UUID, kinds: [MediaKind], includedOnly: Bool) {
        guard let project = project(projectID), let system = libretroSystem(for: project),
              let record = project.datID.flatMap({ datRecord($0) }) else { return }
        let session = onlineMediaSessions[projectID] ?? OnlineMediaSession(projectID: projectID)
        onlineMediaSessions[projectID] = session
        guard !session.isRunning else { return }
        let jobs = jobs(for: project, includedOnly: includedOnly)
        guard !jobs.isEmpty else { return }
        let credentials = ScreenScraperAccount.credentials
        let downloader = OnlineMediaDownloader(cache: onlineMediaCache, metadataStore: metadataStore)
        session.isRunning = true
        session.progress = OnlineMediaProgress()
        session.progress.total = jobs.count * kinds.count
        let origins = system + (credentials == nil ? "" : ", ScreenScraper")
        log(.imagesDownloaded, details: String(localized: "log.detail.imagesSearch \(project.name) \(kinds.count) \(jobs.count) \(origins)"), projectID: projectID)
        let datName = record.name
        // L'annulation d'une tâche ne se transmet pas à une tâche détachée : on garde la main sur celle-ci.
        let worker = Task.detached {
            await downloader.run(jobs: jobs, kinds: kinds, system: system, datName: datName, credentials: credentials, progress: { state in
                Task { @MainActor in session.progress = state }
            }, isCancelled: { Task.isCancelled })
        }
        session.worker = worker
        session.task = Task {
            let result = await worker.value
            session.progress = result
            session.lastResult = result
            session.isRunning = false
            session.task = nil
            session.worker = nil
            log(.imagesDownloaded, details: String(localized: "log.detail.imagesDone \(project.name) \(result.downloaded) \(result.cached) \(result.notFound) \(result.failed) \(result.metadataFetched)"), projectID: projectID)
            if result.interrupted {
                log(.error, details: String(localized: "log.detail.imagesInterrupted \(project.name) \(result.lastError ?? "")"), projectID: projectID)
            }
            invalidateMedia(for: projectID)
            applyMetadata(for: projectID)
        }
    }

    func cancelOnlineMedia(for projectID: UUID) {
        onlineMediaSessions[projectID]?.worker?.cancel()
    }

    /// Reporte les métadonnées enregistrées sur la liste des jeux, puis recalcule la sélection.
    func applyMetadata(for projectID: UUID) {
        guard let project = project(projectID), let session = selectionSessions[projectID], let system = libretroSystem(for: project) else { return }
        let metadata = metadataStore.load(system: system)
        guard !metadata.isEmpty else { return }
        for index in session.entries.indices {
            session.entries[index].metadata = metadata[session.entries[index].name]
        }
        recomputeSelection(for: projectID)
    }

    /// Vérifie des identifiants ScreenScraper auprès du service (ssuserInfos).
    func checkScreenScraper(_ credentials: ScreenScraperCredentials) async -> Result<String, Error> {
        do {
            let (data, status) = try await OnlineMediaDownloader.urlSessionFetch(ScreenScraperAPI.userInfoURL(credentials: credentials))
            guard status == 200 else { throw ScreenScraperError.status(status) }
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let response = root["response"] as? [String: Any], let user = response["ssuser"] as? [String: Any] else {
                throw ScreenScraperError.malformed
            }
            let name = user["id"] as? String ?? credentials.userID
            let threads = (user["maxthreads"] as? String) ?? ""
            let quota = (user["maxrequestsperday"] as? String) ?? ""
            return .success("\(name) · \(threads) · \(quota)")
        } catch {
            return .failure(error)
        }
    }
}
