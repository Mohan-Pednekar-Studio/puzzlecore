import XCTest
@testable import PuzzleMechanics

final class BoardNoteGeometryTests: XCTestCase {
    func testActualSudokuOrderedRowsColumnsAndExplicitBoxes() throws {
        let p = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 371)
        XCTAssertTrue(PuzzleValidator.validate(p).isValid)
        XCTAssertEqual(p.size, 9)
        // Cell 10 is row 1, column 1. Duplicate visits and exact order match
        // the original ledger's row/column walk and then row-major box.
        let expected = [9,1,10,10,11,19,12,28,13,37,14,46,15,55,16,64,17,73,0,1,2,9,10,11,18,19,20]
        XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:p,cell:10,sudokuBoxSize:3),expected)
        XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:p,cell:10,sudokuBoxSize:nil),Array(expected.prefix(18)))
        XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:p,cell:-1,sudokuBoxSize:3),[])
        XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:p,cell:10,sudokuBoxSize:2),[])
        let compact = TinySudoku.generate(seed:371)
        XCTAssertTrue(PuzzleValidator.validate(compact).isValid)
        XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:compact,cell:5,sudokuBoxSize:2),[4,1,5,5,6,9,7,13,0,1,4,5])
    }
    func testActualWholeBoardUniqueNumbersAndRegionCageGeometry() throws {
        for kind in [PuzzleKind.magicSquare,.knightsTour] {
            let p = PuzzleGenerator.generate(kind:kind,difficulty:.easy,seed:371)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid)
            XCTAssertEqual(BoardNoteGeometry.orderedPeers(in:p,cell:0,sudokuBoxSize:nil),Array(0..<p.cellCount))
        }
        for kind in [PuzzleKind.jigsawSudoku,.sumCages] {
            let p = PuzzleGenerator.generate(kind:kind,difficulty:.easy,seed:371)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid)
            let cell = p.cellCount/2, peers = BoardNoteGeometry.orderedPeers(in:p,cell:cell,sudokuBoxSize:nil)
            let r=cell/p.size,c=cell%p.size
            let orderedRC=(0..<p.size).flatMap { [r*p.size+$0,$0*p.size+c] }
            XCTAssertEqual(Array(peers.prefix(orderedRC.count)),orderedRC)
            let groups = kind == .jigsawSudoku ? Regions.groups(p.layout ?? []) : SumCages.boxes(p.size) + (p.cages ?? []).map(\.cells)
            XCTAssertEqual(peers,orderedRC + groups.filter { $0.contains(cell) }.flatMap { $0 })
            XCTAssertTrue(peers.allSatisfy { (0..<p.cellCount).contains($0) })
        }
    }
}
