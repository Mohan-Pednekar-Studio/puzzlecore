import Foundation

extension LogicalDifficultyCalibration {
    /// Apply exactly the first two common deduction strategies to the
    /// unregistered dot-grid candidate. Do not invent a higher band.
    static func assessLoopTree(initial:[Int],clues:[Int],operationLimit:Int=maxOperations)->Difficulty? {
        guard operationLimit>0 else{return nil}
        var budget=operationLimit
        for strategy in strategies.prefix(2) {
            switch LoopTree.solveDetailed(initial,clues:clues,combined:strategy.combined,budget:&budget) {
            case .fixedPoint(let entries):
                if entries.allSatisfy({$0>=0}) {
                    guard LoopTree.valid(entries),zip(clues,LoopTree.degrees(entries)).allSatisfy({$0<0 || $0==$1}) else{return nil}
                    // A complete sound deduction means only this completion
                    // is possible; check the exact finite universe as defence.
                    guard budget>=LoopTree.trees.count else{return nil}
                    budget-=LoopTree.trees.count
                    return LoopTree.compatible(initial,clues:clues)==[entries] ? strategy.band:nil
                }
            case .invalid,.exhausted:return nil
            }
        }
        return nil
    }
}
public struct LoopPracticeEdge: Equatable,Sendable {
    public let from:Int
    public let to:Int
}
public struct LoopPracticeVertex: Equatable,Sendable {
    public let x:Int
    public let y:Int
}
public struct LoopPracticePuzzle: Equatable,Sendable {
    public let seed:UInt64
    public let recipeVersion:Int
    public let difficulty:Difficulty
    public let clues:[Int?]
    public let fixed:[Bool?]

    /// Verify actual rule satisfaction, without exposing any reference
    /// solution or accepting unknowns/altered fixed links.
    public func isSolved(_ links:[Bool?])->Bool {
        guard links.count==fixed.count,
              links.allSatisfy({$0 != nil}),
              zip(fixed,links).allSatisfy({$0==nil || $0==$1}) else{return false}
        let entries=links.map{$0==true ? 1:0}
        return LoopTree.valid(entries) &&
            zip(clues,LoopTree.degrees(entries)).allSatisfy({$0==nil || $0==$1})
    }
    /// Only expose the actual closed perimeter of a solved board.
    public func boundary(_ links:[Bool?])->[LoopPracticeVertex]? {
        guard isSolved(links),let p=LoopTree.boundary(links.map{$0==true ? 1:0}) else{return nil}
        return p.map{.init(x:$0.x,y:$0.y)}
    }
}
public enum LoopPracticeGenerator {
    public static let recipeVersion=1
    public static let gridSize=LoopTree.size
    public static let edges=LoopTree.edges.map{LoopPracticeEdge(from:$0.0,to:$0.1)}
    public static let supportedDifficulties:[Difficulty]=[.beginner,.easy]
    public static func generate(difficulty:Difficulty,seed:UInt64)->LoopPracticePuzzle? {
        let proof:LoopTree.ProofClass
        switch difficulty {
        case .beginner:proof = .degree
        case .easy:proof = .connectivity
        default:return nil
        }
        guard let p=LoopTree.generate(seed:seed,proof:proof),
              LogicalDifficultyCalibration.assessLoopTree(initial:p.initial,clues:p.clues)==difficulty
        else{return nil}
        return .init(seed:seed,recipeVersion:recipeVersion,difficulty:difficulty,
                     clues:p.clues.map{$0<0 ? nil:$0},fixed:p.initial.map{$0<0 ? nil:($0==1)})
    }
    public static func replay(recipeVersion version:Int,difficulty:Difficulty,seed:UInt64)->LoopPracticePuzzle?{
        guard version==recipeVersion else{return nil}
        return generate(difficulty:difficulty,seed:seed)
    }
}
