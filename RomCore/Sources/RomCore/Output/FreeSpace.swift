import Foundation

/// Place libre sur le volume d'un dossier (NF-03).
public enum FreeSpace {
    /// Octets disponibles, ou `nil` si le volume ne répond pas.
    public static func available(at url: URL) -> Int64? {
        // URL neuve : une URL garde en mémoire les valeurs déjà lues.
        let fresh = URL(fileURLWithPath: url.path, isDirectory: true)
        let values = try? fresh.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        return choose(
            importantUsage: values?.volumeAvailableCapacityForImportantUsage,
            ordinary: values?.volumeAvailableCapacity.map(Int64.init)
        )
    }

    /// La mesure « usage important » compte aussi la place que macOS peut libérer, mais elle répond 0 sur
    /// beaucoup de volumes externes : la mesure ordinaire prend alors le relais.
    static func choose(importantUsage: Int64?, ordinary: Int64?) -> Int64? {
        if let importantUsage, importantUsage > 0 { return importantUsage }
        return ordinary ?? importantUsage
    }

    /// Place exigée pour écrire `bytes` octets : 1 % de marge, 100 Mo au moins (avenant 1.11).
    public static func required(for bytes: Int64) -> Int64 {
        bytes + max(bytes / 100, 100_000_000)
    }

    static func sameVolume(_ first: URL, _ second: URL) -> Bool {
        func identifier(_ url: URL) -> NSObject? {
            (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject
        }
        guard let a = identifier(first), let b = identifier(second) else { return false }
        return a.isEqual(b)
    }
}
