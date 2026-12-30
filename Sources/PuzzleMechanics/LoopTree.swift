import Foundation

/// Neutral restricted one-boundary dot-grid candidate. A spanning tree of
/// disks and nonoverlapping links has one closed boundary. This is not a
/// general solver for all traditional loop artwork.
enum LoopTree {
    static let size=3
    static let nodes=9
    static let edges:[(Int,Int)] = {
        var result=[(Int,Int)]()
        for r in 0..<size {for c in 0..<(size-1) {result.append((r*size+c,r*size+c+1))}}
        for r in 0..<(size-1) {for c in 0..<size {result.append((r*size+c,(r+1)*size+c))}}
        return result
    }()
    static let incident=(0..<nodes).map{n in edges.indices.filter{edges[$0].0==n || edges[$0].1==n}}
    struct Connectivity {let connected:Bool;let cycle:Bool;let roots:[Int]}
    static func connectivity(_ links:[Int])->Connectivity {
        var parents=Array(0..<nodes),cycle=false
        func root(_ x:Int)->Int {
            var x=x
            while parents[x] != x { x=parents[x] }
            return x
        }
        for i in links {
            let (a,b)=edges[i];let x=root(a),y=root(b)
            if x==y {cycle=true}else{parents[x]=y}
        }
        let roots=(0..<nodes).map{root($0)}
        return Connectivity(connected:Set(roots).count==1,cycle:cycle,roots:roots)
    }
    static let trees:[[Int]] = {
        var result=[[Int]]()
        for mask in 0..<(1<<edges.count) where mask.nonzeroBitCount==nodes-1 {
            let selected=edges.indices.filter{mask & (1<<$0) != 0}
            let g=connectivity(selected)
            if g.connected && !g.cycle { result.append(edges.indices.map{mask & (1<<$0) != 0 ? 1:0}) }
        }
        return result
    }()
    static func valid(_ tree:[Int])->Bool {
        guard tree.count==edges.count,tree.allSatisfy({$0==0 || $0==1}) else{return false}
        let g=connectivity(tree.indices.filter{tree[$0]==1})
        return g.connected && !g.cycle
    }
    static func degrees(_ tree:[Int])->[Int] {incident.map{e in e.reduce(0){$0+tree[$1]}}}
    static func compatible(_ initial:[Int],clues:[Int],limit:Int=2)->[[Int]] {
        guard initial.count==edges.count,clues.count==nodes,
              initial.allSatisfy({(-1...1).contains($0)}),clues.indices.allSatisfy({(-1...incident[$0].count).contains(clues[$0])}),limit>0 else{return []}
        var matches=[[Int]]()
        for t in trees where zip(initial,t).allSatisfy({$0 == -1 || $0==$1}) &&
            zip(clues,degrees(t)).allSatisfy({$0 == -1 || $0==$1}) {
            matches.append(t)
            if matches.count==limit {break}
        }
        return matches
    }
    enum DeductionResult: Equatable, Sendable {
        case fixedPoint([Int])
        case invalid
        case exhausted
    }
    static func solve(_ input:[Int],clues:[Int],combined:Bool)->[Int]? {
        var budget=LogicalDifficultyCalibration.maxOperations
        if case let .fixedPoint(result)=solveDetailed(input,clues:clues,combined:combined,budget:&budget){return result}
        return nil
    }
    /// Bounded fixed-point deduction. Count rule checks, never elapsed time,
    /// number of taps, or total repeated deductions when assigning a band.
    static func solveDetailed(_ input:[Int],clues:[Int],combined:Bool,budget:inout Int)->DeductionResult {
        guard input.count==edges.count,clues.count==nodes,
              input.allSatisfy({(-1...1).contains($0)}),clues.indices.allSatisfy({(-1...incident[$0].count).contains(clues[$0])}) else{return .invalid}
        var s=input
        while true {
            guard budget>0 else{return .exhausted};budget-=1
            let before=s
            for node in clues.indices where clues[node]>=0 {
                guard budget>0 else{return .exhausted};budget-=1
                let list=incident[node], unknown=list.filter{s[$0] < 0}
                let need=clues[node]-list.filter{s[$0]==1}.count
                guard need>=0,need<=unknown.count else{return .invalid}
                if need==0 {for i in unknown{s[i]=0}}
                else if need==unknown.count {for i in unknown{s[i]=1}}
            }
            guard budget>=2 else{budget=0;return .exhausted};budget-=2
            let opened=s.indices.filter{s[$0]==1}, possible=s.indices.filter{s[$0] != 0}
            let g=connectivity(opened)
            guard !g.cycle,connectivity(possible).connected else{return .invalid}
            if combined {
                for i in s.indices where s[i] == -1 {
                    guard budget>0 else{return .exhausted};budget-=1
                    let (a,b)=edges[i]
                    if g.roots[a]==g.roots[b] {s[i]=0}
                }
                for i in s.indices where s[i] == -1 {
                    guard budget>0 else{return .exhausted};budget-=1
                    if !connectivity(s.indices.filter{s[$0] != 0 && $0 != i}).connected {s[i]=1}
                }
                guard budget>0 else{return .exhausted};budget-=1
                if s.filter({$0==1}).count==nodes-1 {for i in s.indices where s[i]==(-1){s[i]=0}}
            }
            if s==before {return .fixedPoint(s)}
        }
    }
    enum ProofClass: String, Sendable {case degree, connectivity}
    static func classify(_ initial:[Int],clues:[Int])->ProofClass? {
        let matches=compatible(initial,clues:clues)
        guard matches.count==1 else{return nil}
        if solve(initial,clues:clues,combined:false)==matches[0]{return .degree}
        if solve(initial,clues:clues,combined:true)==matches[0]{return .connectivity}
        return nil
    }
    struct Generated:Equatable,Sendable {let initial:[Int];let clues:[Int];let solution:[Int];let seed:UInt64;let proof:ProofClass}
    static func generate(seed:UInt64,proof:ProofClass,attemptLimit:Int=256)->Generated? {
        guard (1...4096).contains(attemptLimit) else{return nil}
        var rng=SeededRandom(seed:seed)
        for _ in 0..<attemptLimit {
            let tree=trees[rng.int(below:trees.count)], actual=degrees(tree)
            let given=Set(rng.shuffled(Array(0..<nodes)).prefix(3+rng.int(below:7)))
            let locked=Set(rng.shuffled(Array(edges.indices)).prefix(rng.int(below:8)))
            let clues=actual.indices.map{given.contains($0) ? actual[$0]: -1}
            let initial=tree.indices.map{locked.contains($0) ? tree[$0]: -1}
            if classify(initial,clues:clues)==proof {return .init(initial:initial,clues:clues,solution:tree,seed:seed,proof:proof)}
        }
        return nil
    }
}

extension LoopTree {
    struct Point: Hashable,Comparable,Sendable {
        let x:Int;let y:Int
        static func <(a:Self,b:Self)->Bool { (a.y,a.x)<(b.y,b.x) }
    }
    /// Derive an actual one-component orthogonal boundary from the selected
    /// disk-and-link polyomino. Returned vertices are unique; close the last
    /// vertex to the first when rendering with original rounded artwork.
    static func boundary(_ tree:[Int])->[Point]? {
        guard valid(tree) else{return nil}
        func dot(_ i:Int)->Point {Point(x:3*(i%size)+1,y:3*(i/size)+1)}
        var cells=Set((0..<nodes).map(dot))
        for i in tree.indices where tree[i]==1 {
            let (u,v)=edges[i],a=dot(u),b=dot(v)
            let dx=(b.x-a.x)/3,dy=(b.y-a.y)/3
            for k in 1...2 {cells.insert(Point(x:a.x+k*dx,y:a.y+k*dy))}
        }
        var graph=[Point:Set<Point>]()
        func add(_ a:Point,_ b:Point) {graph[a,default:[]].insert(b);graph[b,default:[]].insert(a)}
        for c in cells {
            let x=c.x,y=c.y
            let tl=Point(x:x,y:y),tr=Point(x:x+1,y:y),bl=Point(x:x,y:y+1),br=Point(x:x+1,y:y+1)
            if !cells.contains(Point(x:x,y:y-1)){add(tl,tr)}
            if !cells.contains(Point(x:x+1,y:y)){add(tr,br)}
            if !cells.contains(Point(x:x,y:y+1)){add(bl,br)}
            if !cells.contains(Point(x:x-1,y:y)){add(tl,bl)}
        }
        guard let start=graph.keys.min(),graph.values.allSatisfy({$0.count==2}) else{return nil}
        var path=[start],visited:Set<Point>=[start],prev=start
        guard var cur=graph[start]?.min() else{return nil}
        while cur != start {
            guard visited.insert(cur).inserted,let options=graph[cur],
                  let next=options.first(where:{$0 != prev}) else{return nil}
            path.append(cur);prev=cur;cur=next
        }
        return path.count==graph.count ? path:nil
    }
}
