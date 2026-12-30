import XCTest
@testable import PuzzleMechanics

final class HuntGraphTests: XCTestCase {
    func testGraphHasOnlyCollinearLegalJumps() {
        XCTAssertEqual(HuntGraph.adjacent.count,23)
        XCTAssertEqual(HuntGraph.adjacent.map(\.count).reduce(0,+)/2,38)
        XCTAssertEqual(HuntGraph.jumps.map(\.count).reduce(0,+),56)
        for source in 0..<23 {
            for neighbor in HuntGraph.adjacent[source] {
                XCTAssertTrue(HuntGraph.adjacent[neighbor].contains(source))
            }
            for jump in HuntGraph.jumps[source] {
                XCTAssertTrue(HuntGraph.lines.contains{line in
                    zip(line,zip(line.dropFirst(),line.dropFirst(2))).contains{(a,bc) in
                        (a==source && bc.0==jump.over && bc.1==jump.to) ||
                        (bc.1==source && bc.0==jump.over && a==jump.to)
                    }
                })
            }
        }
        XCTAssertTrue(HuntGraph.adjacent[0].contains(2))
        XCTAssertTrue(HuntGraph.adjacent[2].contains(1))
        XCTAssertFalse(HuntGraph.jumps[0].contains(.init(over:2,to:1)))
    }

    func testInitialPlacementAndInvalidMoves() throws {
        let initState=HuntGraph.initial
        XCTAssertTrue(initState.valid)
        XCTAssertEqual(HuntGraph.moves(initState).count,20)
        XCTAssertTrue(HuntGraph.moves(initState).allSatisfy{$0.from==nil && $0.over==nil})
        XCTAssertNil(HuntGraph.apply(initState,.init(from:nil,to:0,over:nil)))
        XCTAssertNil(HuntGraph.apply(initState,.init(from:nil,to:-1,over:nil)))
        XCTAssertNil(HuntGraph.apply(initState,.init(from:0,to:2,over:nil)))
        let first=try XCTUnwrap(HuntGraph.moves(initState).first)
        let next=try XCTUnwrap(HuntGraph.apply(initState,first))
        XCTAssertEqual(next.reserve,14)
        XCTAssertEqual(next.herd.nonzeroBitCount,1)
        XCTAssertEqual(next.turn,.hunter)
        XCTAssertFalse(HuntGraph.Position(hunters:0,herd:0,reserve:15,captures:0,turn:.herd).valid)
        XCTAssertNil(HuntGraph.generate(seed:1,category:.immediate,attemptLimit:0))
        XCTAssertNil(HuntGraph.generate(seed:1,category:.immediate,attemptLimit:129))
    }

    func testSeededReachabilityAndIndependentTacticalProofs() throws {
        for cls in [HuntGraph.ProofClass.immediate,.forcedTwoTurns] {
            var seen=Set<HuntGraph.Position>()
            for seed in UInt64(1)...32 {
                let p=try XCTUnwrap(HuntGraph.generate(seed:seed,category:cls))
                XCTAssertEqual(p,HuntGraph.generate(seed:seed,category:cls))
                var current=HuntGraph.initial
                for m in p.path { current=try XCTUnwrap(HuntGraph.apply(current,m)) }
                XCTAssertEqual(current,p.position)
                XCTAssertEqual(current.reserve,0)
                XCTAssertEqual(current.captures,4)
                XCTAssertEqual(current.turn,.hunter)
                XCTAssertEqual(HuntGraph.classify(current),p.proof)
                let legal=HuntGraph.moves(current)
                let immediate=legal.filter { move in
                    HuntGraph.apply(current,move).flatMap(HuntGraph.outcome) == .hunterWins
                }
                if cls == .immediate {
                    XCTAssertEqual(immediate,[p.proof.first])
                } else {
                    XCTAssertTrue(immediate.isEmpty)
                    let forced=legal.filter{move in
                        guard let a=HuntGraph.apply(current,move),HuntGraph.outcome(a)==nil else{return false}
                        let replies=HuntGraph.moves(a)
                        return !replies.isEmpty && replies.allSatisfy{reply in
                            guard let b=HuntGraph.apply(a,reply),HuntGraph.outcome(b)==nil else{return false}
                            return HuntGraph.moves(b).contains{next in
                                HuntGraph.apply(b,next).flatMap(HuntGraph.outcome) == .hunterWins
                            }
                        }
                    }
                    XCTAssertEqual(forced,[p.proof.first])
                }
                seen.insert(current)
            }
            XCTAssertEqual(seen.count,32)
        }
    }
}
