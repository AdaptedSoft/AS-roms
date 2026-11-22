import Foundation
import Testing
@testable import RomCore

@Suite("Projet : étapes et sources")
struct ProjectTests {
    @Test("Un projet neuf démarre à l'étape Sources, les autres à faire")
    func newProject() {
        let project = Project(name: "Saturn")
        #expect(project.currentStep == .sources)
        #expect(project.state(of: .sources) == .inProgress)
        for step in ProjectStep.allCases where step != .sources {
            #expect(project.state(of: step) == .todo)
        }
        #expect(project.sources.isEmpty)
    }

    @Test("Terminer une étape ouvre la suivante")
    func completeStep() {
        var project = Project(name: "NES")
        project.completeCurrentStep()
        #expect(project.state(of: .sources) == .done)
        #expect(project.currentStep == .reference)
        #expect(project.state(of: .reference) == .inProgress)
    }

    @Test("Revenir en arrière marque les étapes terminées suivantes « à revoir »")
    func goBackMarksToReview() {
        var project = Project(name: "SNES")
        project.completeCurrentStep() // sources terminée, référence en cours
        project.completeCurrentStep() // référence terminée, analyse en cours
        project.go(to: .sources)
        #expect(project.currentStep == .sources)
        #expect(project.state(of: .sources) == .inProgress)
        #expect(project.state(of: .reference) == .toReview)
        #expect(project.state(of: .analysis) == .toReview)
        #expect(project.state(of: .selection) == .todo)
        // En repartant vers l'avant, l'étape « à revoir » redevient en cours.
        project.completeCurrentStep()
        #expect(project.state(of: .reference) == .inProgress)
        #expect(project.currentStep == .reference)
    }

    @Test("On ne saute pas une étape jamais atteinte")
    func cannotSkipAhead() {
        var project = Project(name: "PS1")
        #expect(!project.canGo(to: .output))
        project.go(to: .output)
        #expect(project.currentStep == .sources)
    }

    @Test("Un dossier source n'est ajouté qu'une fois")
    func addSourceOnce() {
        var project = Project(name: "Amiga")
        let folder = SourceFolder(path: "/Volumes/Roms/Amiga")
        let added = project.addSource(folder)
        #expect(added)
        let addedAgain = project.addSource(SourceFolder(path: "/Volumes/Roms/Amiga/"))
        #expect(!addedAgain)
        #expect(project.sources.count == 1)
        project.removeSource(id: folder.id)
        #expect(project.sources.isEmpty)
    }

    @Test("Des sources de même nom sont distinguées par leur dossier parent")
    func distinctSourceNames() {
        var project = Project(name: "NES")
        let a = SourceFolder(path: "/Users/exemple/EMU/ROMS avant/nes")
        let b = SourceFolder(path: "/Users/exemple/EMU/ROMS après/nes")
        let c = SourceFolder(path: "/Users/exemple/EMU/ROMS_old/nes")
        let d = SourceFolder(path: "/Volumes/Disque/snes")
        let e = SourceFolder(path: "/Volumes/A/x/nes")
        let f = SourceFolder(path: "/Volumes/B/x/nes")
        for folder in [a, b, c, d, e, f] { _ = project.addSource(folder) }
        #expect(project.sourceName(a.id) == "ROMS avant/nes")
        #expect(project.sourceName(b.id) == "ROMS après/nes")
        #expect(project.sourceName(c.id) == "ROMS_old/nes")
        #expect(project.sourceName(d.id) == "snes")
        #expect(project.sourceName(e.id) == "A/x/nes")
        #expect(project.sourceName(f.id) == "B/x/nes")
        #expect(project.sourceName(UUID()) == "")
    }

    @Test("Les étapes sont ordonnées de Sources à Exécution")
    func stepOrder() {
        #expect(ProjectStep.sources.order == 1)
        #expect(ProjectStep.execution.order == 6)
        #expect(ProjectStep.sources < ProjectStep.execution)
        #expect(ProjectStep.execution.next == nil)
        #expect(ProjectStep.sources.previous == nil)
        #expect(ProjectStep.analysis.previous == .reference)
        #expect(ProjectStep.selection.followingSteps == [.output, .execution])
    }
}


@Suite("Ordre et groupes des projets (avenant 1.2)")
struct ProjectOrderingTests {
    private func project(_ name: String, created: TimeInterval, rank: Int, group: String? = nil) -> Project {
        var project = Project(name: name, createdAt: Date(timeIntervalSince1970: created))
        project.sortIndex = rank
        project.group = group
        return project
    }

    @Test("Trois tris")
    func sorts() {
        let projects = [project("Zelda", created: 300, rank: 1), project("amiga", created: 100, rank: 2), project("NES", created: 200, rank: 0)]
        #expect(ProjectSortOrder.manual.sorted(projects).map(\.name) == ["NES", "Zelda", "amiga"])
        #expect(ProjectSortOrder.createdAt.sorted(projects).map(\.name) == ["amiga", "NES", "Zelda"])
        #expect(ProjectSortOrder.alphabetical.sorted(projects).map(\.name) == ["amiga", "NES", "Zelda"])
    }

    @Test("Monter et descendre dans son groupe seulement")
    func move() {
        let a = project("A", created: 1, rank: 0, group: "G")
        let b = project("B", created: 2, rank: 1)
        let c = project("C", created: 3, rank: 2, group: "G")
        let moved = ProjectOrdering.move(c.id, up: true, in: [a, b, c])
        #expect(ProjectSortOrder.manual.sorted(moved).map(\.name) == ["C", "B", "A"])
        #expect(ProjectOrdering.move(a.id, up: true, in: [a, b, c]).isEmpty, "déjà en tête")
        #expect(ProjectOrdering.move(b.id, up: false, in: [a, b, c]).isEmpty, "seul dans son groupe")
    }

    @Test("Glisser-déposer : devant un projet (même groupe), ou en fin de groupe")
    func place() {
        let a = project("A", created: 1, rank: 0, group: "G")
        let b = project("B", created: 2, rank: 1)
        let c = project("C", created: 3, rank: 2, group: "G")
        let beforeA = ProjectOrdering.place(b.id, before: a.id, inGroup: nil, in: [a, b, c])
        #expect(beforeA.map(\.name) == ["B", "A", "C"])
        #expect(beforeA[0].group == "G")
        #expect(beforeA.map(\.sortIndex) == [0, 1, 2])
        let intoGroup = ProjectOrdering.place(b.id, before: nil, inGroup: "G", in: [a, b, c])
        #expect(intoGroup.map(\.name) == ["A", "C", "B"])
        #expect(intoGroup[2].group == "G")
        // Hors groupe : à la fin des projets sans groupe, donc avant les groupes.
        let outOfGroup = ProjectOrdering.place(a.id, before: nil, inGroup: nil, in: [a, b, c])
        #expect(outOfGroup.map(\.name) == ["B", "A", "C"])
        #expect(outOfGroup[1].group == nil)
        #expect(ProjectOrdering.place(UUID(), before: nil, inGroup: nil, in: [a]).isEmpty)
    }

    @Test("Un projet enregistré sans groupe ni rang se recharge")
    func decoding() throws {
        let repository = ProjectRepository(directory: try TestFixtures.makeTempDirectory())
        let project = Project(name: "PS1")
        try repository.save(project)
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: repository.fileURL(for: project.id))) as! [String: Any]
        json.removeValue(forKey: "group")
        json.removeValue(forKey: "sortIndex")
        try JSONSerialization.data(withJSONObject: json).write(to: repository.fileURL(for: project.id))
        let loaded = try repository.load(id: project.id)
        #expect(loaded.group == nil)
        #expect(loaded.sortIndex == 0)
    }
}
