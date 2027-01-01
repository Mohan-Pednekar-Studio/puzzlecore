import Foundation

/// A five-row number pyramid. Stones are stored apex first: row `r` holds
/// `r + 1` stones, and every stone above the base is the sum of the two it
/// rests on.
public struct NumberPyramidPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let givens: [Int?]
    /// The one board the givens allow, for hints.
    public let solution: [Int]

    /// Actual rule satisfaction, independent of the stored solution.
    public func isSolved(_ entries: [Int?]) -> Bool {
        guard entries.count == givens.count,
              entries.allSatisfy({ ($0 ?? 0) > 0 && ($0 ?? 0) <= NumberPyramidGenerator.maximumValue }),
              zip(givens, entries).allSatisfy({ $0 == nil || $0 == $1 }) else { return false }
        return conflicts(entries).isEmpty
    }

    /// Stones belonging to a completely filled sum that does not add up.
    public func conflicts(_ entries: [Int?]) -> Set<Int> {
        guard entries.count == givens.count else { return [] }
        var wrong = Set<Int>()
        for sum in NumberPyramidGenerator.sums {
            guard let top = entries[sum[0]], let left = entries[sum[1]], let right = entries[sum[2]] else { continue }
            let (total, overflow) = left.addingReportingOverflow(right)
            if overflow || total != top { wrong.formUnion(sum) }
        }
        return wrong
    }
}

/// Two bands, told apart by reasoning rather than size: in `beginner` some sum
/// always has exactly one missing stone; in `easy` that chain stalls and the
/// player must carry one unknown through the sums to pin it down.
public enum NumberPyramidGenerator {
    public static let recipeVersion = 1
    public static let rows = 5
    public static let cellCount = rows * (rows + 1) / 2
    /// The apex when every base stone is 9.
    public static let maximumValue = 9 << (rows - 1)
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy]
    /// `[stone, lower left, lower right]` for every stone above the base.
    public static let sums: [[Int]] = (0..<(rows - 1)).flatMap { row in
        (0...row).map { column in
            let top = row * (row + 1) / 2 + column
            return [top, top + row + 1, top + row + 2]
        }
    }

    public static func generate(difficulty: Difficulty, seed: UInt64) -> NumberPyramidPuzzle? {
        guard supportedDifficulties.contains(difficulty) else { return nil }
        let depth = difficulty == .beginner ? 0 : 1
        var rng = SeededRandom(seed: Seeds.combine(seed, Seeds.code(for: "number-pyramid"),
                                                   Seeds.code(for: difficulty)))
        for _ in 0..<200 {
            var solution = [Int](repeating: 0, count: cellCount)
            for stone in (cellCount - rows)..<cellCount { solution[stone] = 1 + rng.int(below: 9) }
            for sum in sums.reversed() { solution[sum[0]] = solution[sum[1]] + solution[sum[2]] }
            var given = Set(0..<cellCount)
            for stone in rng.shuffled(Array(0..<cellCount)) {
                given.remove(stone)
                if !determines(given) || reasoningDepth(given) > depth { given.insert(stone) }
            }
            guard reasoningDepth(given) == depth else { continue }
            return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty,
                         givens: (0..<cellCount).map { given.contains($0) ? solution[$0] : nil },
                         solution: solution)
        }
        return nil
    }

    public static func replay(recipeVersion version: Int, difficulty: Difficulty, seed: UInt64) -> NumberPyramidPuzzle? {
        guard version == recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }

    /// Everything reachable by repeatedly completing a sum with one gap.
    static func closure(_ start: Set<Int>) -> Set<Int> {
        var known = start
        var changed = true
        while changed {
            changed = false
            for sum in sums where sum.filter({ known.contains($0) }).count == 2 {
                known.formUnion(sum)
                changed = true
            }
        }
        return known
    }

    /// 0: plain sums finish it. 1: one assumed stone lets them finish. 2: more.
    static func reasoningDepth(_ given: Set<Int>) -> Int {
        let reached = closure(given)
        if reached.count == cellCount { return 0 }
        let oneMore = (0..<cellCount).contains {
            !reached.contains($0) && closure(reached.union([$0])).count == cellCount
        }
        return oneMore ? 1 : 2
    }

    /// Every stone is a fixed combination of the base, so the clues admit one
    /// solution exactly when their combinations have full rank.
    static func determines(_ given: Set<Int>) -> Bool {
        var combination = [[Int]](repeating: [Int](repeating: 0, count: rows), count: cellCount)
        for column in 0..<rows { combination[cellCount - rows + column][column] = 1 }
        for sum in sums.reversed() {
            combination[sum[0]] = zip(combination[sum[1]], combination[sum[2]]).map { $0 + $1 }
        }
        var matrix = given.sorted().map { combination[$0] }
        var rank = 0
        for column in 0..<rows {
            guard let pivot = (rank..<matrix.count).first(where: { matrix[$0][column] != 0 }) else { continue }
            matrix.swapAt(rank, pivot)
            for row in (rank + 1)..<matrix.count where matrix[row][column] != 0 {
                let factor = matrix[row][column]
                matrix[row] = zip(matrix[row], matrix[rank]).map { $0 * matrix[rank][column] - $1 * factor }
                let divisor = matrix[row].reduce(0) { greatestCommonDivisor($0, abs($1)) }
                if divisor > 1 { matrix[row] = matrix[row].map { $0 / divisor } }
            }
            rank += 1
        }
        return rank == rows
    }

    private static func greatestCommonDivisor(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : greatestCommonDivisor(b, a % b)
    }
}
