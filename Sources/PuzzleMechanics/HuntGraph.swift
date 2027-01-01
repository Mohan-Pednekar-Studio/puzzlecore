import Foundation

/// A neutral 23-point asymmetric hunt-graph candidate; no consumer identity.
/// Positions and moves are derived from the chosen rule topology, not fixed content.
enum HuntGraph {
    static let nodeCount = 23
    static let all: UInt32 = (1 << nodeCount) - 1
    static let lines: [[Int]] = [
        Array(1...6), Array(7...12), Array(13...18), Array(19...22),
        [1,7,13], [6,12,18],
        [0,2,8,14,19], [0,3,9,15,20], [0,4,10,16,21], [0,5,11,17,22]
    ]
    struct Jump: Hashable, Sendable { let over: Int; let to: Int }
    static let adjacent: [[Int]] = {
        var graph = Array(repeating: Set<Int>(), count: nodeCount)
        for line in lines {
            for (a,b) in zip(line,line.dropFirst()) { graph[a].insert(b); graph[b].insert(a) }
        }
        return graph.map { $0.sorted() }
    }()
    static let jumps: [[Jump]] = {
        var graph = Array(repeating:Set<Jump>(),count:nodeCount)
        for line in lines where line.count >= 3 {
            for i in 0..<(line.count-2) {
                let a=line[i],b=line[i+1],c=line[i+2]
                graph[a].insert(Jump(over:b,to:c));graph[c].insert(Jump(over:b,to:a))
            }
        }
        return graph.map{$0.sorted{($0.over,$0.to)<($1.over,$1.to)}}
    }()
    enum Side: String, Sendable { case herd, hunter }
    enum Result: Equatable, Sendable { case herdWins, hunterWins, undefinedNoHerdMove }
    struct Move: Hashable, Sendable { let from: Int?; let to: Int; let over: Int? }
    struct Position: Hashable, Sendable {
        let hunters: UInt32
        let herd: UInt32
        let reserve: Int
        let captures: Int
        let turn: Side
        var valid: Bool {
            hunters & ~HuntGraph.all == 0 && herd & ~HuntGraph.all == 0 &&
            hunters.nonzeroBitCount == 3 && hunters & herd == 0 &&
            (0...15).contains(reserve) && (0...5).contains(captures) &&
            herd.nonzeroBitCount+reserve+captures == 15
        }
    }
    static let initial = Position(hunters:(1<<0)|(1<<3)|(1<<4),herd:0,reserve:15,captures:0,turn:.herd)
    private static func bit(_ i:Int)->UInt32 { 1<<i }
    private static func indices(_ mask: UInt32)->[Int] {
        var rest=mask, result=[Int]()
        while rest != 0 { let i=rest.trailingZeroBitCount; result.append(i);rest &= rest-1 }
        return result
    }
    static func moves(_ p:Position,side:Side?=nil)->[Move] {
        guard p.valid, p.captures < 5 else { return [] }
        let empty=all & ~(p.hunters|p.herd)
        let turn=side ?? p.turn
        var result=[Move]()
        if turn == .herd {
            if p.reserve > 0 { return indices(empty).map{Move(from:nil,to:$0,over:nil)} }
            for i in indices(p.herd) { for d in adjacent[i] where empty & bit(d) != 0 { result.append(Move(from:i,to:d,over:nil)) } }
        } else {
            for i in indices(p.hunters) { for d in adjacent[i] where empty & bit(d) != 0 { result.append(Move(from:i,to:d,over:nil)) } }
            for i in indices(p.hunters) {
                for j in jumps[i] where p.herd & bit(j.over) != 0 && empty & bit(j.to) != 0 {
                    result.append(Move(from:i,to:j.to,over:j.over))
                }
            }
        }
        return result
    }
    static func outcome(_ p:Position)->Result? {
        guard p.valid else { return .undefinedNoHerdMove }
        if p.captures == 5 { return .hunterWins }
        if moves(p,side:.hunter).isEmpty { return .herdWins }
        if p.turn == .herd && moves(p,side:.herd).isEmpty { return .undefinedNoHerdMove }
        return nil
    }
    static func apply(_ p:Position,_ move:Move)->Position? {
        guard p.valid, outcome(p)==nil, moves(p).contains(move) else { return nil }
        return applyLegal(p,move)
    }
    /// Used only for moves already enumerated from this exact nonterminal position.
    private static func applyLegal(_ p:Position,_ move:Move)->Position {
        var t=p.hunters,g=p.herd,res=p.reserve,c=p.captures
        if p.turn == .herd {
            if let from=move.from { g ^= bit(from)|bit(move.to) }
            else { g |= bit(move.to);res-=1 }
        } else {
            t ^= bit(move.from!)|bit(move.to)
            if let over=move.over { g ^= bit(over);c+=1 }
        }
        return Position(hunters:t,herd:g,reserve:res,captures:c,turn:p.turn == .herd ? .hunter:.herd)
    }
    enum ProofClass: String, Sendable { case immediate, forcedTwoTurns, forcedThreeTurns }
    /// Whether this hunter move forces the capture within `turns` hunter turns
    /// against every legal reply. Call only with a move legal in `p`.
    static func forces(_ p:Position,_ move:Move,turns:Int)->Bool {
        let next=applyLegal(p,move)
        if let result=outcome(next){return result == .hunterWins}
        guard turns>1 else{return false}
        let replies=moves(next)
        return !replies.isEmpty && replies.allSatisfy { q in
            let after=applyLegal(next,q)
            return outcome(after)==nil && canForce(after,turns:turns-1)
        }
    }
    static func canForce(_ p:Position,turns:Int)->Bool {
        moves(p).contains{forces(p,$0,turns:turns)}
    }
    struct Proof: Equatable,Sendable { let category:ProofClass;let first:Move }
    static func classify(_ p:Position,turns:Int=2)->Proof? {
        guard p.valid,p.turn == .hunter,p.reserve==0,p.captures==4,outcome(p)==nil else { return nil }
        let legal=moves(p)
        let direct=legal.filter{outcome(applyLegal(p,$0)) == .hunterWins}
        if !direct.isEmpty { return direct.count==1 ? Proof(category:.immediate,first:direct[0]):nil }
        let forced=legal.filter { m in
            let next=applyLegal(p,m)
            guard outcome(next)==nil else { return false }
            let replies=moves(next)
            return !replies.isEmpty && replies.allSatisfy { q in
                let reply=applyLegal(next,q)
                return outcome(reply)==nil && moves(reply).contains { outcome(applyLegal(reply,$0)) == .hunterWins }
            }
        }
        if forced.count==1 { return Proof(category:.forcedTwoTurns,first:forced[0]) }
        guard forced.isEmpty,turns==3 else { return nil }
        let deep=legal.filter{forces(p,$0,turns:3)}
        return deep.count==1 ? Proof(category:.forcedThreeTurns,first:deep[0]):nil
    }
    struct Generated: Equatable, Sendable {
        let seed:UInt64
        let category:ProofClass
        let position:Position
        let path:[Move]
        let proof:Proof
    }
    static func generate(seed:UInt64,category:ProofClass,attemptLimit:Int=32)->Generated? {
        guard (1...128).contains(attemptLimit) else { return nil }
        var rng=SeededRandom(seed:seed)
        for _ in 0..<attemptLimit {
            var p=initial,path=[Move]()
            for _ in 0..<180 {
                if outcome(p) != nil { break }
                if let proof=classify(p,turns:category == .forcedThreeTurns ? 3:2),proof.category==category {
                    return Generated(seed:seed,category:category,position:p,path:path,proof:proof)
                }
                var legal=moves(p)
                if legal.isEmpty { break }
                if p.turn == .herd {
                    let scored=legal.map { m in (m,moves(applyLegal(p,m),side:.hunter).filter{$0.over != nil}.count) }
                    let minScore=scored.map{$0.1}.min()!
                    if rng.int(below:100)<72 { legal=scored.filter{$0.1==minScore}.map{$0.0} }
                } else {
                    let captures=legal.filter{$0.over != nil}
                    if !captures.isEmpty && rng.int(below:100)<70 { legal=captures }
                }
                let m=legal[rng.int(below:legal.count)]
                p=applyLegal(p,m);path.append(m)
            }
        }
        return nil
    }
}

/// Additive neutral practice API; no live game, rating, reward or account.
public struct HuntPracticeLink: Equatable, Sendable { public let from:Int;public let to:Int }
public struct HuntPracticeMove: Equatable, Sendable {
    public let from:Int?
    public let to:Int
    public let captured:Int?
    fileprivate init(_ move:HuntGraph.Move) {from=move.from;to=move.to;captured=move.over}
}
public struct HuntPracticeBoard: Equatable, Sendable {
    public let hunters:[Int]
    public let herd:[Int]
    public let captures:Int
    fileprivate init(_ p:HuntGraph.Position) {
        hunters=(0..<HuntGraph.nodeCount).filter{p.hunters & (1<<$0) != 0}
        herd=(0..<HuntGraph.nodeCount).filter{p.herd & (1<<$0) != 0}
        captures=p.captures
    }
}
public struct HuntPracticePuzzle: Equatable, Sendable {
    public let seed:UInt64
    public let difficulty:Difficulty
    public let recipeVersion:Int
    fileprivate let initial:HuntGraph.Position
    public var board:HuntPracticeBoard {HuntPracticeBoard(initial)}
}
public enum HuntPracticeGenerator {
    public static let recipeVersion=1
    public static let nodeCount=HuntGraph.nodeCount
    public static let links=HuntGraph.edgesAsLinks
    public static let supportedDifficulties:[Difficulty]=[.beginner,.easy,.medium]
    public static func generate(difficulty:Difficulty,seed:UInt64)->HuntPracticePuzzle? {
        let category:HuntGraph.ProofClass
        switch difficulty {
        case .beginner:category = .immediate
        case .easy:category = .forcedTwoTurns
        case .medium:category = .forcedThreeTurns
        default:return nil
        }
        guard let candidate=HuntGraph.generate(seed:seed,category:category,
                                               attemptLimit:difficulty == .medium ? 128:32),
              MoveDifficultyProof.assessHuntGraph(candidate.position,turns:difficulty == .medium ? 3:2).band==difficulty
        else{return nil}
        return .init(seed:seed,difficulty:difficulty,recipeVersion:recipeVersion,initial:candidate.position)
    }
    public static func replay(recipeVersion version:Int,difficulty:Difficulty,seed:UInt64)->HuntPracticePuzzle? {
        guard version==recipeVersion else{return nil}
        return generate(difficulty:difficulty,seed:seed)
    }
}
extension HuntGraph {
    static let edgesAsLinks:[HuntPracticeLink] = {
        var links=[HuntPracticeLink]()
        for a in adjacent.indices {for b in adjacent[a] where a<b {links.append(.init(from:a,to:b))}}
        return links
    }()
}
public enum HuntPracticeStatus: String, Sendable {case playing, won, failed}
public struct HuntPracticeTransition: Equatable, Sendable {
    public let playerMove:HuntPracticeMove
    public let afterPlayer:HuntPracticeBoard
    public let response:HuntPracticeMove?
    public let afterResponse:HuntPracticeBoard
    public let status:HuntPracticeStatus
}
public struct HuntPracticeSession: Sendable {
    public let puzzle:HuntPracticePuzzle
    private var position:HuntGraph.Position
    public private(set) var status:HuntPracticeStatus = .playing
    public private(set) var remainingHunterTurns:Int
    public init(puzzle:HuntPracticePuzzle) {
        self.puzzle=puzzle;position=puzzle.initial
        switch puzzle.difficulty {
        case .beginner:remainingHunterTurns=1
        case .easy:remainingHunterTurns=2
        default:remainingHunterTurns=3
        }
    }
    public var board:HuntPracticeBoard {HuntPracticeBoard(position)}
    public var legalMoves:[HuntPracticeMove] {
        status == .playing ? HuntGraph.moves(position).map(HuntPracticeMove.init):[]
    }

    /// The deterministic opponent chooses a legal refutation if one exists;
    /// a favourable response cannot turn a wrong first move into a win.
    /// Any invalid input leaves the session unchanged.
    public mutating func play(from:Int,to:Int)->HuntPracticeTransition? {
        guard status == .playing else{return nil}
        let choices=HuntGraph.moves(position).filter{$0.from==from && $0.to==to}
        guard choices.count==1,let move=choices.first,let after=HuntGraph.apply(position,move) else{return nil}
        position=after;remainingHunterTurns-=1
        let afterPlayer=HuntPracticeBoard(after)
        var response:HuntGraph.Move?
        if HuntGraph.outcome(after) == .hunterWins {status = .won}
        else if remainingHunterTurns==0 || HuntGraph.outcome(after) != nil {status = .failed}
        else {
            let replies=HuntGraph.moves(after)
            // Every reply is a legal move. Choose a terminal loss for the hunter,
            // or a position with no forced capture in the turns left, then one
            // with no immediate capture, otherwise first stable.
            let turnsLeft=remainingHunterTurns
            func holds(_ q:HuntGraph.Move,turns:Int)->Bool {
                guard let next=HuntGraph.apply(after,q) else{return false}
                if let result=HuntGraph.outcome(next){return result != .hunterWins}
                return !HuntGraph.canForce(next,turns:turns)
            }
            let refutation=replies.first{holds($0,turns:turnsLeft)}
                ?? replies.first{holds($0,turns:1)}
            if let q=refutation ?? replies.first,let next=HuntGraph.apply(after,q) {
                position=next;response=q
                if HuntGraph.outcome(next) != nil {status = HuntGraph.outcome(next) == .hunterWins ? .won:.failed}
            } else { status = .failed }
        }
        return .init(playerMove:HuntPracticeMove(move),afterPlayer:afterPlayer,response:response.map(HuntPracticeMove.init),afterResponse:board,status:status)
    }
}
