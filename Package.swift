// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PuzzleCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "PuzzleMechanics", targets: ["PuzzleMechanics"]),
        .library(name: "PuzzleMechanicsC", type: .dynamic, targets: ["PuzzleMechanicsC"]),
        .library(name: "PuzzleCore", targets: ["PuzzleCore"])
    ],
    targets: [
        .target(name: "PuzzleMechanics"),
        .target(name: "PuzzleMechanicsC", dependencies: ["PuzzleMechanics"]),
        .target(name: "PuzzleCore", dependencies: ["PuzzleMechanics"], resources: [.copy("Resources/packs.json"), .copy("Resources/store.json"), .copy("Resources/gamecenter.json")]),
        .testTarget(name: "PuzzleCoreTests", dependencies: ["PuzzleCore", "PuzzleMechanics"]),
        .testTarget(name: "PuzzleMechanicsTests", dependencies: ["PuzzleMechanics"])
    ]
)
