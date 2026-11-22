import Foundation
import RomCore
import SwiftUI

/// Exécution de la consolidation d'un projet (lot 4b) : opération en cours ou dernière opération.
@MainActor
@Observable
final class ExecutionSession {
    let projectID: UUID
    /// Dernière opération connue (en cours, interrompue, terminée ou annulée).
    var manifest: ConsolidationManifest?
    var isRunning = false
    var progress = ConsolidationProgress()
    var errorMessage: String?
    var task: Task<Void, Never>?
    var startedAt: Date?

    init(projectID: UUID) {
        self.projectID = projectID
    }

    /// Opération interrompue (arrêt ou fermeture) qui peut reprendre.
    var canResume: Bool {
        guard let manifest, !isRunning else { return false }
        return !manifest.isFinished && !manifest.isUndone && manifest.pendingCount > 0
    }
}

extension AppModel {
    func executionSession(for projectID: UUID) -> ExecutionSession {
        if let session = executionSessions[projectID] { return session }
        let session = ExecutionSession(projectID: projectID)
        session.manifest = consolidationStore.load(projectID: projectID).first
        executionSessions[projectID] = session
        return session
    }

    /// Lance (ou reprend) la copie selon le plan simulé. Rien ne démarre sans plan (F-30).
    func startConsolidation(for projectID: UUID, resume: Bool) {
        guard let project = project(projectID), let plan = outputSession(for: projectID)?.plan else { return }
        let session = executionSession(for: projectID)
        guard !session.isRunning else { return }
        session.errorMessage = nil

        // Accès aux dossiers (bac à sable) pendant toute l'opération.
        var accessed: [URL] = []
        for folder in project.sources + project.biosFolders {
            if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
                accessed.append(resolved.url)
            }
        }
        if let data = project.output.targetBookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
            accessed.append(resolved.url)
        }
        let accessedURLs = accessed
        let release: @Sendable () -> Void = { for url in accessedURLs { url.stopAccessingSecurityScopedResource() } }

        let manifest: ConsolidationManifest
        do {
            manifest = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, resuming: resume ? session.manifest : nil, environment: .fileSystem)
        } catch let error as ConsolidationError {
            session.errorMessage = describe(error)
            log(.error, details: "\(project.name) — \(describe(error))", projectID: projectID)
            release()
            return
        } catch {
            session.errorMessage = error.localizedDescription
            release()
            return
        }
        session.manifest = manifest
        session.isRunning = true
        session.startedAt = Date()
        try? consolidationStore.save(manifest)
        log(resume ? .consolidationResumed : .consolidationStarted, details: String(localized: "log.detail.consolidationStarted \(project.name) \(manifest.pendingCount) \(ByteCountFormatter.string(fromByteCount: manifest.bytesTotal, countStyle: .file))"), files: [plan.targetPath], projectID: projectID)

        let store = consolidationStore
        session.task = Task.detached(priority: .userInitiated) {
            let result = ConsolidationRunner.run(
                manifest: manifest, plan: plan, environment: .fileSystem,
                save: { updated in
                    try? store.save(updated)
                    Task { @MainActor in session.manifest = updated }
                },
                progress: { progress in
                    Task { @MainActor in session.progress = progress }
                },
                isCancelled: { Task.isCancelled }
            )
            await MainActor.run {
                session.manifest = result
                session.isRunning = false
                session.task = nil
                release()
                let details = String(localized: "log.detail.consolidationDone \(project.name) \(result.doneCount) \(result.failedCount) \(result.clonedCount)")
                self.log(result.wasCancelled ? .consolidationCancelled : .consolidationFinished, details: details, files: [plan.targetPath], projectID: projectID)
                // Opération allée au bout : la cible a changé, le plan est à recalculer (il le sera sans clic).
                if result.isFinished { self.outputSessions[projectID]?.plan = nil }
                if result.isFinished, result.failedCount == 0, var project = self.project(projectID), project.currentStep == .execution {
                    project.completeCurrentStep()
                    _ = self.save(project)
                }
            }
        }
    }

    func cancelConsolidation(for projectID: UUID) {
        executionSessions[projectID]?.task?.cancel()
    }

    /// Annulation de la dernière consolidation (F-31) : déplacement dans « _annulé », aucune suppression.
    func undoLastConsolidation(for projectID: UUID) {
        guard let project = project(projectID) else { return }
        let session = executionSession(for: projectID)
        guard let manifest = session.manifest, !session.isRunning, !manifest.isUndone else { return }
        var accessed: [URL] = []
        if let data = project.output.targetBookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
            accessed.append(resolved.url)
        }
        defer { for url in accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let store = consolidationStore
            let undone = try ConsolidationRunner.undo(manifest: manifest) { try? store.save($0) }
            session.manifest = undone
            outputSessions[projectID]?.plan = nil
            log(.consolidationUndone, details: String(localized: "log.detail.consolidationUndone \(project.name) \(undone.doneCount) \(undone.undoFolder)"), files: [manifest.targetPath], projectID: projectID)
        } catch {
            session.errorMessage = error.localizedDescription
            log(.error, details: String(localized: "log.detail.undoFailed \(project.name) \(error.localizedDescription)"), projectID: projectID)
        }
    }

    private func describe(_ error: ConsolidationError) -> String {
        switch error {
        case .insufficientSpace(let needed, let available):
            String(localized: "execution.error.space \(ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)) \(ByteCountFormatter.string(fromByteCount: available, countStyle: .file))")
        case .targetUnreachable:
            String(localized: "execution.error.target")
        case .nothingToDo:
            String(localized: "execution.error.nothing")
        }
    }
}
