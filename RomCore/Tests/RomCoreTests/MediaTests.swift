import Foundation
import Testing
@testable import RomCore

@Suite("Images locales (6a)")
struct MediaTests {
    @Test("Type d'après le suffixe RetroBat / Skraper, le dossier ES-DE / libretro / Progetto, sinon « autre »")
    func kinds() {
        func describe(_ name: String, in folder: String? = nil, pack: MediaKind? = nil) -> (String, MediaKind)? {
            MediaFile.describe(fileName: name, parentFolder: folder, packKind: pack).map { ($0.gameKey, $0.kind) }
        }
        #expect(describe("Titan (Japan)-thumb.png", in: "images")! == ("titan (japan)", .cover))
        #expect(describe("Titan (Japan)-image.png", in: "images")! == ("titan (japan)", .screenshot))
        #expect(describe("Titan (Japan)-marquee.png", in: "images")! == ("titan (japan)", .marquee))
        #expect(describe("Titan (Japan)-fanart.jpg", in: "images")! == ("titan (japan)", .fanart))
        #expect(describe("gunbird2-video.mp4", in: "videos")! == ("gunbird2", .video))
        #expect(describe("10yard.png", in: "screenshots")! == ("10yard", .screenshot))
        #expect(describe("10yard.png", in: "covers")! == ("10yard", .cover))
        #expect(describe("10yard.png", in: "3dboxes")! == ("10yard", .box3d))
        #expect(describe("10yard.mp4", in: "videos")! == ("10yard", .video))
        #expect(describe("Super Mario Bros. (World).png", in: "Named_Boxarts")! == ("super mario bros. (world)", .cover))
        #expect(describe("sf2.png", in: "snap")! == ("sf2", .screenshot))
        #expect(describe("sf2.png", in: nil, pack: .titleScreen)! == ("sf2", .titleScreen))
        #expect(describe("sf2.png", in: "divers")! == ("sf2", .other))
        // Un tiret dans le titre sans suffixe connu n'est pas un type.
        #expect(describe("Castlevania - The New Generation (Europe).png", in: "covers")! == ("castlevania - the new generation (europe)", .cover))
        #expect(describe("lisez-moi.txt", in: "images") == nil)
        #expect(describe(".DS_Store", in: "images") == nil)
        #expect(MediaFile.normalize("Super_Mario  Bros") == "super mario bros")
    }

    @Test("Inventaire : dossiers RetroBat et ES-DE, pack .zip Progetto-Snaps, .tmp ignorés ; rattachement par nom")
    func scanAndMatch() throws {
        let root = try TestFixtures.makeTempDirectory()
        let roms = root.appendingPathComponent("nes", isDirectory: true)
        let images = roms.appendingPathComponent("images", isDirectory: true)
        let videos = roms.appendingPathComponent("videos", isDirectory: true)
        let esde = root.appendingPathComponent("ES-DE/downloaded_media/arcade", isDirectory: true)
        let packs = root.appendingPathComponent("progetto", isDirectory: true)
        for folder in [images, videos, esde.appendingPathComponent("screenshots"), esde.appendingPathComponent("marquees"), packs] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        try png.write(to: images.appendingPathComponent("Titan (Japan)-thumb.png"))
        try png.write(to: images.appendingPathComponent("Titan (Japan)-image.png"))
        try png.write(to: images.appendingPathComponent("Titan (Japan)-marquee.png.tmp"))
        try png.write(to: images.appendingPathComponent("Metal Gear (USA)-image.png"))
        try Data([0]).write(to: videos.appendingPathComponent("Titan (Japan)-video.mp4"))
        try png.write(to: esde.appendingPathComponent("screenshots/10yard.png"))
        try png.write(to: esde.appendingPathComponent("marquees/10yard.png"))
        try png.write(to: esde.appendingPathComponent("screenshots/mslug.png"))
        try TestFixtures.makeZip(at: packs.appendingPathComponent("titles.zip"), files: ["mslug.png": png, "sf2.png": png, "readme.txt": Data("x".utf8)])

        // Dossiers compagnons d'une source RetroBat.
        #expect(MediaScanner.companionFolders(of: roms).map(\.lastPathComponent) == ["images", "videos"])

        let sourceID = UUID(), esdeID = UUID(), packID = UUID()
        let files = MediaScanner.scan([
            MediaSource(id: sourceID, url: images), MediaSource(id: sourceID, url: videos),
            MediaSource(id: esdeID, url: esde), MediaSource(id: packID, url: packs),
        ])
        #expect(files.count == 9)
        #expect(!files.contains { $0.path.hasSuffix(".tmp") })
        let index = MediaIndex(files: files)

        // Console : par nom du DAT.
        let titan = GameEntry(name: "Titan (Japan)", parsed: ParsedName.parse("Titan (Japan)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        let titanMedia = index.media(for: titan, roms: [])
        #expect(titanMedia.map(\.kind) == [.cover, .screenshot, .video])
        #expect(titanMedia[0].folderID == sourceID)
        // Console : par nom de fichier quand le nom du DAT diffère (rom mal nommée).
        let metal = GameEntry(name: "Metal Gear (USA) (Rev 1)", parsed: ParsedName.parse("Metal Gear (USA) (Rev 1)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        let scanned = ScannedRom(sourceID: sourceID, containerPath: roms.appendingPathComponent("Metal Gear (USA).zip").path, relativePath: "Metal Gear (USA).zip", entryName: "mg.nes", container: .zip, level: .quick, hashes: RomHashes(size: 1, crc32: 1))
        let metalMedia = index.media(for: metal, roms: [AnalyzedRom(rom: scanned, status: .misnamed, gameName: metal.name)])
        #expect(metalMedia.map(\.kind) == [.screenshot])
        // Arcade : par nom de set ; types ES-DE et pack.
        var mslug = GameEntry(name: "mslug", parsed: ParsedName.parseArcade("Metal Slug"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        mslug.arcade = ArcadeGameInfo(description: "Metal Slug")
        let mslugMedia = index.media(for: mslug, roms: [])
        #expect(mslugMedia.map(\.kind) == [.screenshot, .titleScreen])
        #expect(mslugMedia[1].entryName == "mslug.png" && mslugMedia[1].path.hasSuffix("titles.zip"))
        #expect(index.media(forKey: "10yard").map(\.kind) == [.screenshot, .marquee])
        // Jeu sans image : liste vide, l'interface affiche l'emplacement vide.
        let none = GameEntry(name: "Absent (USA)", parsed: ParsedName.parse("Absent (USA)"), cloneOf: nil, isUnknown: false, isComplete: true, isVerified: false, romCount: 1, presentRomCount: 1, size: 1, romIDs: [], sourceIDs: [])
        #expect(index.media(for: none, roms: []).isEmpty)
        // Rien n'a été écrit dans les dossiers parcourus (NF-01).
        #expect(try FileManager.default.contentsOfDirectory(atPath: images.path).count == 4)
    }

    @Test("Dossiers d'images enregistrés avec le projet ; projets antérieurs sans dossiers")
    func projectFolders() throws {
        var project = Project(name: "Test")
        let added = project.addMediaFolder(SourceFolder(path: "/tmp/images"))
        let addedTwice = project.addMediaFolder(SourceFolder(path: "/tmp/images/"))
        #expect(added && !addedTwice)
        let data = try JSONCoding.encoder.encode(project)
        let decoded = try JSONCoding.decoder.decode(Project.self, from: data)
        #expect(decoded.mediaFolders.map(\.path) == ["/tmp/images"])
        project.removeMediaFolder(id: project.mediaFolders[0].id)
        #expect(project.mediaFolders.isEmpty)
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json["mediaFolders"] = nil
        let old = try JSONCoding.decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.mediaFolders.isEmpty)
    }
}
