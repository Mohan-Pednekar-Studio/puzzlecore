import Foundation

/// Dedicated local-only transport. It is not a PracticeWire V1/V2 family,
/// does not modify the shared capability descriptor, and has no occurrence,
/// account, timer, reward, payment, competitive or network context.
public enum BridgeNetworkWireV1 {
    public static let family = "bridgeNetwork"
    public static let schemaVersion = 1
    public static let maximumHistoryActions = BridgeNetwork.maximumHistoryActions
    // 4096 compact [edge,count] tuples need at most 28,672 bytes plus a small
    // identity envelope; whitespace or escaped keys are still byte-bounded.
    public static let maximumRequestBytes = 32768
    public static let maximumResponseBytes = 65536

    private typealias Value = StrictPracticeJSON.Value
    private typealias Parser = StrictPracticeJSON.Parser
    private struct Capabilities: Encodable {
        let family = BridgeNetworkWireV1.family
        let schemaVersion = BridgeNetworkWireV1.schemaVersion
        let recipeVersion = BridgeNetwork.recipeVersion
        let supportedDifficulties = BridgeNetwork.supportedDifficulties
        let size = BridgeNetwork.size
        let countEncoding = ["none": 0, "single": 1, "double": 2]
        let maximumHistoryActions = BridgeNetworkWireV1.maximumHistoryActions
        let maximumRequestBytes = BridgeNetworkWireV1.maximumRequestBytes
        let maximumResponseBytes = BridgeNetworkWireV1.maximumResponseBytes
    }
    private struct Board: Encodable {
        let family = BridgeNetworkWireV1.family
        let schemaVersion = BridgeNetworkWireV1.schemaVersion
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let history: [[Int]]
        let board: BridgeNetworkPresentation
        init(_ session: BridgeNetworkSession) {
            recipeVersion = session.puzzle.recipeVersion
            difficulty = session.puzzle.difficulty
            seed = String(session.puzzle.seed)
            history = session.inputs.map { [$0.edge, $0.count] }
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
    private static func input(_ raw: Value, puzzle: BridgeNetworkPuzzle) -> BridgeNetworkInput? {
        guard case .array(let pair) = raw, pair.count == 2,
              case .integer(let edge) = pair[0], puzzle.edges.indices.contains(edge),
              case .integer(let count) = pair[1], (0...2).contains(count)
        else { return nil }
        return .init(edge: edge, count: count)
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
        case "setCount": expected = identity.union(["history", "input"])
        default: return error("invalidRequest")
        }
        guard Set(object.keys) == expected,
              case .integer(let recipe)? = object["recipeVersion"],
              case .string(let difficultyName)? = object["difficulty"],
              let difficulty = Difficulty(rawValue: difficultyName),
              case .string(let seedText)? = object["seed"], seedText.utf8.count <= 20,
              let seed = UInt64(seedText), String(seed) == seedText
        else { return error("invalidRequest") }
        guard recipe == BridgeNetwork.recipeVersion else { return error("unsupportedRecipe") }
        guard BridgeNetwork.supportedDifficulties.contains(difficulty) else { return error("unsupportedDifficulty") }
        guard let puzzle = BridgeNetwork.replay(recipeVersion: recipe, difficulty: difficulty, seed: seed)
        else { return error("generationUnavailable") }
        var session = BridgeNetworkSession(puzzle: puzzle)
        if operation == "generate" { return encode(Board(session)) }
        // Replay history before performing any requested action. The wire is
        // stateless; a consumer must atomically persist the accepted candidate.
        guard case .array(let history)? = object["history"], history.count <= maximumHistoryActions
        else { return error("invalidInput") }
        for item in history {
            guard let action = input(item, puzzle: puzzle), session.apply(action) else { return error("invalidInput") }
        }
        switch operation {
        case "open": break
        case "setCount":
            guard let raw = object["input"], let action = input(raw, puzzle: puzzle) else { return error("invalidInput") }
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
