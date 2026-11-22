import Foundation

/// Un jeu disque : son descripteur et les fichiers qu'il regroupe (SPEC point 1 : analysés,
/// sélectionnés et copiés ensemble).
public struct DiscGroup: Sendable, Equatable, Identifiable {
    public var id: UUID
    public var kind: DiscKind
    /// Nom du jeu : nom du descripteur sans extension.
    public var name: String
    /// Chemins (relatifs à la source) des fichiers du groupe, descripteur en premier.
    public var files: [String]
    /// Fichiers référencés par le descripteur mais absents.
    public var missingFiles: [String]

    public init(id: UUID = UUID(), kind: DiscKind, name: String, files: [String], missingFiles: [String] = []) {
        self.id = id
        self.kind = kind
        self.name = name
        self.files = files
        self.missingFiles = missingFiles
    }
}

/// Repère les jeux disques parmi les fichiers d'une source. Le descripteur est lu (petit fichier
/// texte) ; les pistes sont retrouvées dans le même dossier, sans tenir compte de la casse.
public enum DiscGrouping {
    public static let descriptorExtensions: Set<String> = ["cue", "gdi", "ccd"]
    public static let standaloneExtensions: Set<String> = ["iso", "chd"]

    /// Résultat : groupes, et table chemin relatif → groupe.
    public struct Result: Sendable {
        public var groups: [DiscGroup] = []
        public var groupByPath: [String: UUID] = [:]
        public var issues: [ScanIssue] = []
    }

    public static func groups(in files: [FoundFile], readText: (URL) -> String? = { try? String(contentsOf: $0, encoding: .utf8) ?? String(data: Data(contentsOf: $0), encoding: .isoLatin1) }) -> Result {
        var result = Result()
        // Index des fichiers par dossier, en minuscules, pour retrouver les pistes.
        var byFolder: [String: [String: FoundFile]] = [:]
        for file in files {
            let folder = (file.relativePath as NSString).deletingLastPathComponent
            let name = (file.relativePath as NSString).lastPathComponent.lowercased()
            byFolder[folder, default: [:]][name] = file
        }

        // Descripteurs dans l'ordre cue, gdi, ccd : un .ccd rejoint le groupe du .cue de même base s'il existe.
        let descriptors = files
            .filter { descriptorExtensions.contains($0.url.pathExtension.lowercased()) }
            .sorted { order($0) < order($1) }
        for descriptor in descriptors {
            guard let kind = DiscKind(fileExtension: descriptor.url.pathExtension) else { continue }
            let folder = (descriptor.relativePath as NSString).deletingLastPathComponent
            let baseName = ((descriptor.relativePath as NSString).lastPathComponent as NSString).deletingPathExtension
            guard let text = readText(descriptor.url) else {
                result.issues.append(ScanIssue(containerPath: descriptor.url.path, message: CoreText.text("issue.descriptorUnreadable")))
                continue
            }
            let parsed = DiscDescriptor.parse(text, kind: kind, baseName: baseName)
            var groupFiles = [descriptor.relativePath]
            var missing: [String] = []
            var joinedGroup: UUID?
            for name in parsed.fileNames {
                let key = (name as NSString).lastPathComponent.lowercased()
                if let found = byFolder[folder]?[key] {
                    if let existing = result.groupByPath[found.relativePath] {
                        joinedGroup = existing
                    } else {
                        groupFiles.append(found.relativePath)
                    }
                } else if kind == .ccd, key.hasSuffix(".sub") {
                    continue // le .sub est facultatif
                } else {
                    missing.append(name)
                }
            }
            if let joinedGroup, let index = result.groups.firstIndex(where: { $0.id == joinedGroup }) {
                result.groups[index].files.append(contentsOf: groupFiles)
                for path in groupFiles { result.groupByPath[path] = joinedGroup }
                continue
            }
            let group = DiscGroup(kind: kind, name: baseName, files: groupFiles, missingFiles: missing)
            result.groups.append(group)
            for path in groupFiles { result.groupByPath[path] = group.id }
            for name in missing {
                result.issues.append(ScanIssue(containerPath: descriptor.url.path, entryName: name, message: CoreText.text("issue.trackMissing")))
            }
        }

        // Images seules : un groupe d'un seul fichier.
        for file in files where standaloneExtensions.contains(file.url.pathExtension.lowercased()) && result.groupByPath[file.relativePath] == nil {
            let kind = DiscKind(fileExtension: file.url.pathExtension) ?? .iso
            let baseName = ((file.relativePath as NSString).lastPathComponent as NSString).deletingPathExtension
            let group = DiscGroup(kind: kind, name: baseName, files: [file.relativePath])
            result.groups.append(group)
            result.groupByPath[file.relativePath] = group.id
        }
        return result
    }

    private static func order(_ file: FoundFile) -> Int {
        switch file.url.pathExtension.lowercased() {
        case "cue": 0
        case "gdi": 1
        default: 2
        }
    }
}
