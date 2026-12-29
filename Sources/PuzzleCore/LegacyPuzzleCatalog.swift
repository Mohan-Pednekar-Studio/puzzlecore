import PuzzleMechanics
import Foundation

// The existing published pool remains frozen for deterministic historical games.
// New consumer catalogs choose their own eligible families.
extension PuzzleKind {
    /// Frozen v1 published pool; preview types remain solo-only.
    public static let releasedKindsV1: [PuzzleKind] = [.sudoku, .futoshiki, .takuzu, .nonogram, .latinSquare, .magicSquare, .maze, .pegSolitaire, .shapeFit, .sowing, .queens, .mapColouring, .knightsTour, .storehouseSowing, .towerOfHanoi, .waterJugs, .skyscrapers, .kropki, .jigsawSudoku, .sumCages, .cageMath, .lightUp, .loneNumbers]
    public static let internalSoloKindsV1: [PuzzleKind] = releasedKindsV1 + [.slidingTiles]

}
