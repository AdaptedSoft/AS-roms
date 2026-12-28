import Foundation
import RomCore
import SwiftUI

/// Analyse d'un projet : avancement, rapport et tâche en cours.
@MainActor
@Observable
final class ScanSession {
    enum Phase {
        case idle
        case scanning
        case matching
    }

    let projectID: UUID
    var level: ScanLevel
    var phase: Phase = .idle
    var progress = ScanProgress()
    /// Dernier rapport, rechargé depuis le disque à l'ouverture du projet (F-10).
    var report: AnalysisReport? {
        didSet { romsByID = Dictionary((report?.roms ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
    }
    /// Roms du rapport par identifiant, pour les vues qui en cherchent quelques-unes (inspecteur, vignettes).
    private(set) var romsByID: [UUID: AnalyzedRom] = [:]
    /// Vrai pendant la relecture du rapport enregistré.
    var isLoadingReport = false
    /// État (DAT et dossiers) pour lequel une analyse automatique a déjà été lancée : une analyse
    /// annulée par l'utilisateur n'est pas relancée dans son dos.
    var autoScanKey: String?
    /// Dossiers dont l'accès sécurisé est ouvert pendant le scan.
    var accessedURLs: [URL] = []
    var task: Task<Void, Never>?

    var isRunning: Bool { phase != .idle }

    init(projectID: UUID, level: ScanLevel, report: AnalysisReport?) {
        self.projectID = projectID
        self.level = level
        self.report = report
        self.romsByID = Dictionary((report?.roms ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func roms(withIDs ids: [UUID]) -> [AnalyzedRom] {
        ids.compactMap { romsByID[$0] }
    }
}

extension AppModel {
    func scanSession(for projectID: UUID) -> ScanSession? {
        scanSessions[projectID]
    }

    /// Charge le rapport conservé, s'il existe, à l'ouverture d'une étape ; la lecture du JSON
    /// (plusieurs dizaines de Mo pour l'arcade) se fait hors du fil principal.
    func loadStoredReport(for projectID: UUID) async {
        if let existing = scanSessions[projectID] {
            // Une autre vue est en train de le charger : attendre qu'elle ait fini.
            while existing.isLoadingReport { try? await Task.sleep(for: .milliseconds(50)) }
            return
        }
        let session = ScanSession(projectID: projectID, level: .quick, report: nil)
        session.isLoadingReport = true
        scanSessions[projectID] = session
        let store = analysisStore
        let report = await Task.detached { store.load(projectID: projectID) }.value
        if let report {
            session.level = report.level
            session.report = report
        }
        session.isLoadingReport = false
    }

    /// Lance l'analyse des sources du projet en arrière-plan (NF-07), puis la comparaison au DAT.
    func startScan(projectID: UUID, level: ScanLevel) {
        guard let project = project(projectID), !(scanSessions[projectID]?.isRunning ?? false) else { return }
        let session = scanSessions[projectID] ?? ScanSession(projectID: projectID, level: level, report: nil)
        session.level = level
        scanSessions[projectID] = session

        var sources: [ScanSource] = []
        for (folders, isBios) in [(project.sources, false), (project.biosFolders, true)] {
            for folder in folders {
                var url = folder.url
                if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data) {
                    url = resolved.url
                }
                if url.startAccessingSecurityScopedResource() {
                    session.accessedURLs.append(url)
                }
                sources.append(ScanSource(id: folder.id, url: url, isBios: isBios))
            }
        }

        let cacheURL = directories.hashCacheFile
        let folders = sources.map(\.url.path)
        // Décompression des .chd et empreintes : travail processeur, jusqu'à 8 fichiers à la fois.
        let scanner = SourceScanner(maxConcurrency: min(8, ProcessInfo.processInfo.activeProcessorCount))
        let datRecord = project.datID.flatMap { datRecord($0) }
        let library = datLibrary
        let signature = project.scanSignature
        session.phase = .scanning
        session.progress = ScanProgress()
        log(.scanStarted, details: "\(project.name) (\(level.rawValue))", files: sources.map(\.url.path), projectID: projectID)

        session.task = Task {
            let cache = await Task.detached { HashCache.load(from: cacheURL) }.value
            let scan = await scanner.scan(sources: sources, level: level, cache: cache) { progress in
                Task { @MainActor in
                    session.progress = progress
                }
            }
            session.phase = .matching
            let datID = datRecord?.id
            let report: AnalysisReport = await Task.detached {
                // Même annulée, l'analyse partielle est comparée au DAT : les fichiers déjà lus ont leur statut.
                var dat: DatFile?
                if let datRecord {
                    dat = try? library.load(datRecord)
                }
                return AnalysisReport.make(projectID: projectID, scan: scan, dat: dat, datID: datID, sourceSignature: signature)
            }.value
            let cacheError: String? = await Task.detached {
                do {
                    try HashCache.update(at: cacheURL, adding: scan.newCacheRecords, cleaning: scan.wasCancelled ? [] : folders)
                    return nil
                } catch {
                    return error.localizedDescription
                }
            }.value
            if let cacheError { self.errorMessage = cacheError }
            self.finishScan(session, scan: scan, report: report, projectName: project.name, datMissing: datRecord != nil && !report.hasDat)
        }
    }

    /// Le rapport ne correspond plus au projet : DAT changé (ou mis à jour), dossiers ajoutés ou retirés.
    func isReportStale(_ report: AnalysisReport, for project: Project) -> Bool {
        guard let record = project.datID.flatMap({ datRecord($0) }) else { return false }
        if !report.hasDat { return true }
        if report.datID != record.id || report.datVersion != record.version { return true }
        // Analyse ancienne : un BIOS rangé dans une archive ne peut pas en être extrait.
        if report.bios?.contains(where: \.needsReanalysis) == true { return true }
        if let signature = report.sourceSignature, signature != project.scanSignature { return true }
        return false
    }

    /// Lance l'analyse sans clic quand il n'y a pas de rapport ou qu'il est périmé (avenant 1.4, P-10).
    /// Une seule fois par état du projet : si l'utilisateur annule, il garde la main.
    func autoScanIfNeeded(projectID: UUID) {
        guard let project = project(projectID), !project.sources.isEmpty,
              let record = project.datID.flatMap({ datRecord($0) }),
              let session = scanSessions[projectID], !session.isRunning, !session.isLoadingReport else { return }
        let key = record.id.uuidString + "|" + record.version + "|" + project.scanSignature
        guard session.autoScanKey != key else { return }
        let needed: Bool
        if let report = session.report {
            needed = !report.wasCancelled && isReportStale(report, for: project)
        } else {
            needed = true
        }
        session.autoScanKey = key
        if needed { startScan(projectID: projectID, level: session.level) }
    }

    func cancelScan(projectID: UUID) {
        scanSessions[projectID]?.task?.cancel()
    }

    private func finishScan(_ session: ScanSession, scan: ScanResult, report: AnalysisReport, projectName: String, datMissing: Bool) {
        for url in session.accessedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        session.accessedURLs = []
        session.progress.filesDone = session.progress.filesTotal
        session.report = report
        session.phase = .idle
        session.task = nil
        // Projet supprimé pendant l'analyse : son rapport ne doit pas réapparaître sur le disque.
        guard project(session.projectID) != nil else { return }

        // Le rapport est conservé même partiel (annulation) : il sera remplacé par la prochaine analyse.
        do {
            try analysisStore.save(report)
        } catch {
            errorMessage = error.localizedDescription
        }
        if datMissing {
            log(.error, details: String(localized: "log.detail.datUnreadable \(projectName)"), projectID: session.projectID)
        }

        let scanSummary = String(localized: "log.detail.scanSummary \(projectName) \(report.roms.count) \(scan.filesScanned) \(scan.cacheHits) \(scan.issues.count)")
        log(scan.wasCancelled ? .scanCancelled : .scanFinished, details: scanSummary, projectID: session.projectID)
        if report.hasDat {
            let s = report.summary
            log(.analysisCompleted, details: String(localized: "log.detail.analysisSummary \(projectName) \(report.datName ?? "") \(s.matched) \(s.misnamed) \(s.unknown) \(s.missing) \(s.duplicates) \(s.gamesComplete) \(s.gamesTotal)"), projectID: session.projectID)
        }
    }

    /// Nom d'affichage d'une source (ou d'un dossier BIOS) du projet.
    func sourceName(_ sourceID: UUID, in project: Project) -> String {
        project.sourceName(sourceID)
    }
}
