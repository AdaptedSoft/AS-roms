import Foundation
import RomCore
import Testing
@testable import AppCode

/// Enchaînement des étapes dans le vrai modèle de l'application, avec des données dans un dossier temporaire
/// (audit, I15). Les roms sont des octets quelconques, décrites par un DAT fabriqué pour l'essai.
@MainActor
@Suite("Parcours d'un projet dans l'application", .serialized)
struct ParcoursTests {
    let root: URL
    let source: URL
    let target: URL
    let model: AppModel
    let files = FileManager.default

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("essais-app-\(UUID().uuidString)", isDirectory: true)
        source = root.appendingPathComponent("roms", isDirectory: true)
        target = root.appendingPathComponent("cible", isDirectory: true)
        for folder in [source, target] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        model = AppModel(directories: AppDirectories(root: root.appendingPathComponent("donnees", isDirectory: true)))
    }

    /// Projet prêt à copier : trois jeux analysés, sélectionnés et simulés.
    private func readyProject(_ name: String = "Essai", group: String? = nil) async throws -> UUID {
        var games = ""
        for index in 0..<3 {
            let data = Data((0..<5_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ index) })
            try data.write(to: source.appendingPathComponent("brut\(index).nes"))
            let hashes = StreamingHasher.hashes(of: data)
            games += "<game name=\"Jeu \(index) (Europe)\"><description>Jeu</description><rom name=\"Jeu \(index) (Europe).nes\" size=\"5000\" crc=\"\(hashes.crc32Hex)\"/></game>\n"
        }
        let dat = root.appendingPathComponent("essai.dat")
        try Data("<?xml version=\"1.0\"?>\n<datafile><header><name>Nintendo - Nintendo Entertainment System</name><description>Essai</description><version>1</version></header>\n\(games)</datafile>".utf8).write(to: dat)
        let record = try #require(await model.importDat(from: dat))
        var project = try #require(model.createProject(named: name))
        project.sources = [SourceFolder(path: source.path)]
        project.datID = record.id
        project.group = group
        project.output.targetPath = target.path
        project.currentStep = .execution
        for step in ProjectStep.allCases where step != .execution { project.stepStates[step] = .done }
        model.save(project)
        model.startScan(projectID: project.id, level: .quick)
        await model.scanSessions[project.id]?.task?.value
        await model.simulate(for: project.id)
        #expect(model.outputSession(for: project.id)?.plan?.filesToWrite == 3)
        return project.id
    }

    private func copied() -> [String] {
        ((try? files.contentsOfDirectory(atPath: target.appendingPathComponent("roms/nes").path)) ?? []).sorted()
    }

    @Test("Analyse, simulation, copie, puis annulation : la cible revient à son état de départ")
    func fullRun() async throws {
        let id = try await readyProject()
        model.startConsolidation(for: id, resume: false)
        let session = model.executionSession(for: id)
        #expect(session.isRunning)
        await session.task?.value
        #expect(session.errorMessage == nil)
        #expect(!session.isRunning)
        #expect(session.manifest?.doneCount == 3)
        #expect(copied() == ["Jeu 0 (Europe).nes", "Jeu 1 (Europe).nes", "Jeu 2 (Europe).nes"])
        #expect(model.outputSession(for: id)?.plan == nil)

        model.undoLastConsolidation(for: id)
        #expect(session.isBusy)
        await session.task?.value
        #expect(session.manifest?.isUndone == true)
        #expect(!session.isBusy)
        #expect(copied().isEmpty)
        #expect(try files.contentsOfDirectory(atPath: source.path).count == 3)
    }

    @Test("Arrêt puis reprise après une relance de l'application, même si la cible du projet a changé")
    func stopAndResume() async throws {
        let id = try await readyProject()
        model.startConsolidation(for: id, resume: false)
        model.cancelConsolidation(for: id)
        await model.executionSession(for: id).task?.value
        #expect(model.executionSession(for: id).canResume)

        let relaunched = AppModel(directories: model.directories)
        var project = try #require(relaunched.project(id))
        project.output.targetPath = root.appendingPathComponent("autre").path
        relaunched.save(project)
        let session = relaunched.executionSession(for: id)
        #expect(session.canResume)
        relaunched.startConsolidation(for: id, resume: true)
        await session.task?.value
        #expect(session.manifest?.isFinished == true)
        #expect(copied().count == 3)
    }

    @Test("Cible débranchée : la copie et l'annulation sont refusées avec un message, rien n'est perdu")
    func missingTarget() async throws {
        let id = try await readyProject()
        let away = root.appendingPathComponent("débranché")
        try files.moveItem(at: target, to: away)
        model.startConsolidation(for: id, resume: false)
        let session = model.executionSession(for: id)
        await session.task?.value
        #expect(session.errorMessage != nil)
        #expect(session.manifest == nil)
        try files.moveItem(at: away, to: target)
        model.startConsolidation(for: id, resume: false)
        await session.task?.value
        #expect(session.errorMessage == nil)
        try files.moveItem(at: target, to: away)
        model.undoLastConsolidation(for: id)
        await session.task?.value
        #expect(session.errorMessage != nil)
        #expect(session.manifest?.isUndoStarted == false)
        try files.moveItem(at: away, to: target)
        model.undoLastConsolidation(for: id)
        await session.task?.value
        #expect(session.manifest?.isUndone == true)
    }

    @Test("Un projet dont la copie est en cours ne peut pas être supprimé ; ensuite, oui")
    func deleteWhileCopying() async throws {
        let id = try await readyProject()
        model.startConsolidation(for: id, resume: false)
        model.deleteProject(id)
        #expect(model.project(id) != nil)
        #expect(model.errorMessage != nil)
        await model.stopExecutionsBeforeQuitting()
        #expect(model.busyExecutions.isEmpty)
        model.deleteProject(id)
        #expect(model.project(id) == nil)
        #expect(model.consolidationStore.load(projectID: id).isEmpty)
    }

    @Test("Projet exporté puis importé : même sélection et même plan ; refus dans un dossier source ; DAT attendu nommé (F-37)")
    func exportImport() async throws {
        let id = try await readyProject()
        let before = try #require(model.project(id))
        let plan = try #require(model.outputSession(for: id)?.plan)
        let file = root.appendingPathComponent("NES.projetroms")
        #expect(await model.exportProject(id, to: source.appendingPathComponent("NES.projetroms"), includeFolders: true) == false)
        #expect(try files.contentsOfDirectory(atPath: source.path).count == 3)
        model.errorMessage = nil
        #expect(await model.exportProject(id, to: file, includeFolders: true))

        var imported = try #require(await model.importProject(from: file))
        #expect(imported.name == "Essai 2" && imported.datID == before.datID && imported.expectedDat == nil)
        #expect(model.project(id) == before)
        #expect(model.checkAccess(of: imported.id).values.allSatisfy { $0 == .lost })
        model.relinkFolder(imported.sources[0].id, to: source, in: imported.id)
        imported = try #require(model.project(imported.id))
        imported.output.targetPath = target.path
        model.save(imported)
        model.startScan(projectID: imported.id, level: .quick)
        await model.scanSessions[imported.id]?.task?.value
        await model.simulate(for: imported.id)
        let newPlan = try #require(model.outputSession(for: imported.id)?.plan)
        #expect(newPlan.items.map(\.destination) == plan.items.map(\.destination))
        #expect(newPlan.items.map(\.sourcePath) == plan.items.map(\.sourcePath))

        // Bibliothèque sans ce DAT (autre Mac) : il est nommé, rien n'est rattaché.
        let other = AppModel(directories: AppDirectories(root: root.appendingPathComponent("autre-mac", isDirectory: true)))
        let elsewhere = try #require(await other.importProject(from: file))
        #expect(elsewhere.datID == nil && elsewhere.expectedDat?.name == "Nintendo - Nintendo Entertainment System")
        // Fichier abîmé : message, aucun projet créé.
        let broken = root.appendingPathComponent("abime.projetroms")
        try Data(contentsOf: file).prefix(200).write(to: broken)
        #expect(await other.importProject(from: broken) == nil)
        #expect(other.projects.count == 1 && other.errorMessage != nil)
        #expect(model.journalEntries.contains { $0.action == .projectExported } && model.journalEntries.contains { $0.action == .projectImported })
    }

    @Test("Groupe supprimé avec ses projets : fiches, rapports et opérations effacés, tout le reste intact (avenant 1.6)")
    func deleteGroupWithProjects() async throws {
        let first = try await readyProject("Un", group: "Consoles")
        model.startConsolidation(for: first, resume: false)
        let session = model.executionSession(for: first)
        // Copie en cours : refusé, rien ne change.
        #expect(model.deleteGroup("Consoles") == false)
        #expect(model.project(first) != nil)
        model.errorMessage = nil
        while session.isBusy { try await Task.sleep(for: .milliseconds(10)) }
        for name in ["Deux", "Trois"] {
            let id = try #require(model.createProject(named: name)).id
            model.setGroup("Consoles", for: id)
        }
        let kept = try #require(model.createProject(named: "Autre")).id
        model.setGroup("Arcade", for: kept)
        // Une analyse en cours est arrêtée, et son rapport ne réapparaît pas.
        model.startScan(projectID: first, level: .full)
        let scan = model.scanSessions[first]?.task
        func tree(_ folder: URL) -> [String] { (files.subpaths(atPath: folder.path) ?? []).sorted() }
        let untouched = [source, target, model.directories.datDirectory]
        let before = untouched.map(tree)

        #expect(model.projects(inGroup: "Consoles").count == 3)
        #expect(model.deleteGroup("Consoles"))
        await scan?.value
        #expect(model.projects.map(\.id) == [kept])
        #expect(model.groups == ["Arcade"])
        #expect(tree(model.directories.projectsDirectory) == ["\(kept.uuidString).json"])
        #expect(tree(model.directories.analysesDirectory).allSatisfy { !$0.contains(first.uuidString) })
        #expect(tree(model.directories.consolidationsDirectory).allSatisfy { !$0.contains(first.uuidString) })
        #expect(untouched.map(tree) == before)
        #expect(model.journalEntries.filter { $0.action == .projectDeleted }.count == 3)
    }

    /// Données de démonstration pour regarder les écrans : `RECETTE_DEMO=/dossier swift test --filter demo`.
    @Test("Données de démonstration (facultatif)", .enabled(if: ProcessInfo.processInfo.environment["RECETTE_DEMO"] != nil))
    func demo() async throws {
        let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["RECETTE_DEMO"] ?? "", isDirectory: true)
        let demo = AppModel(directories: AppDirectories(root: home.appendingPathComponent("Library/Application Support/Gestionnaire ROMS", isDirectory: true)))
        let roms = home.appendingPathComponent("Mes roms NES", isDirectory: true)
        let output = home.appendingPathComponent("Cible", isDirectory: true)
        for folder in [roms, output] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        let titles = ["Super Aventure des Chevaliers de la Table Ronde, The - Deluxe Edition (Europe) (En,Fr,De,Es,It)", "Balle Rouge (USA)", "Course de Nuit (Japan) (Rev 1)", "Quiz des Champions (Europe)", "Le Château Oublié (France)"]
        var games = ""
        for (index, title) in titles.enumerated() {
            let data = Data((0..<40_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ index) })
            if index != 4 { try data.write(to: roms.appendingPathComponent(index == 1 ? "rom inconnue 1.nes" : title + ".nes")) }
            games += "<game name=\"\(title)\"><description>x</description><rom name=\"\(title).nes\" size=\"40000\" crc=\"\(StreamingHasher.hashes(of: data).crc32Hex)\"/></game>\n"
        }
        try Data([1, 2, 3]).write(to: roms.appendingPathComponent("autre.nes"))
        try Data([1, 2, 3]).write(to: roms.appendingPathComponent("abimee.zip"))
        let dat = home.appendingPathComponent("demo.dat")
        try Data("<?xml version=\"1.0\"?>\n<datafile><header><name>Nintendo - Nintendo Entertainment System (Headered) (Parent-Clone)</name><version>20261201-000000</version></header>\n\(games)</datafile>".utf8).write(to: dat)
        let record = try #require(await demo.importDat(from: dat))
        for (name, group) in [("NES", "Consoles"), ("Super Nintendo", "Consoles"), ("Arcade", nil)] {
            var project = try #require(demo.createProject(named: name))
            project.group = group
            if name == "NES" {
                project.sources = [SourceFolder(path: roms.path)]
                project.datID = record.id
                project.output.targetPath = output.path
                project.currentStep = .analysis
                for step in ProjectStep.allCases { project.stepStates[step] = .inProgress }
            }
            demo.save(project)
            guard name == "NES" else { continue }
            demo.startScan(projectID: project.id, level: .quick)
            await demo.scanSessions[project.id]?.task?.value
            // Un projet importé dont le DAT manque.
            let export = home.appendingPathComponent("NES.projetroms")
            await demo.exportProject(project.id, to: export, includeFolders: true)
            var content = try ProjectExport.read(from: export)
            content.dat?.sha1 = "absent"
            try content.encoded().write(to: export)
            await demo.importProject(from: export)
        }
    }
}
