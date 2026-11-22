import CLibArchive
import Foundation

/// Lecture des .7z et .rar (et .zip en secours) via libarchive, fournie par macOS (BSD-2-Clause).
/// Aucune extraction sur disque, aucune écriture (F-34).
public struct LibArchiveReader: ArchiveReader {
    public let url: URL

    private static let chunkSize = 1 << 20

    public init(url: URL) {
        self.url = url
    }

    public func enumerate(
        _ body: (ArchiveEntry, _ read: ((UnsafeRawBufferPointer) throws -> Void) throws -> Void) throws -> Void
    ) throws {
        guard let archive = archive_read_new() else { throw ArchiveError.libarchive("archive_read_new") }
        defer { archive_read_free(archive) }
        archive_read_support_filter_all(archive)
        archive_read_support_format_7zip(archive)
        archive_read_support_format_rar(archive)
        archive_read_support_format_rar5(archive)
        archive_read_support_format_zip(archive)

        let openStatus = url.withUnsafeFileSystemRepresentation { path in
            archive_read_open_filename(archive, path, Self.chunkSize)
        }
        guard openStatus == ARCHIVE_OK else { throw Self.error(archive, fallback: "open") }

        let buffer = UnsafeMutableRawPointer.allocate(byteCount: Self.chunkSize, alignment: 16)
        defer { buffer.deallocate() }

        while true {
            var entryPointer: OpaquePointer?
            let status = archive_read_next_header(archive, &entryPointer)
            if status == ARCHIVE_EOF { break }
            guard status == ARCHIVE_OK || status == ARCHIVE_WARN else { throw Self.error(archive, fallback: "header") }
            guard let entry = entryPointer else { continue }
            guard archive_entry_filetype(entry) == mode_t(AE_IFREG) else {
                archive_read_data_skip(archive)
                continue
            }
            let name = Self.name(of: entry)
            let size: Int64 = archive_entry_size_is_set(entry) != 0 ? archive_entry_size(entry) : -1
            var consumed = false
            try body(ArchiveEntry(name: name, size: size)) { consumer in
                consumed = true
                while true {
                    let read = archive_read_data(archive, buffer, Self.chunkSize)
                    if read == 0 { break }
                    if read < 0 { throw Self.error(archive, fallback: "read \(name)") }
                    try consumer(UnsafeRawBufferPointer(start: buffer, count: read))
                }
            }
            if !consumed {
                archive_read_data_skip(archive)
            }
        }
    }

    private static func name(of entry: OpaquePointer) -> String {
        if let utf8 = archive_entry_pathname_utf8(entry) { return String(cString: utf8) }
        if let raw = archive_entry_pathname(entry) { return String(cString: raw) }
        return ""
    }

    private static func error(_ archive: OpaquePointer, fallback: String) -> ArchiveError {
        if let message = archive_error_string(archive) {
            return .libarchive(String(cString: message))
        }
        return .libarchive(fallback)
    }
}
