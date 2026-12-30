import XCTest
@testable import PuzzleMechanics

final class RelaySowingTests:XCTestCase{
    func testProceduralReachabilityAndIndependentCommonBands()throws{
        for band in RelaySowingPracticeGenerator.supportedDifficulties {
            var seen=Set<[Int]>()
            for seed in UInt64(1)...64 {
                let c=try XCTUnwrap(RelaySowing.generate(seed:seed,band:band))
                let p=try XCTUnwrap(RelaySowingPracticeGenerator.generate(difficulty:band,seed:seed))
                XCTAssertEqual(p,RelaySowingPracticeGenerator.replay(recipeVersion:p.recipeVersion,difficulty:band,seed:seed))
                var position=RelaySowing.Position(seeds:RelaySowing.initial,held:[0,0],side:0)
                for pit in c.history {
                    let step=try XCTUnwrap(RelaySowing.apply(position,pit:pit));position=step.after
                    XCTAssertTrue(position.valid)
                }
                XCTAssertEqual(position,c.position)
                XCTAssertEqual(position.seeds,p.pits)
                XCTAssertEqual(position.held,p.held)
                XCTAssertEqual(p.target,c.target)
                let proof=MoveDifficultyProof.assessRelaySowing(position,target:p.target)
                XCTAssertEqual(proof.band,band)
                XCTAssertEqual(MoveDifficultyProof.assessRelaySowing(position,target:p.target,operationLimit:0).status,.outsideProofBudget)
                let legal=try XCTUnwrap(RelaySowing.moves(position))
                var wins=0
                for step in legal {
                    if band == .beginner {
                        if step.gained>=p.target{wins+=1}
                    }else{
                        XCTAssertLessThan(step.gained,p.target)
                        let replies=try XCTUnwrap(RelaySowing.moves(step.after))
                        if !replies.isEmpty && replies.allSatisfy({r in
                            (RelaySowing.moves(r.after) ?? []).contains{step.gained+$0.gained>=p.target}
                        }){wins+=1}
                    }
                }
                XCTAssertEqual(wins,1)
                seen.insert(position.seeds)
            }
            XCTAssertEqual(seen.count,64)
        }
        XCTAssertNil(RelaySowingPracticeGenerator.generate(difficulty:.hard,seed:42))
        XCTAssertNil(RelaySowingPracticeGenerator.replay(recipeVersion:0,difficulty:.easy,seed:42))
    }
    func testSessionRefutesWrongOpeningAndConservesSeeds()throws{
        for band in RelaySowingPracticeGenerator.supportedDifficulties{
            let game=try XCTUnwrap(RelaySowingPracticeGenerator.generate(difficulty:band,seed:42))
            var winning=0
            let initial=RelaySowingPracticeSession(puzzle:game)
            for pit in initial.legalPits{
                var gameSession=initial
                XCTAssertNil(gameSession.play(pit:-1))
                XCTAssertEqual(gameSession.pits,initial.pits)
                let first=try XCTUnwrap(gameSession.play(pit:pit))
                XCTAssertEqual(first.player.pits.reduce(0,+)+first.player.held.reduce(0,+),84)
                if let response=first.response{XCTAssertEqual(response.pits.reduce(0,+)+response.held.reduce(0,+),84)}
                if gameSession.status == .won{winning+=1}
                else if gameSession.status == .playing {
                    var canWin=false
                    for p in gameSession.legalPits {
                        var follow=gameSession
                        _=follow.play(pit:p)
                        if follow.status == .won {
                            canWin=true
                            XCTAssertNil(follow.play(pit:p))
                        }
                    }
                    if canWin{winning+=1}
                }
            }
            XCTAssertEqual(winning,1)
            print("RELAY_SEED42 \(band) pits=\(game.pits) held=\(game.held) target=\(game.target)")
        }
    }
}
