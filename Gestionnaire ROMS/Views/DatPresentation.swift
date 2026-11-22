import RomCore
import SwiftUI

extension DatSource {
    var titleKey: LocalizedStringKey { dynamicKey("datSource.\(rawValue)") }
}

extension DatCandidateStatus {
    var titleKey: LocalizedStringKey {
        switch self {
        case .new: "datStatus.new"
        case .sameVersion: "datStatus.sameVersion"
        case .newer: "datStatus.newer"
        case .older: "datStatus.older"
        }
    }

    var symbolName: String {
        switch self {
        case .new: "plus.circle"
        case .sameVersion: "checkmark.circle"
        case .newer: "arrow.up.circle.fill"
        case .older: "arrow.down.circle"
        }
    }

    var color: Color {
        switch self {
        case .new: .accentColor
        case .sameVersion: .secondary
        case .newer: .green
        case .older: .orange
        }
    }

    /// Sélection par défaut à l'inventaire d'un pack : les nouveaux et les mises à jour.
    var isSelectedByDefault: Bool {
        switch self {
        case .new, .newer: true
        case .sameVersion, .older: false
        }
    }
}

/// Types de fichiers acceptés à l'import : DAT seul ou pack.
enum DatFileTypes {
    static var all: [UTType] {
        var types: [UTType] = [.zip, .xml]
        if let dat = UTType(filenameExtension: "dat") { types.append(dat) }
        if let sevenZip = UTType(filenameExtension: "7z") { types.append(sevenZip) }
        return types
    }

    static func isPack(_ url: URL) -> Bool {
        ContainerKind(fileExtension: url.pathExtension).isArchive
    }

    /// Fichier acceptable par glisser-déposer : DAT, XML, ou pack .zip / .7z.
    static func isAccepted(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return DatLibrary.datExtensions.contains(ext) || isPack(url)
    }
}

import UniformTypeIdentifiers
