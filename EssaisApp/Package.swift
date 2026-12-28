// swift-tools-version: 6.0
// Essais de l'enchaînement des étapes (AppModel), sans lancer l'application ni toucher à ses données :
//   cd EssaisApp && swift test
// « Sources/AppCode » est un lien vers le code de l'application.
import PackageDescription

let package = Package(
    name: "EssaisApp",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "../RomCore")],
    targets: [
        .target(
            name: "AppCode",
            dependencies: ["RomCore"],
            path: "Sources/AppCode",
            exclude: ["Resources", "GestionnaireROMSApp.swift"]
        ),
        .testTarget(name: "AppTests", dependencies: ["AppCode", "RomCore"]),
    ],
    swiftLanguageModes: [.v6]
)
