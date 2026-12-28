import RomCore
import SwiftUI

/// Construit une clé de traduction à partir d'un texte calculé. Indispensable : `LocalizedStringKey("a\(b)")`
/// interpréterait l'interpolation comme un argument de format (« a%@ ») et la clé ne serait pas trouvée.
func dynamicKey(_ key: String) -> LocalizedStringKey {
    LocalizedStringKey(key)
}

extension ProjectStep {
    var titleKey: LocalizedStringKey { dynamicKey("step.\(rawValue).title") }
    var descriptionKey: LocalizedStringKey { dynamicKey("step.\(rawValue).description") }

    var symbolName: String {
        switch self {
        case .sources: "folder"
        case .reference: "doc.text.magnifyingglass"
        case .analysis: "waveform.path.ecg"
        case .selection: "checklist"
        case .output: "tray.and.arrow.down"
        case .execution: "play.circle"
        }
    }
}

extension StepState {
    var titleKey: LocalizedStringKey { dynamicKey("stepState.\(rawValue)") }

    var symbolName: String {
        switch self {
        case .todo: "circle"
        case .inProgress: "circle.lefthalf.filled"
        case .done: "checkmark.circle.fill"
        case .toReview: "exclamationmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .todo: .secondary
        case .inProgress: .accentColor
        case .done: .green
        case .toReview: .orange
        }
    }
}

extension LogAction {
    var titleKey: LocalizedStringKey { dynamicKey("log.action.\(rawValue)") }
}

/// Pastille d'état d'une étape.
struct StepStateBadge: View {
    let state: StepState

    var body: some View {
        Image(systemName: state.symbolName)
            .foregroundStyle(state.color)
            .accessibilityLabel(Text(state.titleKey))
            .help(Text(state.titleKey))
    }
}


/// Petit indicateur « analyse en cours » avec le pourcentage, pour la barre latérale et l'accueil.
struct ScanActivityBadge: View {
    let session: ScanSession

    var body: some View {
        HStack(spacing: 4) {
            ProgressView()
                .controlSize(.mini)
            if session.phase == .matching {
                Text("analysis.activity.matching")
            } else if session.progress.filesTotal > 0 {
                Text(session.progress.fraction, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            } else {
                Text("analysis.activity.starting")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("analysis.activity.help")
    }
}
