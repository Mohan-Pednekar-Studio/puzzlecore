import Foundation

/// Separate, local-only practice Check contract. Existing PracticeWire v1/v2
/// actions and responses remain unchanged. Check is read-only and returns a
/// count of wrong filled player entries, never answers or cell indices.
/// The consumer owns the confirmation gesture, record identity and the
/// eventual atomic save; this stateless engine cannot authenticate them.
public enum PracticeCheckV1 {
    public static let schemaVersion = 1
    public static let maximumRequestBytes = 4096

    private struct Snapshot: Equatable {
        let family: String
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let recordIdentity: String
        let entries: [Int?]

        static let keys: Set<String> = ["family", "recipeVersion", "difficulty", "seed", "recordIdentity", "entries"]

        init?(_ object: [String: Value]) {
            guard case .string(let family)? = object["family"], family == "cageMath",
                  case .integer(let recipe)? = object["recipeVersion"], recipe == PracticeWireV2.Family.cageMath.recipeVersion,
                  case .string(let difficultyName)? = object["difficulty"],
                  let difficulty = Difficulty(rawValue: difficultyName),
                  PracticeWireV2.Family.cageMath.supportedDifficulties.contains(difficulty),
                  case .string(let seed)? = object["seed"], seed.utf8.count <= 20,
                  let number = UInt64(seed), String(number) == seed,
                  case .string(let identity)? = object["recordIdentity"], identity.utf8.count == 64,
                  identity.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  case .array(let values)? = object["entries"],
                  let size = PracticeWireV2.cageMathSizes(difficulty).first(where: { $0 * $0 == values.count })
            else { return nil }
            var entries: [Int?] = []
            for value in values {
                switch value {
                case .null: entries.append(nil)
                case .integer(let digit) where (1...size).contains(digit): entries.append(digit)
                default: return nil
                }
            }
            self.family = family; self.recipeVersion = recipe; self.difficulty = difficulty
            self.seed = seed; self.recordIdentity = identity; self.entries = entries
        }
    }

    private static func error(_ name: String) -> Data {
        Data("{\"error\":\"\(name)\",\"schemaVersion\":1}".utf8)
    }

    public static func handle(_ data: Data) -> Data {
        guard data.count <= maximumRequestBytes else { return error("requestTooLarge") }
        var parser = Parser(bytes: Array(data))
        guard case .object(let object)? = parser.document(),
              case .integer(let schema)? = object["schemaVersion"],
              case .string(let operation)? = object["operation"]
        else { return error("invalidRequest") }
        guard schema == schemaVersion else { return error("unsupportedSchema") }
        let fields = Snapshot.keys.union(["schemaVersion", "operation"])
        guard operation == "check" || operation == "removeWrong",
              Set(object.keys) == (operation == "check" ? fields : fields.union(["confirmed", "preview"])),
              let current = Snapshot(object)
        else { return error("invalidRequest") }

        var observedCount: Int?
        if operation == "removeWrong" {
            guard case .boolean(true)? = object["confirmed"],
                  case .object(let preview)? = object["preview"],
                  Set(preview.keys) == Snapshot.keys.union(["wrongCount"]),
                  let retained = Snapshot(preview), retained == current,
                  case .integer(let count)? = preview["wrongCount"],
                  (0...current.entries.count).contains(count)
            else { return error("staleOrUnconfirmedPreview") }
            observedCount = count
        }

        // The exact existing V2 admission path owns accepted replay, locked
        // givens, supported shape/symbols/cages and the certified solution.
        // Its response is never passed through here (not even on failure).
        guard let puzzle = PracticeWireV2.cageMathPuzzleForCheck(
            difficulty: current.difficulty, seed: current.seed, entries: current.entries),
            puzzle.solution.count == current.entries.count,
            puzzle.givens.count == current.entries.count
        else { return error("invalidInputOrUnavailable") }
        let wrong = current.entries.indices.filter {
            puzzle.givens[$0] == nil && current.entries[$0] != nil && current.entries[$0] != puzzle.solution[$0]
        }
        if operation == "check" {
            return Data("{\"schemaVersion\":1,\"wrongCount\":\(wrong.count)}".utf8)
        }
        guard observedCount == wrong.count else { return error("staleOrUnconfirmedPreview") }
        var sanitized = current.entries
        for index in wrong { sanitized[index] = nil }
        let encoded = sanitized.map { $0.map(String.init) ?? "null" }.joined(separator: ",")
        return Data("{\"entries\":[\(encoded)],\"schemaVersion\":1}".utf8)
    }

    private typealias Value = StrictPracticeJSON.Value
    private typealias Parser = StrictPracticeJSON.Parser
}
