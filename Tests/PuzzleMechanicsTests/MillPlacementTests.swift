import XCTest
@testable import PuzzleMechanics
final class MillPlacementTests:XCTestCase {
    func testQualifiedBoardsReachabilityAndIndependentMinimax()throws{
        XCTAssertEqual(MillPlacement.lines.count,16)
        for level in [Difficulty.beginner,.easy] {
            var unique=Set<UInt64>()
            for seed in UInt64(1)...64 {
                let c=try XCTUnwrap(MillPlacement.generate(seed:seed,band:level), "seed \(seed) \(level)")
                var replay=MillPlacement.Position(player:0,defender:0)
                for (turn,point) in c.history.enumerated(){
                    XCTAssertTrue(replay.vacant.contains(point))
                    if turn%2==0 {
                        replay.player |= 1<<point
                        XCTAssertFalse(MillPlacement.forms(replay.player,at:point))
                    }else{
                        replay.defender |= 1<<point
                        XCTAssertFalse(MillPlacement.forms(replay.defender,at:point))
                    }
                }
                XCTAssertEqual(replay,c.position)
                XCTAssertEqual(MillPlacement.generate(seed:seed,band:level)?.position,c.position)
                XCTAssertEqual(MillPlacement.proof(replay).band,level)
                XCTAssertEqual(MillPlacement.proof(replay,limit:0).status,.outsideProofBudget)
                var successful=0
                for p in replay.vacant{
                    let after=MillPlacement.Position(player:replay.player | (1<<p),defender:replay.defender)
                    let direct=MillPlacement.forms(after.player,at:p)
                    if level == .beginner{if direct{successful+=1}}
                    else{
                        XCTAssertFalse(direct)
                        let replies=MillPlacement.responses(after)
                        XCTAssertFalse(replies.isEmpty)
                        if replies.allSatisfy({r in
                            r.after.vacant.contains { MillPlacement.forms(r.after.player | (1<<$0),at:$0) }
                        }) {successful+=1}
                    }
                }
                XCTAssertEqual(successful,1)
                unique.insert(UInt64(replay.player)<<24 | UInt64(replay.defender))
                if seed==42{print("MILL_SEED42 \(level) player=\(MillPlacement.points(replay.player)) defender=\(MillPlacement.points(replay.defender))")}
            }
            XCTAssertEqual(unique.count,64)
        }
    }

    func testPublicReplayAndWorstResponse()throws{
        for level in MillPlacementGenerator.supportedDifficulties {
            let p=try XCTUnwrap(MillPlacementGenerator.generate(difficulty:level,seed:42))
            XCTAssertEqual(p,MillPlacementGenerator.replay(recipeVersion:p.recipeVersion,difficulty:level,seed:p.seed))
            XCTAssertNil(MillPlacementGenerator.replay(recipeVersion:0,difficulty:level,seed:p.seed))
            let initial=MillPlacementSession(puzzle:p)
            var successful=0
            for point in initial.legal{
                var s=initial
                XCTAssertNil(s.play(point:-1))
                XCTAssertEqual(s.player,initial.player)
                let t=try XCTUnwrap(s.play(point:point))
                if t.status == .won{
                    successful+=1
                    XCTAssertEqual(s.completedLine?.count,3)
                    XCTAssertNil(s.play(point:point))
                }else if t.status == .playing {
                    XCTAssertNotNil(t.defenderPlacement)
                    if let removed=t.removed{
                        XCTAssertFalse(s.player.contains(removed))
                    }
                    var canWin=false
                    for next in s.legal {
                        var follow=s;let end=try XCTUnwrap(follow.play(point:next))
                        XCTAssertNotEqual(end.status,.playing)
                        XCTAssertNil(follow.play(point:next))
                        if end.status == .won{canWin=true;XCTAssertEqual(follow.completedLine?.count,3)}
                    }
                    if canWin{successful+=1}
                }else{XCTAssertNil(s.play(point:point))}
            }
            XCTAssertEqual(successful,1)
        }
        XCTAssertNil(MillPlacementGenerator.generate(difficulty:.medium,seed:42))
    }
}
