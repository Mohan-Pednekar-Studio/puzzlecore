import Foundation

/// Wire mark values are deliberately separate from the engine's enum raw
/// values: no negative numeric JSON tokens or platform-dependent coercion.
public enum ClueLoopWireMark: Int, Codable, Equatable, Sendable {
    case unset = 0, excluded = 1, selected = 2
    init(_ mark: ClueLoopMark) {
        switch mark {
        case .unset: self = .unset
        case .excluded: self = .excluded
        case .selected: self = .selected
        }
    }
    var engineMark: ClueLoopMark {
        switch self {
        case .unset: .unset
        case .excluded: .excluded
        case .selected: .selected
        }
    }
}

/// Neutral drawing/input projection. It describes the actual current board
/// only; the consumer adapts visual scale and focus, not its mechanics.
public struct ClueLoopPresentation: Encodable, Equatable, Sendable {
    public struct Vertex: Codable, Equatable, Sendable {
        public let id: Int
        public let x: Int
        public let y: Int
    }
    public let rows: Int
    public let columns: Int
    public let vertices: [Vertex]
    public let edges: [ClueLoopEdge]
    public let cells: [ClueLoopCell]
    public let clues: [Int?]
    public let fixed: [ClueLoopWireMark]
    public let marks: [ClueLoopWireMark]
    public let editableEdgeIDs: [Int]
    /// Direct, publicly observable clue/degree contradictions only. These
    /// are not a solution oracle or proof that all remaining moves succeed.
    public let clueConflicts: [Int]
    public let vertexConflicts: [Int]
    public let solved: Bool
    public let canUndo: Bool

    public init(session: ClueLoopSession) {
        rows = ClueLoopFence.rows
        columns = ClueLoopFence.columns
        vertices = (0..<ClueLoopFence.vertexCount).map {
            .init(id: $0, x: $0 % ClueLoopFence.vertexColumns, y: $0 / ClueLoopFence.vertexColumns)
        }
        edges = ClueLoopFence.edges
        cells = ClueLoopFence.cells
        clues = session.puzzle.clues
        fixed = session.puzzle.fixed.map(ClueLoopWireMark.init)
        marks = session.marks.map(ClueLoopWireMark.init)
        solved = session.isSolved
        canUndo = !session.inputs.isEmpty
        editableEdgeIDs = solved || session.inputs.count >= ClueLoopFenceWireV1.maximumHistoryActions
            ? [] : session.puzzle.fixed.indices.filter { session.puzzle.fixed[$0] == .unset }

        func counts(_ ids: [Int]) -> (selected: Int, unknown: Int) {
            (ids.filter { session.marks[$0] == .selected }.count,
             ids.filter { session.marks[$0] == .unset }.count)
        }
        clueConflicts = ClueLoopFence.cells.compactMap { cell in
            guard let clue = session.puzzle.clues[cell.id] else { return nil }
            let count = counts(cell.edges)
            return count.selected > clue || count.selected + count.unknown < clue ? cell.id : nil
        }
        vertexConflicts = ClueLoopFence.incident.indices.filter { vertex in
            let count = counts(ClueLoopFence.incident[vertex])
            return ![0, 2].contains { $0 >= count.selected && $0 <= count.selected + count.unknown }
        }
    }
}

/// Dedicated local-only transport. It is not a PracticeWire V1/V2 family,
/// does not modify the shared capability descriptor, and has no occurrence,
/// account, timer, reward, payment, competitive or network context.
public enum ClueLoopFenceWireV1 {
    public static let family = "clueLoopFence"
    public static let schemaVersion = 1
    public static let maximumHistoryActions = 4096
    // 4096 compact [edge,mark] tuples need at most 28,672 bytes plus a small
    // identity envelope; whitespace or escaped keys are still byte-bounded.
    public static let maximumRequestBytes = 32768
    public static let maximumResponseBytes = 65536

    private typealias Value = StrictPracticeJSON.Value
    private typealias Parser = StrictPracticeJSON.Parser
    private struct Capabilities: Encodable {
        let family = ClueLoopFenceWireV1.family
        let schemaVersion = ClueLoopFenceWireV1.schemaVersion
        let recipeVersion = ClueLoopFence.recipeVersion
        let supportedDifficulties = ClueLoopFence.supportedDifficulties
        let rows = ClueLoopFence.rows
        let columns = ClueLoopFence.columns
        let markEncoding = ["unset": 0, "excluded": 1, "selected": 2]
        let maximumHistoryActions = ClueLoopFenceWireV1.maximumHistoryActions
        let maximumRequestBytes = ClueLoopFenceWireV1.maximumRequestBytes
        let maximumResponseBytes = ClueLoopFenceWireV1.maximumResponseBytes
    }
    private struct Board: Encodable {
        let family = ClueLoopFenceWireV1.family
        let schemaVersion = ClueLoopFenceWireV1.schemaVersion
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let history: [[Int]]
        let board: ClueLoopPresentation
        init(_ session: ClueLoopSession) {
            recipeVersion = session.puzzle.recipeVersion
            difficulty = session.puzzle.difficulty
            seed = String(session.puzzle.seed)
            history = session.inputs.map { [$0.edge, ClueLoopWireMark($0.mark).rawValue] }
            board = .init(session: session)
        }
    }
    private static func error(_ name: String) -> Data {
        Data("{\"error\":\"\(name)\",\"schemaVersion\":1}".utf8)
    }
    private static func encode<T: Encodable>(_ payload: T) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(payload), data.count <= maximumResponseBytes
        else { return error("responseTooLarge") }
        return data
    }
    private static func input(_ raw: Value) -> ClueLoopInput? {
        guard case .array(let pair) = raw, pair.count == 2,
              case .integer(let edge) = pair[0], ClueLoopFence.edges.indices.contains(edge),
              case .integer(let mark) = pair[1], let wire = ClueLoopWireMark(rawValue: mark)
        else { return nil }
        return .init(edge: edge, mark: wire.engineMark)
    }
    public static func handle(_ data: Data) -> Data {
        guard data.count <= maximumRequestBytes else { return error("requestTooLarge") }
        // Cap integer tokens to the common signed 32-bit range so malformed
        // numeric requests fail identically on native and wasm32. Seeds remain UInt64 strings.
        var parser = Parser(bytes: Array(data), maximumArrayElements: maximumHistoryActions,
                            maximumInteger: Int(Int32.max))
        guard case .object(let object)? = parser.document(),
              case .integer(let schema)? = object["schemaVersion"],
              case .string(let familyName)? = object["family"], familyName == family,
              case .string(let operation)? = object["operation"]
        else { return error("invalidRequest") }
        guard schema == schemaVersion else { return error("unsupportedSchema") }
        let prefix: Set<String> = ["schemaVersion", "family", "operation"]
        if operation == "capabilities" {
            guard Set(object.keys) == prefix else { return error("invalidRequest") }
            return encode(Capabilities())
        }
        let identity = prefix.union(["recipeVersion", "difficulty", "seed"])
        let expected: Set<String>
        switch operation {
        case "generate": expected = identity
        case "open", "undo", "restart": expected = identity.union(["history"])
        case "mark": expected = identity.union(["history", "input"])
        default: return error("invalidRequest")
        }
        guard Set(object.keys) == expected,
              case .integer(let recipe)? = object["recipeVersion"],
              case .string(let difficultyName)? = object["difficulty"],
              let difficulty = Difficulty(rawValue: difficultyName),
              case .string(let seedText)? = object["seed"], seedText.utf8.count <= 20,
              let seed = UInt64(seedText), String(seed) == seedText
        else { return error("invalidRequest") }
        guard recipe == ClueLoopFence.recipeVersion else { return error("unsupportedRecipe") }
        guard ClueLoopFence.supportedDifficulties.contains(difficulty) else { return error("unsupportedDifficulty") }
        guard let puzzle = ClueLoopFence.replay(recipeVersion: recipe, difficulty: difficulty, seed: seed)
        else { return error("generationUnavailable") }
        var session = ClueLoopSession(puzzle: puzzle)
        if operation == "generate" { return encode(Board(session)) }
        // Replay history before performing any requested action. The wire is
        // stateless; a consumer must atomically persist the accepted candidate.
        guard case .array(let history)? = object["history"], history.count <= maximumHistoryActions
        else { return error("invalidInput") }
        for item in history {
            guard let action = input(item), session.apply(action) else { return error("invalidInput") }
        }
        switch operation {
        case "open": break
        case "mark":
            guard let raw = object["input"], let action = input(raw) else { return error("invalidInput") }
            guard session.apply(action) else { return error("moveUnavailable") }
        case "undo":
            guard session.undo() else { return error("moveUnavailable") }
        case "restart":
            session.restart()
        default: return error("invalidRequest")
        }
        return encode(Board(session))
    }
}
