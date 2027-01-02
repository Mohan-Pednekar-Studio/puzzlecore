import Foundation
import XCTest
@testable import PuzzleMechanics

final class BridgeNetworkTests: XCTestCase {
    private func graph(_ puzzle: BridgeNetworkPuzzle) throws -> BridgeNetwork.Graph { try XCTUnwrap(puzzle.graph) }

    func testSeededBandsUseDistinctActualReasoningAndReplay() throws {
        var sizes: [Difficulty: Set<Int>] = [:]
        for band in BridgeNetwork.supportedDifficulties {
            for seed in (0..<32).map(UInt64.init) + [42, UInt64.max] {
                let puzzle = try XCTUnwrap(BridgeNetwork.generate(difficulty: band, seed: seed), "\(band) \(seed)")
                XCTAssertEqual(puzzle, BridgeNetwork.replay(recipeVersion: 1, difficulty: band, seed: seed))
                XCTAssertEqual(puzzle.seed, seed)
                XCTAssertEqual(puzzle.recipeVersion, 1)
                XCTAssertEqual(puzzle.difficulty, band)
                let topology = try graph(puzzle), clues = puzzle.islands.map(\.clue)
                sizes[band, default: []].insert(puzzle.islands.count)
                let proof = BridgeNetwork.exact(topology, clues: clues)
                XCTAssertFalse(proof.exhausted)
                XCTAssertEqual(proof.matches.count, 1)
                let answer = try XCTUnwrap(proof.matches.first)
                XCTAssertTrue(puzzle.isSolved(answer))
                XCTAssertEqual(BridgeNetwork.qualification(topology, clues: clues), band)
                guard case let .fixedPoint(local) = BridgeNetwork.deduce(topology, clues: clues, cuts: false) else {
                    return XCTFail("Expected actual local fixed point")
                }
                if band == .beginner {
                    XCTAssertTrue(local.allSatisfy { $0.lo == $0.hi })
                    XCTAssertEqual(local.map(\.lo), answer)
                } else {
                    XCTAssertTrue(local.contains { $0.lo < $0.hi }, "Easy must genuinely need extra reasoning")
                    guard case let .fixedPoint(combined) = BridgeNetwork.deduce(topology, clues: clues, cuts: true) else {
                        return XCTFail("Expected actual connectivity fixed point")
                    }
                    XCTAssertTrue(combined.allSatisfy { $0.lo == $0.hi })
                    XCTAssertEqual(combined.map(\.lo), answer)
                }
            }
        }
        XCTAssertEqual(sizes[.beginner], Set([8, 9, 10]))
        XCTAssertEqual(sizes[.easy], Set([8, 9, 10]))
        for unsupported in [Difficulty.medium, .hard, .expert] {
            XCTAssertNil(BridgeNetwork.generate(difficulty: unsupported, seed: 42))
        }
        XCTAssertNil(BridgeNetwork.replay(recipeVersion: 2, difficulty: .beginner, seed: 42))
    }

    func testPinnedPublicClueGeometryAndActualCompletion() throws {
        let beginner = try XCTUnwrap(BridgeNetwork.generate(difficulty: .beginner, seed: 42))
        let easy = try XCTUnwrap(BridgeNetwork.generate(difficulty: .easy, seed: 42))
        func fingerprint(_ puzzle: BridgeNetworkPuzzle) -> [String] {
            puzzle.islands.map { "\($0.row),\($0.column):\($0.clue)" }
        }
        XCTAssertEqual(fingerprint(beginner), ["0,2:2","0,3:1","2,1:2","2,2:5","3,2:4","3,3:2","3,4:1","4,2:1"])
        XCTAssertEqual(fingerprint(easy), ["0,1:2","0,2:3","1,2:3","2,0:2","2,2:4","2,3:2","2,4:2","3,0:2","3,2:1","4,4:1"])
        XCTAssertEqual(beginner.edges.map { [$0.from,$0.to] }, [[0,1],[2,3],[4,5],[5,6],[0,3],[1,5],[3,4],[4,7]])
        XCTAssertEqual(easy.edges.map { [$0.from,$0.to] }, [[0,1],[3,4],[4,5],[5,6],[7,8],[1,2],[2,4],[3,7],[4,8],[6,9]])
        XCTAssertEqual(beginner.edges.map(\.id), Array(0..<8))
        XCTAssertEqual(easy.edges.map(\.id), Array(0..<10))
        // Actual independently unique answers used only as test witnesses.
        // Public puzzle/presentation contain no reference answer.
        for (puzzle, answer) in [(beginner, [1,2,1,1,1,0,2,1]), (easy, [2,1,1,1,1,1,2,1,0,1])] {
            XCTAssertEqual(BridgeNetwork.exact(try graph(puzzle), clues: puzzle.islands.map(\.clue)).matches, [answer])
            var session = BridgeNetworkSession(puzzle: puzzle)
            let initial = BridgeNetworkPresentation(session: session)
            XCTAssertFalse(initial.solved)
            XCTAssertFalse(initial.canUndo)
            XCTAssertTrue(initial.islandConflicts.isEmpty)
            XCTAssertEqual(initial.legalCounts, Array(repeating: [1,2], count: puzzle.edges.count))
            for edge in answer.indices where answer[edge] > 0 {
                XCTAssertTrue(session.apply(.init(edge: edge, count: answer[edge])))
            }
            XCTAssertTrue(session.isSolved)
            let terminal = BridgeNetworkPresentation(session: session)
            XCTAssertTrue(terminal.solved)
            XCTAssertTrue(terminal.canUndo)
            XCTAssertTrue(terminal.legalCounts.allSatisfy(\.isEmpty))
            XCTAssertTrue(terminal.islandConflicts.isEmpty)
            XCTAssertEqual(terminal.edges, initial.edges)
            let persisted = try JSONEncoder().encode(session.record)
            let restored = try XCTUnwrap(BridgeNetworkSession.restore(JSONDecoder().decode(BridgeNetworkRecord.self, from: persisted)))
            XCTAssertEqual(terminal, BridgeNetworkPresentation(session: restored))
            let before = session.record
            XCTAssertFalse(session.apply(.init(edge: 0, count: 0)))
            XCTAssertEqual(session.record, before)
            XCTAssertTrue(session.undo())
            XCTAssertFalse(session.isSolved)
            session.restart()
            XCTAssertEqual(BridgeNetworkPresentation(session: session), initial)
            XCTAssertTrue(session.record.inputs.isEmpty)
            XCTAssertFalse(session.undo())
            let json = String(decoding: try JSONEncoder().encode(initial), as: UTF8.self)
            for forbidden in ["solution", "answer", "reward", "account", "occurrence"] { XCTAssertFalse(json.contains(forbidden)) }
        }
    }

    func testIndependentExactSearchConnectivityAndGenuineAmbiguity() throws {
        // Four islands at rectangle corners: degree two admits an all-single
        // connected loop; the two doubled opposite-edge assignments satisfy
        // every clue but are disconnected. Cycles are legal in Bridge Network.
        let graph = try XCTUnwrap(BridgeNetwork.Graph(positions: [0,2,10,12]))
        XCTAssertEqual(graph.edges.map { [$0.from,$0.to] }, [[0,1],[2,3],[0,2],[1,3]])
        let disconnected = [2,2,0,0]
        XCTAssertEqual(graph.degrees(disconnected), [2,2,2,2])
        XCTAssertFalse(graph.complete(disconnected, clues: [2,2,2,2]))
        XCTAssertTrue(graph.complete([1,1,1,1], clues: [2,2,2,2]))
        XCTAssertEqual(BridgeNetwork.exact(graph, clues: [2,2,2,2]), .init(matches: [[1,1,1,1]], exhausted: false))
        XCTAssertEqual(BridgeNetwork.qualification(graph, clues: [2,2,2,2]), .easy)
        guard case let .fixedPoint(local) = BridgeNetwork.deduce(graph, clues: [2,2,2,2], cuts: false) else {
            return XCTFail("Expected unresolved local bounds")
        }
        XCTAssertTrue(local.contains { $0.lo < $0.hi })
        let ambiguous = BridgeNetwork.exact(graph, clues: [3,3,3,3])
        XCTAssertFalse(ambiguous.exhausted)
        XCTAssertEqual(ambiguous.matches.count, 2)
        XCTAssertNotEqual(ambiguous.matches[0], ambiguous.matches[1])
        XCTAssertTrue(ambiguous.matches.allSatisfy { graph.complete($0, clues: [3,3,3,3]) })
        XCTAssertNil(BridgeNetwork.qualification(graph, clues: [3,3,3,3]))
        XCTAssertEqual(BridgeNetwork.exact(graph, clues: [1,1,1,1]).matches, [])
        XCTAssertNil(BridgeNetwork.qualification(graph, clues: [1,1,1,1]))
        XCTAssertTrue(BridgeNetwork.exact(graph, clues: [2,2,2,2], nodeLimit: 1).exhausted)
        XCTAssertEqual(BridgeNetwork.deduce(graph, clues: [2,2,2,2], cuts: true, operationLimit: 1), .exhausted)
        XCTAssertFalse(graph.complete([1,1,1], clues: [2,2,2,2]))
        XCTAssertFalse(graph.complete([1,1,1,3], clues: [2,2,2,2]))
        XCTAssertNil(BridgeNetwork.Graph(positions: [0,0]))
        XCTAssertNil(BridgeNetwork.Graph(positions: [0,25]))
        XCTAssertNil(BridgeNetwork.Graph(positions: [2,0]))
    }

    func testCrossingNearestNeighbourAndInputRejection() throws {
        let cross = try XCTUnwrap(BridgeNetwork.Graph(positions: [2,10,14,22]))
        XCTAssertEqual(cross.edges.map { [$0.from,$0.to] }, [[1,2],[0,3]])
        XCTAssertEqual(cross.crossings, [[1],[0]])
        XCTAssertFalse(cross.noCrossing([1,1]))
        XCTAssertFalse(cross.connected([true,true]), "A geometric crossing is not an island")
        let line = try XCTUnwrap(BridgeNetwork.Graph(positions: [0,2,4,10]))
        XCTAssertEqual(line.edges.map { [$0.from,$0.to] }, [[0,1],[1,2],[0,3]])
        XCTAssertFalse(line.edges.contains { $0.from == 0 && $0.to == 2 }, "Bridges cannot skip an intervening island")

        let candidates = (0..<32).compactMap { BridgeNetwork.generate(difficulty: .easy, seed: UInt64($0)) }
        let puzzle = try XCTUnwrap(candidates.first { $0.graph?.crossings.contains(where: { !$0.isEmpty }) == true })
        let topology = try graph(puzzle)
        let edge = try XCTUnwrap(topology.crossings.indices.first { !topology.crossings[$0].isEmpty })
        let crossing = try XCTUnwrap(topology.crossings[edge].first)
        var session = BridgeNetworkSession(puzzle: puzzle)
        XCTAssertFalse(session.apply(.init(edge: -1, count: 1)))
        XCTAssertFalse(session.apply(.init(edge: topology.edges.count, count: 1)))
        XCTAssertFalse(session.apply(.init(edge: edge, count: -1)))
        XCTAssertFalse(session.apply(.init(edge: edge, count: 3)))
        XCTAssertTrue(session.apply(.init(edge: edge, count: 1)))
        let before = session.record
        XCTAssertFalse(session.apply(.init(edge: edge, count: 1)))
        XCTAssertFalse(session.apply(.init(edge: crossing, count: 1)))
        XCTAssertFalse(session.apply(.init(edge: crossing, count: 2)))
        XCTAssertEqual(session.record, before)
        XCTAssertTrue(BridgeNetworkPresentation(session: session).legalCounts[crossing].isEmpty)
        XCTAssertTrue(session.apply(.init(edge: edge, count: 0)))
        XCTAssertTrue(session.apply(.init(edge: crossing, count: 2)))
        XCTAssertTrue(session.undo())
        XCTAssertTrue(session.undo())
        XCTAssertEqual(session.record, before)
        let invalidReplay = BridgeNetworkRecord(recipeVersion: 1, difficulty: .easy, seed: puzzle.seed,
            inputs: [.init(edge: edge, count: 1), .init(edge: crossing, count: 1)])
        XCTAssertNil(BridgeNetworkSession.restore(invalidReplay))
        let noOp = BridgeNetworkRecord(recipeVersion: 1, difficulty: .easy, seed: puzzle.seed,
            inputs: [.init(edge: edge, count: 1), .init(edge: edge, count: 1)])
        XCTAssertNil(BridgeNetworkSession.restore(noOp))

        let anchored = try XCTUnwrap(BridgeNetwork.generate(difficulty: .beginner, seed: 42))
        var conflict = BridgeNetworkSession(puzzle: anchored)
        XCTAssertTrue(conflict.apply(.init(edge: 0, count: 2)))
        XCTAssertTrue(BridgeNetworkPresentation(session: conflict).islandConflicts.contains(1))
        XCTAssertFalse(conflict.isSolved)
        XCTAssertTrue(conflict.undo())
        XCTAssertTrue(BridgeNetworkPresentation(session: conflict).islandConflicts.isEmpty)
    }

    func testBoundedFullHistoryAndCanonicalReplay() throws {
        let puzzle = try XCTUnwrap(BridgeNetwork.generate(difficulty: .beginner, seed: 42))
        var session = BridgeNetworkSession(puzzle: puzzle)
        for i in 0..<BridgeNetwork.maximumHistoryActions {
            XCTAssertTrue(session.apply(.init(edge: 0, count: i % 2 == 0 ? 1 : 0)))
        }
        XCTAssertFalse(session.apply(.init(edge: 0, count: 1)))
        let full = session.record
        XCTAssertTrue(BridgeNetworkPresentation(session: session).legalCounts.allSatisfy(\.isEmpty))
        let restored = try XCTUnwrap(BridgeNetworkSession.restore(full))
        XCTAssertEqual(restored.record, full)
        XCTAssertEqual(restored.counts, session.counts)
        XCTAssertTrue(session.undo())
        XCTAssertEqual(session.inputs.count, BridgeNetwork.maximumHistoryActions - 1)
        XCTAssertTrue(session.apply(.init(edge: 0, count: 0)))
        XCTAssertEqual(session.record, full)
        XCTAssertNil(BridgeNetworkSession.restore(.init(recipeVersion: 1, difficulty: .beginner, seed: 42, inputs: full.inputs + [.init(edge: 0, count: 1)])))
    }
}
