import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2SumCagesTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil) -> Wire.Request {
        .init(family: .sumCages, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion","family","recipeVersion","difficulty","seed","numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size","symbols","givens","regions","cages","conflicts","solved"])
            let cages = try XCTUnwrap(numeric["cages"] as? [[String: Any]])
            for cage in cages { XCTAssertEqual(Set(cage.keys), ["cells","target","operation"]) }
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testExistingCagesAndActualRuleConflicts() throws {
        XCTAssertEqual(Wire.Family.sumCages.supportedDifficulties, [.beginner,.easy,.medium,.hard])
        var sumWitnesses = 0
        for band in [Difficulty.beginner,.easy] {
            let roots: [UInt64] = band == .beginner ? [1,3] : [1,3,25]
            let sizes = band == .beginner ? [6,6] : [6,6,9]
            let seeds: [UInt64] = band == .beginner ? [1,3] : [1,770891538066463109,25]
            for (index,root) in roots.enumerated() {
                let generated = try response(request(band, root))
                let board = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .sumCages, difficulty: band, seed: seed))
                let regions = try XCTUnwrap(board.regions), cages = try XCTUnwrap(board.cages), n = board.size
                print("Sum Cages V2 witness \(band) root \(root) seed \(seed) size \(n)")
                XCTAssertEqual(n, sizes[index]); XCTAssertEqual(seed, seeds[index])
                XCTAssertEqual(n, puzzle.size)
                XCTAssertEqual(cages, puzzle.cages)
                XCTAssertTrue(SumCages.coversGrid(n: n, cages: cages))
                for (id, cells) in SumCages.boxes(n).enumerated() {
                    XCTAssertTrue(cells.allSatisfy { regions[$0] == id })
                }
                XCTAssertEqual(regions.count, n*n)
                XCTAssertEqual(board.givens, puzzle.givens)
                XCTAssertEqual(board.symbols, Array(1...n))
                XCTAssertNil(board.target); XCTAssertNil(board.dotLayout); XCTAssertNil(board.inequalities)
                XCTAssertNil(board.rowClues); XCTAssertNil(board.columnClues)
                XCTAssertFalse(board.solved); XCTAssertTrue(board.conflicts.isEmpty)
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
                if seed != root {
                    let rejected = Wire.execute(request(band, root, .evaluate, entries: puzzle.startEntries))
                    XCTAssertEqual(rejected.error, .unavailable)
                }
                for cage in cages {
                    XCTAssertEqual(cage.operation, .add)
                    let c = cage.cells.count
                    XCTAssertTrue((c*(c+1)/2...c*(2*n-c+1)/2).contains(cage.target))
                    // Fill a real cage with distinct numbers but a wrong total.
                    // Prove cage arithmetic, not merely a duplicate-cell rule.
                    let editable = cage.cells.filter { puzzle.givens[$0] == nil }
                    let fixed = Set(cage.cells.compactMap { puzzle.givens[$0] })
                    guard !editable.isEmpty else { continue }
                    let available = Array((1...n).filter { !fixed.contains($0) })
                    for values in [Array(available.prefix(editable.count)),Array(available.suffix(editable.count))] {
                        guard values.count == editable.count, fixed.reduce(0,+)+values.reduce(0,+) != cage.target else { continue }
                        var entries = puzzle.startEntries
                        for (cell,value) in zip(editable,values) { entries[cell] = value }
                        let edited = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                        XCTAssertEqual(edited.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                        XCTAssertTrue(cage.cells.allSatisfy { edited.conflicts.contains($0) })
                        XCTAssertFalse(edited.solved); XCTAssertEqual(edited.cages,cages); XCTAssertEqual(edited.regions,regions)
                        sumWitnesses += 1
                        break
                    }
                    if sumWitnesses > 0 { break }
                }
                let blank = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
                var entries = puzzle.startEntries; entries[blank] = n+1
                XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                if let locked = puzzle.givens.firstIndex(where: { $0 != nil }) {
                    entries = puzzle.startEntries; entries[locked] = nil
                    XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                }
                let solved = try XCTUnwrap(response(request(band, seed, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
                XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
                XCTAssertEqual(solved.cages,cages); XCTAssertEqual(solved.regions,regions)
            }
        }
        XCTAssertGreaterThan(sumWitnesses,0,"must prove a real distinct-digit wrong cage sum")
    }

    func testAdmissionAndCallerGeometryFailClosed() throws {
        XCTAssertEqual(Wire.execute(request(.expert,1)).error,.unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,entries:Array(repeating:nil,count:81))).error,.invalidInput)
        let raw = Data(#"{"schemaVersion":2,"family":"sumCages","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","cages":[]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self,from:Wire.handle(raw)).error,.invalidRequest)
    }
}
