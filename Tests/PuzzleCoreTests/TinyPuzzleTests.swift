@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class TinyPuzzleTests: XCTestCase {
    func testValidatedDeterministicTinyBoardsAndPlayableSolution() throws {
        for type in TinyPuzzle.canonicalCases {
            for seed in UInt64(1)...128 {
                let puzzle = type.generate(seed: seed)
                XCTAssertEqual(puzzle, type.generate(seed: seed))
                XCTAssertEqual(puzzle.size, type.size)
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
                let empty = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
                XCTAssertGreaterThan(empty.count, 0)
                var session = GameSession(puzzle: puzzle)
                let given = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 != nil }))
                XCTAssertFalse(type.tap(given, session: &session))
                XCTAssertFalse(type.tap(-1, session: &session))
                let first = try XCTUnwrap(empty.first)
                XCTAssertTrue(type.tap(first, session: &session))
                XCTAssertEqual(session.entries[first], 1)
                XCTAssertEqual(session.undo(), first)
                XCTAssertNil(session.entries[first])
                for cell in empty where type != .queens || puzzle.solution[cell] == 1 {
                    for _ in 0..<type.symbols.count where session.entries[cell] != puzzle.solution[cell] {
                        XCTAssertTrue(type.tap(cell, session: &session))
                    }
                }
                XCTAssertTrue(session.completed)
                let data = try JSONEncoder().encode(session)
                XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: data), session)
            }
        }
    }

    func testWatchOnlyTypesUseCheckedBoardsAndCountProgress() throws {
        XCTAssertEqual(TinyPuzzle.canonicalCases.map(\.size), [3, 4, 3, 5])
        XCTAssertEqual(TinyPuzzle.allCases.count, 23)
        XCTAssertEqual(Set(TinyPuzzle.allCases.map(\.kind)), Set(PuzzleKind.releasedKindsV1))
        XCTAssertFalse(TinyPuzzle.allCases.contains { $0.kind == .slidingTiles })
        for type in TinyPuzzle.allCases {
            XCTAssertNil(type.symbols[0], "\(type) starts from empty")
            XCTAssertEqual(type.symbols.count, Set(type.symbols.map { $0 ?? -1 }).count)
        }
        XCTAssertFalse(TinyPuzzle.queens.title.lowercased() == "queens", "never the bare word Queens")

        let magic = TinyPuzzle.magic.generate(seed: 7)
        XCTAssertEqual(magic.kind, .magicSquare)
        XCTAssertTrue(magic.givens.contains(nil))
        XCTAssertTrue(MagicSquare.isValidSolution(n: 3, magic.solution))

        let queens = TinyPuzzle.queens.generate(seed: 7)
        XCTAssertEqual(queens.kind, .queens)
        XCTAssertEqual(queens.solution.filter { $0 == 1 }.count, 5)
        var session = GameSession(puzzle: queens)
        let placed = queens.givens.filter { $0 == 1 }.count
        XCTAssertEqual(TinyPuzzle.queens.progress(session).done, placed)
        XCTAssertEqual(TinyPuzzle.queens.progress(session).total, 5)
        // A cross is a note, not a queen, so it doesn't count as progress.
        // A square outside the answer, so the queen placed there can never finish the board.
        let open = try XCTUnwrap(queens.givens.indices.first { queens.givens[$0] == nil && queens.solution[$0] == 0 })
        XCTAssertTrue(TinyPuzzle.queens.tap(open, session: &session))
        XCTAssertTrue(TinyPuzzle.queens.tap(open, session: &session))
        XCTAssertEqual(session.entries[open], 0)
        XCTAssertEqual(TinyPuzzle.queens.progress(session).done, placed)
    }

    func testNewWatchClueGridsAreActuallyPlayableAndRoundTrip() throws {
        let added = TinyPuzzle.allCases.filter { !TinyPuzzle.canonicalCases.contains($0) && !$0.kind.isMoveBased && $0 != .map && $0 != .maze && $0 != .knight && $0 != .shape }
        XCTAssertEqual(Set(added), [.futoshiki, .kropki, .skyscrapers, .nonogram, .lightUp, .loneNumbers, .cageMath, .jigsawSudoku, .sumCages, .sudoku])
        for type in added {
            for seed in UInt64(1)...128 {
                let puzzle = type.generate(seed: seed)
                XCTAssertEqual(puzzle, type.generate(seed: seed), "\(type) seed \(seed)")
                XCTAssertEqual(puzzle.kind, type.kind)
                XCTAssertEqual(puzzle.size, type.size)
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid, "\(type) seed \(seed)")
                var session = GameSession(puzzle: puzzle)
                let empty = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
                let first = try XCTUnwrap(empty.first)
                if let given = puzzle.givens.firstIndex(where: { $0 != nil }) {
                    XCTAssertFalse(type.tap(given, session: &session))
                }
                XCTAssertFalse(type.tap(-1, session: &session))
                XCTAssertTrue(type.tap(first, session: &session))
                XCTAssertEqual(session.entries[first], 1)
                XCTAssertEqual(session.undo(), first)
                XCTAssertNil(session.entries[first])
                for cell in empty where !session.completed {
                    for _ in 0..<type.symbols.count where !session.completed && session.entries[cell] != puzzle.solution[cell] {
                        XCTAssertTrue(type.tap(cell, session: &session))
                    }
                }
                XCTAssertTrue(session.completed, "\(type) seed \(seed)")
                XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
            }
        }
    }

    func testWatchCagesAndRegionsUseRealRulesWithoutChangingPhoneSizes() {
        XCTAssertEqual(CageMath.generate(difficulty: .easy, seed: 1).size, 4)
        XCTAssertEqual(JigsawSudoku.generate(difficulty: .easy, seed: 1).size, 6)
        XCTAssertEqual(SumCages.generate(difficulty: .easy, seed: 1).size, 6)
        for seed in UInt64(1)...64 {
            let arithmetic = TinyPuzzle.cageMath.generate(seed: seed)
            XCTAssertTrue(CageMath.isValidSolution(n: 3, arithmetic.solution, cages: arithmetic.cages ?? []))
            let jigsaw = TinyPuzzle.jigsawSudoku.generate(seed: seed)
            XCTAssertTrue(JigsawSudoku.isValidSolution(n: 4, jigsaw.solution, layout: jigsaw.layout ?? []))
            let sums = TinyPuzzle.sumCages.generate(seed: seed)
            XCTAssertTrue(SumCages.isValidSolution(n: 4, sums.solution, cages: sums.cages ?? []))
            XCTAssertEqual(SumCages.boxes(4).count, 4)
        }
    }

    func testWatchMoveFamiliesUseLegalMovesUndoAndSolvableGeneratedBoards() throws {
        let types = TinyPuzzle.allCases.filter { $0.kind.isMoveBased }
        XCTAssertEqual(Set(types), [.peg, .sowing, .storehouse, .hanoi, .jugs])
        // Clearance forbids Watch distribution even in internal builds.
        XCTAssertFalse(TinyPuzzle.allCases.contains { $0.kind == .slidingTiles })
        for type in types {
            var witnessedUndo = false
            for seed in UInt64(1)...64 {
                let puzzle = type.generate(seed: seed)
                XCTAssertEqual(puzzle, type.generate(seed: seed))
                XCTAssertEqual(puzzle.kind, type.kind)
                XCTAssertEqual(puzzle.size, type.size)
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
                var session = GameSession(puzzle: puzzle)
                let initial = session.entries
                XCTAssertFalse(type.tap(0, session: &session), "Move puzzles never use grid cycling")
                XCTAssertFalse(session.legalMoves.contains(.init(from: -1, to: -1)))
                let first = try XCTUnwrap(MoveRules.nextMove(in: puzzle, entries: session.entries, movesMade: 0))
                XCTAssertTrue(session.legalMoves.contains(first))
                XCTAssertTrue(session.make(first))
                if !session.completed {
                    XCTAssertNotNil(session.undo())
                    XCTAssertEqual(session.entries, initial)
                    witnessedUndo = true
                }
                var stepCount = 0
                while !session.completed && stepCount < 512 {
                    let move = try XCTUnwrap(MoveRules.nextMove(in: puzzle, entries: session.entries, movesMade: session.movesMade))
                    XCTAssertTrue(session.legalMoves.contains(move))
                    XCTAssertTrue(session.make(move))
                    stepCount += 1
                }
                XCTAssertTrue(session.completed, "\(type) seed \(seed)")
                XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
            }
            XCTAssertTrue(witnessedUndo, "\(type) must have nontrivial reversible play")
        }
    }

    func testMiniSudokuHasActualTwoByTwoBoxesAndSeparateIdentity() throws {
        let tiny = TinyPuzzle.sudoku.generate(seed: 7)
        let phone = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 7)
        XCTAssertEqual(tiny.size, 4)
        XCTAssertEqual(phone.size, 9)
        XCTAssertNotEqual(tiny.id, phone.id)
        XCTAssertTrue(PuzzleValidator.validate(tiny).isValid)
        XCTAssertTrue(PuzzleValidator.validate(phone).isValid)
        XCTAssertEqual(Rules.groups(of: tiny).count, 12)
        XCTAssertEqual(Array(Rules.groups(of: tiny).suffix(4)), [[0, 1, 4, 5], [2, 3, 6, 7], [8, 9, 12, 13], [10, 11, 14, 15]])
        // A repeated number on a diagonal of the same box is a rule violation
        // even though there is no repeated number in a row or column.
        var entries = Array<Int?>(repeating: nil, count: 16)
        entries[0] = 1
        entries[5] = 1
        XCTAssertEqual(Rules.conflicts(in: tiny, entries: entries), [0, 5])
        let merelyLatin = (0..<16).map { ($0 / 4 + $0 % 4) % 4 + 1 }
        let invalid = Puzzle(kind: .sudoku, difficulty: .easy, seed: 7, size: 4,
                             givens: merelyLatin.map(Optional.some), solution: merelyLatin,
                             layout: TinySudoku.layout)
        XCTAssertFalse(PuzzleValidator.validate(invalid).isValid)
        let malformed = Puzzle(kind: .sudoku, difficulty: .easy, seed: 7, size: 4,
                               givens: tiny.givens, solution: tiny.solution)
        XCTAssertFalse(PuzzleValidator.validate(malformed).isValid)
        let session = GameSession(puzzle: tiny)
        let hint = try XCTUnwrap(Hints.next(for: session))
        XCTAssertTrue((hint.area + hint.focus).allSatisfy { (0..<16).contains($0) })
        XCTAssertEqual(FriendHint.choices(for: tiny).count, 12)
        XCTAssertEqual(FriendHint(area: .box, index: 3).cells(for: tiny), [10, 11, 14, 15])
        XCTAssertFalse(FriendHint(area: .box, index: 4).isValid(for: tiny))
        XCTAssertFalse(TinyPuzzle.canonicalCases.contains(.sudoku))
    }

    func testWatchMapChangesWholeRegionsWithOneUndo() throws {
        let type = TinyPuzzle.map
        for seed in UInt64(1)...128 {
            let puzzle = type.generate(seed: seed)
            XCTAssertEqual(puzzle, type.generate(seed: seed))
            XCTAssertEqual(puzzle.kind, .mapColouring)
            XCTAssertEqual(puzzle.size, 5)
            XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
            var session = GameSession(puzzle: puzzle)
            let first = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
            let cells = puzzle.regions.indices.filter { puzzle.regions[$0] == puzzle.regions[first] }
            XCTAssertTrue(type.setSymbol(puzzle.solution[first] == 1 ? 2 : 1, at: first, session: &session))
            XCTAssertTrue(cells.allSatisfy { session.entries[$0] == session.entries[first] })
            XCTAssertFalse(session.completed)
            XCTAssertNotNil(session.undo())
            XCTAssertEqual(session.entries, puzzle.givens)
            let before = type.progress(session)
            XCTAssertTrue(type.tap(first, session: &session))
            XCTAssertTrue(cells.allSatisfy { session.entries[$0] == 1 })
            XCTAssertEqual(type.progress(session).done, before.done + 1)
            if !session.completed {
                XCTAssertNotNil(session.undo())
                XCTAssertEqual(session.entries, puzzle.givens)
                for cell in puzzle.givens.indices where puzzle.givens[cell] == nil && !session.completed {
                    if session.entries[cell] != puzzle.solution[cell] {
                        XCTAssertTrue(type.setSymbol(puzzle.solution[cell], at: cell, session: &session))
                    }
                }
            }
            XCTAssertTrue(session.completed)
            XCTAssertEqual(type.progress(session).done, type.progress(session).total)
            XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
        }
        XCTAssertEqual(PuzzleGenerator.generate(kind: .mapColouring, difficulty: .easy, seed: 1).size, 6)
        XCTAssertFalse(TinyPuzzle.canonicalCases.contains(.map))
    }

    func testWatchMazeUsesLiteralSwipeEdgesAndTapRemoval() throws {
        for seed in UInt64(1)...128 {
            let puzzle = TinyPuzzle.maze.generate(seed: seed)
            XCTAssertEqual(puzzle, TinyPuzzle.maze.generate(seed: seed))
            XCTAssertEqual(puzzle.size, 5)
            XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
            var session = GameSession(puzzle: puzzle)
            let route = MazePath.solution(in: puzzle)
            XCTAssertGreaterThan(route.count, 2)
            let a = route[0], b = route[1], edge = MazeEdge(a, b)
            let stroke = [a, b].map { MazePoint(x: Double($0 % 5) + 0.5, y: Double($0 / 5) + 0.5) }
            XCTAssertEqual(MazePath.trace(stroke, in: puzzle), [a, b])
            XCTAssertFalse(TinyPuzzle.maze.tap(a, session: &session))
            XCTAssertFalse(session.removeMaze(edge))
            XCTAssertTrue(session.drawMaze([a, b]))
            XCTAssertEqual(session.mazeEdges, [edge])
            XCTAssertFalse(session.drawMaze([a, b]))
            XCTAssertTrue(session.removeMaze(edge))
            XCTAssertTrue(session.mazeEdges.isEmpty)
            XCTAssertEqual(session.mazeRemovals, 1)
            XCTAssertFalse(session.removeMaze(edge))
            XCTAssertTrue(session.drawMaze(route))
            XCTAssertTrue(session.completed)
            XCTAssertTrue(session.hasValidMazeState)
            XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
        }
        XCTAssertEqual(PuzzleGenerator.generate(kind: .maze, difficulty: .easy, seed: 1).size, 7)
        XCTAssertFalse(TinyPuzzle.canonicalCases.contains(.maze))
    }

    func testWatchKnightTourUsesOnlyNextLegalKnightJump() throws {
        var hasIllegalExample = false
        var hasUndoExample = false
        for seed in UInt64(1)...128 {
            let puzzle = TinyPuzzle.knight.generate(seed: seed)
            XCTAssertEqual(puzzle, TinyPuzzle.knight.generate(seed: seed))
            XCTAssertEqual(puzzle.size, 5)
            XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
            var session = GameSession(puzzle: puzzle)
            let first = try XCTUnwrap(TinyKnightTour.nextNumber(size: 5, entries: session.entries))
            let cell = try XCTUnwrap(puzzle.solution.firstIndex(of: first))
            XCTAssertTrue(TinyKnightTour.canPlace(size: 5, entries: session.entries, cell: cell))
            if let illegal = session.entries.indices.first(where: {
                session.entries[$0] == nil && !TinyKnightTour.canPlace(size: 5, entries: session.entries, cell: $0)
            }) {
                XCTAssertFalse(TinyPuzzle.knight.tap(illegal, session: &session))
                XCTAssertEqual(session.entries, puzzle.givens)
                hasIllegalExample = true
            }
            XCTAssertFalse(TinyPuzzle.knight.setSymbol(first, at: cell, session: &session))
            XCTAssertTrue(TinyPuzzle.knight.tap(cell, session: &session))
            XCTAssertEqual(session.entries[cell], first)
            if !session.completed {
                XCTAssertEqual(session.undo(), cell)
                XCTAssertEqual(session.entries, puzzle.givens)
                hasUndoExample = true
            }
            var count = 0
            while !session.completed && count < 25 {
                let number = try XCTUnwrap(TinyKnightTour.nextNumber(size: 5, entries: session.entries))
                let target = try XCTUnwrap(puzzle.solution.firstIndex(of: number))
                XCTAssertTrue(TinyPuzzle.knight.tap(target, session: &session))
                count += 1
            }
            XCTAssertTrue(session.completed)
            XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
        }
        XCTAssertTrue(hasIllegalExample)
        XCTAssertTrue(hasUndoExample)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .knightsTour, difficulty: .medium, seed: 1).size, 6)
        XCTAssertFalse(TinyPuzzle.canonicalCases.contains(.knight))
    }

    func testWatchShapeFitPlacesAndRemovesRealWholePieces() throws {
        var witnessedMove = false
        for seed in UInt64(1)...64 {
            let puzzle = TinyPuzzle.shape.generate(seed: seed)
            XCTAssertEqual(puzzle, TinyPuzzle.shape.generate(seed: seed))
            XCTAssertEqual(puzzle.size, 5)
            XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
            var session = GameSession(puzzle: puzzle)
            XCTAssertTrue(TinyShapeFit.validBoard(session))
            let pieces = puzzle.shapePieces
            XCTAssertEqual(pieces.count, 4)
            func solutionPlacement(_ id: Int) -> (shape: [GridPoint], anchor: Int) {
                let cells = puzzle.solution.indices.filter { puzzle.solution[$0] == id }
                let row = cells.map { $0 / puzzle.size }.min()!
                let col = cells.map { $0 % puzzle.size }.min()!
                return (cells.map { GridPoint($0 / puzzle.size - row, $0 % puzzle.size - col) }.sorted(),
                        row * puzzle.size + col)
            }
            let first = solutionPlacement(1)
            let base = TinyShapeFit.baseShape(piece: 1, puzzle: puzzle)
            XCTAssertEqual(ShapeFit.canonical(TinyShapeFit.rotate(base)), base)
            XCTAssertEqual(ShapeFit.canonical(TinyShapeFit.flip(base)), base)
            XCTAssertFalse(TinyPuzzle.shape.tap(first.anchor, session: &session))
            XCTAssertFalse(TinyShapeFit.place(piece: 1, shape: [GridPoint(0, 0)], anchor: first.anchor, session: &session))
            XCTAssertFalse(TinyShapeFit.place(piece: 1, shape: first.shape, anchor: -1, session: &session))
            XCTAssertTrue(TinyShapeFit.legalAnchors(piece: 1, shape: first.shape, session: session).contains(first.anchor))
            XCTAssertTrue(TinyShapeFit.place(piece: 1, shape: first.shape, anchor: first.anchor, session: &session))
            XCTAssertTrue(TinyShapeFit.validBoard(session))
            XCTAssertEqual(session.completedGroups, [0])
            XCTAssertFalse(TinyShapeFit.place(piece: 1, shape: first.shape, anchor: first.anchor, session: &session))
            // Moving an already placed piece is still one Undo group.
            if let alternate = TinyShapeFit.legalAnchors(piece: 1, shape: first.shape, session: session).sorted().first {
                let before = session.entries
                XCTAssertTrue(TinyShapeFit.place(piece: 1, shape: first.shape, anchor: alternate, session: &session))
                XCTAssertNotEqual(session.entries, before)
                XCTAssertNotNil(session.undo())
                XCTAssertEqual(session.entries, before)
                witnessedMove = true
            }
            let occupied = try XCTUnwrap(session.entries.firstIndex(of: 1))
            let other = TinyShapeFit.baseShape(piece: 2, puzzle: puzzle)
            let square = try XCTUnwrap(other.first)
            let anchorRow = occupied / puzzle.size - square.row
            let anchorCol = occupied % puzzle.size - square.column
            if (0..<puzzle.size).contains(anchorRow), (0..<puzzle.size).contains(anchorCol) {
                XCTAssertFalse(TinyShapeFit.place(piece: 2, shape: other,
                    anchor: anchorRow * puzzle.size + anchorCol, session: &session))
            }
            XCTAssertTrue(TinyShapeFit.remove(piece: 1, session: &session))
            XCTAssertEqual(session.entries, puzzle.givens)
            XCTAssertNotNil(session.undo()) // Undo removal once, restoring the entire piece.
            XCTAssertEqual(session.completedGroups, [0])
            XCTAssertNotNil(session.undo()) // Undo placement once, clearing the entire piece.
            XCTAssertEqual(session.entries, puzzle.givens)
            for id in 1...pieces.count {
                let placement = solutionPlacement(id)
                XCTAssertTrue(TinyShapeFit.place(piece: id, shape: placement.shape, anchor: placement.anchor, session: &session))
                XCTAssertTrue(TinyShapeFit.validBoard(session))
            }
            XCTAssertTrue(session.completed)
            XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session)), session)
        }
        XCTAssertTrue(witnessedMove)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .shapeFit, difficulty: .medium, seed: 1).size, 6)
        XCTAssertFalse(TinyPuzzle.canonicalCases.contains(.shape))
    }

    func testOverlappingWatchShapeMoveIsOneWholeLatestEntry() throws {
        var witnessedOverlap = false
        for seed in UInt64(1)...64 {
            let puzzle = TinyPuzzle.shape.generate(seed: seed)
            let shape = TinyShapeFit.baseShape(piece: 1, puzzle: puzzle)
            let blank = GameSession(puzzle: puzzle)
            let anchors = TinyShapeFit.legalAnchors(piece: 1, shape: shape, session: blank).sorted()
            for first in anchors {
                var session = blank
                XCTAssertTrue(TinyShapeFit.place(piece: 1, shape: shape, anchor: first, session: &session))
                let old = Set(session.entries.indices.filter { session.entries[$0] == 1 })
                if let next = TinyShapeFit.legalAnchors(piece: 1, shape: shape, session: session).sorted().first(where: {
                    guard let cells = TinyShapeFit.targetCells(piece: 1, shape: shape, anchor: $0, session: session) else { return false }
                    return !old.isDisjoint(with: Set(cells))
                }) {
                    witnessedOverlap = true
                    XCTAssertTrue(TinyShapeFit.place(piece: 1, shape: shape, anchor: next, session: &session))
                    let before = session.undoPenaltySeconds
                    XCTAssertTrue(TinyShapeFit.remove(piece: 1, session: &session))
                    XCTAssertEqual(session.undoPenaltySeconds, before, "removing the latest whole piece must be free")
                    XCTAssertEqual(session.entries, blank.entries)
                    XCTAssertNotNil(session.undo())
                    XCTAssertTrue(TinyShapeFit.validBoard(session))
                    break
                }
            }
        }
        XCTAssertTrue(witnessedOverlap, "exercise a real overlapping placement")
    }

    func testPhoneSizesAreUnchanged() {
        XCTAssertEqual(PuzzleGenerator.generate(kind: .queens, difficulty: .easy, seed: 1).size, 6)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .magicSquare, difficulty: .easy, seed: 1).size, 3)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 1).size, 5)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .takuzu, difficulty: .easy, seed: 1).size, 6)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .futoshiki, difficulty: .easy, seed: 1).size, 4)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .kropki, difficulty: .easy, seed: 1).size, 4)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .skyscrapers, difficulty: .easy, seed: 1).size, 4)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .nonogram, difficulty: .easy, seed: 1).size, 5)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .lightUp, difficulty: .easy, seed: 1).size, 7)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .loneNumbers, difficulty: .easy, seed: 1).size, 5)
    }
}
