import XCTest
@testable import PuzzleMechanics

final class LoopTreeTests: XCTestCase {
    func testAllTreesHaveOneActualClosedBoundary() throws {
        XCTAssertEqual(LoopTree.edges.count,12)
        XCTAssertEqual(LoopTree.trees.count,192)
        XCTAssertEqual(Set(LoopTree.trees).count,192)
        for tree in LoopTree.trees {
            XCTAssertTrue(LoopTree.valid(tree))
            XCTAssertEqual(tree.filter{$0==1}.count,8)
            let path=try XCTUnwrap(LoopTree.boundary(tree))
            XCTAssertEqual(Set(path).count,path.count)
            XCTAssertFalse(path.isEmpty)
            for i in path.indices {
                let a=path[i],b=path[(i+1)%path.count]
                XCTAssertEqual(abs(a.x-b.x)+abs(a.y-b.y),1)
            }
        }
        XCTAssertNil(LoopTree.boundary(Array(repeating:1,count:12)))
        XCTAssertNil(LoopTree.boundary(Array(repeating:0,count:12)))
    }
    func testTwoDistinctUniqueDeductionProofsAndReplay() throws {
        for proof in [LoopTree.ProofClass.degree,.connectivity] {
            var seen=Set<[Int]>()
            for seed in UInt64(1)...64 {
                let p=try XCTUnwrap(LoopTree.generate(seed:seed,proof:proof))
                XCTAssertEqual(p,LoopTree.generate(seed:seed,proof:proof))
                XCTAssertEqual(LoopTree.compatible(p.initial,clues:p.clues),[p.solution])
                XCTAssertTrue(LoopTree.valid(p.solution))
                XCTAssertEqual(LoopTree.classify(p.initial,clues:p.clues),proof)
                XCTAssertEqual(LoopTree.solve(p.initial,clues:p.clues,combined:true),p.solution)
                if proof == .connectivity {
                    XCTAssertNotEqual(LoopTree.solve(p.initial,clues:p.clues,combined:false),p.solution)
                } else {
                    XCTAssertEqual(LoopTree.solve(p.initial,clues:p.clues,combined:false),p.solution)
                }
                seen.insert(p.initial+p.clues)
            }
            XCTAssertEqual(seen.count,64)
        }
    }
    func testAmbiguousAndMalformedCannotQualify() {
        XCTAssertNil(LoopTree.classify(Array(repeating:-1,count:12),clues:Array(repeating:-1,count:9)))
        XCTAssertNil(LoopTree.classify([2],clues:[5]))
        XCTAssertNil(LoopTree.solve(Array(repeating:7,count:12),clues:Array(repeating:-1,count:9),combined:true))
        XCTAssertNil(LoopTree.generate(seed:1,proof:.degree,attemptLimit:0))
    }
}
