import Foundation

/// Experimental procedural parameter recipes for families where the legacy
/// generator mostly adds work rather than distinct reasoning. Not wired into
/// PuzzleGenerator, Atlas, Today, Odyssey or League. A recipe yields a
/// candidate, not a promised difficulty; a separate proof and validity gate
/// must certify its actual band. Existing V1 recipes remain frozen.
enum CalibrationMoveCandidates {
    static func candidate(kind: PuzzleKind, seed: UInt64) -> Puzzle? {
        var rng = SeededRandom(seed: seed)
        switch kind {
        case .pegSolitaire: return peg(seed: seed, rng: &rng)
        case .sowing: return sowing(seed: seed, twoRows: false, rng: &rng)
        case .storehouseSowing: return sowing(seed: seed, twoRows: true, rng: &rng)
        case .waterJugs: return jugs(seed: seed, rng: &rng)
        case .towerOfHanoi: return directHanoi(seed: seed, rng: &rng)
        default: return nil
        }
    }

    private static func directHanoi(seed: UInt64, rng: inout SeededRandom) -> Puzzle {
        let n = 3+rng.int(below: 3), target = rng.int(below: TowerOfHanoi.pegs)
        let other = rng.shuffled((0..<TowerOfHanoi.pegs).filter { $0 != target })
        var layout = [Int](repeating: -1, count: n*n)
        var givens = [Int?](repeating: 0, count: n*n)
        var solution = [Int](repeating: 0, count: n*n)
        for disc in 0..<n { layout[disc] = target; givens[disc] = nil; solution[disc] = target }
        // Two exposed small discs on different pegs create a simple legal
        // ordering problem. Larger discs already occupy the target.
        layout[0] = other[0]; layout[1] = other[1]
        layout[n] = 2+rng.int(below: 3); layout[n+1] = target
        return Puzzle(kind: .towerOfHanoi, difficulty: .beginner, seed: seed,
                      size: n, givens: givens, solution: solution, layout: layout)
    }

    private static func peg(seed: UInt64, rng: inout SeededRandom) -> Puzzle? {
        let shape = PegSolitaire.shape(for: .beginner)
        let n = shape.n, holes = shape.holes
        let lines = PegSolitaire.lines(n: n, holes: holes)
        let cells = holes.indices.filter { holes[$0] }
        let target = cells[rng.int(below: cells.count)]
        var present = [Bool](repeating: false, count: holes.count)
        present[target] = true
        // Small reverse-construction variants may need real choices or only
        // direct jumps; classify by reasoning, not this number.
        for _ in 0..<(2 + rng.int(below: 4)) {
            let options = lines.filter { present[$0.to] && !present[$0.from] && !present[$0.over] }
            guard !options.isEmpty else { return nil }
            let choice = options[rng.int(below: options.count)]
            present[choice.to] = false; present[choice.from] = true; present[choice.over] = true
        }
        return Puzzle(kind: .pegSolitaire, difficulty: .beginner, seed: seed, size: n,
                      givens: holes.map { $0 ? nil : 0 },
                      solution: holes.indices.map { $0 == target ? 1 : 0 },
                      layout: holes.indices.map { !holes[$0] ? 0 : (present[$0] ? 2 : 1) })
    }

    private static func sowing(seed: UInt64, twoRows: Bool, rng: inout SeededRandom) -> Puzzle? {
        let n = twoRows ? 4 : 3
        let path = twoRows ? StorehouseSowing.path(n) : Sowing.ring(n)
        let total = 3 + rng.int(below: 4)
        var counts = [Int](repeating: 0, count: path.count)
        let own = twoRows ? Array(StorehouseSowing.ownPits(n-1)) : Array(1..<path.count)
        // At least one active player's pit. The remaining seeds may be in
        // any legal pit, with a seeded tendency towards the store.
        counts[own[rng.int(below: own.count)]] += 1
        for _ in 1..<total {
            let choices = rng.unit() < 0.5 ? Array((path.count/2)..<path.count) : Array(1..<path.count)
            counts[choices[rng.int(below: choices.count)]] += 1
        }
        let plan = twoRows ? StorehouseSowing.fewestSowings(counts, budget: 24) : Sowing.fewestSowings(counts, budget: 24)
        guard let plan, !plan.isEmpty else { return nil }
        var layout = [Int](repeating: -1, count: n*n)
        var givens = [Int?](repeating: 0, count: n*n)
        var solution = [Int](repeating: 0, count: n*n)
        for (i,cell) in path.enumerated() { layout[cell] = counts[i]; givens[cell] = nil }
        // Actual shortest path used only to produce a feasible legal move
        // limit, as in V1; it never supplies the difficulty certificate.
        layout[path[0]] = plan.count + 3
        solution[path[0]] = total
        return Puzzle(kind: twoRows ? .storehouseSowing : .sowing, difficulty: .beginner, seed: seed,
                      size: n, givens: givens, solution: solution, layout: layout)
    }

    private static func jugs(seed: UInt64, rng: inout SeededRandom) -> Puzzle? {
        let large = 7 + rng.int(below: 4)
        let cap = [large, 3 + rng.int(below: 3), 2 + rng.int(below: 2)]
        let start = [large,0,0]
        var state = start, seen: Set<[Int]> = [start]
        for _ in 0..<(2 + rng.int(below: 4)) {
            var options = [[Int]]()
            for from in 0..<3 {
                for to in 0..<3 {
                    if let next = WaterJugs.pour(state, capacities: cap, from: from, to: to), !seen.contains(next) {
                        options.append(next)
                    }
                }
            }
            guard !options.isEmpty else { break }
            state = options[rng.int(below: options.count)]
            seen.insert(state)
        }
        guard state != start, let plan = WaterJugs.fewestPours(start, to: state, capacities: cap, budget: 24) else { return nil }
        return Puzzle(kind: .waterJugs, difficulty: .beginner, seed: seed, size: 3,
                      givens: [nil,nil,nil,0,0,0,0,0,0],
                      solution: state + [0,0,0,0,0,0],
                      layout: cap + start + [plan.count+2,0,0])
    }
}
