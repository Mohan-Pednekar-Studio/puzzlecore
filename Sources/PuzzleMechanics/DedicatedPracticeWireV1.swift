import Foundation

/// Separate neutral transport identity. These are not legacy PuzzleKind
/// values, generic PracticeWire families, or product catalogue entries.
public enum DedicatedPracticeFamily: String, Codable, CaseIterable, Sendable {
    case clueLoopFence
    case bridgeNetwork

    fileprivate var wireSchema: Int {
        switch self {
        case .clueLoopFence: ClueLoopFenceWireV1.schemaVersion
        case .bridgeNetwork: BridgeNetworkWireV1.schemaVersion
        }
    }
    fileprivate var recipe: Int {
        switch self {
        case .clueLoopFence: ClueLoopFence.recipeVersion
        case .bridgeNetwork: BridgeNetwork.recipeVersion
        }
    }
    fileprivate var historyLimit: Int {
        switch self {
        case .clueLoopFence: ClueLoopFenceWireV1.maximumHistoryActions
        case .bridgeNetwork: BridgeNetworkWireV1.maximumHistoryActions
        }
    }
    fileprivate var requestLimit: Int {
        switch self {
        case .clueLoopFence: ClueLoopFenceWireV1.maximumRequestBytes
        case .bridgeNetwork: BridgeNetworkWireV1.maximumRequestBytes
        }
    }
    fileprivate var responseLimit: Int {
        switch self {
        case .clueLoopFence: ClueLoopFenceWireV1.maximumResponseBytes
        case .bridgeNetwork: BridgeNetworkWireV1.maximumResponseBytes
        }
    }
    fileprivate func handle(_ request: Data) -> Data {
        switch self {
        case .clueLoopFence: ClueLoopFenceWireV1.handle(request)
        case .bridgeNetwork: BridgeNetworkWireV1.handle(request)
        }
    }
}

/// Read-only inventory of dedicated wire contracts. Qualified bands come
/// from the actual per-family capabilities response, never a copied table.
/// No product profile, renderer coverage, account, or release eligibility.
public struct DedicatedPracticeDescriptor: Encodable, Equatable, Sendable {
    public let schemaVersion: Int
    public let families: [Family]

    public struct Family: Encodable, Equatable, Sendable {
        public let family: DedicatedPracticeFamily
        public let schemaVersion: Int
        public let recipeVersion: Int
        public let supportedDifficulties: [Difficulty]
        public let maximumHistoryActions: Int
        public let maximumRequestBytes: Int
        public let maximumResponseBytes: Int
    }

    private struct CapabilityResponse: Decodable {
        let family: DedicatedPracticeFamily
        let schemaVersion: Int
        let recipeVersion: Int
        let supportedDifficulties: [Difficulty]
        let maximumHistoryActions: Int
        let maximumRequestBytes: Int
        let maximumResponseBytes: Int
    }

    /// A malformed or mismatched capabilities response does not advertise
    /// a partially available catalogue or silently use old defaults.
    public static func snapshot() -> Self? {
        var entries = [Family]()
        for family in DedicatedPracticeFamily.allCases {
            let raw = family.handle(Data("{\"family\":\"\(family.rawValue)\",\"schemaVersion\":\(family.wireSchema),\"operation\":\"capabilities\"}".utf8))
            guard raw.count <= family.responseLimit,
                  let entry = try? JSONDecoder().decode(CapabilityResponse.self, from: raw),
                  entry.family == family, entry.schemaVersion == family.wireSchema,
                  entry.recipeVersion == family.recipe,
                  !entry.supportedDifficulties.isEmpty,
                  Set(entry.supportedDifficulties).count == entry.supportedDifficulties.count,
                  entry.maximumHistoryActions == family.historyLimit,
                  entry.maximumRequestBytes == family.requestLimit,
                  entry.maximumResponseBytes == family.responseLimit else { return nil }
            entries.append(.init(family: entry.family, schemaVersion: entry.schemaVersion,
                                 recipeVersion: entry.recipeVersion, supportedDifficulties: entry.supportedDifficulties,
                                 maximumHistoryActions: entry.maximumHistoryActions, maximumRequestBytes: entry.maximumRequestBytes,
                                 maximumResponseBytes: entry.maximumResponseBytes))
        }
        return .init(schemaVersion: 1, families: entries)
    }

    public static func encodedJSON() -> Data? { snapshot().flatMap { DedicatedPracticeWireV1.encode($0) } }
}

/// The common entry point selects an existing dedicated handler. It neither
/// rewrites a valid request nor re-encodes the response, preserving exact
/// operation/error semantics and bytes of each family. This is not a new ABI.
public enum DedicatedPracticeWireV1 {
    public static let schemaVersion = 1
    public static let maximumRequestBytes = DedicatedPracticeFamily.allCases.map(\.requestLimit).max()!
    public static let maximumResponseBytes = DedicatedPracticeFamily.allCases.map(\.responseLimit).max()!
    public static let maximumHistoryActions = DedicatedPracticeFamily.allCases.map(\.historyLimit).max()!

    fileprivate static func encode<T: Encodable>(_ value: T) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? encoder.encode(value)
    }
    private static func error(_ name: String) -> Data {
        Data("{\"error\":\"\(name)\",\"schemaVersion\":1}".utf8)
    }
    fileprivate static func object(_ data: Data) -> [String: StrictPracticeJSON.Value]? {
        guard data.count <= maximumRequestBytes else { return nil }
        var parser = StrictPracticeJSON.Parser(bytes: Array(data), maximumArrayElements: maximumHistoryActions,
                                               maximumInteger: Int(Int32.max))
        guard case .object(let object)? = parser.document() else { return nil }
        return object
    }

    /// Consumers that already know the selected route should pass it; a
    /// request cannot be reinterpreted as another family or a generic wire.
    public static func handle(_ data: Data, expectedFamily: DedicatedPracticeFamily? = nil) -> Data {
        guard data.count <= maximumRequestBytes else { return error("requestTooLarge") }
        guard let object = object(data),
              case .string(let name)? = object["family"],
              let family = DedicatedPracticeFamily(rawValue: name),
              expectedFamily == nil || expectedFamily == family
        else { return error("invalidRequest") }
        return family.handle(data)
    }
}

/// Bounded input-only accepted record. Identity and history are validated
/// by the actual dedicated engine replay. The caller supplies a separate
/// authoritative scope and durable revision; this value cannot establish CAS
/// ownership, occurrence, or player progress outside the selected record.
public struct DedicatedPracticeRecord: Encodable, Equatable, Sendable {
    public let family: DedicatedPracticeFamily
    public let schemaVersion: Int
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let seed: String
    public let history: [[Int]]

    private struct OpenRequest: Encodable {
        let family: DedicatedPracticeFamily
        let schemaVersion: Int
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let history: [[Int]]
        let operation = "open"
    }
    private struct AcceptedIdentity: Decodable {
        let family: DedicatedPracticeFamily
        let schemaVersion: Int
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let history: [[Int]]
    }
    private var request: OpenRequest {
        .init(family: family, schemaVersion: schemaVersion, recipeVersion: recipeVersion,
              difficulty: difficulty, seed: seed, history: history)
    }

    /// A new candidate is accepted only when the actual engine can replay
    /// every action. No alternate board, seed normalization or downgraded
    /// recipe is substituted.
    public static func validate(family: DedicatedPracticeFamily, schemaVersion: Int,
                                recipeVersion: Int, difficulty: Difficulty, seed: String,
                                history: [[Int]]) -> Self? {
        guard schemaVersion == family.wireSchema, recipeVersion == family.recipe,
              seed.utf8.count <= 20, let numericSeed = UInt64(seed), String(numericSeed) == seed,
              history.count <= family.historyLimit, history.allSatisfy({
                  $0.count == 2 && $0.allSatisfy { (0...Int(Int32.max)).contains($0) }
              }) else { return nil }
        let record = Self(family: family, schemaVersion: schemaVersion, recipeVersion: recipeVersion,
                          difficulty: difficulty, seed: seed, history: history)
        guard let requestData = record.openRequest(), requestData.count <= family.requestLimit,
              let bytes = record.encodedJSON(), bytes.count <= family.requestLimit else { return nil }
        let raw = DedicatedPracticeWireV1.handle(requestData, expectedFamily: family)
        guard raw.count <= family.responseLimit,
              let accepted = try? JSONDecoder().decode(AcceptedIdentity.self, from: raw),
              accepted.family == family, accepted.schemaVersion == schemaVersion,
              accepted.recipeVersion == recipeVersion, accepted.difficulty == difficulty,
              accepted.seed == seed, accepted.history == history else { return nil }
        return record
    }

    public func encodedJSON() -> Data? { DedicatedPracticeWireV1.encode(self) }
    public func openRequest() -> Data? { DedicatedPracticeWireV1.encode(request) }

    /// Strict record boundary: no extra or duplicate keys, foreign family,
    /// numeric seed, or enum coercion; caller supplies expected route.
    public static func decode(_ data: Data, expectedFamily: DedicatedPracticeFamily) -> Self? {
        guard data.count <= expectedFamily.requestLimit,
              let fields = DedicatedPracticeWireV1.object(data),
              Set(fields.keys) == ["family", "schemaVersion", "recipeVersion", "difficulty", "seed", "history"],
              case .string(let name)? = fields["family"], name == expectedFamily.rawValue,
              case .integer(let schema)? = fields["schemaVersion"],
              case .integer(let recipe)? = fields["recipeVersion"],
              case .string(let band)? = fields["difficulty"], let difficulty = Difficulty(rawValue: band),
              case .string(let seed)? = fields["seed"],
              case .array(let items)? = fields["history"], items.count <= expectedFamily.historyLimit
        else { return nil }
        var history = [[Int]]()
        for item in items {
            guard case .array(let pair) = item, pair.count == 2,
                  case .integer(let edge) = pair[0], case .integer(let value) = pair[1]
            else { return nil }
            history.append([edge, value])
        }
        return validate(family: expectedFamily, schemaVersion: schema, recipeVersion: recipe,
                        difficulty: difficulty, seed: seed, history: history)
    }
}
