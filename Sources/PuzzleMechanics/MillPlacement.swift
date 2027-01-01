import Foundation

/// Neutral, constrained Nine Men's Morris placement tactic. This is not a
/// full match: from a reachable placement-only position, form a new mill.
package enum MillPlacement {
    static let boardMask:UInt32=(1<<24)-1
    static let lines:[UInt32] = (0..<3).flatMap { ring in
        stride(from:0,to:8,by:2).map { i in
            mask([ring*8+i,ring*8+(i+1)%8,ring*8+(i+2)%8])
        }
    } + stride(from:1,to:8,by:2).map { mask([$0,$0+8,$0+16]) }
    static let at:[[UInt32]] = (0..<24).map { point in lines.filter{$0 & (1<<point) != 0} }
    static func mask(_ points:[Int])->UInt32 { points.reduce(0){$0 | (1<<$1)} }
    static func points(_ bits:UInt32)->[Int] {
        var remaining=bits & boardMask,result=[Int]()
        while remaining != 0 {
            let p=remaining.trailingZeroBitCount
            remaining &= remaining-1;result.append(p)
        }
        return result
    }
    struct Position:Equatable,Sendable {
        var player:UInt32
        var defender:UInt32
        var valid:Bool {
            ((player|defender)&(~boardMask))==0 && (player&defender)==0 &&
            player.nonzeroBitCount<=9 && defender.nonzeroBitCount<=9
        }
        var vacant:[Int]{points(boardMask ^ (player|defender))}
    }
    static func forms(_ bits:UInt32,at point:Int)->Bool {
        guard (0..<24).contains(point) else{return false}
        return at[point].contains{bits & $0 == $0}
    }
    static func winning(_ p:Position)->[Int] {
        p.vacant.filter{forms(p.player | (1<<$0),at:$0)}
    }
    struct Response:Equatable,Sendable {
        let point:Int
        let capture:Int?
        let after:Position
    }
    /// Opponent placements include all legal capture choices when a new mill
    /// is formed. Prefer unprotected pieces; protected pieces only if all are in mills.
    static func responses(_ p:Position)->[Response] {
        var result=[Response]()
        for point in p.vacant {
            let next=p.defender | (1<<point)
            if forms(next,at:point) {
                let all=points(p.player),unprotected=all.filter{!forms(p.player,at:$0)}
                for target in unprotected.isEmpty ? all:unprotected {
                    result.append(.init(point:point,capture:target,after:.init(player:p.player & ~(1<<target),defender:next)))
                }
            } else {
                result.append(.init(point:point,capture:nil,after:.init(player:p.player,defender:next)))
            }
        }
        return result
    }
    /// Whether the player, to place, can force a mill within `turns`
    /// placements against every legal reply. Nil when the budget runs out.
    static func canForce(_ p:Position,turns:Int,budget:inout Int)->Bool? {
        guard budget>=p.vacant.count else{budget=0;return nil}
        budget-=p.vacant.count
        if !winning(p).isEmpty{return true}
        guard turns>1 else{return false}
        for point in p.vacant {
            guard let found=forces(p,at:point,turns:turns,budget:&budget) else{return nil}
            if found{return true}
        }
        return false
    }
    static func forces(_ p:Position,at point:Int,turns:Int,budget:inout Int)->Bool? {
        let moved=Position(player:p.player | (1<<point),defender:p.defender)
        if forms(moved.player,at:point){return true}
        guard turns>1 else{return false}
        let replies=responses(moved)
        guard !replies.isEmpty else{return false}
        for r in replies {
            guard let found=canForce(r.after,turns:turns-1,budget:&budget) else{return nil}
            if !found{return false}
        }
        return true
    }
    /// `turns` of three also qualifies Medium; two keeps the earlier proof.
    static func proof(_ p:Position,limit:Int=LogicalDifficultyCalibration.maxOperations,turns:Int=2)->SpatialDifficultyProof.Result {
        let maxOps=max(0,limit);var remaining=maxOps
        func spend(_ count:Int)->Bool {
            guard remaining>=count else{remaining=0;return false};remaining-=count;return true
        }
        func result(_ status:LogicalDifficultyCalibration.Status,band:Difficulty?=nil,decisions:Int=0)->SpatialDifficultyProof.Result {
            .init(status:status,band:band,decisions:decisions,operations:maxOps-remaining)
        }
        guard p.valid,p.player.nonzeroBitCount==6,p.defender.nonzeroBitCount==6,
              points(p.player).allSatisfy({!forms(p.player,at:$0)}),
              points(p.defender).allSatisfy({!forms(p.defender,at:$0)})
        else{return result(.invalidBoard)}
        guard spend(p.vacant.count) else{return result(.outsideProofBudget)}
        let direct=winning(p)
        if !direct.isEmpty{return direct.count==1 ? result(.measured,band:.beginner):result(.outsideProofBudget)}
        var forced=0
        for point in p.vacant {
            let moved=Position(player:p.player | (1<<point),defender:p.defender)
            let reply=responses(moved)
            guard !reply.isEmpty,spend(moved.vacant.count+reply.count) else{return result(.outsideProofBudget)}
            var guaranteed=true
            for r in reply {
                guard spend(r.after.vacant.count) else{return result(.outsideProofBudget)}
                if winning(r.after).isEmpty{guaranteed=false}
            }
            if guaranteed{forced+=1}
        }
        if forced==1{return result(.measured,band:.easy,decisions:1)}
        guard forced==0,turns==3 else{return result(.outsideProofBudget)}
        let deepLimit=maxOps*16
        var deep=deepLimit,openings=0
        for point in p.vacant {
            guard let found=forces(p,at:point,turns:3,budget:&deep) else{return result(.outsideProofBudget)}
            if found{openings+=1}
        }
        guard openings==1 else{return result(.outsideProofBudget)}
        return .init(status:.measured,band:.medium,decisions:2,operations:maxOps-remaining+deepLimit-deep)
    }
    struct Candidate {let position:Position;let history:[Int]}
    static func generate(seed:UInt64,band:Difficulty)->Candidate? {
        guard band == .beginner || band == .easy || band == .medium else{return nil}
        var rng=SeededRandom(seed:seed)
        for _ in 0..<4096 {
            var p=Position(player:0,defender:0),history=[Int]()
            // Restricted generation: all twelve alternating placements were
            // legal and no mill occurred earlier, so no capture was omitted.
            for turn in 0..<12 {
                let current=turn%2==0 ? p.player:p.defender
                let choices=p.vacant.filter{!forms(current | (1<<$0),at:$0)}
                guard !choices.isEmpty else{break}
                let next=choices[rng.int(below:choices.count)];history.append(next)
                if turn%2==0{p.player |= (1<<next)}else{p.defender |= (1<<next)}
            }
            guard history.count==12 else{continue}
            if proof(p,turns:band == .medium ? 3:2).band==band{return .init(position:p,history:history)}
        }
        return nil
    }
}

/// Published local solo practice, separate from the generic calibrated
/// daily catalogue and competition wire. Positions are stable across replay.
public struct MillPlacementPuzzle:Equatable,Sendable {
    public let seed:UInt64
    public let recipeVersion:Int
    public let difficulty:Difficulty
    fileprivate let root:MillPlacement.Position
    public var player:[Int]{MillPlacement.points(root.player)}
    public var defender:[Int]{MillPlacement.points(root.defender)}
}
public enum MillPlacementGenerator {
    public static let recipeVersion=1
    public static let supportedDifficulties:[Difficulty]=[.beginner,.easy,.medium]
    public static var lines:[[Int]]{MillPlacement.lines.map(MillPlacement.points)}
    public static func generate(difficulty:Difficulty,seed:UInt64)->MillPlacementPuzzle? {
        guard let candidate=MillPlacement.generate(seed:seed,band:difficulty) else{return nil}
        return .init(seed:seed,recipeVersion:recipeVersion,difficulty:difficulty,root:candidate.position)
    }
    public static func replay(recipeVersion:Int,difficulty:Difficulty,seed:UInt64)->MillPlacementPuzzle? {
        guard recipeVersion==Self.recipeVersion else{return nil}
        return generate(difficulty:difficulty,seed:seed)
    }
}
public struct MillPlacementSession:Sendable{
    public enum Status:String,Sendable{case playing,won,failed}
    public struct Transition:Equatable,Sendable{
        public let placed:Int
        public let defenderPlacement:Int?
        public let removed:Int?
        public let status:Status
    }
    public let puzzle:MillPlacementPuzzle
    private var position:MillPlacement.Position
    public private(set)var status:Status = .playing
    public private(set)var remaining:Int
    public var player:[Int]{MillPlacement.points(position.player)}
    public var defender:[Int]{MillPlacement.points(position.defender)}
    public var legal:[Int]{status == .playing ? position.vacant:[]}
    public var completedLine:[Int]?{
        guard status == .won else{return nil}
        return MillPlacement.lines.first{position.player & $0 == $0}.map(MillPlacement.points)
    }
    public init(puzzle:MillPlacementPuzzle){
        self.puzzle=puzzle;position=puzzle.root
        switch puzzle.difficulty {
        case .beginner:remaining=1
        case .easy:remaining=2
        default:remaining=3
        }
    }
    public mutating func play(point:Int)->Transition?{
        guard status == .playing,legal.contains(point) else{return nil}
        position.player |= (1<<point);remaining-=1
        if MillPlacement.forms(position.player,at:point){
            status = .won
            return .init(placed:point,defenderPlacement:nil,removed:nil,status:status)
        }
        if remaining==0{
            status = .failed
            return .init(placed:point,defenderPlacement:nil,removed:nil,status:status)
        }
        let replies=MillPlacement.responses(position)
        // Legal defender takes a reply after which no mill can be forced in the
        // placements left, so an incorrect choice cannot be rescued. Among
        // those (or all, if none) it minimizes immediate winning placements;
        // deterministic enumeration order settles ties.
        var pool=replies
        if remaining>1 {
            let refuting=replies.filter{reply in
                var budget=LogicalDifficultyCalibration.maxOperations*16
                return MillPlacement.canForce(reply.after,turns:remaining,budget:&budget) == false
            }
            if !refuting.isEmpty{pool=refuting}
        }
        guard let reply=pool.min(by:{MillPlacement.winning($0.after).count < MillPlacement.winning($1.after).count}) else{
            status = .failed
            return .init(placed:point,defenderPlacement:nil,removed:nil,status:status)
        }
        position=reply.after
        return .init(placed:point,defenderPlacement:reply.point,removed:reply.capture,status:status)
    }
}
