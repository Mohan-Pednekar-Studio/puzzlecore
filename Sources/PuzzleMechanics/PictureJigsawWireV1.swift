import Foundation

/// Dedicated bounded, local-only picture-piece practice transport. It is not
/// added to existing product catalogs, certified league routes or old v1/v2
/// wires. Native Swift, JNI and WASM consumers call this same engine.
public enum PictureJigsawWireV1 {
    public static let schemaVersion = 1
    public static let maximumRequestBytes = 4096
    public static let maximumResponseBytes = 65536
    public static let family = "pictureJigsaw"

    private typealias Value = StrictPracticeJSON.Value
    private typealias Parser = StrictPracticeJSON.Parser

    private struct Capabilities: Encodable {
        let family = PictureJigsawWireV1.family
        let schemaVersion = PictureJigsawWireV1.schemaVersion
        let recipeVersion = PictureJigsawGenerator.recipeVersion
        let unitsPerCell = PictureJigsawGenerator.unitsPerCell
        let levels = PictureJigsawGenerator.supportedLevels
    }

    private struct Board: Encodable {
        let family = PictureJigsawWireV1.family
        let schemaVersion = PictureJigsawWireV1.schemaVersion
        let recipeVersion: Int
        let difficulty: Difficulty
        let seed: String
        let rows: Int
        let columns: Int
        let unitsPerCell = PictureJigsawGenerator.unitsPerCell
        let allowsRotation: Bool
        let pieces: [PictureJigsawPiece]
        let placements: [PictureJigsawPlacement]
        let solved: Bool
        let canUndo: Bool

        init(_ session: PictureJigsawSession) {
            let puzzle = session.puzzle
            recipeVersion = puzzle.recipeVersion
            difficulty = puzzle.difficulty
            seed = String(puzzle.seed)
            rows = puzzle.rows; columns = puzzle.columns
            allowsRotation = puzzle.allowsRotation
            pieces = puzzle.pieces
            placements = session.placements
            solved = session.solved
            canUndo = session.canUndo
        }
    }

    private struct Presentation: Encodable {
        let family = PictureJigsawWireV1.family
        let schemaVersion = PictureJigsawWireV1.schemaVersion
        let seed: String
        let recipeVersion: Int
        let difficulty: Difficulty
        let presentation: PictureJigsawPresentation
    }

    private static func error(_ name: String) -> Data {
        Data("{\"error\":\"\(name)\",\"schemaVersion\":1}".utf8)
    }

    private static func encode<T: Encodable>(_ value: T) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), data.count <= maximumResponseBytes else {
            return error("responseTooLarge")
        }
        return data
    }

    private static func placement(_ value: Value) -> PictureJigsawPlacement? {
        guard case .object(let object) = value,
              Set(object.keys) == ["pieceID", "cell", "quarterTurns"],
              case .integer(let piece)? = object["pieceID"],
              case .integer(let cell)? = object["cell"],
              case .integer(let turns)? = object["quarterTurns"]
        else { return nil }
        return .init(pieceID: piece, cell: cell, quarterTurns: turns)
    }

    /// Every mutating operation revalidates the whole input-only history
    /// before producing a candidate. A consumer commits that candidate only
    /// to its own isolated practice save. No session or token exists in the
    /// engine; an invalid request changes no state.
    public static func handle(_ data: Data) -> Data {
        guard data.count <= maximumRequestBytes else { return error("requestTooLarge") }
        var parser = Parser(bytes: Array(data))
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
        case "open", "undo", "restart": expected = identity.union(["placements"])
        case "place": expected = identity.union(["placements", "placement"])
        case "presentation": expected = identity.union(["placements", "selection"])
        default: return error("invalidRequest")
        }
        guard Set(object.keys) == expected,
              case .integer(let recipe)? = object["recipeVersion"],
              case .string(let difficultyName)? = object["difficulty"],
              let difficulty = Difficulty(rawValue: difficultyName),
              case .string(let seedText)? = object["seed"], seedText.utf8.count <= 20,
              let seed = UInt64(seedText), String(seed) == seedText
        else { return error("invalidRequest") }
        guard recipe == PictureJigsawGenerator.recipeVersion else { return error("unsupportedRecipe") }
        guard let puzzle = PictureJigsawGenerator.replay(recipeVersion: recipe, difficulty: difficulty, seed: seed)
        else { return error("unsupportedDifficulty") }
        if operation == "generate" { return encode(Board(PictureJigsawSession(puzzle: puzzle))) }

        guard case .array(let history)? = object["placements"], history.count <= puzzle.pieces.count
        else { return error("invalidInput") }
        var placements: [PictureJigsawPlacement] = []
        for item in history {
            guard let decoded = placement(item) else { return error("invalidInput") }
            placements.append(decoded)
        }
        guard var session = PictureJigsawSession.restore(puzzle: puzzle, placements: placements)
        else { return error("invalidInput") }
        switch operation {
        case "open": break
        case "presentation":
            let selection: PictureJigsawSelection?
            switch object["selection"] {
            case .null?: selection = nil
            case .object(let fields)?:
                guard Set(fields.keys) == ["pieceID", "quarterTurns"],
                      case .integer(let piece)? = fields["pieceID"],
                      case .integer(let turns)? = fields["quarterTurns"] else { return error("invalidInput") }
                selection = .init(pieceID: piece, quarterTurns: turns)
            default: return error("invalidInput")
            }
            guard let scene = PictureJigsawPresentation.make(session: session, selection: selection)
            else { return error("invalidInput") }
            return encode(Presentation(seed: seedText, recipeVersion: recipe, difficulty: difficulty, presentation: scene))
        case "place":
            guard let raw = object["placement"], let action = placement(raw),
                  session.place(action) else { return error("moveUnavailable") }
        case "undo":
            guard session.undo() else { return error("moveUnavailable") }
        case "restart":
            // Consumer owns confirmation before replacing its durable record.
            session = PictureJigsawSession(puzzle: puzzle)
        default: return error("invalidRequest")
        }
        return encode(Board(session))
    }
}
