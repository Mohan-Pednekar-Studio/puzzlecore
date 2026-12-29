import PuzzleMechanics
import Foundation

/// A puzzle one player hands another: the recipe, not the board, so it stays small and nobody can
/// send a doctored grid. Both devices build the same puzzle from it.
public struct SharedPuzzle: Codable, Hashable, Sendable {
    public let kind: PuzzleKind
    public let difficulty: Difficulty
    public let seed: UInt64
    public let size: Int?
    public let version: Int

    /// Friend play sticks to the levels everyone can play for free, so it is never a way past
    /// Photons or a subscription.
    public static let levels: [Difficulty] = [.beginner, .easy, .medium]

    public init(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64, size: Int? = nil,
                version: Int = PuzzleGenerator.currentVersion) {
        self.kind = kind
        self.difficulty = difficulty
        self.seed = seed
        self.size = size
        self.version = version
    }

    /// Nil for a puzzle above the free levels.
    public init?(sharing puzzle: Puzzle) {
        guard PuzzleKind.releasedKindsV1.contains(puzzle.kind),
              Self.levels.contains(puzzle.difficulty) else { return nil }
        if let recipe = puzzle.calibratedRecipe {
            // The accepted V2 seed and actual free band reproduce the
            // board, never a V1 recipe or an independently regenerated board.
            guard recipe.version == CalibratedPuzzleGenerator.version,
                  CalibratedPuzzleGenerator.supports(puzzle.difficulty,for:puzzle.kind)
            else { return nil }
            self.init(kind:puzzle.kind,difficulty:puzzle.difficulty,seed:puzzle.seed,version:recipe.version)
        } else {
            self.init(kind: puzzle.kind, difficulty: puzzle.difficulty, seed: puzzle.seed,
                      size: PuzzleGenerator.supportedSizes(puzzle.kind).contains(puzzle.size) ? puzzle.size : nil,
                      version: 1)
        }
    }

    public static func random(kind: PuzzleKind, difficulty: Difficulty) -> SharedPuzzle {
        SharedPuzzle(kind: kind, difficulty: difficulty, seed: UInt64.random(in: 1...UInt64.max))
    }

    /// Calibrated friend creation must accept a genuine free-tier board
    /// first. Its final accepted seed, not an arbitrary request seed, is
    /// what is shared. Not used by V1 creation routes.
    public static func randomCalibrated(kind: PuzzleKind, difficulty: Difficulty) -> SharedPuzzle? {
        guard PuzzleKind.releasedKindsV1.contains(kind), levels.contains(difficulty),
              let board = CalibratedPuzzleGenerator.generate(kind:kind,difficulty:difficulty,
                    seed:UInt64.random(in:1...UInt64.max)) else { return nil }
        return SharedPuzzle(sharing:board)
    }

    /// Whether this app understands the recipe. Unknown versions are refused,
    /// and V2 seeds must additionally pass exact replay at admission.
    public var isPlayable: Bool {
        guard PuzzleKind.releasedKindsV1.contains(kind), Self.levels.contains(difficulty) else { return false }
        if version == 1 {
            return size.map { PuzzleGenerator.supportedSizes(kind).contains($0) } ?? true
        }
        if version == CalibratedPuzzleGenerator.version {
            return size == nil && CalibratedPuzzleGenerator.supports(difficulty,for:kind)
        }
        return false
    }

    public func puzzle() -> Puzzle? {
        guard isPlayable else { return nil }
        if version == CalibratedPuzzleGenerator.version {
            return CalibratedPuzzleGenerator.replay(kind:kind,difficulty:difficulty,seed:seed)
        }
        return PuzzleGenerator.generate(kind:kind,difficulty:difficulty,seed:seed,size:size,version:1)
    }
}
