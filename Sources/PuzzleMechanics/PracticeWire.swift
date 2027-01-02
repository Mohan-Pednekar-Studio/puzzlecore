import Foundation

/// A separate versioned local-practice contract for non-Puzzle payloads.
/// Product names, saves, entitlements and competition do not cross this API.
/// The existing PuzzleWire request/response and C ABI remain unchanged.
public enum PracticeWire {
    public static let schemaVersion = 1
    public static let maximumRequestBytes = 4096
    public enum Family: String, Codable, CaseIterable, Sendable { case pandiagonal, huntGraph, loopTree }
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy]
    public enum Operation: String, Codable, Sendable { case generate, evaluate }
    public enum Failure: String, Codable, Sendable {
        case requestTooLarge, invalidRequest, unsupportedSchema, unsupportedRecipe
        case unsupportedDifficulty, invalidSeed, invalidInput, unavailable
    }
    public struct Move: Codable, Equatable, Sendable {
        public let from: Int
        public let to: Int
        public init(from:Int,to:Int) {self.from=from;self.to=to}
    }
    public struct Request: Codable, Sendable {
        public let schemaVersion: Int
        public let family: Family
        public let operation: Operation
        public let recipeVersion: Int
        public let difficulty: Difficulty
        public let seed: String
        public let entries: [Int?]?
        public let links: [Bool?]?
        public let moves: [Move]?
        public init(family:Family,operation:Operation,recipeVersion:Int=1,difficulty:Difficulty,seed:String,
                    entries:[Int?]?=nil,links:[Bool?]?=nil,moves:[Move]?=nil,schemaVersion:Int=PracticeWire.schemaVersion) {
            self.family=family;self.operation=operation;self.recipeVersion=recipeVersion
            self.difficulty=difficulty;self.seed=seed;self.entries=entries;self.links=links
            self.moves=moves;self.schemaVersion=schemaVersion
        }
    }
    public struct Square: Codable, Equatable, Sendable {
        public let size:Int
        public let target:Int
        public let givens:[Int?]
        public let conflicts:[Int]
        public let solved:Bool
    }
    public struct Edge: Codable, Equatable, Sendable { public let from:Int;public let to:Int }
    public struct Point: Codable, Equatable, Sendable { public let x:Int;public let y:Int }
    public struct Loop: Codable, Equatable, Sendable {
        public let size:Int
        public let clues:[Int?]
        public let fixed:[Bool?]
        public let edges:[Edge]
        public let solved:Bool
        public let boundary:[Point]?
    }
    public struct Hunt: Codable, Equatable, Sendable {
        public let nodeCount:Int
        public let topology:[Edge]
        public let hunters:[Int]
        public let herd:[Int]
        public let captures:Int
        public let legalMoves:[Move]
        public let status:String
        public let remainingTurns:Int
    }
    public struct Response: Codable, Equatable, Sendable {
        public let schemaVersion:Int
        public let family:Family?
        public let recipeVersion:Int?
        public let difficulty:Difficulty?
        public let seed:String?
        public let square:Square?
        public let loop:Loop?
        public let hunt:Hunt?
        public let error:Failure?
        fileprivate static func rejected(_ error:Failure)->Self {
            .init(schemaVersion:PracticeWire.schemaVersion,family:nil,recipeVersion:nil,difficulty:nil,seed:nil,
                  square:nil,loop:nil,hunt:nil,error:error)
        }
        fileprivate static func accepted(_ r:Request,square:Square?=nil,loop:Loop?=nil,hunt:Hunt?=nil)->Self{
            .init(schemaVersion:PracticeWire.schemaVersion,family:r.family,recipeVersion:r.recipeVersion,difficulty:r.difficulty,
                  seed:r.seed,square:square,loop:loop,hunt:hunt,error:nil)
        }
    }

    public static func execute(_ r:Request)->Response{
        execute(r, qualifiedBands: false)
    }

    // V2 calls the same mechanical route; V1 retains its historical two-band
    // acceptance, wire schema and exact bytes.
    static func execute(_ r:Request, qualifiedBands:Bool)->Response{
        guard r.schemaVersion==schemaVersion else{return .rejected(.unsupportedSchema)}
        guard r.recipeVersion==recipeVersion else{return .rejected(.unsupportedRecipe)}
        let bands: [Difficulty]
        if qualifiedBands {
            switch r.family {
            case .pandiagonal: bands = PandiagonalPracticeGenerator.supportedDifficulties
            case .huntGraph: bands = HuntPracticeGenerator.supportedDifficulties
            case .loopTree: bands = LoopPracticeGenerator.supportedDifficulties
            }
        } else { bands = supportedDifficulties }
        guard bands.contains(r.difficulty) else{return .rejected(.unsupportedDifficulty)}
        guard r.seed.utf8.count<=20,let seed=UInt64(r.seed),String(seed)==r.seed else{return .rejected(.invalidSeed)}
        if r.operation == .generate, r.entries != nil || r.links != nil || r.moves != nil{return .rejected(.invalidInput)}
        switch r.family {
        case .pandiagonal:
            guard r.links==nil,r.moves==nil else{return .rejected(.invalidInput)}
            if r.operation == .evaluate {
                guard let entries=r.entries,entries.count==16,
                      entries.allSatisfy({$0.map{(1...16).contains($0)} ?? true})
                else{return .rejected(.invalidInput)}
            }
            guard let p=PandiagonalPracticeGenerator.replay(recipeVersion:r.recipeVersion,difficulty:r.difficulty,seed:seed)
            else{return .rejected(.unavailable)}
            let entries=r.entries ?? p.givens
            guard zip(p.givens,entries).allSatisfy({$0==nil || $0==$1}) else{return .rejected(.invalidInput)}
            return .accepted(r,square:.init(size:PandiagonalPracticePuzzle.size,target:PandiagonalPracticePuzzle.target,
                                           givens:p.givens,conflicts:p.conflicts(in:entries).sorted(),solved:p.isSolved(entries)))
        case .loopTree:
            guard r.entries==nil,r.moves==nil else{return .rejected(.invalidInput)}
            if r.operation == .evaluate {
                guard let links=r.links,links.count==LoopPracticeGenerator.edges.count else{return .rejected(.invalidInput)}
            }
            guard let p=LoopPracticeGenerator.replay(recipeVersion:r.recipeVersion,difficulty:r.difficulty,seed:seed)
            else{return .rejected(.unavailable)}
            let links=r.links ?? p.fixed
            guard zip(p.fixed,links).allSatisfy({$0==nil || $0==$1}) else{return .rejected(.invalidInput)}
            return .accepted(r,loop:.init(size:LoopPracticeGenerator.gridSize,clues:p.clues,fixed:p.fixed,
                                           edges:LoopPracticeGenerator.edges.map{.init(from:$0.from,to:$0.to)},
                                           solved:p.isSolved(links),boundary:p.boundary(links)?.map{.init(x:$0.x,y:$0.y)}))
        case .huntGraph:
            guard r.entries==nil,r.links==nil else{return .rejected(.invalidInput)}
            let limit=r.difficulty == .beginner ? 1 : (r.difficulty == .medium ? 3 : 2)
            if r.operation == .evaluate {
                guard let moves=r.moves,moves.count<=limit,
                      moves.allSatisfy({(0..<HuntPracticeGenerator.nodeCount).contains($0.from) && (0..<HuntPracticeGenerator.nodeCount).contains($0.to)})
                else{return .rejected(.invalidInput)}
            }
            guard let p=HuntPracticeGenerator.replay(recipeVersion:r.recipeVersion,difficulty:r.difficulty,seed:seed)
            else{return .rejected(.unavailable)}
            var s=HuntPracticeSession(puzzle:p)
            for move in r.moves ?? [] {
                guard s.play(from:move.from,to:move.to) != nil else{return .rejected(.invalidInput)}
            }
            return .accepted(r,hunt:.init(nodeCount:HuntPracticeGenerator.nodeCount,
                                           topology:HuntPracticeGenerator.links.map{.init(from:$0.from,to:$0.to)},
                                           hunters:s.board.hunters,herd:s.board.herd,captures:s.board.captures,
                                           legalMoves:s.legalMoves.compactMap{m in m.from.map{.init(from:$0,to:m.to)}},
                                           status:s.status.rawValue,remainingTurns:s.remainingHunterTurns))
        }
    }

    public static func handle(_ data:Data)->Data{
        let response:Response
        if data.count>maximumRequestBytes{response = .rejected(.requestTooLarge)}
        else if let request=try? JSONDecoder().decode(Request.self,from:data){response=execute(request)}
        else{response = .rejected(.invalidRequest)}
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        return (try? encoder.encode(response)) ?? Data("{\"error\":\"unavailable\",\"schemaVersion\":1}".utf8)
    }
}
