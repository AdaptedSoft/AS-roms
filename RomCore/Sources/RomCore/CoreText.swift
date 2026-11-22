import Foundation

/// Textes du cœur montrés à l'utilisateur (messages d'erreur, problèmes d'analyse) : ils passent par
/// les fichiers de traduction du paquet (`Resources/<langue>.lproj/Localizable.strings`), en français
/// et en anglais (NF-14). Les arguments sont toujours insérés comme du texte (`%@`).
enum CoreText {
    static func text(_ key: String, _ arguments: Any...) -> String {
        let format = NSLocalizedString(key, bundle: .module, comment: "")
        guard !arguments.isEmpty else { return format }
        return String(format: format, arguments: arguments.map { String(describing: $0) as NSString })
    }
}
