import Foundation

/// Versioned, product-neutral JSON boundary for a future JNI or native consumer.
/// It never handles accounts, user progress, purchases or competitive admission.
/// Generation is synchronous and must be scheduled off the consumer's UI thread.
public enum PuzzleWire {
    public static let schemaVersion = 1
    public static let maximumRequestBytes = 4096

    public enum Operation: String, Codable, Sendable { case generate, replay }
    public enum Recipe: String, Codable, Sendable { case legacyV1, calibratedV2, singularV2 }
    public enum ErrorCode: String, Codable, Sendable {
        case requestTooLarge, invalidRequest, unsupportedSchema, invalidSeed, unsupportedSize
        case unsupportedDifficulty, unsupportedOperation, unavailable
    }

    public struct Request: Codable, Sendable {
        public let schemaVersion: Int
        public let operation: Operation
        public let recipe: Recipe
        public let kind: PuzzleKind
        public let difficulty: Difficulty
        /// Canonical unsigned decimal. Never a JSON number or floating point.
        public let seed: String
        public let size: Int?

        public init(operation: Operation, recipe: Recipe, kind: PuzzleKind,
                    difficulty: Difficulty, seed: String, size: Int? = nil,
                    schemaVersion: Int = PuzzleWire.schemaVersion) {
            self.schemaVersion = schemaVersion
            self.operation = operation
            self.recipe = recipe
            self.kind = kind
            self.difficulty = difficulty
            self.seed = seed
            self.size = size
        }
    }

    public struct Provenance: Codable, Equatable, Sendable {
        public let version: Int
        public let proofVersion: Int
        public let source: CalibratedPuzzleRecipe.Source
        public let sourceDifficulty: Difficulty
        public let sourceSeed: String

        init(_ recipe: CalibratedPuzzleRecipe) {
            version = recipe.version
            proofVersion = recipe.proofVersion
            source = recipe.source
            sourceDifficulty = recipe.sourceDifficulty
            sourceSeed = String(recipe.sourceSeed)
        }
    }

    public struct Board: Codable, Equatable, Sendable {
        public let id: String
        public let kind: PuzzleKind
        public let difficulty: Difficulty
        /// Use this accepted seed to replay exactly, not the requested root.
        public let seed: String
        public let size: Int
        public let givens: [Int?]
        public let solution: [Int]
        public let inequalities: [Inequality]
        public let rowClues: [[Int]]
        public let columnClues: [[Int]]
        public let layout: [Int]?
        public let cages: [Cage]?
        public let calibratedRecipe: Provenance?

        init(_ board: Puzzle) {
            id = board.id
            kind = board.kind
            difficulty = board.difficulty
            seed = String(board.seed)
            size = board.size
            givens = board.givens
            solution = board.solution
            inequalities = board.inequalities
            rowClues = board.rowClues
            columnClues = board.columnClues
            layout = board.layout
            cages = board.cages
            calibratedRecipe = board.calibratedRecipe.map(Provenance.init)
        }
    }

    public struct Response: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let board: Board?
        public let error: ErrorCode?

        private init(board: Board?, error: ErrorCode?) {
            self.schemaVersion = PuzzleWire.schemaVersion
            self.board = board
            self.error = error
        }

        fileprivate static func succeeded(_ board: Puzzle) -> Self {
            Self(board: Board(board), error: nil)
        }

        fileprivate static func rejected(_ error: ErrorCode) -> Self {
            Self(board: nil, error: error)
        }
    }

    /// The typed API and JSON wrapper use the same deterministic validation.
    /// No malformed caller-supplied board is passed to the mechanical solver.
    public static func execute(_ request: Request) -> Response {
        guard request.schemaVersion == schemaVersion else { return .rejected(.unsupportedSchema) }
        guard request.seed.utf8.count <= 20, let seed = UInt64(request.seed),
              String(seed) == request.seed else { return .rejected(.invalidSeed) }
        if let size = request.size {
            guard request.recipe == .legacyV1,
                  PuzzleGenerator.supportedSizes(request.kind).contains(size) else {
                return .rejected(.unsupportedSize)
            }
        }

        let puzzle: Puzzle?
        switch request.recipe {
        case .legacyV1:
            puzzle = PuzzleGenerator.generate(kind: request.kind, difficulty: request.difficulty,
                                              seed: seed, size: request.size, version: 1)
        case .calibratedV2:
            guard CalibratedPuzzleGenerator.supports(request.difficulty, for: request.kind) else {
                return .rejected(.unsupportedDifficulty)
            }
            switch request.operation {
            case .generate:
                puzzle = CalibratedPuzzleGenerator.generate(kind: request.kind, difficulty: request.difficulty, seed: seed)
            case .replay:
                puzzle = CalibratedPuzzleGenerator.replay(kind: request.kind, difficulty: request.difficulty, seed: seed)
            }
        case .singularV2:
            // Exclusive deep-proof generation is a separately budgeted prewarming
            // task. The bridge only replays an already accepted root seed.
            guard request.operation == .replay else { return .rejected(.unsupportedOperation) }
            guard request.kind == .nonogram, request.difficulty == .expert else {
                return .rejected(.unsupportedDifficulty)
            }
            puzzle = CalibratedSingularGenerator.replay(kind: request.kind, seed: seed)
        }
        guard let puzzle, request.operation != .replay || puzzle.seed == seed else {
            return .rejected(.unavailable)
        }
        return .succeeded(puzzle)
    }

    /// Strictly bounded UTF-8 JSON input. Outputs stable keys and errors, not
    /// exceptions or platform-specific diagnostic strings. No solution claim
    /// here is authoritative for a competitive mode.
    public static func handle(_ data: Data) -> Data {
        let response: Response
        if data.count > maximumRequestBytes {
            response = .rejected(.requestTooLarge)
        } else if let request = try? JSONDecoder().decode(Request.self, from: data) {
            response = execute(request)
        } else {
            response = .rejected(.invalidRequest)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // All fields are finite integers, strings or enums. The fallback is
        // defensive and remains protocol-shaped without disclosing errors.
        return (try? encoder.encode(response))
            ?? Data("{\"error\":\"unavailable\",\"schemaVersion\":1}".utf8)
    }
}
