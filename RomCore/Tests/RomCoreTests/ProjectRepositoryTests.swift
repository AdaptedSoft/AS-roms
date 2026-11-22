import Foundation
import Testing
@testable import RomCore

@Suite("Stockage des projets")
struct ProjectRepositoryTests {
    private func makeTempRepository() throws -> ProjectRepository {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RomCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return ProjectRepository(directory: directory)
    }

    @Test("Enregistrer puis recharger rend un projet identique")
    func roundTrip() throws {
        let repository = try makeTempRepository()
        var project = Project(name: "Dreamcast")
        project.addSource(SourceFolder(path: "/Volumes/Roms/DC", bookmark: Data([1, 2, 3])))
        project.completeCurrentStep()
        let saved = try repository.save(project)
        let loaded = try repository.load(id: project.id)
        #expect(loaded.name == "Dreamcast")
        #expect(loaded.currentStep == .reference)
        #expect(loaded.state(of: .sources) == .done)
        #expect(loaded.sources.first?.bookmark == Data([1, 2, 3]))
        #expect(abs(loaded.updatedAt.timeIntervalSince(saved.updatedAt)) < 1)
    }

    @Test("La liste est triée du plus récent au plus ancien")
    func sortedByUpdatedAt() throws {
        let repository = try makeTempRepository()
        let older = Project(name: "Ancien")
        let newer = Project(name: "Récent")
        try repository.save(older, at: Date(timeIntervalSince1970: 1_000))
        try repository.save(newer, at: Date(timeIntervalSince1970: 2_000))
        let result = try repository.loadAll()
        #expect(result.projects.map(\.name) == ["Récent", "Ancien"])
        #expect(result.skipped.isEmpty)
    }

    @Test("Un fichier illisible est ignoré sans bloquer les autres")
    func skipsCorruptFile() throws {
        let repository = try makeTempRepository()
        try repository.save(Project(name: "Valide"))
        let corrupt = repository.directory.appendingPathComponent("corrompu.json")
        try Data("pas du json".utf8).write(to: corrupt)
        let result = try repository.loadAll()
        #expect(result.projects.map(\.name) == ["Valide"])
        #expect(result.skipped.map(\.lastPathComponent) == ["corrompu.json"])
    }

    @Test("Supprimer une fiche de projet (avenant 1.3)")
    func deleteProject() throws {
        let repository = try makeTempRepository()
        let project = Project(name: "À effacer")
        try repository.save(project)
        try repository.delete(id: project.id)
        #expect(try repository.loadAll().projects.isEmpty)
        #expect(throws: ProjectRepositoryError.notFound(project.id)) { try repository.delete(id: project.id) }
    }

    @Test("Charger un projet absent échoue proprement")
    func missingProject() throws {
        let repository = try makeTempRepository()
        let id = UUID()
        #expect(throws: ProjectRepositoryError.notFound(id)) {
            try repository.load(id: id)
        }
    }

    @Test("Deux enregistrements identiques produisent le même fichier (NF-16)")
    func deterministicOutput() throws {
        let repository = try makeTempRepository()
        let project = Project(name: "Stable")
        let date = Date(timeIntervalSince1970: 5_000)
        try repository.save(project, at: date)
        let first = try Data(contentsOf: repository.fileURL(for: project.id))
        try repository.save(project, at: date)
        let second = try Data(contentsOf: repository.fileURL(for: project.id))
        #expect(first == second)
    }
}
