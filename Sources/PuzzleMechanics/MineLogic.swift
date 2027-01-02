import Foundation

/// Mine Logic: some cells show how many of their eight neighbours hide a mine. Mark every mine.
/// All numbers are on the board from the start and each grid follows from them alone, so nothing
/// is ever revealed by risk and no guess is needed.
///
/// `Puzzle.layout` holds each cell: `open` (-1) or a number (0…8). Numbered cells are given
/// (value 0); in open cells 1 is a mine and 0 a cross.
public enum MineLogic {
    public static let open = -1

    public static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner: 5
        case .easy, .medium: 6
        case .hard: 7
        case .expert: 8
        }
    }

    /// Single numbers, then pairs of numbers, then one tried mark.
    public enum Depth: Int, Comparable {
        case single, pair, trial
        public static func < (a: Depth, b: Depth) -> Bool { a.rawValue < b.rawValue }
    }

    public static func depth(for difficulty: Difficulty) -> Depth {
        switch difficulty {
        case .beginner, .easy: .single
        case .medium, .hard: .pair
        case .expert: .trial
        }
    }

    public static func neighbours(_ i: Int, n: Int) -> [Int] {
        guard (1...8).contains(n),(0..<n*n).contains(i) else {return []}
        let r = i / n, c = i % n
        var out: [Int] = []
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                if (0..<n).contains(r + dr) && (0..<n).contains(c + dc) { out.append((r + dr) * n + c + dc) }
            }
        }
        return out
    }

    public struct Board {
        public let n: Int
        public let layout: [Int]
        /// Numbered cells with the open cells each one counts.
        public let clues: [(cell: Int, around: [Int])]

        public init(n: Int, layout: [Int]) {
            self.n = n
            self.layout = layout
            guard (1...8).contains(n),layout.count==n*n,layout.allSatisfy({(-1...8).contains($0)}) else {clues=[];return}
            clues = layout.indices.filter { layout[$0] >= 0 }.map { i in
                (i, MineLogic.neighbours(i, n: n).filter { layout[$0] == MineLogic.open })
            }
        }
    }

    public enum Reason: Equatable {
        /// The number is met, so its other neighbours are safe.
        case clueFull(clue: Int)
        /// Every undecided neighbour has to be a mine.
        case clueNeedsAll(clue: Int)
        /// Two numbers that share neighbours settle this cell together.
        case overlap(first: Int, second: Int)
    }

    public struct Deduction: Equatable {
        public let cell: Int
        public let mine: Bool
        public let reason: Reason
    }

    public enum Step: Equatable {
        case deduce(Deduction)
        case contradiction
    }

    /// State per cell: -1 undecided, 1 mine, 0 safe. Numbered cells are 0.
    public static func next(_ b: Board, _ st: [Int], pairs: Bool) -> Step? {
        guard (1...8).contains(b.n),b.layout.count==b.n*b.n,
              b.layout.allSatisfy({(-1...8).contains($0)}),st.count==b.layout.count,
              st.allSatisfy({(-1...1).contains($0)}) else{return .contradiction}
        var live: [(cell: Int, hidden: [Int], need: Int)] = []
        for clue in b.clues {
            var hidden: [Int] = []
            var mines = 0
            for j in clue.around {
                if st[j] == -1 { hidden.append(j) } else if st[j] == 1 { mines += 1 }
            }
            let need = b.layout[clue.cell] - mines
            if need < 0 || need > hidden.count { return .contradiction }
            guard let first = hidden.first else { continue }
            if need == 0 { return .deduce(Deduction(cell: first, mine: false, reason: .clueFull(clue: clue.cell))) }
            if need == hidden.count { return .deduce(Deduction(cell: first, mine: true, reason: .clueNeedsAll(clue: clue.cell))) }
            live.append((clue.cell, hidden, need))
        }
        guard pairs else { return nil }
        for a in live {
            for c in live where a.cell != c.cell {
                let shared = a.hidden.filter { c.hidden.contains($0) }
                if shared.isEmpty { continue }
                let onlyA = a.hidden.filter { !c.hidden.contains($0) }
                let onlyC = c.hidden.count - shared.count
                // How many mines the shared cells can hold, given both numbers.
                let low = max(0, a.need - onlyA.count, c.need - onlyC)
                let high = min(shared.count, a.need, c.need)
                if low > high { return .contradiction }
                let reason = Reason.overlap(first: a.cell, second: c.cell)
                if high == 0 { return .deduce(Deduction(cell: shared[0], mine: false, reason: reason)) }
                if low == shared.count { return .deduce(Deduction(cell: shared[0], mine: true, reason: reason)) }
                if let cell = onlyA.first {
                    if a.need - low == 0 { return .deduce(Deduction(cell: cell, mine: false, reason: reason)) }
                    if a.need - high == onlyA.count { return .deduce(Deduction(cell: cell, mine: true, reason: reason)) }
                }
            }
        }
        return nil
    }

    /// Applies deductions until none is left. False on a contradiction.
    public static func propagate(_ b: Board, _ st: inout [Int], pairs: Bool = true) -> Bool {
        while let step = next(b, st, pairs: pairs) {
            switch step {
            case .contradiction: return false
            case .deduce(let d): st[d.cell] = d.mine ? 1 : 0
            }
        }
        return true
    }

    public static func startState(_ b: Board) -> [Int] { b.layout.map { $0 == open ? -1 : 0 } }

    /// Whether the numbers alone settle every cell at the given depth. Every step is forced,
    /// so a solved grid is also the only answer.
    public static func solves(_ b: Board, depth: Depth) -> Bool {
        var st = startState(b)
        while true {
            guard propagate(b, &st, pairs: depth >= .pair) else { return false }
            if !st.contains(-1) { return true }
            guard depth == .trial, let forced = tried(b, st) else { return false }
            st[forced.cell] = forced.value
        }
    }

    /// A cell where one of the two marks runs into a contradiction.
    public static func tried(_ b: Board, _ st: [Int]) -> (cell: Int, value: Int)? {
        for i in st.indices where st[i] == -1 {
            for v in [1, 0] {
                var trial = st
                trial[i] = v
                if !propagate(b, &trial) { return (i, 1 - v) }
            }
        }
        return nil
    }

    public static func countSolutions(_ b: Board, limit: Int = 2) -> Int {
        var count = 0
        func search(_ start: [Int]) {
            guard count < limit else { return }
            var st = start
            guard propagate(b, &st) else { return }
            guard let i = st.firstIndex(of: -1) else {
                count += 1
                return
            }
            for v in [1, 0] {
                var trial = st
                trial[i] = v
                search(trial)
            }
        }
        search(startState(b))
        return count
    }

    public static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let depth = depth(for: difficulty)
        var attempts = 0
        while true {
            attempts += 1
            let mines = Set(rng.shuffled(Array(0..<(n * n))).prefix(n * n / 4))
            var layout = (0..<(n * n)).map { i in
                mines.contains(i) ? open : neighbours(i, n: n).filter(mines.contains).count
            }
            guard solves(Board(n: n, layout: layout), depth: depth) else { continue }
            // Hide numbers while the grid can still be worked out at this depth.
            for i in rng.shuffled(layout.indices.filter { layout[$0] >= 0 }) {
                let k = layout[i]
                layout[i] = open
                if !solves(Board(n: n, layout: layout), depth: depth) { layout[i] = k }
            }
            // A deeper band must really need its extra step. The cap keeps generation bounded.
            if depth > .single, attempts < 40,
               solves(Board(n: n, layout: layout), depth: depth == .trial ? .pair : .single) { continue }
            return Puzzle(kind: .mineLogic, difficulty: difficulty, seed: seed, size: n,
                          givens: layout.map { $0 == open ? nil : 0 },
                          solution: layout.indices.map { mines.contains($0) ? 1 : 0 }, layout: layout)
        }
    }

    public static func isValidSolution(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        guard (1...8).contains(n),layout.count == n * n, s.count == n * n, layout.allSatisfy({ (-1...8).contains($0) }) else { return false }
        return s.indices.allSatisfy { i in
            guard layout[i] >= 0 else { return s[i] == 0 || s[i] == 1 }
            return s[i] == 0 && neighbours(i, n: n).filter { s[$0] == 1 }.count == layout[i]
        }
    }

    public static func board(_ p: Puzzle) -> Board { Board(n: p.size, layout: p.layout ?? []) }

    /// Numbers with too many mines, or the wrong count once every neighbour is marked.
    public static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let b = board(p)
        guard (1...8).contains(p.size),b.layout.count == p.cellCount,entries.count==p.cellCount else { return [] }
        var bad = Set<Int>()
        for clue in b.clues {
            let mines = clue.around.filter { entries[$0] == 1 }.count
            if mines > b.layout[clue.cell] || (clue.around.allSatisfy { entries[$0] != nil } && mines != b.layout[clue.cell]) {
                bad.insert(clue.cell)
            }
        }
        return bad
    }

}
