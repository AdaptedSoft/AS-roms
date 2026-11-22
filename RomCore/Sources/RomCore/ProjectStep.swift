import Foundation

/// Les six étapes du parcours d'un projet (SPEC point 6).
public enum ProjectStep: String, Codable, CaseIterable, Sendable, Identifiable, Comparable {
    case sources
    case reference
    case analysis
    case selection
    case output
    case execution

    public var id: String { rawValue }

    /// Rang de l'étape, de 1 à 6.
    public var order: Int {
        Self.allCases.firstIndex(of: self)! + 1
    }

    /// Étape suivante, ou `nil` pour la dernière.
    public var next: ProjectStep? {
        let all = Self.allCases
        let index = all.firstIndex(of: self)!
        return index + 1 < all.count ? all[index + 1] : nil
    }

    /// Étape précédente, ou `nil` pour la première.
    public var previous: ProjectStep? {
        let all = Self.allCases
        let index = all.firstIndex(of: self)!
        return index > 0 ? all[index - 1] : nil
    }

    /// Étapes situées après celle-ci.
    public var followingSteps: [ProjectStep] {
        Self.allCases.filter { $0 > self }
    }

    public static func < (lhs: ProjectStep, rhs: ProjectStep) -> Bool {
        lhs.order < rhs.order
    }
}

/// État d'une étape dans la barre latérale : à faire, en cours, terminé, à revoir.
public enum StepState: String, Codable, Sendable, CaseIterable {
    case todo
    case inProgress
    case done
    case toReview
}
