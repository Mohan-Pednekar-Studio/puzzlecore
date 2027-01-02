// swift-tools-version:5.9
import PackageDescription

// Independent test-only executable; no external dependencies or app routes.
let package = Package(
    name: "ClueLoopWasiFixture",
    dependencies: [.package(name: "PuzzleCore", path: "../../..")],
    targets: [.executableTarget(name: "ClueLoopWasiFixture",
        dependencies: [.product(name: "PuzzleMechanics", package: "PuzzleCore")])]
)
