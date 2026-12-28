import Foundation
import Testing
@testable import RomCore

@Suite("Export et import d'un projet (F-37)")
struct ProjectExportTests {
    private var project: Project {
        var project = Project(name: "NES")
        project.group = "Consoles"
        project.sources = [SourceFolder(path: "/Volumes/Roms/nes", bookmark: Data("signet".utf8))]
        project.biosFolders = [SourceFolder(path: "/Volumes/Roms/bios", bookmark: Data("signet".utf8))]
        project.selection.excludedRegions = ["Japan"]
        project.selection.requireComplete = true
        project.output = OutputSettings(targetPath: "/Volumes/Cible", targetBookmark: Data("signet".utf8), format: .zip, folderComponents: [.region])
        return project
    }
    private let dat = DatReference(source: .noIntro, name: "Nintendo - NES", version: "1", sha1: "abc")

    @Test("Mêmes réglages après import, nouveau projet au nom distinct, dossiers à désigner de nouveau")
    func roundTrip() throws {
        let original = project
        let data = try ProjectExport(project: original, dat: dat, includeFolders: true).encoded()
        let imported = try ProjectExport.decode(data).makeProject(existingNames: ["nes", "NES 2"])
        #expect(imported.id != original.id)
        #expect(imported.name == "NES 3")
        #expect(imported.group == "Consoles")
        #expect(imported.selection == original.selection)
        #expect(imported.output.format == .zip && imported.output.folderComponents == [.region])
        #expect(imported.output.targetPath == nil && imported.output.targetBookmark == nil)
        #expect(imported.sources.map(\.path) == ["/Volumes/Roms/nes"] && imported.sources[0].bookmark == nil)
        #expect(imported.biosFolders.map(\.path) == ["/Volumes/Roms/bios"])
        #expect(imported.expectedDat == dat)
        #expect(imported.currentStep == .sources)
        // Déterministe : même projet, même fichier.
        #expect(try ProjectExport(project: original, dat: dat, includeFolders: true).encoded() == data)
    }

    @Test("Le fichier ne contient ni autorisation, ni cible, ni chemin quand c'est demandé")
    func content() throws {
        let with = String(decoding: try ProjectExport(project: project, dat: dat, includeFolders: true).encoded(), as: UTF8.self)
        #expect(!with.contains("ookmark") && !with.contains("Cible") && !with.contains(Data("signet".utf8).base64EncodedString()))
        let without = String(decoding: try ProjectExport(project: project, dat: dat, includeFolders: false).encoded(), as: UTF8.self)
        #expect(!without.contains("Volumes"))
    }

    @Test("Fichiers refusés : trop récent, abîmé, coupé, ou qui n'est pas un export")
    func refused() throws {
        let data = try ProjectExport(project: project, dat: nil, includeFolders: true).encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(throws: ProjectExportError.newerVersion) { try ProjectExport.decode(Data(text.replacingOccurrences(of: "\"formatVersion\" : 1", with: "\"formatVersion\" : 2, \"nouveau\" : {}").utf8)) }
        #expect(throws: ProjectExportError.damaged) { try ProjectExport.decode(Data(text.replacingOccurrences(of: "\"selection\"", with: "\"autre\"").utf8)) }
        #expect(throws: ProjectExportError.damaged) { try ProjectExport.decode(data.prefix(data.count - 5)) }
        for other in ["", "bonjour", "{}", "{\"format\":\"autre\",\"formatVersion\":1}"] {
            #expect(throws: ProjectExportError.notAnExport) { try ProjectExport.decode(Data(other.utf8)) }
        }
    }
}
