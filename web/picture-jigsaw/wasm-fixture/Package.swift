// swift-tools-version:6.3
import PackageDescription

// Standalone proof only. The product builds use the same JavaScriptKit version
// and BridgeJS flags, but their package and engine pins are not changed.
let package = Package(
    name: "PictureJigsawWasmFixture",
    dependencies: [
        .package(name: "PuzzleCore", path: "../../.."),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", exact: "0.65.0")
    ],
    targets: [
        .executableTarget(
            name: "PictureJigsawWasmFixture",
            dependencies: [
                .product(name: "PuzzleMechanics", package: "PuzzleCore"),
                .product(name: "JavaScriptKit", package: "JavaScriptKit")
            ],
            swiftSettings: [.enableExperimentalFeature("Extern"), .swiftLanguageMode(.v5)],
            plugins: [.plugin(name: "BridgeJS", package: "JavaScriptKit")]
        )
    ]
)
