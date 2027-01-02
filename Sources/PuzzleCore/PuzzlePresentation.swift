import PuzzleMechanics
import Foundation

// Compatibility presentation. New consumers attach their own localized copy.
extension PuzzleKind {
    /// The name shown to players in the current device region.
    public var displayName: String { displayName(regionCode: PuzzleKind.currentRegionCode) }

    /// The name shown to players in a region (ISO 3166 code such as "JP").
    /// In Japan, 数独/SUDOKU is Nikoli's registered trademark, so Sudoku goes by
    /// its generic name, Number Place, there. See docs/puzzle-clearance.md.
    public func displayName(regionCode: String?) -> String {
        switch self {
        case .sudoku: regionCode?.uppercased() == "JP" ? "Number Place" : "Sudoku"
        case .futoshiki: "Futoshiki"
        case .takuzu: "Binary Puzzle"
        case .nonogram: "Nonogram"
        case .latinSquare: "Latin Square"
        case .magicSquare: "Magic Square"
        case .maze: "Maze"
        case .pegSolitaire: "Peg Solitaire"
        case .shapeFit: "Shape Fit"
        case .sowing: "Sowing"
        case .queens: "Eight Queens"
        case .mapColouring: "Map Colouring"
        case .knightsTour: "Knight's Tour"
        case .storehouseSowing: "Storehouse Sowing"
        case .towerOfHanoi: "Tower of Hanoi"
        case .waterJugs: "Water Jugs"
        case .skyscrapers: "Skyscrapers"
        case .kropki: "Dots"
        case .jigsawSudoku: regionCode?.uppercased() == "JP" ? "Jigsaw Number Place" : "Jigsaw Sudoku"
        case .sumCages: "Sum Cages"
        case .cageMath: "Cage Math"
        case .lightUp: "Light Up"
        case .loneNumbers: "Lone Numbers"
        case .slidingTiles: "Sliding Tiles"
        case .mineLogic: "Mine Logic"
        }
    }

    /// The device's region code, read from the locale identifier (for example
    /// "ja_JP" or "en_JP@calendar=japanese" gives "JP") so it works on every platform.
    public static var currentRegionCode: String? { regionCode(fromLocaleIdentifier: Locale.current.identifier) }

    static func regionCode(fromLocaleIdentifier identifier: String) -> String? {
        let base = identifier.split(separator: "@").first.map(String.init) ?? identifier
        let parts = base.split(whereSeparator: { $0 == "_" || $0 == "-" })
        guard let region = parts.dropFirst().last(where: { $0.count == 2 && $0.allSatisfy(\.isLetter) }) else { return nil }
        return region.uppercased()
    }

    public var tagline: String {
        switch self {
        case .sudoku: "Fill every row, column and box with 1–9."
        case .futoshiki: "A Latin square bound by greater-than signs."
        case .takuzu: "Balance suns and moons. No three in a row."
        case .nonogram: "Paint the hidden picture from the number clues."
        case .latinSquare: "Every number once in each row and column."
        case .magicSquare: "Every row, column and diagonal adds up the same."
        case .maze: "Find the one path from the entrance to the exit."
        case .pegSolitaire: "Jump and take pegs until one is left, in the ringed hole."
        case .shapeFit: "Fit every piece into the outline. Turn and flip them."
        case .sowing: "Sow seeds around the ring until all of them reach the store."
        case .queens: "Place the queens so that none can take another."
        case .mapColouring: "Four colours, and no two neighbours alike."
        case .knightsTour: "Number the knight's path through every square."
        case .storehouseSowing: "Sow along two rows and capture across into the storehouse."
        case .towerOfHanoi: "Stack every disc on the ringed peg, never a big one on a small one."
        case .waterJugs: "Pour between three jugs until each holds the amount shown."
        case .skyscrapers: "Build a city of towers that matches the view from every side."
        case .kropki: "A Latin square where dots tell neighbours apart."
        case .jigsawSudoku: "Sudoku with wandering regions instead of boxes."
        case .sumCages: "Sudoku drawn in cages, each with a total to make."
        case .cageMath: "A Latin square of cages, each with a sum to work out."
        case .lightUp: "Light every cell with bulbs that never shine on each other."
        case .loneNumbers: "Shade the repeats until every number stands alone."
        case .slidingTiles: "Slide numbered tiles into order, with the empty space last."
        case .mineLogic: "Work out every hidden mine from the numbers, with no guessing."
        }
    }

    public var rules: [String] {
        switch self {
        case .sudoku:
            [
                "Place a digit from 1 to 9 in every empty cell.",
                "Each row, column and 3×3 box contains every digit exactly once.",
            ]
        case .futoshiki:
            [
                "Place a number from 1 to N in every cell (N is the grid size).",
                "Each row and column contains every number exactly once.",
                "Respect every ‹ and › sign between neighbouring cells.",
            ]
        case .takuzu:
            [
                "Fill every cell with a sun or a moon.",
                "No more than two of the same symbol may sit next to each other in a row or column.",
                "Each row and column holds equally many suns and moons.",
                "No two rows, and no two columns, are identical.",
            ]
        case .nonogram:
            [
                "The numbers beside each row and above each column give the lengths of the filled runs, in order.",
                "Runs are separated by at least one empty cell.",
                "Tap to fill a cell; switch to ✕ mode to mark cells you know are empty.",
            ]
        case .latinSquare:
            [
                "Place a number from 1 to N in every cell (N is the grid size).",
                "Each row and column contains every number exactly once.",
            ]
        case .magicSquare:
            [
                "Place each number from 1 to N² exactly once (N is the grid size).",
                "Every row, every column and both long diagonals add up to the same total.",
                "That total is shown above the board: 15 for a 3×3 square, 34 for a 4×4 and 65 for a 5×5.",
                "Running totals beside each row, below each column and in the corner for the diagonals show how far each line has got.",
            ]
        case .maze:
            [
                "Draw the path from the entrance on the left edge to the exit on the right.",
                "Swipe through open corridors to draw; tap a drawn edge to remove it. Retracing does nothing.",
                "With a keyboard, use Shift + arrow to Draw or Option/Alt + arrow to Remove.",
                "The path can't pass through walls, and there is exactly one way through.",
            ]
        case .pegSolitaire:
            [
                "Tap a peg, then the empty hole two steps away in a straight line: the peg jumps over its neighbour, and the jumped peg is taken away.",
                "Jumps go across or up and down, never diagonally.",
                "Finish with a single peg, in the ringed hole.",
            ]
        case .shapeFit:
            [
                "Choose a piece below, then tap or drag across the outline to place its squares.",
                "Use every piece exactly once. Pieces can be turned and flipped.",
                "Fill the whole outline. There is only one way to fit the pieces.",
            ]
        case .sowing:
            [
                "Tap a pit to lift all its seeds and drop them one by one clockwise into the next pits. The store counts as a pit.",
                "If the last seed lands in a pit that already had seeds, those are lifted and sown too.",
                "The sowing stops when the last seed lands in the store or in an empty pit.",
                "Get every seed into the store within the number of sowings shown.",
            ]
        case .queens:
            [
                "Place one queen in every row and every column.",
                "No two queens may share a diagonal either, so none can take another.",
                "Tap a square for a queen, again to cross it out, and once more to clear it. Crosses are only notes.",
            ]
        case .mapColouring:
            [
                "Give every region of the map one of the four colours.",
                "Regions that share a border must have different colours. Touching only at a corner is fine.",
                "Choose a colour below, then tap a region to paint it. Tap it again to clear it.",
            ]
        case .knightsTour:
            [
                "A knight visits every square once. Number the squares 1, 2, 3 and so on, in the order it lands on them.",
                "Each number is a knight's move from the one before: two squares one way and one square to the side, like an L.",
                "Some numbers are given. Select a square and enter a number; the squares a knight's move away are lit.",
            ]
        case .storehouseSowing:
            [
                "Tap a pit on your row (the bottom one) to lift its seeds. They are dropped one by one to the right, into the storehouse, then along the top row from right to left and back onto your row.",
                "If the last seed lands in a pit that already had seeds, those are lifted and sown too.",
                "If it lands in an empty pit on your row, that seed and all the seeds in the pit across from it go to the storehouse.",
                "The sowing stops in the storehouse, after a capture, or in an empty pit on the top row. Get every seed into the storehouse within the number of sowings shown.",
            ]
        case .towerOfHanoi:
            [
                "Tap a peg to pick up its top disc, then tap another peg to put it there.",
                "Move one disc at a time, and never put a disc on a smaller one.",
                "Get every disc onto the ringed peg within the number of moves shown.",
            ]
        case .waterJugs:
            [
                "Tap a jug, then another jug to pour into it. The pouring stops when the first jug is empty or the second is full.",
                "The jugs have no markings, and no water is added or spilled.",
                "Make each jug hold the amount shown under it, within the number of pours shown.",
            ]
        case .skyscrapers:
            [
                "Each cell holds a tower from 1 to N storeys high (N is the grid size). Every row and column has one tower of each height.",
                "A number outside the grid says how many towers you can see looking along that row or column from there.",
                "Taller towers hide the shorter ones behind them.",
            ]
        case .kropki:
            [
                "Place a number from 1 to N in every cell (N is the grid size). Each row and column contains every number once.",
                "A white dot joins two consecutive numbers, such as 4 and 5. A black dot joins a number and its double, such as 3 and 6.",
                "Every dot is shown, so neighbours with no dot between them are neither. 1 and 2 always get a white dot.",
            ]
        case .jigsawSudoku:
            [
                "Place a number from 1 to N in every cell (N is the grid size).",
                "Each row, each column and each region inside the bold lines contains every number once.",
                "The regions have uneven shapes, but each one has exactly N cells.",
            ]
        case .sumCages:
            [
                "Place a number from 1 to N in every cell (N is the grid size). Each row, column and box contains every number once.",
                "The numbers in each dashed cage add up to the total in its corner, and never repeat inside the cage.",
                "Some grids give you no numbers at all: the cage totals are enough to work everything out.",
            ]
        case .cageMath:
            [
                "Place a number from 1 to N in every cell (N is the grid size). Each row and column contains every number once.",
                "Each bold cage shows a target and a sign. Its numbers must make the target with that sign: added (+), multiplied (×), or for two cells, the bigger minus the smaller (−) or the bigger divided by the smaller (÷).",
                "A number may repeat inside a cage, as long as it isn't in the same row or column. A cage with no sign is just that number.",
            ]
        case .lightUp:
            [
                "Tap a white cell for a bulb, again for a cross, again to clear it.",
                "A bulb lights its whole row and column until a wall stops the light. Every white cell must be lit, and no bulb may shine on another.",
                "A number on a wall says how many bulbs sit right beside it, above, below, left and right.",
            ]
        case .slidingTiles:
            ["Tap a tile next to the empty space to slide it there.", "Arrange 1–8 in reading order, with the blank at the bottom right.", "Finish within the move limit. Undo to try a different route."]
        case .mineLogic:
            ["Mark every hidden mine using the numbered clues. Each clue counts mines among its eight neighbours.",
             "Tap to mark a mine, cross a safe cell, or clear your choice. No guessing is needed."]
        case .loneNumbers:
            [
                "Tap a cell to shade it, again to circle it as kept, again to clear it.",
                "Shade cells until no number appears twice in any row or column among the cells left.",
                "Shaded cells never touch side by side, and the cells left must stay joined in one piece.",
            ]
        }
    }

    /// Kinds played by selecting a cell and entering a number from a pad.
    public var usesNumberPad: Bool {
        switch self {
        case .sudoku, .futoshiki, .latinSquare, .magicSquare, .knightsTour, .skyscrapers, .kropki, .jigsawSudoku, .sumCages, .cageMath: true
        case .takuzu, .nonogram, .maze, .pegSolitaire, .shapeFit, .sowing, .queens, .mapColouring, .storehouseSowing, .towerOfHanoi, .waterJugs, .lightUp, .loneNumbers, .slidingTiles, .mineLogic: false
        }
    }

    /// The name this type is sold under as a brand, if it has one. Branded types keep a generic
    /// name in the game, sit in their own group, and carry a credit line. See
    /// docs/puzzle-clearance.md.
    public var brand: String? {
        switch self {
        case .cageMath: "KenKen"
        default: nil
        }
    }

    public var isBranded: Bool { brand != nil }

    /// Who created the type (and, for a branded type, who owns the brand), in plain text.
    /// Only types with a known creator have one.
    public var credit: String? {
        switch self {
        case .sudoku: "Created by Howard Garns and first printed in the United States in 1979."
        case .nonogram: "Created independently by Non Ishida and Tetsuya Nishio in Japan in 1987."
        case .futoshiki: "Created by Tamaki Seto in Japan in 2001."
        case .lightUp: "First published by the Japanese puzzle publisher Nikoli."
        case .loneNumbers: "First published by the Japanese puzzle publisher Nikoli."
        case .takuzu: "Created by Peter De Schepper and Frank Coussement in Belgium, and separately by Adolfo Zanellati."
        case .cageMath:
            "Based on the puzzle known as KenKen, created by Tetsuya Miyamoto. KenKen is a trademark of KenKen Puzzle LLC. "
                + "Sutark is not affiliated with or endorsed by KenKen Puzzle LLC."
        default: nil
        }
    }

}

extension Difficulty {
    public var displayName: String {
        switch self {
        case .beginner: "Lunar"
        case .easy: "Solar"
        case .medium: "Stellar"
        case .hard: "Galactic"
        case .expert: "Cosmic"
        }
    }

}
