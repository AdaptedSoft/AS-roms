import Foundation
import RomCore
import SwiftUI

/// Résultat d'un téléchargement de DAT (Redump, GitHub).
enum DatDownloadResult: Equatable {
    case added(DatRecord)
    case updated(from: DatRecord, to: DatRecord)
    case upToDate(DatRecord)
    case failed(String)
}

/// Bilan d'un import de pack.
struct PackImportSummary: Sendable, Equatable {
    var imported = 0
    var replaced = 0
    var failed: [String] = []
}

extension AppModel {
    /// Un DAT plus ancien que celui de la bibliothèque ne le remplace qu'après confirmation.
    static func askOlderDat(name: String, existing: String, candidate: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "datLibrary.older.title")
        alert.informativeText = String(localized: "datLibrary.older.message \(name) \(existing) \(candidate)")
        alert.addButton(withTitle: String(localized: "datLibrary.older.keep"))
        alert.addButton(withTitle: String(localized: "datLibrary.older.replace"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    func reloadDats() {
        datRecords = datLibrary.records()
    }

    func datRecord(_ id: UUID) -> DatRecord? {
        datRecords.first { $0.id == id }
    }

    /// Importe un fichier .dat ou .xml choisi par l'utilisateur. Renvoie la fiche importée.
    @discardableResult
    func importDat(from url: URL, allowOlder: Bool = false) async -> DatRecord? {
        let library = datLibrary
        let result: Result<DatImportOutcome, Error> = await Task.detached {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            return Result { try library.importDat(from: url, allowOlder: allowOlder) }
        }.value
        if case .failure(DatLibraryError.olderVersion(let name, let existing, let candidate)) = result {
            guard confirmOlderDat(name, existing, candidate) else { return nil }
            return await importDat(from: url, allowOlder: true)
        }
        reloadDats()
        switch result {
        case .success(.added(let record)):
            log(.datImported, details: "\(record.name) — \(record.version)", files: [url.path])
            return record
        case .success(.replaced(let old, let new)):
            log(.datImported, details: "\(new.name) — \(old.version) → \(new.version)", files: [url.path])
            return new
        case .failure(let error):
            errorMessage = error.localizedDescription
            log(.error, details: error.localizedDescription, files: [url.path])
            return nil
        }
    }

    /// Inventaire d'un pack (.zip ou .7z) de DAT, en arrière-plan.
    func listDatPack(at url: URL) async throws -> [DatPackEntry] {
        try await Task.detached {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            return try DatLibrary.listPack(at: url)
        }.value
    }

    /// Importe les entrées choisies d'un pack, en arrière-plan.
    func importDatPack(at url: URL, entryNames: Set<String>, progress: @escaping @Sendable (String) -> Void) async -> PackImportSummary {
        let library = datLibrary
        let results: Result<[String: Result<DatImportOutcome, Error>], Error> = await Task.detached {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            return Result { try library.importFromPack(at: url, entryNames: entryNames, progress: progress) }
        }.value
        reloadDats()
        var summary = PackImportSummary()
        switch results {
        case .failure(let error):
            errorMessage = error.localizedDescription
            summary.failed = Array(entryNames).sorted()
        case .success(let outcomes):
            for (name, outcome) in outcomes.sorted(by: { $0.key < $1.key }) {
                switch outcome {
                case .success(.added(let record)):
                    summary.imported += 1
                    log(.datImported, details: "\(record.name) — \(record.version)", files: [url.path + "/" + name])
                case .success(.replaced(let old, let new)):
                    summary.replaced += 1
                    log(.datImported, details: "\(new.name) — \(old.version) → \(new.version)", files: [url.path + "/" + name])
                case .failure(let error):
                    summary.failed.append(name)
                    log(.error, details: error.localizedDescription, files: [url.path + "/" + name])
                }
            }
        }
        return summary
    }

    /// Fiche importée correspondant à un système Redump, s'il y en a une.
    func redumpRecord(for system: RedumpSystem) -> DatRecord? {
        datRecords.first { $0.name == system.name && $0.source == .redump }
    }

    /// Télécharge et importe le DAT Redump d'un système (NF-10 : seule redump.org est contactée).
    func downloadRedump(_ system: RedumpSystem) async -> DatDownloadResult {
        let library = datLibrary
        let result: Result<[String: Result<DatImportOutcome, Error>], Error> = await Task.detached {
            do {
                let download = try await RedumpDownloader().download(system)
                return .success(try library.importPack(data: download.data, fileName: download.fileName))
            } catch {
                return .failure(error)
            }
        }.value
        reloadDats()
        switch result {
        case .failure(let error):
            log(.error, details: "Redump \(system.name) : \(error.localizedDescription)")
            return .failed(error.localizedDescription)
        case .success(let outcomes):
            guard let outcome = outcomes.values.first else {
                log(.error, details: String(localized: "log.detail.redumpNoDat \(system.name)"))
                return .failed(String(localized: "log.detail.redumpNoDat \(system.name)"))
            }
            switch outcome {
            case .success(.added(let record)):
                log(.datImported, details: "\(record.name) — \(record.version) (Redump)", files: [RedumpCatalog.url(for: system).absoluteString])
                return .added(record)
            case .success(.replaced(let old, let new)):
                log(.datImported, details: "\(new.name) — \(old.version) → \(new.version) (Redump)", files: [RedumpCatalog.url(for: system).absoluteString])
                return old.version == new.version ? .upToDate(new) : .updated(from: old, to: new)
            case .failure(let error):
                log(.error, details: "Redump \(system.name) : \(error.localizedDescription)")
                return .failed(error.localizedDescription)
            }
        }
    }

    // MARK: - Arcade (F-17)

    /// Fiche MAME courant importée (fichier -listxml ou Progetto-Snaps).
    var mameRecord: DatRecord? {
        datRecords.first { $0.source == .mame }
    }

    /// Fiche importée pour un DAT arcade téléchargé, retrouvée par son nom de fichier d'origine.
    func arcadeRecord(for item: ArcadeDatItem) -> DatRecord? {
        datRecords.first { $0.originalFileName == item.fileName && $0.source == item.core.datSource }
            ?? datRecords.first { $0.name == item.name }
    }

    /// Liste des DAT FBNeo publiés (api.github.com), ou la liste de repli.
    func listFBNeoDats() async -> [ArcadeDatItem] {
        await ArcadeDownloader().listFBNeo()
    }

    /// Télécharge et importe un DAT arcade depuis GitHub (NF-10 : seul github.com est contacté).
    func downloadArcade(_ item: ArcadeDatItem) async -> DatDownloadResult {
        let library = datLibrary
        let result: Result<DatImportOutcome, Error> = await Task.detached {
            do {
                let download = try await ArcadeDownloader().download(item)
                return .success(try library.importArcade(download, item: item))
            } catch {
                return .failure(error)
            }
        }.value
        reloadDats()
        let origin = item.downloadURL.absoluteString
        switch result {
        case .failure(let error):
            log(.error, details: "\(item.name) : \(error.localizedDescription)", files: [origin])
            return .failed(error.localizedDescription)
        case .success(.added(let record)):
            log(.datImported, details: "\(record.name) — \(record.version) (GitHub)", files: [origin])
            return .added(record)
        case .success(.replaced(let old, let new)):
            log(.datImported, details: "\(new.name) — \(old.version) → \(new.version) (GitHub)", files: [origin])
            return old.version == new.version ? .upToDate(new) : .updated(from: old, to: new)
        }
    }

    /// Retire un DAT de la bibliothèque (copie interne, jamais un fichier utilisateur).
    func removeDat(_ record: DatRecord) {
        do {
            try datLibrary.remove(record)
            reloadDats()
            log(.datRemoved, details: "\(record.name) — \(record.version)")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Choisit le DAT de référence d'un projet.
    func selectDat(_ datID: UUID?, for projectID: UUID) {
        guard var project = project(projectID), project.datID != datID else { return }
        project.datID = datID
        if datID != nil { project.expectedDat = nil }
        if save(project) != nil, let datID, let record = datRecord(datID) {
            log(.datSelected, details: "\(project.name) : \(record.name) — \(record.version)", projectID: projectID)
        }
    }
}
