import Foundation

/// A maze of concentric rings with one way from the outer entrance to the
/// centre: its open passages form a spanning tree. Cell ring × 12 + sector lies
/// on ring 0 (outermost) to 4, sector 0...11 clockwise from the top; the last
/// number is the centre.
package enum RingMaze {
    static let rings = 5
    static let sectors = 12
    static let centre = rings * sectors
    static let entrance = 0

    static func neighbours(_ cell: Int) -> [Int] {
        if cell == centre { return (0..<sectors).map { (rings - 1) * sectors + $0 } }
        let ring = cell / sectors, sector = cell % sectors
        var result = [ring * sectors + (sector + 1) % sectors, ring * sectors + (sector + sectors - 1) % sectors]
        if ring > 0 { result.append(cell - sectors) }
        result.append(ring < rings - 1 ? cell + sectors : centre)
        return result
    }

    /// Open neighbours of every cell, by randomised depth-first search.
    static func carve(_ rng: inout SeededRandom) -> [[Int]] {
        var open = [[Int]](repeating: [], count: centre + 1)
        var seen: Set<Int> = [entrance], stack = [entrance]
        while let cell = stack.last {
            // The centre is an end: nothing is carved onward from it.
            let next = cell == centre ? [] : neighbours(cell).filter { !seen.contains($0) }
            guard !next.isEmpty else { stack.removeLast(); continue }
            let chosen = next[rng.int(below: next.count)]
            open[cell].append(chosen)
            open[chosen].append(cell)
            seen.insert(chosen)
            stack.append(chosen)
        }
        return open.map { $0.sorted() }
    }

    /// For each cell, the next one on its way to the centre.
    static func towardsCentre(_ open: [[Int]]) -> [Int] {
        var next = [Int](repeating: centre, count: open.count)
        var seen: Set<Int> = [centre], queue = [centre]
        while !queue.isEmpty {
            let cell = queue.removeFirst()
            for other in open[cell] where seen.insert(other).inserted {
                next[other] = cell
                queue.append(other)
            }
        }
        return next
    }

    static func route(_ open: [[Int]]) -> [Int] {
        let next = towardsCentre(open)
        var path = [entrance]
        while let last = path.last, last != centre, path.count <= open.count { path.append(next[last]) }
        return path
    }

    /// The first maze of the seed whose way in is long enough to be worth tracing.
    static func generate(seed: UInt64) -> [[Int]] {
        var rng = SeededRandom(seed: seed)
        var open = carve(&rng)
        for _ in 0..<64 where route(open).count < 20 { open = carve(&rng) }
        return open
    }
}

public struct RingMazePuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    /// Open neighbours of each cell.
    public let open: [[Int]]
}

public enum RingMazeGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner]
    public static let rings = RingMaze.rings
    public static let sectors = RingMaze.sectors
    public static let centre = RingMaze.centre
    public static let entrance = RingMaze.entrance
    public static func generate(difficulty: Difficulty, seed: UInt64) -> RingMazePuzzle? {
        guard supportedDifficulties.contains(difficulty) else { return nil }
        return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty,
                     open: RingMaze.generate(seed: seed))
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> RingMazePuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

public struct RingMazeSession: Sendable {
    public let puzzle: RingMazePuzzle
    /// The trail from the entrance to where the player stands.
    public private(set) var path = [RingMaze.entrance]
    public init(puzzle: RingMazePuzzle) { self.puzzle = puzzle }
    public var solved: Bool { path.last == RingMaze.centre }
    public var legal: [Int] { solved ? [] : puzzle.open[path[path.count - 1]] }
    /// The next cell on the way to the centre.
    public var hint: Int? { solved ? nil : RingMaze.towardsCentre(puzzle.open)[path[path.count - 1]] }

    /// Steps into an open neighbour; stepping back shortens the trail.
    public mutating func move(to cell: Int) -> Bool {
        guard legal.contains(cell) else { return false }
        if path.count > 1, path[path.count - 2] == cell { path.removeLast() } else { path.append(cell) }
        return true
    }
}
