import Foundation

/// Sélection à la main (F-05) : cocher ou décocher des jeux dans la liste.
extension SelectionSettings {
    /// Réglages pour lesquels les jeux nommés sont tous retenus (`included`) ou tous écartés.
    ///
    /// Une exception n'est posée que si les règles ne donnent pas déjà l'état voulu : recocher un jeu
    /// que les règles retiennent le rend aux règles. Écarter un jeu peut en faire retenir un autre de
    /// la même famille (une version par jeu) : le calcul est repris jusqu'à ce que tous les jeux
    /// nommés soient dans l'état voulu.
    public func settingIncluded(_ included: Bool, games names: Set<String>, entries: [GameEntry]) -> SelectionSettings {
        let targets = entries.filter { names.contains($0.name) && !$0.isUnknown }.map(\.name)
        guard !targets.isEmpty else { return self }
        var settings = self
        for name in targets {
            for key in [name, GameFamilies.versionKey(name)] {
                settings.oneGame.alwaysKeep.remove(key)
                settings.oneGame.alwaysExclude.remove(key)
            }
        }
        let wanted = Set(targets)
        // Chaque tour pose au moins une exception nouvelle ; au-delà de quelques tours, toutes sont posées.
        for round in 0..<4 {
            let wrong = round == 3
                ? targets
                : SelectionEngine.compute(entries: entries, settings: settings).decisions
                    .filter { wanted.contains($0.name) && $0.included != included }.map(\.name)
            if wrong.isEmpty { break }
            let keys = wrong.map { GameFamilies.versionKey($0) }
            if included {
                settings.oneGame.alwaysKeep.formUnion(keys)
            } else {
                settings.oneGame.alwaysExclude.formUnion(keys)
            }
        }
        return settings
    }
}
