import Darwin
import Foundation

/// État d'un fichier dans une opération de consolidation.
public enum ConsolidationState: String, Codable, Sendable, CaseIterable, Hashable {
    case pending
    case done
    case failed
}

/// Ce que l'annulation a fait d'un fichier (F-31, avenant 1.8).
public enum UndoOutcome: String, Codable, Sendable, Hashable {
    /// Déplacé dans « _annulé » ; le fichier qu'il avait remplacé est revenu à sa place.
    case moved
    /// Modifié depuis la copie : laissé en place.
    case modified
    /// Introuvable à sa place : rien à déplacer.
    case missing
    /// Déplacement refusé : l'annulation peut être relancée.
    case failed
}

/// Un fichier d'une opération : ce qui a été fait, vérifié, et où est parti un éventuel fichier remplacé.
public struct ConsolidationRecord: Codable, Identifiable, Sendable, Equatable {
    public var destination: String
    public var sourcePath: String
    public var size: Int64
    public var state: ConsolidationState
    public var error: String?
    /// Empreintes du fichier écrit, relu après copie (NF-02).
    public var crc32: String?
    public var sha1: String?
    /// Fichier qui occupait la destination, déplacé dans « _annulé » avant remplacement (jamais effacé).
    public var replacedBackup: String?
    /// Copie par clone APFS (F-32) plutôt que par lecture / écriture.
    public var cloned: Bool
    public var isBios: Bool
    /// Mise en place annoncée, pas encore confirmée : après une coupure, dit ce qui a pu se passer (NF-05).
    public var delivering: Bool?
    /// Date de modification du fichier une fois en place (secondes depuis 1970) : dit s'il a changé depuis.
    public var modifiedAt: Double?
    /// Taille du fichier en place (celle d'une archive ou d'un .chd diffère de la taille prévue).
    public var writtenSize: Int64?
    public var undo: UndoOutcome?
    public var undoError: String?
    /// Original copié parce que sa conversion a échoué (F-27) : destination du .chd prévu, et raison.
    public var fallbackOf: String?
    public var fallbackReason: String?

    public var id: String { destination }
}

/// Journal d'une consolidation, écrit après chaque fichier dans le dossier de l'application :
/// permet la reprise (NF-05) et l'annulation (F-31).
public struct ConsolidationManifest: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: UUID
    public var projectID: UUID
    public var targetPath: String
    public var startedAt: Date
    public var finishedAt: Date?
    public var wasCancelled: Bool
    public var undoneAt: Date?
    /// Fichiers du plan non écrits car déjà présents (sans « remplacer »).
    public var skippedExisting: Int
    public var records: [ConsolidationRecord]
    /// Ce que la simulation annonçait ne pas copier (avenant 1.9) ; `nil` pour une opération antérieure.
    public var notCopied: [String]?
    /// Accès à la cible de l'opération : l'annulation s'en sert, même si le projet a changé de cible.
    public var targetBookmark: Data?
    /// Numéro du dernier enregistrement complet : une ligne de suivi d'un numéro antérieur est ignorée.
    public var revision: Int?
    /// Arrêt imposé par une panne du suivi (disque du Mac plein, par exemple).
    public var interruption: String?

    /// Une annulation a commencé : l'opération ne peut plus reprendre.
    public var isUndoStarted: Bool { undoneAt != nil || records.contains { $0.undo != nil } }
    /// Fichiers que l'annulation n'a pas pu remettre dans l'état d'avant.
    public var undoLeftovers: [ConsolidationRecord] { records.filter { $0.undo != nil && $0.undo != .moved } }
    /// Conversions remplacées par la copie des originaux, avec la raison.
    public var conversionFallbacks: [(destination: String, reason: String)] {
        var seen = Set<String>()
        return records.compactMap { record in
            guard let name = record.fallbackOf, seen.insert(name).inserted else { return nil }
            return (name, record.fallbackReason ?? "")
        }
    }

    public var isFinished: Bool { finishedAt != nil }
    public var isUndone: Bool { undoneAt != nil }
    public var doneCount: Int { records.filter { $0.state == .done }.count }
    public var failedCount: Int { records.filter { $0.state == .failed }.count }
    public var pendingCount: Int { records.filter { $0.state == .pending }.count }
    public var bytesDone: Int64 { records.filter { $0.state == .done }.reduce(0) { $0 + $1.size } }
    public var bytesTotal: Int64 { records.reduce(0) { $0 + $1.size } }
    public var clonedCount: Int { records.filter { $0.state == .done && $0.cloned }.count }

    /// Sous-dossier de « _annulé » propre à cette opération.
    public var undoFolder: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "_annulé/" + formatter.string(from: startedAt) + " " + String(id.uuidString.prefix(4))
    }
}

/// Ce qui a été demandé au départ d'une opération : le plan complet et l'accès à sa cible.
public struct ConsolidationOrder: Codable, Sendable, Equatable {
    public var plan: CopyPlan
    public var targetBookmark: Data?

    public init(plan: CopyPlan, targetBookmark: Data?) {
        self.plan = plan
        self.targetBookmark = targetBookmark
    }
}

/// Stockage des manifestes : un fichier par opération, dans « Consolidations/<projet>/ ».
public struct ConsolidationStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileURL(for manifest: ConsolidationManifest) -> URL {
        directory.appendingPathComponent(manifest.projectID.uuidString, isDirectory: true)
            .appendingPathComponent("\(manifest.id.uuidString).json")
    }

    public func save(_ manifest: ConsolidationManifest) throws {
        let url = fileURL(for: manifest)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONCoding.encoder.encode(manifest).write(to: url, options: [.atomic])
        // Les lignes de suivi sont maintenant dans le manifeste ; si ce retrait échoue, leur numéro les périme.
        try? FileManager.default.removeItem(at: updatesURL(for: manifest))
    }

    // Suivi fichier par fichier : une ligne ajoutée par changement, au lieu de tout réécrire à chaque fois.

    private struct Update: Codable {
        var revision: Int
        var index: Int
        var record: ConsolidationRecord
    }

    private func updatesURL(for manifest: ConsolidationManifest) -> URL {
        fileURL(for: manifest).deletingPathExtension().appendingPathExtension("suivi")
    }

    /// Ajoute l'état d'un fichier de l'opération au suivi.
    public func append(_ manifest: ConsolidationManifest, index: Int) throws {
        let encoder = JSONEncoder()
        var line = try encoder.encode(Update(revision: manifest.revision ?? 0, index: index, record: manifest.records[index]))
        line.append(0x0A)
        let url = updatesURL(for: manifest)
        if !FileManager.default.fileExists(atPath: url.path) {
            try Data().write(to: url)
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    private func applyUpdates(to manifest: inout ConsolidationManifest) {
        guard let data = try? Data(contentsOf: updatesURL(for: manifest)) else { return }
        let decoder = JSONDecoder()
        // Une dernière ligne tronquée par une coupure est illisible : elle est ignorée.
        for line in data.split(separator: 0x0A) {
            guard let update = try? decoder.decode(Update.self, from: Data(line)), update.revision == manifest.revision ?? 0 else { continue }
            if manifest.records.indices.contains(update.index) {
                manifest.records[update.index] = update.record
            } else if update.index == manifest.records.count {
                manifest.records.append(update.record)
            }
        }
    }

    /// Opérations d'un projet, la plus récente d'abord.
    public func load(projectID: UUID) -> [ConsolidationManifest] {
        let folder = directory.appendingPathComponent(projectID.uuidString, isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.compactMap { url -> ConsolidationManifest? in
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url),
                  var manifest = try? JSONCoding.decoder.decode(ConsolidationManifest.self, from: data),
                  manifest.schemaVersion <= ConsolidationManifest.currentSchemaVersion else { return nil }
            applyUpdates(to: &manifest)
            return manifest
        }.sorted { $0.startedAt > $1.startedAt }
    }

    // Plan d'origine, écrit une fois au départ : une reprise n'utilise que lui (NF-05, avenant 1.8).

    private func planURL(for manifest: ConsolidationManifest) -> URL {
        fileURL(for: manifest).deletingPathExtension().appendingPathExtension("plan")
    }

    public func saveOrder(_ order: ConsolidationOrder, for manifest: ConsolidationManifest) throws {
        let url = planURL(for: manifest)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONCoding.encoder.encode(order).write(to: url, options: [.atomic])
    }

    /// `nil` pour une opération commencée avant l'enregistrement du plan : elle ne peut pas reprendre.
    public func loadOrder(for manifest: ConsolidationManifest) -> ConsolidationOrder? {
        guard let data = try? Data(contentsOf: planURL(for: manifest)) else { return nil }
        return try? JSONCoding.decoder.decode(ConsolidationOrder.self, from: data)
    }

    /// Opération terminée : son plan ne sert plus (fichier propre à l'application).
    public func deleteOrder(for manifest: ConsolidationManifest) {
        try? FileManager.default.removeItem(at: planURL(for: manifest))
    }

    /// Efface les manifestes d'un projet (fichiers propres à l'application).
    public func delete(projectID: UUID) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(projectID.uuidString, isDirectory: true))
    }
}

public struct ConsolidationProgress: Sendable, Equatable {
    public var filesDone = 0
    public var filesTotal = 0
    public var bytesDone: Int64 = 0
    public var bytesTotal: Int64 = 0
    public var currentDestination: String?

    public init() {}
}

public enum ConsolidationError: Error, Equatable {
    case insufficientSpace(needed: Int64, available: Int64)
    /// Place temporaire insuffisante sur le disque du Mac pour ouvrir les archives (avenant 1.11).
    case insufficientTemporarySpace(needed: Int64, available: Int64)
    case targetUnreachable(String)
    case nothingToDo
    /// La cible est un dossier lu par le projet, placée dedans ou au-dessus (avenant 1.7).
    case targetOverlapsSource(TargetGuard.Conflict)
    /// Reprise avec un plan absent ou différent de celui de l'opération : les fichiers seraient faux (avenant 1.8).
    case planMismatch
    /// L'opération a été annulée, même en partie : elle ne reprend pas.
    case alreadyUndone
}

/// Accès au disque injectable (espace libre, point d'altération pour les tests de vérification).
public struct ConsolidationEnvironment: Sendable {
    public var freeSpace: @Sendable (URL) -> Int64?
    /// Appelé après la copie temporaire et avant la vérification (tests NF-02).
    public var afterCopy: (@Sendable (URL) -> Void)?

    public init(freeSpace: @escaping @Sendable (URL) -> Int64?, afterCopy: (@Sendable (URL) -> Void)? = nil) {
        self.freeSpace = freeSpace
        self.afterCopy = afterCopy
    }

    public static let fileSystem = ConsolidationEnvironment(freeSpace: { FreeSpace.available(at: $0) })
}

/// Exécution d'un plan de copie (lot 4b). Règles : sources jamais touchées (NF-01) ; chaque fichier
/// relu et comparé (NF-02) ; espace vérifié avant de commencer (NF-03) ; un fichier existant n'est
/// remplacé que si le plan le dit, et il est alors déplacé dans « _annulé », jamais effacé (NF-04,
/// F-31) ; le manifeste enregistré après chaque fichier permet la reprise (NF-05) ; clone APFS quand
/// c'est possible (F-32). Les seuls fichiers effacés sont les copies temporaires de l'opération elle-même.
public enum ConsolidationRunner {
    static let partialSuffix = ".partiel"

    /// Prépare le manifeste à partir du plan (ou reprend un manifeste inachevé), refuse une cible qui touche
    /// un dossier protégé (sources, BIOS, images du projet) et contrôle l'espace libre.
    public static func prepare(plan: CopyPlan, projectID: UUID, resuming: ConsolidationManifest? = nil, protectedFolders: [URL] = [], environment: ConsolidationEnvironment) throws -> ConsolidationManifest {
        let target = URL(fileURLWithPath: plan.targetPath, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ConsolidationError.targetUnreachable(plan.targetPath)
        }
        // Une reprise écrit dans la cible d'origine de l'opération : les deux sont contrôlées.
        for path in Set([plan.targetPath, resuming?.targetPath ?? plan.targetPath]).sorted() {
            if let conflict = TargetGuard.conflict(target: URL(fileURLWithPath: path, isDirectory: true), protected: protectedFolders) {
                throw ConsolidationError.targetOverlapsSource(conflict)
            }
        }
        if let resuming {
            guard !resuming.isUndoStarted else { throw ConsolidationError.alreadyUndone }
            let sources = Dictionary(plan.items.map { ($0.destination, $0.sourcePath) }, uniquingKeysWith: { first, _ in first })
            guard resuming.targetPath == plan.targetPath,
                  resuming.records.allSatisfy({ $0.state == .done || $0.fallbackOf != nil || sources[$0.destination] == $0.sourcePath }) else {
                throw ConsolidationError.planMismatch
            }
        }
        var manifest = resuming ?? ConsolidationManifest(
            schemaVersion: ConsolidationManifest.currentSchemaVersion, id: UUID(), projectID: projectID, targetPath: plan.targetPath,
            startedAt: Date(), finishedAt: nil, wasCancelled: false, undoneAt: nil, skippedExisting: 0, records: []
        )
        manifest.wasCancelled = false
        manifest.finishedAt = nil
        manifest.interruption = nil
        manifest.revision = (manifest.revision ?? 0) + 1
        // Une reprise garde la liste de départ : rien ne s'y ajoute.
        for item in plan.items where resuming == nil && plan.willWrite(item) {
            manifest.records.append(ConsolidationRecord(
                destination: item.destination, sourcePath: item.sourcePath, size: item.size, state: .pending,
                error: nil, crc32: nil, sha1: nil, replacedBackup: nil, cloned: false, isBios: item.isBios
            ))
        }
        // Un lien symbolique placé dans la cible peut mener à une source : les dossiers d'arrivée sont contrôlés aussi.
        if !protectedFolders.isEmpty {
            let parents = Set(manifest.records.filter { $0.state != .done }.map { ($0.destination as NSString).deletingLastPathComponent })
            for parent in parents.sorted() {
                let folder = URL(fileURLWithPath: manifest.targetPath, isDirectory: true).appendingPathComponent(parent, isDirectory: true)
                if let conflict = TargetGuard.conflict(target: folder, protected: protectedFolders), conflict.relation != .above {
                    throw ConsolidationError.targetOverlapsSource(conflict)
                }
            }
        }
        reconcile(&manifest, target: target)
        restoreInterruptedConversions(&manifest, plan: plan)
        // Un fichier en échec lors d'une tentative précédente est retenté.
        for index in manifest.records.indices where manifest.records[index].state == .failed {
            manifest.records[index].state = .pending
            manifest.records[index].error = nil
        }
        manifest.skippedExisting = plan.items.count - plan.filesToWrite
        manifest.notCopied = plan.allNotCopied
        guard manifest.pendingCount > 0 else { throw ConsolidationError.nothingToDo }
        let bytes = manifest.records.filter { $0.state == .pending }.reduce(0) { $0 + $1.size }
        let pending = Set(manifest.records.filter { $0.state == .pending }.map(\.destination))
        let scratch = plan.items.filter { pending.contains($0.destination) }.map(\.temporaryBytes).max() ?? 0
        let temporary = FileManager.default.temporaryDirectory
        let sameVolume = scratch > 0 && FreeSpace.sameVolume(target, temporary)
        let needed = FreeSpace.required(for: bytes) + (sameVolume ? scratch : 0)
        if let available = environment.freeSpace(target), available < needed {
            throw ConsolidationError.insufficientSpace(needed: needed, available: available)
        }
        if scratch > 0, !sameVolume, let available = environment.freeSpace(temporary), available < scratch {
            throw ConsolidationError.insufficientTemporarySpace(needed: scratch, available: available)
        }
        return manifest
    }

    /// Coupure entre la mise en place d'un fichier et son enregistrement : le disque dit où l'on en était.
    private static func reconcile(_ manifest: inout ConsolidationManifest, target: URL) {
        let files = FileManager.default
        for index in manifest.records.indices where manifest.records[index].delivering == true {
            let record = manifest.records[index]
            manifest.records[index].delivering = nil
            guard record.state != .done else { continue }
            let destination = target.appendingPathComponent(record.destination)
            let backup = record.replacedBackup.map { target.appendingPathComponent($0) }
            let backupExists = backup.map { files.fileExists(atPath: $0.path) } ?? false
            if files.fileExists(atPath: destination.path) {
                // Le nouveau fichier est en place si son contenu est celui qui avait été vérifié.
                if let hashes = try? SourceScanner.hashFile(at: destination, level: .full).hashes, hashes.crc32Hex == record.crc32, hashes.sha1 == record.sha1 {
                    manifest.records[index].state = .done
                    manifest.records[index].error = nil
                    manifest.records[index].modifiedAt = modificationDate(of: destination)
                    manifest.records[index].writtenSize = fileSize(of: destination)
                    if !backupExists { manifest.records[index].replacedBackup = nil }
                    continue
                }
            } else if let backup, backupExists {
                // L'ancien fichier était écarté, le nouveau pas encore posé : l'ancien reprend sa place.
                guard (try? files.moveItem(at: backup, to: destination)) != nil else { continue }
            }
            manifest.records[index].replacedBackup = nil
            manifest.records[index].crc32 = nil
            manifest.records[index].sha1 = nil
        }
    }

    /// Coupure pendant la copie des originaux d'une conversion en échec : la conversion est remise en attente.
    private static func restoreInterruptedConversions(_ manifest: inout ConsolidationManifest, plan: CopyPlan) {
        let interrupted = manifest.records.filter { $0.fallbackOf != nil && $0.state != .done }
        guard !interrupted.isEmpty else { return }
        manifest.records.removeAll { $0.fallbackOf != nil && $0.state != .done }
        for name in Set(interrupted.compactMap(\.fallbackOf)).sorted() where !manifest.records.contains(where: { $0.destination == name }) {
            guard let item = plan.items.first(where: { $0.destination == name }) else { continue }
            manifest.records.append(ConsolidationRecord(destination: name, sourcePath: item.sourcePath, size: item.size, state: .pending, cloned: false, isBios: item.isBios))
        }
    }

    static func modificationDate(of url: URL) -> Double? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)?.timeIntervalSince1970
    }

    /// Le suivi n'a pas pu être enregistré : la copie s'arrête plutôt que de continuer sans trace.
    private struct JournalFailure: Error { var message: String }

    /// Copie les fichiers en attente. `update` enregistre l'état d'un seul fichier (par défaut, `save` enregistre
    /// tout). `isCancelled` est consulté entre deux fichiers ; l'annulation de la tâche arrête aussi le fichier en
    /// cours, dont la copie temporaire est retirée.
    public static func run(
        manifest initial: ConsolidationManifest,
        plan: CopyPlan,
        environment: ConsolidationEnvironment,
        save: @escaping @Sendable (ConsolidationManifest) throws -> Void,
        update: (@Sendable (ConsolidationManifest, Int) throws -> Void)? = nil,
        progress: @Sendable (ConsolidationProgress) -> Void,
        isCancelled: @Sendable () -> Bool
    ) -> ConsolidationManifest {
        var manifest = initial
        let target = URL(fileURLWithPath: manifest.targetPath, isDirectory: true)
        let undoFolder = manifest.undoFolder
        let expected = Dictionary(plan.items.map { ($0.destination, $0) }, uniquingKeysWith: { first, _ in first })
        var state = ConsolidationProgress()
        state.filesTotal = manifest.records.count
        state.bytesTotal = manifest.bytesTotal
        state.filesDone = manifest.records.filter { $0.state == .done }.count
        state.bytesDone = manifest.bytesDone
        progress(state)

        func record(_ index: Int) throws {
            do {
                if let update { try update(manifest, index) } else { try save(manifest) }
            } catch {
                throw JournalFailure(message: error.localizedDescription)
            }
        }

        /// Copie un fichier : l'intention est enregistrée avant la mise en place, le résultat après.
        func process(_ index: Int, item: PlannedItem?) throws {
            let context = Context(target: target, undoFolder: undoFolder, environment: environment, replaceExisting: plan.settings.replaceExisting) { crc32, sha1, backup in
                manifest.records[index].delivering = true
                manifest.records[index].crc32 = crc32
                manifest.records[index].sha1 = sha1
                manifest.records[index].replacedBackup = backup
                try record(index)
            }
            do {
                let result = try copyOne(record: manifest.records[index], item: item, context: context)
                manifest.records[index].state = .done
                manifest.records[index].error = nil
                manifest.records[index].crc32 = result.crc32
                manifest.records[index].sha1 = result.sha1
                manifest.records[index].cloned = result.cloned
                manifest.records[index].replacedBackup = result.replacedBackup
                let delivered = target.appendingPathComponent(manifest.records[index].destination)
                manifest.records[index].modifiedAt = modificationDate(of: delivered)
                manifest.records[index].writtenSize = fileSize(of: delivered)
            } catch {
                manifest.records[index].crc32 = nil
                manifest.records[index].sha1 = nil
                manifest.records[index].replacedBackup = nil
                manifest.records[index].delivering = nil
                throw error
            }
            manifest.records[index].delivering = nil
        }

        /// Conversion en échec : les originaux sont copiés à la place du .chd (F-27).
        func copyOriginals(_ index: Int, item: PlannedItem, reason: Error) throws {
            var converted = manifest.records[index]
            let folder = (item.destination as NSString).deletingLastPathComponent
            let already = Set(manifest.records.filter { $0.state == .done }.map(\.destination))
            var originals: [(record: ConsolidationRecord, item: PlannedItem)] = []
            for member in item.members {
                let destination = folder.isEmpty ? member.name : folder + "/" + member.name
                if already.contains(destination) { continue }
                var copy = PlannedItem(
                    destination: destination, gameName: item.gameName, sourceID: item.sourceID, sourcePath: member.sourcePath,
                    action: member.entryName == nil ? .copy : .extract, status: .new, size: member.size, members: member.entryName == nil ? [] : [member]
                )
                copy.expectedCRC32 = member.crc32
                copy.expectedSHA1 = member.sha1
                var original = ConsolidationRecord(destination: destination, sourcePath: member.sourcePath, size: member.size, state: .pending, cloned: false, isBios: false)
                original.fallbackOf = item.destination
                original.fallbackReason = reason.localizedDescription
                originals.append((original, copy))
            }
            var indices: [Int] = []
            for (offset, original) in originals.enumerated() {
                if offset == 0 { manifest.records[index] = original.record; indices.append(index) } else {
                    manifest.records.append(original.record)
                    indices.append(manifest.records.count - 1)
                }
                try record(indices[offset])
            }
            var failure: Error?
            for (offset, position) in indices.enumerated() {
                do {
                    try process(position, item: originals[offset].item)
                    try record(position)
                } catch let error as JournalFailure {
                    throw error
                } catch {
                    if error is CancellationError || Task.isCancelled { throw CancellationError() }
                    failure = failure ?? error
                    manifest.records[position].state = .failed
                }
            }
            if let failure {
                // Les originaux ne sont pas tous passés : la conversion reste en échec, et sera retentée.
                converted.state = .failed
                converted.error = CoreText.text("error.copy.fallbackFailed %@ %@", reason.localizedDescription, failure.localizedDescription)
                manifest.records.removeAll { $0.fallbackOf == item.destination && $0.state != .done }
                manifest.records.append(converted)
                manifest.revision = (manifest.revision ?? 0) + 1
                do { try save(manifest) } catch { throw JournalFailure(message: error.localizedDescription) }
            }
        }

        func stop(_ message: String? = nil) -> ConsolidationManifest {
            manifest.wasCancelled = true
            manifest.interruption = message
            manifest.revision = (manifest.revision ?? 0) + 1
            try? save(manifest)
            return manifest
        }

        // Destinations relevées au départ : la copie d'originaux ajoute des lignes en cours de route.
        for destination in manifest.records.filter({ $0.state == .pending }).map(\.destination) {
            if isCancelled() { return stop() }
            guard let index = manifest.records.firstIndex(where: { $0.destination == destination }) else { continue }
            let size = manifest.records[index].size
            let item = expected[destination]
            state.currentDestination = destination
            progress(state)
            do {
                do {
                    try process(index, item: item)
                } catch let error as JournalFailure {
                    throw error
                } catch {
                    if error is CancellationError || Task.isCancelled { throw CancellationError() }
                    if let item, item.action == .convert, !item.members.isEmpty {
                        try copyOriginals(index, item: item, reason: error)
                    } else {
                        manifest.records[index].state = .failed
                        manifest.records[index].error = error.localizedDescription
                    }
                }
                if manifest.records.indices.contains(index) { try record(index) }
            } catch let error as JournalFailure {
                return stop(error.message)
            } catch {
                return stop()
            }
            state.filesDone += 1
            state.bytesDone += size
            progress(state)
        }
        manifest.finishedAt = Date()
        manifest.revision = (manifest.revision ?? 0) + 1
        state.currentDestination = nil
        do { try save(manifest) } catch { manifest.interruption = error.localizedDescription }
        progress(state)
        return manifest
    }

    /// Ce qu'il faut pour mettre un fichier en place. `willDeliver` est appelé juste avant, avec les empreintes
    /// vérifiées et l'endroit où ira l'ancien fichier.
    private struct Context {
        var target: URL
        var undoFolder: String
        var environment: ConsolidationEnvironment
        var replaceExisting: Bool
        var willDeliver: (_ crc32: String, _ sha1: String?, _ backup: String?) throws -> Void
    }

    private struct CopyOutcome {
        var crc32: String
        var sha1: String?
        var cloned: Bool
        var replacedBackup: String?
    }

    enum CopyFailure: LocalizedError {
        case sourceUnreadable(String)
        case copy(String)
        case verification(expected: String, actual: String)
        case archiveVerification(String)
        case entryMissing(String)
        case formatUnavailable(String)
        case occupied

        var errorDescription: String? {
            switch self {
            case .sourceUnreadable(let path): CoreText.text("error.copy.sourceUnreadable %@", path)
            case .copy(let message): CoreText.text("error.copy.failed %@", message)
            case .verification(let expected, let actual): CoreText.text("error.copy.verification %@ %@", expected, actual)
            case .archiveVerification(let message): CoreText.text("error.copy.archiveVerification %@", message)
            case .entryMissing(let name): CoreText.text("error.copy.entryMissing %@", name)
            case .formatUnavailable(let name): CoreText.text("error.copy.formatUnavailable %@", name)
            case .occupied: CoreText.text("error.copy.occupied")
            }
        }
    }

    private static func copyOne(record: ConsolidationRecord, item: PlannedItem?, context: Context) throws -> CopyOutcome {
        let destination = context.target.appendingPathComponent(record.destination)
        // Absent de la simulation, ou nom ne différant que par les majuscules : jamais remplacé sans accord (NF-04).
        if !context.replaceExisting, FileManager.default.fileExists(atPath: destination.path) { throw CopyFailure.occupied }
        let temporary = URL(fileURLWithPath: destination.path + partialSuffix)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Reste d'une copie interrompue de cette même opération : fichier temporaire à nous.
        if FileManager.default.fileExists(atPath: temporary.path) {
            chflags(temporary.path, 0)
            try FileManager.default.removeItem(at: temporary)
        }
        // Échec ou arrêt : la copie temporaire, qui est à nous, ne reste pas dans la cible (I6).
        defer {
            if FileManager.default.fileExists(atPath: temporary.path) {
                chflags(temporary.path, 0)
                try? FileManager.default.removeItem(at: temporary)
            }
        }
        // Sans sa ligne du plan, rien ne dit comment produire le fichier : jamais de copie par défaut (B3).
        guard let item else { throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noPlan")) }
        switch item.action {
        case .copy:
            return try copyFile(record: record, item: item, destination: destination, temporary: temporary, context: context)
        case .compress:
            switch destination.pathExtension.lowercased() {
            case "zip":
                return try compressArchive(kind: .zip, record: record, item: item, destination: destination, temporary: temporary, context: context)
            case "7z":
                return try compressArchive(kind: .sevenZip, record: record, item: item, destination: destination, temporary: temporary, context: context)
            default:
                throw CopyFailure.formatUnavailable(destination.pathExtension)
            }
        case .convert:
            return try convertToChd(record: record, item: item, destination: destination, temporary: temporary, context: context)
        case .extract:
            return try extractEntry(record: record, item: item, destination: destination, temporary: temporary, context: context)
        }
    }

    // MARK: Extraction d'une entrée d'archive (images des packs, lot 6c ; roms des profils MiSTer et Pocket)

    /// Écrit une entrée d'archive telle quelle, puis relit le fichier écrit et le compare aux octets lus.
    private static func extractEntry(record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, context: Context) throws -> CopyOutcome {
        guard let member = item.members.first, let entryName = member.entryName else { throw CopyFailure.entryMissing(record.destination) }
        let source = URL(fileURLWithPath: member.sourcePath)
        guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
        let kind = ContainerKind(fileExtension: source.pathExtension)
        let reader = try ArchiveReaders.reader(for: source, kind: kind)
        var hasher = RomHasher(level: .full)
        var found = false
        FileManager.default.createFile(atPath: temporary.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temporary)
        do {
            try reader.enumerate { entry, read in
                guard entry.name == entryName, !found else { return }
                found = true
                try read { buffer in
                    try Task.checkCancellation()
                    hasher.update(buffer)
                    try handle.write(contentsOf: Data(buffer))
                }
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        guard found else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.entryMissing(entryName)
        }
        context.environment.afterCopy?(temporary)
        let expected = hasher.finalize().hashes
        let written = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        guard written.crc32 == expected.crc32, written.sha1 == expected.sha1 else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: expected.crc32Hex, actual: written.crc32Hex)
        }
        // Rom extraite : comparée aussi aux empreintes relevées à l'analyse (NF-02).
        if let crc = member.crc32, crc != written.crc32Hex {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: crc, actual: written.crc32Hex)
        }
        if let sha1 = member.sha1, let actual = written.sha1, sha1 != actual {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: sha1, actual: actual)
        }
        let replacedBackup = try deliver(temporary: temporary, destination: destination, context: context, relative: record.destination, crc32: written.crc32Hex, sha1: written.sha1)
        return CopyOutcome(crc32: written.crc32Hex, sha1: written.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    /// Le fichier vérifié prend sa place ; l'ancien occupant part dans « _annulé » (jamais effacé).
    private static func deliver(temporary: URL, destination: URL, context: Context, relative: String, crc32: String, sha1: String?) throws -> String? {
        let files = FileManager.default
        guard files.fileExists(atPath: destination.path) else {
            try context.willDeliver(crc32, sha1, nil)
            try files.moveItem(at: temporary, to: destination)
            return nil
        }
        guard context.replaceExisting else { throw CopyFailure.occupied }
        let backup = freeName(for: context.undoFolder + "/remplacés/" + relative, in: context.target)
        let backupURL = context.target.appendingPathComponent(backup)
        try files.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try context.willDeliver(crc32, sha1, backup)
        try files.moveItem(at: destination, to: backupURL)
        do {
            try files.moveItem(at: temporary, to: destination)
        } catch {
            try? files.moveItem(at: backupURL, to: destination)
            throw error
        }
        return backup
    }

    /// Chemin libre dans la cible : « nom 2.ext » si « nom.ext » est déjà pris.
    private static func freeName(for relative: String, in target: URL) -> String {
        var candidate = relative
        var number = 2
        while FileManager.default.fileExists(atPath: target.appendingPathComponent(candidate).path) {
            let ext = (relative as NSString).pathExtension
            candidate = (relative as NSString).deletingPathExtension + " \(number)" + (ext.isEmpty ? "" : "." + ext)
            number += 1
        }
        return candidate
    }

    // MARK: Compression .zip (TorrentZip) et .7z

    private static func compressArchive(kind: ContainerKind, record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, context: Context) throws -> CopyOutcome {
        let members = item.members
        // Source déjà au format TorrentZip avec exactement les bons noms : copie directe.
        if kind == .zip, members.count > 0, Set(members.map(\.sourcePath)).count == 1, members.allSatisfy({ $0.container == .zip }),
           let path = members.first?.sourcePath, TorrentZipWriter.isTorrentZipped(URL(fileURLWithPath: path)),
           let zip = try? ZipArchive(url: URL(fileURLWithPath: path)),
           zip.fileEntries.map(\.name).sorted() == members.map(\.name).sorted(),
           zip.fileEntries.allSatisfy({ entry in members.contains { $0.name == entry.name && ($0.entryName == entry.name) } }) {
            var passthrough = record
            passthrough.sourcePath = path
            return try copyFile(record: passthrough, item: nil, destination: destination, temporary: temporary, context: context)
        }

        // Entrées des .7z / .rar extraites dans un dossier temporaire à nous (lecture séquentielle seulement).
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("GestionnaireROMS-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var inputs: [ArchiveMemberInput] = []
        for member in members {
            let source = URL(fileURLWithPath: member.sourcePath)
            guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
            switch (member.entryName, member.container) {
            case (nil, _):
                inputs.append(ArchiveMemberInput(name: member.name, size: member.size) { consumer in
                    try readFile(source, consumer: consumer)
                })
            case (let entryName?, .zip):
                let zip = try ZipArchive(url: source)
                guard let entry = zip.entries.first(where: { $0.name == entryName }) else { throw CopyFailure.entryMissing(entryName) }
                inputs.append(ArchiveMemberInput(name: member.name, size: entry.uncompressedSize) { consumer in
                    try zip.read(entry) { buffer in
                        try Task.checkCancellation()
                        try consumer(buffer)
                    }
                })
            case (let entryName?, _):
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let extracted = scratch.appendingPathComponent(UUID().uuidString)
                var found = false
                let reader = try ArchiveReaders.reader(for: source, kind: member.container)
                try reader.enumerate { entry, read in
                    guard entry.name == entryName, !found else { return }
                    found = true
                    FileManager.default.createFile(atPath: extracted.path, contents: nil)
                    let handle = try FileHandle(forWritingTo: extracted)
                    defer { try? handle.close() }
                    try read { buffer in
                        try Task.checkCancellation()
                        try handle.write(contentsOf: Data(buffer))
                    }
                }
                guard found else { throw CopyFailure.entryMissing(entryName) }
                let size = (try? FileManager.default.attributesOfItem(atPath: extracted.path)[.size] as? NSNumber)?.int64Value ?? member.size
                inputs.append(ArchiveMemberInput(name: member.name, size: size) { consumer in
                    try readFile(extracted, consumer: consumer)
                })
            }
        }
        let digests = kind == .zip ? try TorrentZipWriter.write(members: inputs, to: temporary) : try SevenZipWriter.write(members: inputs, to: temporary)
        context.environment.afterCopy?(temporary)

        // Vérification (NF-02) : chaque entrée relue et comparée au contenu source (et au rapport quand il le connaît).
        do {
            let reader = try ArchiveReaders.reader(for: temporary, kind: kind)
            var seen: [String] = []
            try reader.enumerate { entry, read in
                var hasher = RomHasher(level: .full)
                try read { buffer in
                    try Task.checkCancellation()
                    hasher.update(buffer)
                }
                let actual = hasher.finalize().hashes
                seen.append(entry.name)
                guard let digest = digests.first(where: { $0.name == entry.name }), digest.hashes == actual else {
                    throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.content %@", entry.name))
                }
                if let member = members.first(where: { $0.name == entry.name }) {
                    if let crc = member.crc32, crc != actual.crc32Hex { throw CopyFailure.verification(expected: crc, actual: actual.crc32Hex) }
                    if let sha1 = member.sha1, let actualSHA1 = actual.sha1, sha1 != actualSHA1 { throw CopyFailure.verification(expected: sha1, actual: actualSHA1) }
                }
            }
            guard seen.sorted() == members.map(\.name).sorted() else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.entries %@", seen)) }
            if kind == .zip, !TorrentZipWriter.isTorrentZipped(temporary) { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.torrentZip")) }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        let archiveHashes = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let replacedBackup = try deliver(temporary: temporary, destination: destination, context: context, relative: record.destination, crc32: archiveHashes.crc32Hex, sha1: archiveHashes.sha1)
        return CopyOutcome(crc32: archiveHashes.crc32Hex, sha1: archiveHashes.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    // MARK: Conversion .cue/.bin et .iso → .chd (F-27)

    private static func convertToChd(record: ConsolidationRecord, item: PlannedItem, destination: URL, temporary: URL, context: Context) throws -> CopyOutcome {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("GestionnaireROMS-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        // Fichiers sources sur le disque ; les entrées d'archives sont d'abord extraites (temporaires à nous).
        var files: [(name: String, url: URL, member: PlannedMember)] = []
        for member in item.members {
            let source = URL(fileURLWithPath: member.sourcePath)
            guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(member.sourcePath) }
            if let entryName = member.entryName {
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let extracted = scratch.appendingPathComponent((entryName as NSString).lastPathComponent)
                var found = false
                let reader = try ArchiveReaders.reader(for: source, kind: member.container)
                try reader.enumerate { entry, read in
                    guard entry.name == entryName, !found else { return }
                    found = true
                    FileManager.default.createFile(atPath: extracted.path, contents: nil)
                    let handle = try FileHandle(forWritingTo: extracted)
                    defer { try? handle.close() }
                    try read { buffer in
                        try Task.checkCancellation()
                        try handle.write(contentsOf: Data(buffer))
                    }
                }
                guard found else { throw CopyFailure.entryMissing(entryName) }
                files.append(((entryName as NSString).lastPathComponent, extracted, member))
            } else {
                files.append((source.lastPathComponent, source, member))
            }
        }
        func resolve(_ name: String) -> URL? {
            let wanted = (name as NSString).lastPathComponent.lowercased()
            return files.first { $0.name.lowercased() == wanted }?.url
                ?? files.first { ($0.member.name as NSString).lastPathComponent.lowercased() == wanted }?.url
        }

        let tracks: [ChdInputTrack]
        if let cue = files.first(where: { $0.name.lowercased().hasSuffix(".cue") }) {
            let data = try Data(contentsOf: cue.url)
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            tracks = try CueSheet.parse(text).layout(resolve: resolve)
        } else if let iso = files.first(where: { $0.name.lowercased().hasSuffix(".iso") }) {
            guard let size = (try? FileManager.default.attributesOfItem(atPath: iso.url.path)[.size] as? NSNumber)?.int64Value, size > 0, size % 2048 == 0 else {
                throw ChdWriteError.badFileSize(iso.name)
            }
            tracks = [ChdInputTrack(number: 1, type: "MODE1", sectorSize: 2048, fileURL: iso.url, byteOffset: 0, frames: Int(size / 2048), pregap: 0, pregapInFile: false)]
        } else {
            throw CopyFailure.formatUnavailable(CoreText.text("error.copy.detail.noCue"))
        }
        let digests = try ChdWriter.write(tracks: tracks, to: temporary)
        context.environment.afterCopy?(temporary)

        // Vérification (NF-02, F-27) : le .chd est relu par notre lecteur ; intégrité et empreinte de chaque piste.
        do {
            let scan = try ChdTrackExtractor.scan(url: temporary, level: .full)
            guard scan.rawSHA1Matches == true else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.dataSHA1")) }
            guard scan.tracks.count == tracks.count else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.trackCount")) }
            for (index, track) in tracks.enumerated() {
                let read = scan.tracks[index]
                let actual = track.isAudio ? read.swappedHashes : read.hashes
                guard let actual, actual == digests[index] else { throw CopyFailure.archiveVerification(CoreText.text("error.copy.detail.track %@", track.number)) }
                // Fichier d'une seule piste (Redump) : le rapport connaît son empreinte.
                let sharing = tracks.filter { $0.fileURL == track.fileURL }.count
                if sharing == 1, let file = files.first(where: { $0.url == track.fileURL }), let crc = file.member.crc32, crc != actual.crc32Hex {
                    throw CopyFailure.verification(expected: crc, actual: actual.crc32Hex)
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        let fileHashes = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let replacedBackup = try deliver(temporary: temporary, destination: destination, context: context, relative: record.destination, crc32: fileHashes.crc32Hex, sha1: fileHashes.sha1)
        return CopyOutcome(crc32: fileHashes.crc32Hex, sha1: fileHashes.sha1, cloned: false, replacedBackup: replacedBackup)
    }

    private static func readFile(_ url: URL, consumer: (UnsafeRawBufferPointer) throws -> Void) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty {
            try Task.checkCancellation()
            try data.withUnsafeBytes { try consumer($0) }
        }
    }

    // MARK: Copie d'un fichier

    private static func copyFile(record: ConsolidationRecord, item: PlannedItem?, destination: URL, temporary: URL, context: Context) throws -> CopyOutcome {
        let source = URL(fileURLWithPath: record.sourcePath)
        guard FileManager.default.isReadableFile(atPath: source.path) else { throw CopyFailure.sourceUnreadable(record.sourcePath) }
        let cloned = clonefile(source.path, temporary.path, 0) == 0
        if !cloned {
            let state = copyfile_state_alloc()
            defer { copyfile_state_free(state) }
            // Une copie longue s'arrête sans attendre la fin du fichier.
            let callback: copyfile_callback_t = { _, _, _, _, _, _ in Task.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE }
            copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
            let status = copyfile(source.path, temporary.path, state, copyfile_flags_t(COPYFILE_ALL))
            if status != 0 {
                if Task.isCancelled { throw CancellationError() }
                let message = String(cString: strerror(errno))
                try? FileManager.default.removeItem(at: temporary)
                throw CopyFailure.copy(message)
            }
        }
        // Un original verrouillé dans le Finder donne une copie verrouillée, impossible à mettre en place.
        chflags(temporary.path, 0)
        context.environment.afterCopy?(temporary)

        // Vérification (NF-02) : empreinte attendue du rapport, sinon celle de la source relue maintenant.
        let expectedCRC: String
        let expectedSHA1: String?
        if let item, let crc = item.expectedCRC32 {
            expectedCRC = crc
            expectedSHA1 = item.expectedSHA1
        } else {
            let sourceHashes = try SourceScanner.hashFile(at: source, level: .full).hashes
            expectedCRC = sourceHashes.crc32Hex
            expectedSHA1 = sourceHashes.sha1
        }
        let written = try SourceScanner.hashFile(at: temporary, level: .full).hashes
        let matches = written.crc32Hex == expectedCRC && (expectedSHA1 == nil || written.sha1 == expectedSHA1)
        guard matches else {
            try? FileManager.default.removeItem(at: temporary)
            throw CopyFailure.verification(expected: expectedCRC, actual: written.crc32Hex)
        }

        let replacedBackup = try deliver(temporary: temporary, destination: destination, context: context, relative: record.destination, crc32: written.crc32Hex, sha1: written.sha1)
        return CopyOutcome(crc32: written.crc32Hex, sha1: written.sha1, cloned: cloned, replacedBackup: replacedBackup)
    }

    /// Annulation (F-31, avenant 1.8) : les fichiers écrits par l'opération sont déplacés dans
    /// « _annulé/<opération>/ » ; ceux qu'elle avait remplacés reprennent leur place. Rien n'est effacé. Un
    /// fichier modifié depuis la copie reste en place. Cible absente : erreur, et rien n'est marqué annulé.
    /// S'il reste des échecs, l'opération n'est pas marquée annulée : l'annulation peut être relancée.
    public static func undo(
        manifest initial: ConsolidationManifest,
        save: (ConsolidationManifest) throws -> Void,
        update: ((ConsolidationManifest, Int) throws -> Void)? = nil,
        progress: (Int, Int) -> Void = { _, _ in }
    ) throws -> ConsolidationManifest {
        var manifest = initial
        let files = FileManager.default
        let target = URL(fileURLWithPath: manifest.targetPath, isDirectory: true)
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: target.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ConsolidationError.targetUnreachable(manifest.targetPath)
        }
        reconcile(&manifest, target: target)
        manifest.revision = (manifest.revision ?? 0) + 1
        try save(manifest)
        let undoFolder = manifest.undoFolder
        let indices = manifest.records.indices.filter { manifest.records[$0].state == .done && (manifest.records[$0].undo == nil || manifest.records[$0].undo == .failed) }
        for (count, index) in indices.enumerated() {
            progress(count, indices.count)
            let record = manifest.records[index]
            let destination = target.appendingPathComponent(record.destination)
            var outcome = UndoOutcome.moved
            manifest.records[index].undoError = nil
            do {
                if files.fileExists(atPath: destination.path) {
                    if try isModified(destination, since: record) {
                        outcome = .modified
                    } else {
                        let parked = target.appendingPathComponent(freeName(for: undoFolder + "/" + record.destination, in: target))
                        try files.createDirectory(at: parked.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try files.moveItem(at: destination, to: parked)
                    }
                } else if record.undo != .failed || record.replacedBackup == nil {
                    // Relance après un échec : le fichier était déjà parti, seul l'ancien reste à remettre.
                    outcome = .missing
                }
                if outcome != .modified, let backup = record.replacedBackup {
                    let backupURL = target.appendingPathComponent(backup)
                    if files.fileExists(atPath: backupURL.path) {
                        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try files.moveItem(at: backupURL, to: destination)
                        manifest.records[index].replacedBackup = nil
                    } else {
                        outcome = .missing
                    }
                }
            } catch {
                outcome = .failed
                manifest.records[index].undoError = error.localizedDescription
            }
            manifest.records[index].undo = outcome
            if let update { try update(manifest, index) }
        }
        progress(indices.count, indices.count)
        if !manifest.records.contains(where: { $0.undo == .failed }) { manifest.undoneAt = Date() }
        manifest.revision = (manifest.revision ?? 0) + 1
        try save(manifest)
        return manifest
    }

    /// Le fichier a-t-il changé depuis sa copie ? Taille et date d'abord ; empreinte si la date ne suffit pas.
    private static func isModified(_ url: URL, since record: ConsolidationRecord) throws -> Bool {
        if let expected = record.modifiedAt, let actual = modificationDate(of: url), abs(expected - actual) < 2.1,
           let size = record.writtenSize, size == fileSize(of: url) { return false }
        guard record.crc32 != nil || record.sha1 != nil else { return false }
        let hashes = try SourceScanner.hashFile(at: url, level: .full).hashes
        if let sha1 = record.sha1 { return hashes.sha1 != sha1 }
        return hashes.crc32Hex != record.crc32
    }

    static func fileSize(of url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }
}
