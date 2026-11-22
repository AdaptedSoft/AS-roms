import Foundation

/// Un dossier source à analyser, avec l'identifiant du `SourceFolder` du projet.
public struct ScanSource: Sendable {
    public let id: UUID
    public let url: URL
    /// Dossier de BIOS : ses fichiers sont toujours hachés en complet (MD5 nécessaire, F-08) et
    /// ne sont pas comparés au DAT.
    public let isBios: Bool

    public init(id: UUID, url: URL, isBios: Bool = false) {
        self.id = id
        self.url = url
        self.isBios = isBios
    }
}

/// Fichier trouvé dans une source, avant calcul des empreintes.
public struct FoundFile: Sendable, Equatable {
    public var sourceID: UUID
    public var url: URL
    public var relativePath: String
    public var size: Int64
    public var modified: Double

    public init(sourceID: UUID, url: URL, relativePath: String, size: Int64, modified: Double) {
        self.sourceID = sourceID
        self.url = url
        self.relativePath = relativePath
        self.size = size
        self.modified = modified
    }
}

/// Analyse des sources : parcours des dossiers, lecture des archives, empreintes en parallèle,
/// cache. Ne lit que les sources, n'écrit jamais dedans (NF-01).
public struct SourceScanner: Sendable {
    public var maxConcurrency: Int

    private static let chunkSize = 1 << 20

    public init(maxConcurrency: Int = 4) {
        self.maxConcurrency = max(1, maxConcurrency)
    }

    // MARK: - Parcours

    /// Liste les fichiers réguliers d'une source (fichiers cachés, paquets et `IgnoredFiles` ignorés).
    public static func enumerateFiles(in source: ScanSource) -> (files: [FoundFile], issues: [ScanIssue]) {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let basePath = source.url.standardizedFileURL.path
        var issues: [ScanIssue] = []
        guard let enumerator = FileManager.default.enumerator(
            at: source.url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, error in
                issues.append(ScanIssue(containerPath: url.path, message: error.localizedDescription))
                return true
            }
        ) else {
            return ([], [ScanIssue(containerPath: source.url.path, message: CoreText.text("issue.cannotEnumerate"))])
        }
        var files: [FoundFile] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            if IgnoredFiles.isIgnored(name: url.lastPathComponent) { continue }
            let path = url.standardizedFileURL.path
            var relative = path
            if path.hasPrefix(basePath) {
                relative = String(path.dropFirst(basePath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            }
            files.append(FoundFile(
                sourceID: source.id,
                url: url,
                relativePath: relative,
                size: Int64(values.fileSize ?? 0),
                modified: values.contentModificationDate?.timeIntervalSince1970 ?? 0
            ))
        }
        files.sort { $0.relativePath < $1.relativePath }
        return (files, issues)
    }

    // MARK: - Scan

    public func scan(
        sources: [ScanSource],
        level: ScanLevel,
        cache: HashCache,
        progress: @escaping @Sendable (ScanProgress) -> Void
    ) async -> ScanResult {
        let start = Date()
        var files: [FoundFile] = []
        var result = ScanResult(level: level)
        var groups: [String: DiscGroup] = [:]
        var biosSources = Set<UUID>()
        for source in sources {
            let found = Self.enumerateFiles(in: source)
            files.append(contentsOf: found.files)
            if source.isBios { biosSources.insert(source.id) }
            result.issues.append(contentsOf: found.issues)
            // Jeux disques : descripteur et pistes regroupés (clé = chemin absolu).
            let grouping = DiscGrouping.groups(in: found.files)
            result.issues.append(contentsOf: grouping.issues)
            let groupsByID = Dictionary(uniqueKeysWithValues: grouping.groups.map { ($0.id, $0) })
            for file in found.files {
                if let id = grouping.groupByPath[file.relativePath], let group = groupsByID[id] {
                    groups[file.url.standardizedFileURL.path] = group
                }
            }
        }
        let discGroups = groups
        let biosSourceIDs = biosSources
        var state = ScanProgress(filesTotal: files.count)
        progress(state)

        await withTaskGroup(of: FileOutcome.self) { group in
            var iterator = files.makeIterator()
            func addNext() -> Bool {
                guard !Task.isCancelled, let file = iterator.next() else { return false }
                let isBios = biosSourceIDs.contains(file.sourceID)
                group.addTask {
                    Self.scanFile(file, level: isBios ? .full : level, cache: cache, discGroup: discGroups[file.url.standardizedFileURL.path], isBios: isBios)
                }
                return true
            }
            for _ in 0..<maxConcurrency where addNext() {}
            while let outcome = await group.next() {
                result.roms.append(contentsOf: outcome.roms)
                result.issues.append(contentsOf: outcome.issues)
                if let record = outcome.cacheRecord { result.newCacheRecords.append(record) }
                if outcome.cacheHit { result.cacheHits += 1 }
                if !outcome.wasCancelled { result.filesScanned += 1 }
                state.filesDone += 1
                state.romsFound = result.roms.count
                state.issueCount = result.issues.count
                state.currentPath = outcome.path
                progress(state)
                _ = addNext()
            }
        }
        result.wasCancelled = Task.isCancelled
        result.roms.sort { ($0.relativePath, $0.entryName ?? "") < ($1.relativePath, $1.entryName ?? "") }
        result.duration = Date().timeIntervalSince(start)
        return result
    }

    struct FileOutcome: Sendable {
        var path: String
        var roms: [ScannedRom] = []
        var issues: [ScanIssue] = []
        var cacheRecord: HashCache.Record?
        var cacheHit = false
        var wasCancelled = false
    }

    static func scanFile(_ file: FoundFile, level: ScanLevel, cache: HashCache, discGroup: DiscGroup? = nil, isBios: Bool = false) -> FileOutcome {
        var outcome = scanFileContent(file, level: level, cache: cache)
        // Le regroupement et le rôle dépendent du dossier, pas du contenu : appliqués après le cache.
        for index in outcome.roms.indices {
            outcome.roms[index].groupID = discGroup?.id
            outcome.roms[index].groupName = discGroup?.name
            outcome.roms[index].groupKind = discGroup?.kind
            outcome.roms[index].fromBiosFolder = isBios ? true : nil
        }
        return outcome
    }

    private static func scanFileContent(_ file: FoundFile, level: ScanLevel, cache: HashCache) -> FileOutcome {
        let path = file.url.standardizedFileURL.path
        var outcome = FileOutcome(path: path)
        if Task.isCancelled {
            outcome.wasCancelled = true
            return outcome
        }
        let kind = ContainerKind(fileExtension: file.url.pathExtension)
        if let record = cache.lookup(path: path, size: file.size, modified: file.modified, level: level, container: kind) {
            outcome.cacheHit = true
            outcome.roms = record.roms.map { rom in
                var rom = rom
                rom.sourceID = file.sourceID
                rom.relativePath = file.relativePath
                return rom
            }
            return outcome
        }

        func makeRom(entryName: String?, result: RomHashResult, romLevel: ScanLevel) -> ScannedRom {
            ScannedRom(
                sourceID: file.sourceID,
                containerPath: path,
                relativePath: file.relativePath,
                entryName: entryName,
                container: kind,
                level: romLevel,
                hashes: result.hashes,
                header: result.header,
                headerlessHashes: result.headerlessHashes
            )
        }

        do {
            switch kind {
            case .file:
                let result = try hashFile(at: file.url, level: level)
                outcome.roms.append(makeRom(entryName: nil, result: result, romLevel: level))
            case .zip where level == .quick:
                // Scan rapide : CRC lus dans le répertoire central, sans décompression.
                let zip = try ZipArchive(url: file.url)
                for entry in zip.fileEntries where !IgnoredFiles.isIgnored(name: entry.name) {
                    let hashes = RomHashes(size: entry.size, crc32: entry.storedCRC32 ?? 0)
                    outcome.roms.append(makeRom(entryName: entry.name, result: RomHashResult(hashes: hashes), romLevel: .quick))
                }
            case .chd:
                let chd = try ChdTrackExtractor.scan(url: file.url, level: level, isCancelled: { Task.isCancelled })
                let base = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
                for item in chd.tracks {
                    var rom = makeRom(entryName: ChdTrackExtractor.trackFileName(base: base, track: item.track, trackCount: chd.tracks.count), result: RomHashResult(hashes: item.hashes), romLevel: level)
                    rom.alternateHashes = item.swappedHashes
                    rom.containerSHA1 = chd.sha1
                    outcome.roms.append(rom)
                }
                if chd.rawSHA1Matches == false {
                    outcome.issues.append(ScanIssue(containerPath: path, message: CoreText.text("issue.chdDamaged")))
                }
            case .zip, .sevenZip, .rar:
                let reader = try ArchiveReaders.reader(for: file.url, kind: kind)
                try reader.enumerate { entry, read in
                    if Task.isCancelled { throw CancellationError() }
                    if IgnoredFiles.isIgnored(name: entry.name) { return }
                    do {
                        var hasher = RomHasher(level: level)
                        try read { buffer in
                            hasher.update(buffer)
                        }
                        let result = hasher.finalize()
                        if let stored = entry.storedCRC32, stored != result.hashes.crc32 {
                            outcome.issues.append(ScanIssue(containerPath: path, entryName: entry.name, message: CoreText.text("issue.crcMismatch %@ %@", String(format: "%08x", stored), result.hashes.crc32Hex)))
                        } else {
                            outcome.roms.append(makeRom(entryName: entry.name, result: result, romLevel: level))
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        outcome.issues.append(ScanIssue(containerPath: path, entryName: entry.name, message: error.localizedDescription))
                    }
                }
            }
        } catch is CancellationError {
            outcome.wasCancelled = true
            outcome.roms = []
            return outcome
        } catch {
            outcome.issues.append(ScanIssue(containerPath: path, message: error.localizedDescription))
        }

        if outcome.issues.isEmpty {
            var cached = outcome.roms
            for index in cached.indices {
                cached[index].groupID = nil
                cached[index].groupName = nil
                cached[index].groupKind = nil
                cached[index].fromBiosFolder = nil
            }
            outcome.cacheRecord = HashCache.Record(path: path, size: file.size, modified: file.modified, level: level, container: kind, roms: cached)
        }
        return outcome
    }

    /// Empreintes d'un fichier nu, lu par blocs.
    static func hashFile(at url: URL, level: ScanLevel) throws -> RomHashResult {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = RomHasher(level: level)
        while let data = try handle.read(upToCount: chunkSize), !data.isEmpty {
            if Task.isCancelled { throw CancellationError() }
            hasher.update(data)
        }
        return hasher.finalize()
    }
}
