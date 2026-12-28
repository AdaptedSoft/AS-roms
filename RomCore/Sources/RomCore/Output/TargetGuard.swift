import Darwin
import Foundation

/// Séparation de la source et de la cible (avenant 1.7, NF-01) : la cible ne peut être ni un dossier
/// lu par le projet (roms, BIOS, images), ni placée dedans, ni placée au-dessus.
public enum TargetGuard {
    public enum Relation: Sendable, Equatable {
        /// La cible est ce dossier.
        case same
        /// La cible est à l'intérieur de ce dossier.
        case inside
        /// La cible contient ce dossier.
        case above
    }

    public struct Conflict: Sendable, Equatable {
        public let relation: Relation
        /// Dossier protégé en cause, tel que donné par l'appelant.
        public let folder: String

        public init(relation: Relation, folder: String) {
            self.relation = relation
            self.folder = folder
        }
    }

    /// Premier conflit entre la cible et les dossiers protégés, ou `nil`. Lecture seule.
    public static func conflict(target: URL, protected folders: [URL]) -> Conflict? {
        let targetChain = chain(of: target)
        for folder in folders {
            let folderChain = chain(of: folder)
            let relation: Relation?
            if targetChain[0].isSameFolder(as: folderChain[0]) {
                relation = .same
            } else if targetChain.dropFirst().contains(where: { $0.isSameFolder(as: folderChain[0]) }) {
                relation = .inside
            } else if folderChain.dropFirst().contains(where: { $0.isSameFolder(as: targetChain[0]) }) {
                relation = .above
            } else {
                relation = nil
            }
            if let relation { return Conflict(relation: relation, folder: folder.path) }
        }
        return nil
    }

    /// Un dossier du disque : son identité réelle quand elle est lisible, sinon son chemin.
    private struct Location {
        let path: String
        let device: dev_t?
        let inode: ino_t?

        init(path: String) {
            var info = stat()
            let known = stat(path, &info) == 0
            device = known ? info.st_dev : nil
            inode = known ? info.st_ino : nil
            // Par prudence, majuscules et formes Unicode sont confondues : c'est le cas de presque tous les disques d'un Mac.
            self.path = path.precomposedStringWithCanonicalMapping.lowercased()
        }

        func isSameFolder(as other: Location) -> Bool {
            if let device, let inode, let otherDevice = other.device, let otherInode = other.inode {
                return device == otherDevice && inode == otherInode
            }
            return path == other.path
        }
    }

    /// Le dossier puis tous ses parents jusqu'à la racine, liens symboliques résolus.
    private static func chain(of url: URL) -> [Location] {
        var current = url.standardizedFileURL.resolvingSymlinksInPath().path
        var result = [Location(path: current)]
        while current != "/", !current.isEmpty {
            current = (current as NSString).deletingLastPathComponent
            result.append(Location(path: current))
        }
        return result
    }
}
