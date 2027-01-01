import Foundation

/// Neutral 4x4 normal pandiagonal square candidate. Rows, columns and
/// diagonals wrapping in either direction total 34, with 1...16 used once.
/// No app-specific names, rewards, or assumed global difficulty levels.
enum PandiagonalSquare {
    static let size = 4
    static let target = 34
    static let symbols = Array(1...16)
    static let lines: [[Int]] = {
        var result = (0..<4).map { r in (0..<4).map { r*4+$0 } }
        result += (0..<4).map { c in (0..<4).map { $0*4+c } }
        for direction in [1, -1] {
            for start in 0..<4 {
                result.append((0..<4).map { r in r*4+(start+direction*r+4)%4 })
            }
        }
        return result
    }()
    static let through = (0..<16).map { cell in lines.filter { $0.contains(cell) } }
    static func valid(_ board: [Int]) -> Bool {
        board.count == 16 && Set(board) == Set(symbols) &&
            lines.allSatisfy { line in line.reduce(0) { $0+board[$1] } == target }
    }

    // The finite universe is derived rather than shipped as fixed puzzles.
    // Independent full enumeration uses the positive wrapped diagonals and
    // column sums to derive c,d given the first two distinct sum-34 rows.
    static let solutions: [[Int]] = enumerate()
    private static func enumerate() -> [[Int]] {
        var rows: [(values: [Int], bits: UInt32)] = []
        for a in symbols { for b in symbols where b != a {
            for c in symbols where c != a && c != b {
                let d = target-a-b-c
                guard (1...16).contains(d), d != a, d != b, d != c else { continue }
                let mask: UInt32 = [a,b,c,d].reduce(0) { $0 | (UInt32(1) << $1) }
                rows.append(([a,b,c,d], mask))
            }
        }}
        var result: [[Int]] = []
        for (a, am) in rows { for (b, bm) in rows where am & bm == 0 {
            var delta: [Int] = []
            for k in 0..<4 {
                let sum = a[(k+1)%4] + b[(k+1)%4]
                let subtract = a[(k+2)%4] + b[(k+3)%4]
                delta.append(sum-subtract)
            }
            guard delta.reduce(0,+) == 0 else { continue }
            let numerator = target+3*delta[0]+2*delta[1]+delta[2]
            guard numerator%4 == 0 else { continue }
            let c0 = numerator/4
            let c = [c0,c0-delta[0],c0-delta[0]-delta[1],c0-delta[0]-delta[1]-delta[2]]
            let d = (0..<4).map { target-a[$0]-b[$0]-c[$0] }
            let board = a+b+c+d
            if valid(board) { result.append(board) }
        }}
        return result.sorted { $0.lexicographicallyPrecedes($1) }
    }

    static func compatible(_ clues: [Int], limit: Int = 2) -> [[Int]] {
        guard clues.count == 16, clues.allSatisfy({ (0...16).contains($0) }), limit > 0 else { return [] }
        var matches: [[Int]] = []
        for board in solutions where zip(clues,board).allSatisfy({ $0 == 0 || $0 == $1 }) {
            matches.append(board)
            if matches.count == limit { break }
        }
        return matches
    }
    private static func reachable(_ need: Int, _ count: Int, _ pool: ArraySlice<Int>) -> Bool {
        if count == 0 { return need == 0 }
        guard count <= pool.count, need > 0 else { return false }
        for (i,v) in pool.enumerated() where v <= need {
            if reachable(need-v,count-1,pool.dropFirst(i+1)) { return true }
        }
        return false
    }
    private static func direct(_ start: [Int]) -> [Int]? {
        var board = start
        guard board.count == 16, board.allSatisfy({ (0...16).contains($0) }),
              Set(board.filter { $0 != 0 }).count == board.filter({ $0 != 0 }).count else { return nil }
        var changed = true
        while changed {
            changed = false
            for line in lines {
                let empty = line.filter { board[$0] == 0 }
                let sum = line.reduce(0) { $0+board[$1] }
                if empty.isEmpty && sum != target { return nil }
                if empty.count == 1 {
                    let value = target-sum
                    guard symbols.contains(value), !board.contains(value) else { return nil }
                    board[empty[0]] = value
                    changed = true
                }
            }
        }
        return board
    }
    static func solve(_ clues: [Int], advanced: Bool) -> [Int]? {
        guard var board = direct(clues) else { return nil }
        while advanced && board.contains(0) {
            let pool = symbols.filter { !board.contains($0) }
            var candidates = [Int:[Int]]()
            for cell in board.indices where board[cell] == 0 {
                let values = pool.filter { value in
                    through[cell].allSatisfy { line in
                        let gaps = line.filter { board[$0] == 0 }.count-1
                        let need = target-line.reduce(0) { $0+board[$1] }-value
                        return reachable(need,gaps,pool.filter { $0 != value }[...])
                    }
                }
                if values.isEmpty { return nil }
                candidates[cell] = values
            }
            var forced: (Int,Int)?
            for cell in board.indices {
                if let values = candidates[cell], values.count == 1 { forced=(cell,values[0]);break }
            }
            if forced == nil {
                for value in pool {
                    let places = board.indices.filter { candidates[$0]?.contains(value) == true }
                    if places.isEmpty { return nil }
                    if places.count == 1 { forced=(places[0],value);break }
                }
            }
            guard let (cell,value) = forced else { break }
            board[cell] = value
            guard let next = direct(board) else { return nil }
            board = next
        }
        return board
    }
    enum DeductionClass: Equatable, Sendable { case direct, lineCandidates }
    struct Generated: Equatable, Sendable {
        let clues: [Int]
        let solution: [Int]
        let seed: UInt64
        let deduction: DeductionClass
    }
    /// Bounded, deterministic generation. The deduction classes are proof
    /// categories only; they do not claim global difficulty calibration.
    static func generate(seed: UInt64, deduction: DeductionClass, attemptLimit: Int = 256) -> Generated? {
        guard attemptLimit > 0, attemptLimit <= 4096 else { return nil }
        var rng = SeededRandom(seed: seed)
        for _ in 0..<attemptLimit {
            let solution = solutions[rng.int(below: solutions.count)]
            let chosen = Set(rng.shuffled(Array(0..<16)).prefix(5+rng.int(below:7)))
            let clues = solution.indices.map { chosen.contains($0) ? solution[$0] : 0 }
            if classify(clues) == deduction {
                return Generated(clues: clues, solution: solution, seed: seed, deduction: deduction)
            }
        }
        return nil
    }
    /// Three or four clues: unique boards beyond the two local deduction
    /// classes. The common reasoning ladder alone decides their band.
    static func generateSparse(seed: UInt64, band: Difficulty, attemptLimit: Int = 1024)
        -> (clues: [Int], solution: [Int])? {
        var rng = SeededRandom(seed: seed)
        for _ in 0..<attemptLimit {
            let solution = solutions[rng.int(below: solutions.count)]
            let chosen = Set(rng.shuffled(Array(0..<16)).prefix(3+rng.int(below:2)))
            let clues = solution.indices.map { chosen.contains($0) ? solution[$0] : 0 }
            if compatible(clues).count == 1,
               LogicalDifficultyCalibration.assessPandiagonal(clues: clues, solution: solution) == band {
                return (clues, solution)
            }
        }
        return nil
    }
    static func classify(_ clues: [Int]) -> DeductionClass? {
        let matches = compatible(clues)
        guard matches.count == 1 else { return nil }
        if solve(clues, advanced: false) == matches[0] { return .direct }
        if solve(clues, advanced: true) == matches[0] { return .lineCandidates }
        return nil
    }
}

/// Neutral, versioned candidate for consumer practice. Existing PuzzleKind
/// identifiers and generation recipes remain unchanged. Generation accepts
/// only a unique board certified by the common reasoning ladder.
public struct PandiagonalPracticePuzzle: Equatable, Sendable {
    public let recipeVersion: Int
    public let seed: UInt64
    public let difficulty: Difficulty
    public let givens: [Int?]
    public let solution: [Int]
    public static let size = 4
    public static let target = 34
    public static let symbols = Array(1...16)

    /// Check only actual rules and locked clues, never the reference solution.
    /// Incomplete valid entries are not treated as solved.
    public func conflicts(in entries: [Int?]) -> Set<Int> {
        guard entries.count == 16 else { return Set(0..<16) }
        var issues = Set<Int>()
        for i in entries.indices {
            if let given = givens[i], entries[i] != given { issues.insert(i) }
            if let value = entries[i], !Self.symbols.contains(value) { issues.insert(i) }
        }
        for value in Self.symbols {
            let same = entries.indices.filter { entries[$0] == value }
            if same.count > 1 { issues.formUnion(same) }
        }
        guard issues.isEmpty else { return issues }
        let unused = Self.symbols.filter { !entries.contains($0) }
        for line in PandiagonalSquare.lines {
            let known = line.compactMap { entries[$0] }
            let missing = line.count - known.count
            let remaining = Self.target-known.reduce(0,+)
            // Bounds are necessary, not a hint or a complete search.
            if unused.count < missing || remaining < unused.prefix(missing).reduce(0,+) ||
                remaining > unused.suffix(missing).reduce(0,+) {
                issues.formUnion(known.isEmpty ? line : line.filter { entries[$0] != nil })
            }
        }
        return issues
    }
    public func isSolved(_ entries: [Int?]) -> Bool {
        entries.count == 16 && entries.allSatisfy { $0 != nil } &&
            conflicts(in: entries).isEmpty && PandiagonalSquare.valid(entries.compactMap { $0 })
    }
}

public enum PandiagonalPracticeGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy, .medium, .hard]

    public static func generate(difficulty: Difficulty, seed: UInt64) -> PandiagonalPracticePuzzle? {
        let found: (clues: [Int], solution: [Int])?
        switch difficulty {
        case .beginner, .easy:
            let deduction: PandiagonalSquare.DeductionClass = difficulty == .beginner ? .direct : .lineCandidates
            found = PandiagonalSquare.generate(seed: seed, deduction: deduction).flatMap { candidate in
                LogicalDifficultyCalibration.assessPandiagonal(clues: candidate.clues, solution: candidate.solution) == difficulty
                    ? (candidate.clues, candidate.solution) : nil
            }
        case .medium, .hard: found = PandiagonalSquare.generateSparse(seed: seed, band: difficulty)
        case .expert: found = nil
        }
        guard let found else { return nil }
        return .init(recipeVersion: recipeVersion, seed: seed, difficulty: difficulty,
                     givens: found.clues.map { $0 == 0 ? nil : $0 }, solution: found.solution)
    }
    public static func replay(recipeVersion version: Int, difficulty: Difficulty, seed: UInt64) -> PandiagonalPracticePuzzle? {
        guard version == recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}
