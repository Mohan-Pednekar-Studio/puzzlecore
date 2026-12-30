import XCTest
@testable import PuzzleMechanics
final class LoopPracticeTests:XCTestCase {
    func testCommonBandsAndExactProceduralReplay() throws {
        for difficulty in LoopPracticeGenerator.supportedDifficulties {
            var seen=Set<[Int]>()
            for seed in UInt64(1)...32 {
                let proof:LoopTree.ProofClass = difficulty == .beginner ? .degree:.connectivity
                let internalPuzzle=try XCTUnwrap(LoopTree.generate(seed:seed,proof:proof))
                let p=try XCTUnwrap(LoopPracticeGenerator.generate(difficulty:difficulty,seed:seed))
                XCTAssertEqual(LogicalDifficultyCalibration.assessLoopTree(initial:internalPuzzle.initial,clues:internalPuzzle.clues),difficulty)
                XCTAssertNil(LogicalDifficultyCalibration.assessLoopTree(initial:internalPuzzle.initial,clues:internalPuzzle.clues,operationLimit:0))
                XCTAssertEqual(p,LoopPracticeGenerator.replay(recipeVersion:p.recipeVersion,difficulty:difficulty,seed:seed))
                XCTAssertFalse(p.isSolved(Array(repeating:nil,count:12)))
                XCTAssertNil(p.boundary(Array(repeating:nil,count:12)))
                let sol:[Bool?]=internalPuzzle.solution.map{$0==1}
                XCTAssertTrue(p.isSolved(sol))
                let vertices=try XCTUnwrap(p.boundary(sol))
                for i in vertices.indices {
                    let a=vertices[i],b=vertices[(i+1)%vertices.count]
                    XCTAssertEqual(abs(a.x-b.x)+abs(a.y-b.y),1)
                }
                for i in sol.indices {
                    var wrong=sol;wrong[i] = !(sol[i]!)
                    XCTAssertFalse(p.isSolved(wrong));XCTAssertNil(p.boundary(wrong))
                }
                seen.insert(internalPuzzle.initial+internalPuzzle.clues)
            }
            XCTAssertEqual(seen.count,32)
        }
        XCTAssertEqual(LoopPracticeGenerator.edges.count,12)
        XCTAssertEqual(LoopPracticeGenerator.gridSize,3)
        XCTAssertNil(LoopPracticeGenerator.generate(difficulty:.medium,seed:1))
        XCTAssertNil(LoopPracticeGenerator.replay(recipeVersion:0,difficulty:.beginner,seed:1))
        XCTAssertNil(LogicalDifficultyCalibration.assessLoopTree(initial:Array(repeating:-1,count:12),clues:Array(repeating:-1,count:9)))
    }
}
