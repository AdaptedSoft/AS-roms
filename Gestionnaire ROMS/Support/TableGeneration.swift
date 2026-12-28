import SwiftUI

/// Identité d'une table dont les lignes changent avec les filtres.
///
/// Quand beaucoup de lignes arrivent d'un coup dans une table déjà affichée, AppKit prépare une vue
/// pour chacune : avec plus de mille lignes, l'application reste bloquée (« Retenus » → « Tous »).
/// Changer l'identité de la table (`.id`) la fait recréer, et seules les lignes visibles sont préparées.
@MainActor
final class TableGeneration {
    /// Nombre de lignes ajoutées d'un coup au-delà duquel la table est recréée.
    static let threshold = 20

    private var rows: Set<AnyHashable> = []
    private var value = 0

    /// Identité à donner à la table pour ces lignes. Même valeur tant que peu de lignes s'ajoutent.
    func id(for ids: some Sequence<some Hashable>) -> Int {
        let next = Set(ids.map { AnyHashable($0) })
        if next.count > Self.threshold, next.subtracting(rows).count > Self.threshold {
            value += 1
        }
        rows = next
        return value
    }
}
