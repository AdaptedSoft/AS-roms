import AppKit
import RomCore

/// Fermeture pendant une copie : la demander d'abord, puis attendre que le fichier en cours soit rangé.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, !model.busyExecutions.isEmpty else { return .terminateNow }
        if model.busyExecutions.contains(where: \.isRunning) {
            let alert = NSAlert()
            alert.messageText = String(localized: "quit.copy.title")
            alert.informativeText = String(localized: "quit.copy.message")
            alert.addButton(withTitle: String(localized: "quit.copy.continue"))
            alert.addButton(withTitle: String(localized: "quit.copy.stop"))
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        }
        Task {
            await model.stopExecutionsBeforeQuitting()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

enum WindowID {
    static let home = "home"
    static let journal = "journal"
    static let datLibrary = "datLibrary"
    static let help = "help"
    static let update = "update"
}
