import PuzzleMechanics
import Foundation

/// Shared release decision: both native and web public beta keep guided tutorials dormant
/// until an exact internal build is verified and the owner approves public availability.
public enum TutorialReleasePolicy {
    public static let publicEnabled = false
}

/// A short, replayable lesson using the actual puzzle engine. There is no player save, clock,
/// leaderboard, entitlement or real Photon wallet in this value. Each lesson gets its own help.
public struct TutorialPractice: Sendable {
    public private(set) var session: GameSession
    public private(set) var usedHint = false
    public private(set) var usedCheck = false
    public private(set) var madeMove = false
    public private(set) var hint: Hint?
    public private(set) var hintDepth: HintDepth = .look
    private var transcript: [CanonicalBoardAction] = []

    public init(puzzle: Puzzle) {
        session = GameSession(puzzle: puzzle)
    }

    /// The introductory lesson is procedural, pinned independently of normal puzzle seeds.
    public static func initial(playerSeed: UInt64) -> TutorialPractice {
        TutorialPractice(puzzle: PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner,
            seed: Seeds.combine(playerSeed, 0x5455544F5249414C), version: 1))
    }

    public var completionProof: TutorialCompletionProof? {
        guard isComplete, transcript.count <= TutorialCompletionProof.maximumActions else { return nil }
        return TutorialCompletionProof(actions: transcript)
    }

    /// Exactly one sample Hint and Check are included; deepening the existing Hint is free.
    public var freePhotons: Int { 2 - (usedHint ? 1 : 0) - (usedCheck ? 1 : 0) }
    /// Check's on-screen result is dismissed on any edit, even when another mistake remains.
    /// Re-evaluate a scratch board, not the dismissed overlay or the player's real history.
    public var currentCheckFinding: CheckFinding? {
        guard usedCheck, !session.completed else { return nil }
        var probe = session
        return probe.check()
    }
    public var isComplete: Bool { session.completed || (usedHint && usedCheck && madeMove && currentCheckFinding == nil) }
    public var hintCells: Set<Int> { Set(hint?.cells(at: hintDepth) ?? []) }

    /// A lesson uses the same validated board command reducer as real play. Only the practice
    /// copy changes; there is no route into payment, score, statistics or the player's save.
    @discardableResult
    public mutating func apply(_ action: CanonicalBoardAction) -> Bool {
        guard !isComplete else { return false }
        switch action {
        case .hint:
            guard !usedHint, let next = session.nextHint,
                  let updated = try? action.replay(on: session) else { return false }
            session = updated
            usedHint = true
            hint = next
            hintDepth = .look
            transcript.append(action)
            return true
        case .deepenHint:
            guard let hint, hintDepth == .look, session.nextHint == hint,
                  let updated = try? action.replay(on: session) else { return false }
            session = updated
            hintDepth = .rule
            transcript.append(action)
            return true
        case .check:
            guard !usedCheck, let updated = try? action.replay(on: session) else { return false }
            session = updated
            usedCheck = true
            transcript.append(action)
            return true
        default:
            guard let updated = try? action.replay(on: session) else { return false }
            switch action {
            case .set(let cell, let value):
                if let value, session.puzzle.solution.indices.contains(cell),
                   session.puzzle.solution[cell] == value { madeMove = true }
            case .paint(let cells, let value):
                if let value, cells.contains(where: { session.puzzle.solution.indices.contains($0) && session.puzzle.solution[$0] == value }) { madeMove = true }
            case .mazeDraw, .move: madeMove = true
            default: break
            }
            session = updated
            hint = nil
            hintDepth = .look
            transcript.append(action)
            return true
        }
    }
}

/// A bounded transcript is replayed against the account-derived introductory board.
/// The store never trusts a cleared flag, arbitrary solved board or proposed wallet.
public struct TutorialCompletionProof: Codable, Equatable, Sendable {
    public static let maximumActions = 512
    public let actions: [CanonicalBoardAction]
    public init(actions: [CanonicalBoardAction]) { self.actions = actions }

    public func isValid(playerSeed: UInt64) -> Bool {
        guard !actions.isEmpty, actions.count <= Self.maximumActions else { return false }
        var lesson = TutorialPractice.initial(playerSeed: playerSeed)
        for action in actions { guard lesson.apply(action) else { return false } }
        return lesson.isComplete
    }
}

public extension TokenBank {
    /// The initial tutorial fills only the Core. A larger retained balance is never reduced,
    /// neither Vault is changed, and this helper does not create or consume a reward receipt.
    func refilledForInitialTutorial(at date: Date) -> TokenBank {
        let bank = settled(at: date)
        return TokenBank(stored: max(bank.stored, bank.capacity), since: max(bank.since, date),
                         plan: bank.plan, purchased: bank.purchased, earned: bank.earned,
                         leagueBonus: bank.leagueBonus)
    }
}
