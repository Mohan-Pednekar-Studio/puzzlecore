import PuzzleMechanics
/// In-memory identity/read fencing for social lists. No persistent identity,
/// ranking, entitlement, network operation or score is stored here.
public struct SocialReadFence: Sendable {
    public struct Token: Equatable, Sendable {
        fileprivate let identity: String
        fileprivate let epoch: UInt64
        fileprivate let request: UInt64
    }
    private var identity: String?
    private var epoch: UInt64 = 0
    private var request: UInt64 = 0

    public init() {}

    @discardableResult
    public mutating func update(identity: String?) -> Bool {
        let normalized = identity.flatMap { $0.isEmpty ? nil : $0 }
        guard normalized != self.identity else { return false }
        self.identity = normalized
        epoch &+= 1
        request &+= 1
        return true
    }
    public mutating func begin(identity: String?) -> Token? {
        guard let identity, !identity.isEmpty, identity == self.identity else { return nil }
        request &+= 1
        return Token(identity: identity, epoch: epoch, request: request)
    }
    public func accepts(_ token: Token, actualIdentity: String?) -> Bool {
        identity == token.identity && actualIdentity == token.identity &&
            epoch == token.epoch && request == token.request
    }
}

/// Captured before a user action starts or an automatic publication is queued.
/// Identity alone is insufficient if an A → B → A authentication cycle occurs.
public struct SocialAccountScope: Equatable, Sendable {
    public let identity: String
    public let revision: UInt64

    public init?(identity: String?, revision: UInt64) {
        guard let identity, !identity.isEmpty else { return nil }
        self.identity = identity
        self.revision = revision
    }

    public func matches(identity: String?, revision: UInt64) -> Bool {
        identity == self.identity && revision == self.revision
    }
}
