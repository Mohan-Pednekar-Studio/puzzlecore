import Foundation

/// Neutral two-row relay-sowing tactic. Sows in one fixed anticlockwise ring;
/// the pit following the last seed supplies the next handful. If that pit
/// is empty, capture the following pit and end the turn. Optional regional
/// four-seed/facing captures and refill rounds are not part of this variant.
package enum RelaySowing {
    static let pits=14
    static let initial=[Int](repeating:6,count:pits)
    static let total=84
    struct Position:Equatable,Sendable {
        var seeds:[Int]
        var held:[Int]
        var side:Int
        var valid:Bool {
            seeds.count==pits && held.count==2 && (0..<2).contains(side) &&
            (seeds+held).allSatisfy{(0...total).contains($0)} &&
            seeds.reduce(0,+)+held.reduce(0,+)==total
        }
    }
    struct Step:Equatable,Sendable {
        let pit:Int
        let gained:Int
        let after:Position
        let operations:Int
    }
    struct Trace:Hashable {let seeds:[Int];let pit:Int}
    static func indices(_ side:Int)->Range<Int>{(side*7)..<((side+1)*7)}
    static func apply(_ p:Position,pit:Int)->Step?{
        guard p.valid,indices(p.side).contains(pit),p.seeds[pit]>0 else{return nil}
        var seeds=p.seeds,held=p.held,at=pit,seen=Set<Trace>(),operations=0
        // Detect relay cycles and refuse an unqualified candidate, rather than
        // arbitrarily truncating an otherwise legal turn to a different result.
        for _ in 0..<160 {
            guard seen.insert(.init(seeds:seeds,pit:at)).inserted else{return nil}
            let hand=seeds[at];seeds[at]=0;operations+=1
            for _ in 0..<hand{at=(at+1)%pits;seeds[at]+=1;operations+=1}
            let next=(at+1)%pits
            if seeds[next]==0 {
                let captured=(next+1)%pits,gained=seeds[captured]
                held[p.side]+=gained;seeds[captured]=0
                let after=Position(seeds:seeds,held:held,side:1-p.side)
                guard after.valid else{return nil}
                return Step(pit:pit,gained:gained,after:after,operations:operations+1)
            }
            at=next
        }
        return nil
    }
    /// For proof, all selectable pits must have finite, well-defined results.
    static func moves(_ p:Position)->[Step]? {
        guard p.valid else{return nil}
        var result=[Step]()
        for i in indices(p.side) where p.seeds[i]>0 {
            guard let next=apply(p,pit:i) else{return nil}
            result.append(next)
        }
        return result
    }
    struct Plan {let target:Int;let band:Difficulty}
    /// Derive a target from the complete decision tree, not a nominal tier.
    /// A direct unique capture qualifies Beginner; Easy must exceed every
    /// immediate capture and have one unique opening even under worst response.
    static func target(_ p:Position,band:Difficulty)->Int?{
        guard p.side==0,let legal=moves(p),legal.count>=2 else{return nil}
        let direct=legal.map(\.gained),maxOne=direct.max() ?? 0
        if band == .beginner{return maxOne>=2 && direct.filter{$0==maxOne}.count==1 ? maxOne:nil}
        if band == .medium{return deepTarget(p,legal:legal)}
        guard band == .easy else{return nil}
        var totals=[Int]()
        for move in legal {
            guard let replies=moves(move.after),!replies.isEmpty else{return nil}
            var minimum=Int.max
            for reply in replies {
                guard let follow=moves(reply.after) else{return nil}
                minimum=min(minimum,move.gained+(follow.map(\.gained).max() ?? 0))
            }
            totals.append(minimum)
        }
        guard let best=totals.max(),best>maxOne,totals.filter({$0==best}).count==1 else{return nil}
        return best
    }
    /// The most the player can guarantee from `move` over `turns` turns.
    static func guaranteed(_ move:Step,turns:Int)->Int? {
        if turns==1{return move.gained}
        guard let replies=moves(move.after),!replies.isEmpty else{return move.gained}
        var least=Int.max
        for reply in replies {
            guard let follow=moves(reply.after) else{return nil}
            var best=0
            for next in follow {
                guard let value=guaranteed(next,turns:turns-1) else{return nil}
                best=max(best,value)
            }
            least=min(least,move.gained+best)
        }
        return least
    }
    private static func deepTarget(_ p:Position,legal:[Step])->Int? {
        var two=0,totals=[Int]()
        for move in legal {
            guard let short=guaranteed(move,turns:2),let long=guaranteed(move,turns:3) else{return nil}
            two=max(two,short);totals.append(long)
        }
        guard let best=totals.max(),best>two,totals.filter({$0==best}).count==1 else{return nil}
        return best
    }
    /// Whether the player, to move, can guarantee `need` more seeds within `turns`.
    static func canReach(_ p:Position,need:Int,turns:Int)->Bool? {
        guard let legal=moves(p) else{return nil}
        for move in legal {
            guard let value=guaranteed(move,turns:turns) else{return nil}
            if value>=need{return true}
        }
        return false
    }
    struct Candidate {let position:Position;let target:Int;let history:[Int]}
    static func generate(seed:UInt64,band:Difficulty)->Candidate? {
        var rng=SeededRandom(seed:seed)
        for _ in 0..<128 {
            var p=Position(seeds:initial,held:[0,0],side:0),history=[Int]()
            for _ in 0..<44 {
                if p.side==0,(4...24).contains(p.seeds.reduce(0,+)),
                   let target=target(p,band:band),
                   MoveDifficultyProof.assessRelaySowing(p,target:target,turns:band == .medium ? 3:2).band==band {
                    return Candidate(position:p,target:target,history:history)
                }
                guard let legal=moves(p),!legal.isEmpty else{break}
                let step=legal[rng.int(below:legal.count)]
                history.append(step.pit);p=step.after
            }
        }
        return nil
    }
}

extension MoveDifficultyProof {
    /// Bounded complete tactical proof, classified by necessary decisions rather
    /// than number of seed drops or time to perform the relay.
    static func assessRelaySowing(_ p:RelaySowing.Position,target:Int,
                                 operationLimit:Int=LogicalDifficultyCalibration.maxOperations,
                                 turns:Int=2)->SpatialDifficultyProof.Result {
        let limit=max(0,operationLimit);var remaining=limit
        func spend(_ n:Int)->Bool {guard remaining>=n else{remaining=0;return false};remaining-=n;return true}
        func result(_ status:LogicalDifficultyCalibration.Status,band:Difficulty?=nil,decisions:Int=0)->SpatialDifficultyProof.Result {
            .init(status:status,band:band,decisions:decisions,operations:limit-remaining)
        }
        func charge(_ steps:[RelaySowing.Step])->Bool{spend(1+steps.reduce(0){$0+$1.operations})}
        guard p.valid,p.side==0,target>=2,target<=p.seeds.reduce(0,+) else{return result(.invalidBoard)}
        guard spend(1) else{return result(.outsideProofBudget)}
        guard let legal=RelaySowing.moves(p),legal.count>=2 else{return result(.outsideProofBudget)}
        guard charge(legal) else{return result(.outsideProofBudget)}
        let immediate=legal.filter{$0.gained>=target}
        if !immediate.isEmpty{return immediate.count==1 ? result(.measured,band:.beginner):result(.outsideProofBudget)}
        var forced=0
        for step in legal {
            guard let replies=RelaySowing.moves(step.after) else{return result(.outsideProofBudget)}
            guard charge(replies) else{return result(.outsideProofBudget)}
            if replies.isEmpty{continue}
            var guaranteed=true
            for reply in replies {
                guard let follow=RelaySowing.moves(reply.after) else{return result(.outsideProofBudget)}
                guard charge(follow) else{return result(.outsideProofBudget)}
                if !follow.contains(where:{step.gained+$0.gained>=target}){guaranteed=false}
            }
            if guaranteed{forced+=1}
        }
        if forced==1{return result(.measured,band:.easy,decisions:1)}
        guard forced==0,turns==3 else{return result(.outsideProofBudget)}
        var openings=0
        for step in legal {
            guard let value=RelaySowing.guaranteed(step,turns:3) else{return result(.outsideProofBudget)}
            if value>=target{openings+=1}
        }
        return openings==1 ? result(.measured,band:.medium,decisions:2):result(.outsideProofBudget)
    }
}

/// Neutral consumer practice API. The player starts from a reachable
/// late-round position and collects an additional target in one or two turns.
public struct RelaySowingPracticePuzzle:Equatable,Sendable {
    public let seed:UInt64
    public let difficulty:Difficulty
    public let recipeVersion:Int
    public let target:Int
    fileprivate let initial:RelaySowing.Position
    public var pits:[Int]{initial.seeds}
    public var held:[Int]{initial.held}
}
public enum RelaySowingPracticeGenerator {
    public static let recipeVersion=1
    public static let supportedDifficulties:[Difficulty]=[.beginner,.easy,.medium]
    public static func generate(difficulty:Difficulty,seed:UInt64)->RelaySowingPracticePuzzle?{
        guard supportedDifficulties.contains(difficulty),let c=RelaySowing.generate(seed:seed,band:difficulty) else{return nil}
        return .init(seed:seed,difficulty:difficulty,recipeVersion:recipeVersion,target:c.target,initial:c.position)
    }
    public static func replay(recipeVersion:Int,difficulty:Difficulty,seed:UInt64)->RelaySowingPracticePuzzle?{
        guard recipeVersion==Self.recipeVersion else{return nil}
        return generate(difficulty:difficulty,seed:seed)
    }
}
public struct RelaySowingPracticeSession:Sendable{
    public enum Status:String,Sendable{case playing,won,failed}
    public struct Phase:Equatable,Sendable{
        public let pit:Int
        public let gained:Int
        public let pits:[Int]
        public let held:[Int]
    }
    public struct Transition:Equatable,Sendable{
        public let player:Phase
        public let response:Phase?
        public let status:Status
    }
    public let puzzle:RelaySowingPracticePuzzle
    private var position:RelaySowing.Position
    public private(set)var status:Status = .playing
    public private(set)var turnsRemaining:Int
    public init(puzzle:RelaySowingPracticePuzzle){
        self.puzzle=puzzle;self.position=puzzle.initial
        switch puzzle.difficulty {
        case .beginner:turnsRemaining=1
        case .easy:turnsRemaining=2
        default:turnsRemaining=3
        }
    }
    public var pits:[Int]{position.seeds}
    public var held:[Int]{position.held}
    public var collected:Int{position.held[0]-puzzle.initial.held[0]}
    public var legalPits:[Int]{status == .playing ? RelaySowing.moves(position)?.map(\.pit) ?? []:[]}
    private func phase(_ s:RelaySowing.Step)->Phase{.init(pit:s.pit,gained:s.gained,pits:s.after.seeds,held:s.after.held)}
    public mutating func play(pit:Int)->Transition?{
        guard status == .playing,position.side==0,let move=RelaySowing.moves(position)?.first(where:{$0.pit==pit}) else{return nil}
        position=move.after;turnsRemaining-=1
        let player=phase(move);var response:Phase?
        if collected>=puzzle.target{status = .won}
        else if turnsRemaining==0{status = .failed}
        else if let replies=RelaySowing.moves(position),!replies.isEmpty{
            // The opponent takes a reply that keeps the target out of reach in
            // the turns left, then the least achievable next capture; stable
            // topology order breaks ties. A wrong choice is not rescued.
            var pool=replies
            if turnsRemaining>1 {
                let need=puzzle.target-collected
                let refuting=replies.filter{RelaySowing.canReach($0.after,need:need,turns:turnsRemaining) == false}
                if !refuting.isEmpty{pool=refuting}
            }
            let sorted=pool.map{r in
                (r,RelaySowing.moves(r.after)?.map(\.gained).max() ?? 0)
            }
            let worst=sorted.min{a,b in a.1==b.1 ? a.0.pit<b.0.pit:a.1<b.1}!.0
            position=worst.after;response=phase(worst)
            if legalPits.isEmpty{status = .failed}
        } else {status = .failed}
        return .init(player:player,response:response,status:status)
    }
}
