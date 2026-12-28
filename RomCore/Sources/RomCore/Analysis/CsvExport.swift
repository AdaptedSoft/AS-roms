import Foundation

/// Export CSV (F-09) : virgule, guillemets doublés, UTF-8 avec BOM pour les tableurs.
public enum CsvExport {
    public static func escape(_ field: String) -> String {
        if field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    public static func document(headers: [String], rows: [[String]]) -> String {
        var lines = [headers.map(escape).joined(separator: ",")]
        for row in rows {
            lines.append(row.map(escape).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\n") + "\n"
    }

    /// État complet : une ligne par rom trouvée. `statusLabel` traduit le statut.
    public static func fullReport(_ report: AnalysisReport, headers: [String], sourceName: (UUID) -> String, statusLabel: (RomStatus) -> String) -> String {
        let rows = report.roms.map { entry -> [String] in
            [
                statusLabel(entry.status),
                entry.gameName ?? "",
                entry.datRomName ?? "",
                entry.rom.relativePath,
                entry.rom.entryName ?? "",
                sourceName(entry.rom.sourceID),
                String(entry.rom.size),
                entry.rom.hashes.crc32Hex,
                entry.rom.hashes.md5 ?? "",
                entry.rom.hashes.sha1 ?? "",
                entry.rom.header?.rawValue ?? "",
                String(entry.copies),
                entry.rom.groupName ?? "",
            ]
        }
        return document(headers: headers, rows: rows)
    }

    /// Roms du DAT manquantes.
    public static func missingReport(_ report: AnalysisReport, headers: [String]) -> String {
        let rows = report.missing.map { [$0.gameName, $0.romName, $0.size.map(String.init) ?? "", $0.crc32 ?? "", $0.sha1 ?? ""] }
        return document(headers: headers, rows: rows)
    }

    /// Fichiers inconnus du DAT.
    public static func unknownReport(_ report: AnalysisReport, headers: [String], sourceName: (UUID) -> String) -> String {
        let rows = report.roms.filter { $0.status == .unknown }.map { entry in
            [entry.rom.relativePath, entry.rom.entryName ?? "", sourceName(entry.rom.sourceID), String(entry.rom.size), entry.rom.hashes.crc32Hex, entry.rom.hashes.sha1 ?? ""]
        }
        return document(headers: headers, rows: rows)
    }

    /// Sets arcade (lot 5) : une ligne par set, avec son état et ses dépendances.
    public static func arcadeSetsReport(_ sets: [ArcadeSet], headers: [String], kindLabel: (ArcadeSetKind) -> String, stateLabel: (ArcadeSetState) -> String) -> String {
        let rows = sets.map { set -> [String] in
            [
                set.name,
                set.description,
                kindLabel(set.kind),
                stateLabel(set.state),
                String(set.romsPresent),
                String(set.romsRequired),
                String(set.disksPresent),
                String(set.disksRequired),
                set.cloneOf ?? "",
                set.dependencies.joined(separator: " "),
                set.missingDependencies.joined(separator: " "),
                set.year ?? "",
                set.manufacturer ?? "",
                set.players.map(String.init) ?? "",
                set.buttons.map(String.init) ?? "",
                set.orientation?.rawValue ?? "",
                set.locations.joined(separator: " | "),
            ]
        }
        return document(headers: headers, rows: rows)
    }

    /// Rapport de consolidation (F-09) : une ligne par fichier de l'opération.
    public static func consolidationReport(_ manifest: ConsolidationManifest, headers: [String], stateLabel: (ConsolidationState) -> String, yes: String, no: String) -> String {
        let rows = manifest.records.map { record -> [String] in
            [
                stateLabel(record.state),
                record.destination,
                record.sourcePath,
                String(record.size),
                record.crc32 ?? "",
                record.sha1 ?? "",
                record.cloned ? yes : no,
                record.replacedBackup ?? "",
                record.isBios ? yes : no,
                record.error ?? record.undoError ?? record.fallbackReason ?? "",
            ]
        }
        return document(headers: headers, rows: rows)
    }
}
