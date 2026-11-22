import CLibArchive
import Foundation

/// Écriture d'un .7z (LZMA2) via libarchive fournie par macOS (BSD-2-Clause). Entrées triées
/// comme pour TorrentZip, horodatage fixe ; le format 7z n'est pas normalisé au bit près.
public enum SevenZipWriter {
    public enum WriteError: Error, LocalizedError, Equatable {
        case libarchive(String)
        case sizeMismatch(name: String, expected: Int64, actual: Int64)

        public var errorDescription: String? {
            switch self {
            case .libarchive(let message): CoreText.text("error.writer.libarchive %@", message)
            case .sizeMismatch(let name, let expected, let actual): CoreText.text("error.writer.sizeMismatch %@ %@ %@", name, actual, expected)
            }
        }
    }

    /// Horodatage fixe des entrées (24/12/1996 23:32:00 UTC, comme TorrentZip).
    static let fixedTime: time_t = 851_470_320

    @discardableResult
    public static func write(members: [ArchiveMemberInput], to url: URL) throws -> [ArchiveMemberDigest] {
        let sorted = members.sorted { TorrentZipWriter.sortKey($0.name).lexicographicallyPrecedes(TorrentZipWriter.sortKey($1.name)) }
        guard let archive = archive_write_new() else { throw WriteError.libarchive("archive_write_new") }
        defer { archive_write_free(archive) }
        guard archive_write_set_format_7zip(archive) == ARCHIVE_OK else { throw error(archive, "format 7zip") }
        // LZMA2 niveau 9 ; si l'option n'est pas disponible, la compression par défaut du format est gardée.
        _ = archive_write_set_options(archive, "7zip:compression=lzma2,7zip:compression-level=9")
        let openStatus = url.withUnsafeFileSystemRepresentation { path in archive_write_open_filename(archive, path) }
        guard openStatus == ARCHIVE_OK else { throw error(archive, "open") }

        var digests: [ArchiveMemberDigest] = []
        for member in sorted {
            guard let entry = archive_entry_new() else { throw WriteError.libarchive("archive_entry_new") }
            defer { archive_entry_free(entry) }
            archive_entry_set_pathname(entry, member.name)
            archive_entry_set_size(entry, member.size)
            archive_entry_set_filetype(entry, UInt32(AE_IFREG))
            archive_entry_set_perm(entry, 0o644)
            archive_entry_set_mtime(entry, fixedTime, 0)
            guard archive_write_header(archive, entry) == ARCHIVE_OK else { throw error(archive, "header \(member.name)") }
            var hasher = RomHasher(level: .full)
            var written: Int64 = 0
            try member.read { buffer in
                hasher.update(buffer)
                var offset = 0
                while offset < buffer.count {
                    let count = archive_write_data(archive, buffer.baseAddress! + offset, buffer.count - offset)
                    guard count > 0 else { throw error(archive, "data \(member.name)") }
                    offset += count
                    written += Int64(count)
                }
            }
            guard written == member.size else { throw WriteError.sizeMismatch(name: member.name, expected: member.size, actual: written) }
            digests.append(ArchiveMemberDigest(name: member.name, hashes: hasher.finalize().hashes))
        }
        guard archive_write_close(archive) == ARCHIVE_OK else { throw error(archive, "close") }
        return digests
    }

    private static func error(_ archive: OpaquePointer, _ context: String) -> WriteError {
        if let message = archive_error_string(archive) {
            return .libarchive("\(context) : \(String(cString: message))")
        }
        return .libarchive(context)
    }
}
