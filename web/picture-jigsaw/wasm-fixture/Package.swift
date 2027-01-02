// swift-tools-version:5.9
import PackageDescription

// A command-line test fixture for the actual shared engine, with no external
// dependencies or production route. The root package and app pins stay intact.
let package = Package(
    name: "PictureJigsawWasiFixture",
    dependencies: [.package(name: "PuzzleCore", path: "../../..")],
    targets: [
        .executableTarget(
            name: "PictureJigsawWasiFixture",
            dependencies: [.product(name: "PuzzleMechanics", package: "PuzzleCore")]
        )
    ]
)
