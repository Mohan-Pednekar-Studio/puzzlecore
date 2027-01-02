import Foundation

/// Experimental recipe profile derived from exact independent measurements
/// and fresh seed-admission trials. Not selected by PuzzleGenerator.currentVersion
/// or public/authoritative game modes. The profile is versioned and independent of the
/// historical V1 nominal tier catalogue. No puzzle boards or seed answers
/// are stored here; only generation parameter preferences.
public enum CalibratedPuzzleGenerator {
    public static let version = 2
    private enum Source: Sendable {
        case legacy(Difficulty), variant

        var provenance: CalibratedPuzzleRecipe.Source {
            switch self { case .legacy: .legacy; case .variant: .proceduralVariant }
        }

        func board(kind: PuzzleKind, seed: UInt64) -> Puzzle? {
            switch self {
            case .legacy(let level): PuzzleGenerator.generate(kind: kind, difficulty: level, seed: seed, version: 1)
            case .variant: CalibrationMoveCandidates.candidate(kind: kind, seed: seed)
            }
        }
    }

    // Evidence: d624b352 1,200-board corpus; fb365f3c independent
    // 156 recipe admission trials, followed by 219 versioned replay trials.
    // Require both admission and all three replay trials to succeed. The
    // single incomplete Queens Galactic pair remains a research candidate.
    // Knight and Nonogram Cosmic subsequently passed 6/6 each with
    // offline prewarming (95cee07d rare trial). Still not a live rollout.
    private static let profile: [PuzzleKind: [Difficulty: [Source]]] = [
        .sudoku: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)],
            .easy: [.legacy(.medium), .legacy(.hard), .legacy(.expert)],
            .medium: [.legacy(.expert), .legacy(.hard)],
        ],
        .latinSquare: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)],
            .easy: [.legacy(.expert), .legacy(.hard), .legacy(.medium)],
        ],
        .shapeFit: [
            .easy: [.legacy(.easy)],
            .medium: [.legacy(.easy), .legacy(.beginner), .legacy(.medium)],
        ],
        .knightsTour: [
            .expert: [.legacy(.hard)],
            .beginner: [.legacy(.beginner)],
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.beginner)],
            .medium: [.legacy(.hard), .legacy(.expert)],
            .hard: [.legacy(.expert), .legacy(.hard)],
        ],
        .skyscrapers: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.hard), .legacy(.expert)],
            .easy: [.legacy(.easy), .legacy(.expert), .legacy(.hard), .legacy(.beginner)],
            .medium: [.legacy(.medium), .legacy(.easy), .legacy(.expert)],
            .hard: [.legacy(.hard), .legacy(.medium), .legacy(.expert)],
            .expert: [.legacy(.expert)],
        ],
        .cageMath: [
            .beginner: [.legacy(.beginner)],
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert), .legacy(.beginner)],
            .medium: [.legacy(.medium), .legacy(.expert), .legacy(.hard)],
            .hard: [.legacy(.hard), .legacy(.expert), .legacy(.medium)],
        ],
        .futoshiki: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)],
            .easy: [.legacy(.medium), .legacy(.hard), .legacy(.expert)],
            .medium: [.legacy(.expert), .legacy(.hard)],
            .hard: [.legacy(.hard), .legacy(.expert)],
        ],
        .magicSquare: [
            .beginner: [.legacy(.beginner), .legacy(.easy)],
            .easy: [.legacy(.medium), .legacy(.expert), .legacy(.easy)],
            .medium: [.legacy(.hard)],
            .hard: [.legacy(.hard)],
            .expert: [.legacy(.hard)],
        ],
        .sowing: [
            .beginner: [.legacy(.easy), .variant, .legacy(.beginner)],
            .easy: [.variant, .legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)],
        ],
        .storehouseSowing: [
            .beginner: [.variant, .legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)],
            .easy: [.variant, .legacy(.beginner), .legacy(.medium), .legacy(.easy), .legacy(.hard), .legacy(.expert)],
        ],
        .kropki: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)],
            .easy: [.legacy(.hard), .legacy(.expert), .legacy(.medium), .legacy(.easy)],
            .medium: [.legacy(.expert), .legacy(.hard)],
        ],
        .lightUp: [
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.beginner), .legacy(.expert)],
            .medium: [.legacy(.hard), .legacy(.expert)],
        ],
        .takuzu: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)],
            .medium: [.legacy(.hard), .legacy(.expert)],
            .hard: [.legacy(.hard), .legacy(.expert)],
            .expert: [.legacy(.expert)],
        ],
        .maze: [
            .beginner: [.legacy(.beginner), .legacy(.easy)],
            .easy: [.legacy(.medium), .legacy(.hard), .legacy(.expert), .legacy(.easy), .legacy(.beginner)],
        ],
        .queens: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.hard)],
            .easy: [.legacy(.medium), .legacy(.hard), .legacy(.expert)],
            .medium: [.legacy(.medium), .legacy(.hard), .legacy(.expert)],
        ],
        .towerOfHanoi: [
            .easy: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert)],
            .beginner: [.variant],
        ],
        .jigsawSudoku: [
            .beginner: [.legacy(.beginner)],
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.hard)],
            .medium: [.legacy(.hard)],
            .hard: [.legacy(.expert), .legacy(.hard)],
        ],
        .loneNumbers: [
            .easy: [.legacy(.beginner), .legacy(.hard), .legacy(.expert), .legacy(.easy), .legacy(.medium)],
            .medium: [.legacy(.medium), .legacy(.easy)],
        ],
        .nonogram: [
            .expert: [.legacy(.expert)],
            .beginner: [.legacy(.easy), .legacy(.beginner), .legacy(.medium)],
            .easy: [.legacy(.medium), .legacy(.beginner), .legacy(.hard), .legacy(.easy), .legacy(.expert)],
            .medium: [.legacy(.hard), .legacy(.expert)],
            .hard: [.legacy(.hard), .legacy(.expert)],
        ],
        .pegSolitaire: [
            .beginner: [.variant],
            .easy: [.variant, .legacy(.beginner)],
            .medium: [.variant, .legacy(.beginner)],
        ],
        .mapColouring: [
            .beginner: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert)],
            .easy: [.legacy(.expert), .legacy(.hard)],
        ],
        .waterJugs: [
            .beginner: [.variant],
            .easy: [.variant, .legacy(.easy), .legacy(.medium), .legacy(.beginner), .legacy(.hard)],
        ],
        .sumCages: [
            .beginner: [.legacy(.beginner)],
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.expert), .legacy(.hard)],
            .medium: [.legacy(.hard), .legacy(.medium), .legacy(.expert)],
            .hard: [.legacy(.expert), .legacy(.hard)],
        ],
        .mineLogic: [
            .beginner: [.legacy(.beginner), .legacy(.easy)],
            .easy: [.legacy(.easy), .legacy(.medium), .legacy(.beginner)],
        ],
        .slidingTiles: [
            .beginner: [.legacy(.beginner), .legacy(.easy)],
            .easy: [.legacy(.easy), .legacy(.beginner)],
        ],
    ]

    public static func availableDifficulties(for kind: PuzzleKind) -> [Difficulty] {
        (profile[kind]?.keys.map { $0 } ?? []).sorted()
    }

    public static func supports(_ difficulty: Difficulty, for kind: PuzzleKind) -> Bool {
        !(profile[kind]?[difficulty] ?? []).isEmpty
    }

    private static func source(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64) -> Source? {
        guard let sources = profile[kind]?[difficulty], !sources.isEmpty else { return nil }
        var rng = SeededRandom(seed: Seeds.combine(seed, 0x535243))
        return sources.count == 1 || rng.int(below: 4) != 0
            ? sources[0] : sources[1+rng.int(below: sources.count-1)]
    }

    /// Optional by design. A generation miss must be handled before a ranked
    /// attempt, purchase, daily obligation or journey node is issued. Never
    /// return a puzzle from a different actual band. Call off the UI thread.
    public static func generate(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64) -> Puzzle? {
        find(kind: kind, difficulty: difficulty, seed: seed, attempts: 32)
    }

    /// Rare Cosmic source recipes passed six additional independent
    /// offline-prewarming trials each, but one used 93 candidates. Do not
    /// stretch an interactive admission: this producer runs before offering
    /// a day/league board. It keeps each candidate chunk bounded to 32.
    public static func prepare(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64) -> Puzzle? {
        let rare = difficulty == .expert && [.knightsTour,.nonogram].contains(kind)
        for chunk in 0..<(rare ? 4 : 1) {
            let chunkSeed = chunk == 0 ? seed : Seeds.combine(seed,UInt64(chunk))
            if let board = find(kind:kind,difficulty:difficulty,seed:chunkSeed,attempts:32) { return board }
        }
        return nil
    }

    /// For an already accepted versioned seed, do not silently advance to a
    /// different board when reloading or comparing a shared challenge.
    public static func replay(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64) -> Puzzle? {
        find(kind: kind, difficulty: difficulty, seed: seed, attempts: 1)
    }

    private static func find(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64, attempts: Int) -> Puzzle? {
        guard supports(difficulty, for: kind) else { return nil }
        guard let found = CertifiedCandidateSearch.search(kind: kind, requested: difficulty, seed: seed,
                                                          maximumCandidates: attempts, candidate: { attempt in
            source(kind: kind, difficulty: difficulty, seed: attempt)?.board(kind: kind, seed: attempt)
        }), let provenance = source(kind: kind, difficulty: difficulty, seed: found.reproductionSeed)
        else { return nil }
        return found.materialized(source: provenance.provenance)
    }
}
