"""Compile a second isolated probe from the actual neutral target; no duplicate source is committed."""
from pathlib import Path
import argparse
import json
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = '''
// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "MechanicsBoundaryProbe",
    products: [.library(name: "MechanicsBoundaryProbe", targets: ["MechanicsBoundaryProbe"])],
    targets: [
        .target(name: "MechanicsBoundaryProbe"),
        .testTarget(name: "MechanicsBoundaryProbeTests", dependencies: ["MechanicsBoundaryProbe"]),
    ]
)
'''.lstrip()
TEST = r'''
import XCTest
import Foundation
@testable import MechanicsBoundaryProbe
final class MechanicsBoundaryTests: XCTestCase {
    func testDeterministicGenerationAndIdentity() throws {
        let a = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
        let b = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.id, "sudoku-beginner-42")
        XCTAssertTrue(PuzzleValidator.validate(a).isValid)
        XCTAssertEqual(Difficulty.allCases.map(\.rawValue), ["beginner", "easy", "medium", "hard", "expert"])
        XCTAssertEqual(try JSONDecoder().decode(Puzzle.self, from: JSONEncoder().encode(a)), a)
    }
}
'''.lstrip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prepare-only", action="store_true",
                        help="Verify isolated source staging only; does not compile")
    options = parser.parse_args()
    subprocess.run(["python3", str(ROOT / "tools/check-engine-boundary.py")], check=True)
    manifest = json.loads((ROOT / "docs/engine-boundary.json").read_text())
    with tempfile.TemporaryDirectory(prefix="puzzle-mechanics-") as tmp:
        root = Path(tmp)
        (root / "Package.swift").write_text(PACKAGE)
        source = root / "Sources/MechanicsBoundaryProbe"
        source.mkdir(parents=True)
        for name in manifest["mechanicsCandidates"]:
            shutil.copyfile(ROOT / "Sources/PuzzleMechanics" / name, source / name)
        tests = root / "Tests/MechanicsBoundaryProbeTests"
        tests.mkdir(parents=True)
        (tests / "MechanicsBoundaryTests.swift").write_text(TEST)
        assert {p.name for p in source.iterdir()} == set(manifest["mechanicsCandidates"])
        if options.prepare_only:
            print("Isolated package staging verified. NO Swift compilation or test execution.")
            return
        subprocess.run(["swift", "test", "-c", "release", "--package-path", str(root)], check=True)


if __name__ == "__main__":
    main()
