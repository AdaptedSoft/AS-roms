import Foundation

/// Fabrique des fichiers et archives temporaires pour les tests (jamais de vraies roms).
enum TestFixtures {
    static func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RomCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Données pseudo-aléatoires reproductibles.
    static func bytes(count: Int, seed: UInt64) -> Data {
        var state = seed &+ 0x9E37_79B9_7F4A_7C15
        var data = Data(capacity: count)
        for _ in 0..<count {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            data.append(UInt8(truncatingIfNeeded: state))
        }
        return data
    }

    @discardableResult
    static func run(_ executable: String, _ arguments: [String], in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "TestFixtures", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: String(decoding: output, as: UTF8.self)])
        }
        return String(decoding: output, as: UTF8.self)
    }

    /// Crée un .zip avec `zip` (deflate par défaut, `stored` pour la méthode 0).
    static func makeZip(at url: URL, files: [String: Data], stored: Bool = false) throws {
        let work = try makeTempDirectory()
        for (name, data) in files {
            let fileURL = work.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL)
        }
        var arguments = ["-q", "-r"]
        if stored { arguments.append("-0") }
        arguments.append(url.path)
        arguments.append(contentsOf: files.keys.sorted())
        try run("/usr/bin/zip", arguments, in: work)
    }

    /// Crée un .7z avec bsdtar (libarchive sait écrire ce format).
    static func make7z(at url: URL, files: [String: Data]) throws {
        let work = try makeTempDirectory()
        for (name, data) in files {
            let fileURL = work.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL)
        }
        try run("/usr/bin/bsdtar", ["--format", "7zip", "-cf", url.path] + files.keys.sorted(), in: work)
    }
}
