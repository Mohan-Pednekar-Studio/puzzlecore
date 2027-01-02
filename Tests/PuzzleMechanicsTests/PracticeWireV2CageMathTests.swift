import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2CageMathTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil) -> Wire.Request {
        .init(family: .cageMath, operation: operation, recipeVersion: 2, difficulty: band, seed: String(seed), entries: entries)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let bytes = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        if let body = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion","family","recipeVersion","difficulty","seed","numeric"])
            XCTAssertEqual(Set(body.keys), ["size","symbols","givens","cages","conflicts","solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: bytes)
    }

    func testCalibratedVisibleCagesAndReplay() throws {
        XCTAssertEqual(Wire.Family.cageMath.supportedDifficulties,[.beginner,.easy,.medium,.hard])
        var seen = Set<Cage.Operation>()
        var sizes = Set<Int>()
        var arithmeticWitnesses = Set<Cage.Operation>()
        for band in [Difficulty.beginner,.easy] {
            let roots: [UInt64] = band == .beginner ? [1,3] : [1,25,42,597]
            let expectedSeeds: [UInt64] = band == .beginner ? [1,3] : [1,748012510176087423,42,597]
            let expectedSizes = band == .beginner ? [4,4] : [4,4,5,6]
            for (index,root) in roots.enumerated() {
                let start = Date()
                let generated = try response(request(band,root))
                let board = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let cages = try XCTUnwrap(board.cages)
                let p = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.cageMath,difficulty:band,seed:seed))
                let n = board.size
                XCTAssertEqual(seed,expectedSeeds[index]); XCTAssertEqual(n,expectedSizes[index])
                print("Cage Math witness",band,root,seed,n,Set(cages.map(\.operation)),Date().timeIntervalSince(start))
                seen.formUnion(cages.map(\.operation)); sizes.insert(n)
                XCTAssertEqual(board.cages,p.cages); XCTAssertEqual(board.givens,p.givens)
                XCTAssertTrue(SumCages.coversGrid(n:n,cages:cages))
                XCTAssertEqual(CageMath.countSolutions(n:n,grid:p.startEntries.map{$0 ?? 0},cages:cages),1)
                XCTAssertEqual(board.symbols,Array(1...n)); XCTAssertNil(board.regions)
                XCTAssertFalse(board.solved); XCTAssertTrue(board.conflicts.isEmpty)
                XCTAssertEqual(generated,try response(request(band,seed,.evaluate,entries:p.startEntries)))
                if root != seed { XCTAssertEqual(Wire.execute(request(band,root,.evaluate,entries:p.startEntries)).error,.unavailable) }
                let blank = try XCTUnwrap(p.givens.firstIndex(where:{$0 == nil}))
                var edit = p.startEntries; edit[blank] = n+1
                XCTAssertEqual(Wire.execute(request(band,seed,.evaluate,entries:edit)).error,.invalidInput)
                edit[blank] = 0
                XCTAssertEqual(Wire.execute(request(band,seed,.evaluate,entries:edit)).error,.invalidInput)
                // Isolate arithmetic errors: fill a single cage with a wrong
                // target but no repeated value in any row/column, respecting givens.
                for cage in cages where !arithmeticWitnesses.contains(cage.operation) {
                    let count=cage.cells.count
                    let combinations=(0..<count).reduce(1){ total,_ in total*n }
                    for code in 0..<combinations {
                        var q=code, wrong=p.startEntries
                        for cell in cage.cells {
                            wrong[cell]=q%n+1; q/=n
                        }
                        guard zip(p.givens,wrong).allSatisfy({$0 == nil || $0 == $1}),
                              LatinCSP.repeats(n:n,wrong).isEmpty,
                              !Regions.makesTarget(cage.cells.compactMap{wrong[$0]},cage) else { continue }
                        let evaluated = try XCTUnwrap(response(request(band,seed,.evaluate,entries:wrong)).numeric)
                        XCTAssertEqual(evaluated.conflicts,Rules.conflicts(in:p,entries:wrong).sorted())
                        XCTAssertTrue(cage.cells.allSatisfy{evaluated.conflicts.contains($0)})
                        XCTAssertFalse(evaluated.solved); XCTAssertEqual(evaluated.cages,cages)
                        arithmeticWitnesses.insert(cage.operation)
                        break
                    }
                }
                let done = try XCTUnwrap(response(request(band,seed,.evaluate,entries:p.solution.map(Optional.some))).numeric)
                XCTAssertTrue(done.solved); XCTAssertTrue(done.conflicts.isEmpty)
            }
        }
        XCTAssertEqual(seen,[.add,.subtract,.multiply,.divide])
        XCTAssertTrue(sizes == [4,5,6])
        XCTAssertEqual(arithmeticWitnesses,[.add,.subtract,.multiply,.divide])
        print("Cage Math isolated arithmetic witnesses",arithmeticWitnesses)
    }

    func testSolarAcceptedGeometryAcrossAllLegacySourceTiers() throws {
        let witnesses: [(root: UInt64, seed: UInt64, size: Int)] = [
            (3,770891538066463109,6), (9,9,5), (10,10,7), (15,15,7), (26,26,7)
        ]
        for witness in witnesses {
            let direct = try XCTUnwrap(CalibratedPuzzleGenerator.generate(
                kind:.cageMath,difficulty:.easy,seed:witness.root))
            XCTAssertEqual(direct.seed,witness.seed)
            XCTAssertEqual(direct.size,witness.size)
            XCTAssertEqual(direct.cages?.map { $0.cells.count }.max(),4)
            let generated = try response(request(.easy,witness.root))
            let visible = try XCTUnwrap(generated.numeric)
            XCTAssertEqual(generated.seed,String(witness.seed))
            XCTAssertEqual(visible.size,direct.size)
            XCTAssertEqual(visible.symbols,Array(1...direct.size))
            XCTAssertEqual(visible.cages,direct.cages)
            XCTAssertEqual(visible.givens,direct.givens)
            XCTAssertFalse(visible.solved)
            XCTAssertTrue(visible.conflicts.isEmpty)
            let replay = request(.easy,witness.seed,.evaluate,entries:direct.startEntries)
            XCTAssertEqual(generated,try response(replay))
            XCTAssertEqual(Wire.handle(try JSONEncoder().encode(request(.easy,witness.root))),
                           Wire.handle(try JSONEncoder().encode(replay)))
            if witness.root != witness.seed {
                XCTAssertEqual(Wire.execute(request(.easy,witness.root,.evaluate,entries:direct.startEntries)).error,.unavailable)
            }
            let blank = try XCTUnwrap(direct.givens.firstIndex(where:{$0 == nil}))
            var wrong = direct.startEntries
            wrong[blank] = direct.solution[blank] == 1 ? 2 : 1
            let evaluated = try XCTUnwrap(response(request(.easy,witness.seed,.evaluate,entries:wrong)).numeric)
            XCTAssertEqual(evaluated.conflicts,Rules.conflicts(in:direct,entries:wrong).sorted())
            XCTAssertFalse(evaluated.solved)
            wrong[blank] = direct.size+1
            XCTAssertEqual(Wire.execute(request(.easy,witness.seed,.evaluate,entries:wrong)).error,.invalidInput)
            let otherSize = witness.size == 7 ? 6 : 7
            XCTAssertEqual(Wire.execute(request(.easy,witness.seed,.evaluate,
                entries:Array(repeating:nil,count:otherSize*otherSize))).error,.invalidInput)
            let done = try XCTUnwrap(response(request(.easy,witness.seed,.evaluate,
                entries:direct.solution.map(Optional.some))).numeric)
            XCTAssertTrue(done.solved); XCTAssertTrue(done.conflicts.isEmpty)
        }
        XCTAssertEqual(Wire.execute(request(.easy,10,.evaluate,
            entries:Array(repeating:nil,count:64))).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.easy,10,.evaluate,
            entries:Array(repeating:nil,count:48))).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,
            entries:Array(repeating:nil,count:49))).error,.invalidInput)
    }

    func testUnsupportedAndCallerGeometryRejected() throws {
        XCTAssertEqual(Wire.execute(request(.expert,1)).error,.unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,entries:Array(repeating:nil,count:25))).error,.invalidInput)
        let raw=Data(#"{"schemaVersion":2,"family":"cageMath","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","cages":[]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self,from:Wire.handle(raw)).error,.invalidRequest)
    }
}
