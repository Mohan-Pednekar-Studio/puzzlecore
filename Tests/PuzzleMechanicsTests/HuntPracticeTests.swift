import XCTest
@testable import PuzzleMechanics

final class HuntPracticeTests: XCTestCase {
    func testSharedPlanningProofAndVersionedReplay() throws {
        for difficulty in HuntPracticeGenerator.supportedDifficulties {
            let cls:HuntGraph.ProofClass=difficulty == .beginner ? .immediate:.forcedTwoTurns
            for seed in UInt64(1)...32 {
                let gen=try XCTUnwrap(HuntGraph.generate(seed:seed,category:cls))
                let common=MoveDifficultyProof.assessHuntGraph(gen.position)
                XCTAssertEqual(common.status,.measured)
                XCTAssertEqual(common.band,difficulty)
                XCTAssertEqual(common.decisions,difficulty == .beginner ? 0:1)
                XCTAssertEqual(MoveDifficultyProof.assessHuntGraph(gen.position,operationLimit:0).status,.outsideProofBudget)
                let p=try XCTUnwrap(HuntPracticeGenerator.generate(difficulty:difficulty,seed:seed))
                XCTAssertEqual(p,HuntPracticeGenerator.replay(recipeVersion:p.recipeVersion,difficulty:difficulty,seed:seed))
                XCTAssertEqual(p.board.captures,4)
                XCTAssertEqual(p.board.hunters.count,3)
                XCTAssertEqual(p.board.herd.count,11)
            }
        }
        XCTAssertEqual(HuntPracticeGenerator.links.count,38)
        XCTAssertEqual(HuntPracticeGenerator.nodeCount,23)
        XCTAssertNil(HuntPracticeGenerator.generate(difficulty:.medium,seed:1))
        XCTAssertNil(HuntPracticeGenerator.replay(recipeVersion:0,difficulty:.beginner,seed:1))
    }

    func testLegalPlayerInputAndAdversaryCannotGrantWrongMoveWin() throws {
        for difficulty in HuntPracticeGenerator.supportedDifficulties {
            let cls:HuntGraph.ProofClass=difficulty == .beginner ? .immediate:.forcedTwoTurns
            let candidate=try XCTUnwrap(HuntGraph.generate(seed:42,category:cls))
            let puzzle=try XCTUnwrap(HuntPracticeGenerator.generate(difficulty:difficulty,seed:42))
            var session=HuntPracticeSession(puzzle:puzzle)
            let prior=session.board
            XCTAssertNil(session.play(from:-1,to:42))
            XCTAssertEqual(session.board,prior)
            let first=candidate.proof.first
            let t=try XCTUnwrap(session.play(from:try XCTUnwrap(first.from),to:first.to))
            if difficulty == .beginner {
                XCTAssertEqual(t.status,.won)
                XCTAssertNil(t.response)
            } else {
                XCTAssertEqual(t.status,.playing)
                XCTAssertNotNil(t.response)
                let capture=try XCTUnwrap(session.legalMoves.first{$0.captured != nil})
                XCTAssertEqual(session.play(from:try XCTUnwrap(capture.from),to:capture.to)?.status,.won)
            }
            XCTAssertEqual(session.board.captures,5)
            XCTAssertTrue(session.legalMoves.isEmpty)
            XCTAssertNil(session.play(from:0,to:1))
            // Every wrong legal opening is either conclusively lost or met
            // by a refutation leaving no immediate capture on the last turn.
            for wrong in HuntGraph.moves(candidate.position) where wrong != first {
                var wrongPlay=HuntPracticeSession(puzzle:puzzle)
                let response=try XCTUnwrap(wrongPlay.play(from:try XCTUnwrap(wrong.from),to:wrong.to))
                XCTAssertNotEqual(response.status,.won)
                if response.status == .playing { XCTAssertFalse(wrongPlay.legalMoves.contains{$0.captured != nil}) }
            }
        }
    }
}
