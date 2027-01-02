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

    /// Bounded, strict JSON subset: objects, arrays, strings, unsuffixed
    /// nonnegative integer tokens, booleans and null. A custom structural
    /// reader is needed because Foundation's dictionary/decoder discard
    /// duplicate keys and may coerce numeric token shapes. Strings delegate
    /// to JSONDecoder for Unicode/escape validity, then compare decoded keys.
    private indirect enum Value {
        case object([String: Value]), array([Value]), string(String), integer(Int), boolean(Bool), null
    }

    private struct Parser {
        let bytes: [UInt8]
        var i = 0

        mutating func whitespace() {
            while i < bytes.count && [9,10,13,32].contains(bytes[i]) { i += 1 }
        }
        mutating func take(_ byte: UInt8) -> Bool {
            whitespace()
            guard i < bytes.count, bytes[i] == byte else { return false }
            i += 1; return true
        }
        mutating func literal(_ word: String) -> Bool {
            let token = Array(word.utf8)
            guard token.count <= bytes.count - i, bytes[i..<(i + token.count)].elementsEqual(token) else { return false }
            i += token.count; return true
        }
        mutating func string() -> String? {
            whitespace()
            guard i < bytes.count, bytes[i] == 34 else { return nil }
            let start = i
            i += 1
            while i < bytes.count {
                let byte = bytes[i]; i += 1
                if byte == 34 {
                    return try? JSONDecoder().decode(String.self, from: Data(bytes[start..<i]))
                }
                if byte == 92 {
                    guard i < bytes.count else { return nil }
                    i += 1
                } else if byte < 32 { return nil }
            }
            return nil
        }
        mutating func document() -> Value? {
            guard let root = value(depth: 0) else { return nil }
            whitespace(); return i == bytes.count ? root : nil
        }
        mutating func value(depth: Int) -> Value? {
            whitespace()
            guard depth <= 4, i < bytes.count else { return nil }
            switch bytes[i] {
            case 123:
                i += 1
                var result: [String: Value] = [:]
                if take(125) { return .object(result) }
                repeat {
                    guard result.count < 11, let key = string(), result[key] == nil,
                          take(58), let item = value(depth: depth + 1) else { return nil }
                    result[key] = item
                    if take(125) { return .object(result) }
                } while take(44)
                return nil
            case 91:
                i += 1
                var result: [Value] = []
                if take(93) { return .array(result) }
                repeat {
                    // The largest qualified Cage Math board is 7×7.
                    guard result.count < 49, let item = value(depth: depth + 1) else { return nil }
                    result.append(item)
                    if take(93) { return .array(result) }
                } while take(44)
                return nil
            case 34: return string().map(Value.string)
            case 110: return literal("null") ? .null : nil
            case 116: return literal("true") ? .boolean(true) : nil
            case 102: return literal("false") ? .boolean(false) : nil
            case 48...57:
                let start = i
                i += 1
                if bytes[start] != 48 {
                    while i < bytes.count && (48...57).contains(bytes[i]) { i += 1 }
                }
                guard i - start <= 18, let number = Int(String(decoding: bytes[start..<i], as: UTF8.self)) else { return nil }
                return .integer(number)
            default: return nil
            }
        }
    }
}
