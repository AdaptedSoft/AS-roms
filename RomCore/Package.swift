// swift-tools-version: 6.0
// Logique métier du Gestionnaire de roms, sans interface, testable avec `swift test`.
import PackageDescription

let package = Package(
    name: "RomCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "RomCore", targets: ["RomCore"]),
    ],
    targets: [
        // libarchive fournie par macOS (licence BSD-2-Clause, compatible GPLv3) : lecture des .7z et .rar (F-34).
        .systemLibrary(name: "CLibArchive", path: "Sources/CLibArchive"),
        // libchdr (BSD-3-Clause) et ses décodeurs, pour lire les .chd sans extraction (voir Sources/CLibChdr/NOTICE.md).
        .target(
            name: "CLibChdr",
            path: "Sources/CLibChdr",
            exclude: [
                "LICENSE.txt",
                "NOTICE.md",
                "deps/lzma-26.02/LICENSE",
                "deps/lzma-26.02/src/real",
            ],
            sources: [
                "src",
                "deps/lzma-26.02/src/LzmaDec.c",
                "deps/zstd-1.5.7/zstddeclib.c",
            ],
            publicHeadersPath: "include/libchdr",
            cSettings: [
                .define("CHDR_SYSTEM_ZLIB"),
                .define("WANT_RAW_DATA_SECTOR", to: "1"),
                .define("WANT_SUBCODE", to: "1"),
                .define("VERIFY_BLOCK_CRC", to: "1"),
                .define("LOWRAM_TARGET", to: "0"),
                .define("ZSTD_DISABLE_ASM"),
                .unsafeFlags(["-Wno-everything"]),
            ],
            linkerSettings: [.linkedLibrary("z")]
        ),
        .target(
            name: "RomCore",
            dependencies: ["CLibArchive", "CLibChdr"],
            // Textes du cœur en français et en anglais (NF-14).
            resources: [.process("Resources")],
            linkerSettings: [.linkedLibrary("z")]
        ),
        .testTarget(name: "RomCoreTests", dependencies: ["RomCore"]),
    ],
    swiftLanguageModes: [.v6]
)
