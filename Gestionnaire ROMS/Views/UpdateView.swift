import RomCore
import SwiftUI

/// Commande « Rechercher les mises à jour… » du menu de l'application (F-36). La recherche ne part
/// que d'ici ou d'un bouton de la fenêtre : jamais toute seule.
struct CheckForUpdatesCommand: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("update.menu") {
            openWindow(id: WindowID.update)
            model.checkForUpdates()
        }
    }
}

/// Fenêtre de mise à jour : le résultat de la recherche.
struct UpdateWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        UpdateCheckView(
            state: model.updateCheck,
            installed: AppModel.installedVersion,
            check: { model.checkForUpdates() },
            open: { model.openUpdatePage($0) },
            close: { dismissWindow(id: WindowID.update) }
        )
    }
}

/// Contenu de la fenêtre pour un état donné : à jour, version disponible, recherche impossible.
struct UpdateCheckView: View {
    let state: UpdateCheckState
    let installed: String
    let check: () -> Void
    let open: (URL) -> Void
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                content
                HStack {
                    Spacer()
                    buttons
                }
                .padding(.top, 8)
            }
        }
        .padding(20)
        .frame(width: 480, alignment: .leading)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .idle:
            title("update.idle.title", symbol: "arrow.triangle.2.circlepath", color: .secondary)
            detail(Text("update.idle.detail \(installed)"))
        case .checking:
            title("update.checking", symbol: "arrow.triangle.2.circlepath", color: .secondary)
            ProgressView()
                .progressViewStyle(.linear)
        case .upToDate(let mine, let latest):
            title("update.upToDate.title", symbol: "checkmark.circle.fill", color: .green)
            detail(Text("update.upToDate.detail \(mine) \(latest)"))
        case .available(let mine, let latest, _):
            title("update.available.title \(latest)", symbol: "arrow.down.circle.fill", color: .accentColor)
            detail(Text("update.available.detail \(mine)"))
        case .notPublished(let mine):
            title("update.notPublished.title", symbol: "info.circle.fill", color: .secondary)
            detail(Text("update.notPublished.detail \(mine)"))
        case .failed(let message):
            title("update.failed.title", symbol: "exclamationmark.triangle.fill", color: .orange)
            detail(Text(verbatim: message))
        }
    }

    @ViewBuilder private var buttons: some View {
        switch state {
        case .idle:
            Button("update.close", action: close)
            Button("update.check", action: check)
                .keyboardShortcut(.defaultAction)
        case .checking:
            Button("update.close", action: close)
        case .upToDate, .notPublished:
            Button("update.close", action: close)
                .keyboardShortcut(.defaultAction)
        case .available(_, _, let page):
            Button("update.close", action: close)
            Button("update.openPage") { open(page) }
                .keyboardShortcut(.defaultAction)
        case .failed:
            Button("update.close", action: close)
            Button("update.retry", action: check)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func title(_ key: LocalizedStringKey, symbol: String, color: Color) -> some View {
        Label {
            Text(key)
                .font(.headline)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(color)
        }
    }

    private func detail(_ text: Text) -> some View {
        text
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
