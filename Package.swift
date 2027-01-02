// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PuzzleCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "PuzzleMechanics", targets: ["PuzzleMechanics"]),
        .library(name: "PuzzleMechanicsC", type: .dynamic, targets: ["PuzzleMechanicsC"]),
        .library(name: "PuzzleCore", targets: ["PuzzleCore"]),
        .library(name: "PuzzleFeel", targets: ["PuzzleFeel"]),
        .library(name: "PuzzleBoardPresentation", targets: ["PuzzleBoardPresentation"])
    ],
    targets: [
        .target(name: "PuzzleMechanics"),
        // Haptics and sound shared by the games. No puzzle rules, product identity or storage.
        .target(name: "PuzzleFeel"),
        .testTarget(name: "PuzzleFeelTests", dependencies: ["PuzzleFeel"]),
        .target(name: "PuzzleMechanicsC", dependencies: ["PuzzleMechanics"]),
        // Optional board UI/input adapter; the engine and its C/JNI ABI never import it.
        .target(name: "PuzzleBoardPresentation", dependencies: ["PuzzleMechanics"]),
        .testTarget(name: "PuzzleBoardPresentationTests", dependencies: ["PuzzleBoardPresentation", "PuzzleMechanics"]),
        .target(name: "PuzzleCore", dependencies: ["PuzzleMechanics"], resources: [.copy("Resources/packs.json"), .copy("Resources/store.json"), .copy("Resources/gamecenter.json")]),
        .testTarget(name: "PuzzleCoreTests", dependencies: ["PuzzleCore", "PuzzleMechanics"]),
        .testTarget(name: "PuzzleMechanicsTests", dependencies: ["PuzzleMechanics"])
    ]
)
