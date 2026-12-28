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
    /// Annulation en cours : (fichiers traités, total).
    var undoProgress: (done: Int, total: Int)?
    var progress = ConsolidationProgress()
    var errorMessage: String?
    var task: Task<Void, Never>?
    /// Début de la copie elle-même et octets déjà faits à ce moment : sert au temps restant.
    var startedAt: Date?
    var bytesAtStart: Int64 = 0
    /// Temps restant estimé, d'après le débit depuis le départ.
    var remaining: TimeInterval?
    /// Le plan d'origine de la dernière opération est enregistré : elle peut reprendre.
    var hasOrder = false

    init(projectID: UUID) {
        self.projectID = projectID
    }

    var isBusy: Bool { isRunning || undoProgress != nil }

    func receive(_ progress: ConsolidationProgress) {
        self.progress = progress
        guard let startedAt else { return }
        let elapsed = Date().timeIntervalSince(startedAt)
        let copied = progress.bytesDone - bytesAtStart
        guard elapsed > 5, copied > 0 else { return }
        remaining = elapsed * Double(max(0, progress.bytesTotal - progress.bytesDone)) / Double(copied)
    }

    /// Opération interrompue (arrêt ou fermeture) qui peut reprendre.
    var canResume: Bool { isInterrupted && hasOrder }

    var isInterrupted: Bool {
        guard let manifest, !isRunning else { return false }
        return !manifest.isFinished && !manifest.isUndoStarted && manifest.pendingCount > 0
    }
}

/// Limite les mises à jour de l'écran à une dizaine par seconde, même avec des milliers de petits fichiers.
private final class ProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date.distantPast

    func allows(_ progress: ConsolidationProgress) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        guard progress.filesDone == progress.filesTotal || now.timeIntervalSince(last) >= 0.1 else { return false }
        last = now
        return true
    }
}

extension AppModel {
    /// Copies et annulations en cours, tous projets confondus.
    var busyExecutions: [ExecutionSession] { executionSessions.values.filter(\.isBusy) }

    func executionSession(for projectID: UUID) -> ExecutionSession {
        if let session = executionSessions[projectID] { return session }
        let session = ExecutionSession(projectID: projectID)
        session.manifest = consolidationStore.load(projectID: projectID).first
        if session.isInterrupted, let manifest = session.manifest {
            session.hasOrder = consolidationStore.loadOrder(for: manifest) != nil
        }
        executionSessions[projectID] = session
        return session
    }

    /// Lance (ou reprend) la copie selon le plan simulé. Rien ne démarre sans plan (F-30).
    func startConsolidation(for projectID: UUID, resume: Bool) {
        guard let project = project(projectID) else { return }
        let session = executionSession(for: projectID)
        guard !session.isBusy else { return }
        // Une reprise suit le plan et la cible d'origine, jamais les réglages actuels (avenant 1.8).
        let order: ConsolidationOrder
        if resume {
            guard let stored = session.manifest.flatMap({ consolidationStore.loadOrder(for: $0) }) else {
                session.hasOrder = false
                return
            }
            order = stored
        } else {
            guard let plan = outputSession(for: projectID)?.plan else { return }
            order = ConsolidationOrder(plan: plan, targetBookmark: project.output.targetBookmark)
        }
        let plan = order.plan
        session.errorMessage = nil

        // Accès aux dossiers (bac à sable) pendant toute l'opération.
        var accessed: [URL] = []
        for folder in project.sources + project.biosFolders {
            if let data = folder.bookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
                accessed.append(resolved.url)
            }
        }
        if let data = order.targetBookmark, let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
            accessed.append(resolved.url)
        }
        let accessedURLs = accessed
        let release: @Sendable () -> Void = { for url in accessedURLs { url.stopAccessingSecurityScopedResource() } }

        let store = consolidationStore
        let protected = protectedFolders(of: project)
        let previous = resume ? session.manifest : nil
        let throttle = ProgressThrottle()
        session.isRunning = true
        session.progress = ConsolidationProgress()
        session.startedAt = nil
        session.remaining = nil
        session.task = Task.detached(priority: .userInitiated) {
            // Le Mac ne se met pas en veille tant que la copie dure (l'écran, lui, peut s'éteindre).
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Copy")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let manifest: ConsolidationManifest
            do {
                var prepared = try ConsolidationRunner.prepare(plan: plan, projectID: projectID, resuming: previous, protectedFolders: protected, environment: .fileSystem)
                prepared.targetBookmark = prepared.targetBookmark ?? order.targetBookmark
                // Sans plan ni suivi enregistrés, une interruption ne pourrait pas être reprise : on ne commence pas.
                if !resume { try store.saveOrder(order, for: prepared) }
                try store.save(prepared)
                manifest = prepared
            } catch {
                await MainActor.run {
                    session.isRunning = false
                    session.task = nil
                    release()
                    let message = (error as? ConsolidationError).map(self.describe) ?? error.localizedDescription
                    session.errorMessage = message
                    self.log(.error, details: "\(project.name) — \(message)", projectID: projectID)
                }
                return
            }
            await MainActor.run {
                session.manifest = manifest
                session.hasOrder = true
                session.startedAt = Date()
                session.bytesAtStart = manifest.bytesDone
                self.log(resume ? .consolidationResumed : .consolidationStarted, details: String(localized: "log.detail.consolidationStarted \(project.name) \(manifest.pendingCount) \(ByteCountFormatter.string(fromByteCount: manifest.bytesTotal, countStyle: .file))"), files: [plan.targetPath], projectID: projectID)
            }
            let result = ConsolidationRunner.run(
                manifest: manifest, plan: plan, environment: .fileSystem,
                save: { try store.save($0) },
                update: { try store.append($0, index: $1) },
                progress: { progress in
                    guard throttle.allows(progress) else { return }
                    Task { @MainActor in session.receive(progress) }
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
                if let message = result.interruption {
                    self.log(.error, details: "\(project.name) — \(message)", projectID: projectID)
                }
                // Opération allée au bout : la cible a changé, le plan est à recalculer (il le sera sans clic).
                if result.isFinished {
                    self.outputSessions[projectID]?.plan = nil
                    store.deleteOrder(for: result)
                    session.hasOrder = false
                }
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
        guard let manifest = session.manifest, !session.isBusy, !manifest.isUndone else { return }
        session.errorMessage = nil
        // L'accès à la cible de l'opération, sinon celui du projet (opérations d'une version précédente).
        var accessed: [URL] = []
        for data in [manifest.targetBookmark, project.output.targetBookmark].compactMap({ $0 }) {
            if let resolved = try? FolderBookmark.resolve(data), resolved.url.startAccessingSecurityScopedResource() {
                accessed.append(resolved.url)
            }
        }
        let accessedURLs = accessed
        let store = consolidationStore
        session.undoProgress = (0, manifest.doneCount)
        session.task = Task.detached(priority: .userInitiated) {
            let outcome = Result {
                try ConsolidationRunner.undo(
                    manifest: manifest,
                    save: { try store.save($0) },
                    update: { try store.append($0, index: $1) },
                    progress: { done, total in
                        guard done % 50 == 0 || done == total else { return }
                        Task { @MainActor in if session.undoProgress != nil { session.undoProgress = (done, total) } }
                    }
                )
            }
            await MainActor.run {
                for url in accessedURLs { url.stopAccessingSecurityScopedResource() }
                session.undoProgress = nil
                session.task = nil
                switch outcome {
                case .success(let undone):
                    session.manifest = undone
                    self.outputSessions[projectID]?.plan = nil
                    let moved = undone.records.filter { $0.undo == .moved }.count
                    self.log(.consolidationUndone, details: String(localized: "log.detail.consolidationUndone \(project.name) \(moved) \(undone.undoFolder)"), files: [manifest.targetPath], projectID: projectID)
                case .failure(let error):
                    // Ce qui a déjà été déplacé est dans le suivi : l'annulation peut être relancée.
                    session.manifest = store.load(projectID: projectID).first ?? manifest
                    let message = (error as? ConsolidationError).map(self.describe) ?? error.localizedDescription
                    session.errorMessage = message
                    self.log(.error, details: String(localized: "log.detail.undoFailed \(project.name) \(message)"), projectID: projectID)
                }
            }
        }
    }

    /// Fermeture de l'application : arrête les copies, laisse finir une annulation, et attend.
    func stopExecutionsBeforeQuitting() async {
        for session in busyExecutions {
            if session.isRunning { session.task?.cancel() }
            await session.task?.value
        }
    }

    private func describe(_ error: ConsolidationError) -> String {
        switch error {
        case .insufficientSpace(let needed, let available):
            String(localized: "execution.error.space \(ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)) \(ByteCountFormatter.string(fromByteCount: available, countStyle: .file))")
        case .insufficientTemporarySpace(let needed, let available):
            String(localized: "execution.error.temporarySpace \(ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)) \(ByteCountFormatter.string(fromByteCount: available, countStyle: .file))")
        case .targetOverlapsSource(let conflict):
            describe(conflict)
        case .targetUnreachable:
            String(localized: "execution.error.target")
        case .nothingToDo:
            String(localized: "execution.error.nothing")
        case .planMismatch, .alreadyUndone:
            String(localized: "execution.resume.unavailable")
        }
    }
}
