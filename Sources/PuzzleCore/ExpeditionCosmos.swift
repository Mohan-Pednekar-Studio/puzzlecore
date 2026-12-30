import PuzzleMechanics
import Foundation

/// A generated Expedition Cosmos. Its weekly identity and v1 recipe are frozen so a saved
/// landing site never changes when another week begins or a new puzzle type is added.
public struct ExpeditionCosmos: Sendable, Hashable {
    public enum ID: Codable, Hashable, Sendable {
        case curated
        case weeklyV1(monday: DayKey)
        case voyageV2(started: Int64)
        case journeyV3(started: Int64, galaxy: Int)
        case calibratedCuratedV4
        case journeyV4(started: Int64, galaxy: Int)

        public var isInitial: Bool { self == .curated || self == .calibratedCuratedV4 }

        public var isCalibrated: Bool {
            switch self { case .calibratedCuratedV4, .journeyV4: true; default: false }
        }

        /// All nested map identities retain their own recipe version.
        public var journeyLocation: (started:Int64,galaxy:Int,calibrated:Bool)? {
            switch self {
            case .journeyV3(let start,let galaxy): (start,galaxy,false)
            case .journeyV4(let start,let galaxy): (start,galaxy,true)
            default: nil
            }
        }

        /// Shares the dailies' Gregorian civil day, not a locale-dependent week number.
        public static func weekly(containing day: DayKey) -> ID {
            .weeklyV1(monday: day.offset(by: 1 - day.isoWeekday))
        }

        public var monday: DayKey? {
            if case .weeklyV1(let monday) = self { return monday }
            return nil
        }

        public var startedAt: Date? {
            switch self {
            case .voyageV2(let seconds), .journeyV3(let seconds, _), .journeyV4(let seconds,_):
                return Date(timeIntervalSince1970: Double(seconds))
            default: return nil
            }
        }

        public func packID(for kind: PuzzleKind) -> String {
            switch self {
            case .curated: return Expedition.packPrefix + kind.rawValue
            case .calibratedCuratedV4: return Expedition.packPrefix + "c4." + kind.rawValue
            case .journeyV4(let started,let galaxy):
                return Expedition.packPrefix + "v4.\(started).\(galaxy).\(kind.rawValue)"
            case .voyageV2(let started):
                return Expedition.packPrefix + "v2.\(started).\(kind.rawValue)"
            case .journeyV3(let started, let galaxy):
                return Expedition.packPrefix + "v3.\(started).\(galaxy).\(kind.rawValue)"
            case .weeklyV1(let monday):
                return Expedition.packPrefix + "w1.\(monday.dayNumber).\(kind.rawValue)"
            }
        }

        /// Decode both original pack IDs and generated pack IDs. Reject unknown recipe versions
        /// and malformed or non-Monday identities rather than treating them as curated worlds.
        public static func parse(packID: String) -> (id: ID, kind: PuzzleKind)? {
            guard packID.hasPrefix(Expedition.packPrefix) else { return nil }
            let tail = String(packID.dropFirst(Expedition.packPrefix.count))
            if let kind = PuzzleKind(rawValue: tail) { return (.curated, kind) }
            let parts = tail.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count == 2, parts[0] == "c4", let kind = PuzzleKind(rawValue:String(parts[1])),
               ExpeditionCosmos.v1Kinds.contains(kind) { return (.calibratedCuratedV4,kind) }
            if parts.count == 3, parts[0] == "v2", let started = Int64(parts[1]),
               (0...253_402_300_799).contains(started), String(started) == parts[1],
               let kind = PuzzleKind(rawValue: String(parts[2])),
               ExpeditionCosmos.v1Kinds.contains(kind) {
                return (.voyageV2(started: started), kind)
            }
            if parts.count == 4, (parts[0] == "v3" || parts[0] == "v4"), let started = Int64(parts[1]),
               (0...253_402_300_799).contains(started), String(started) == parts[1],
               let galaxy = Int(parts[2]), String(galaxy) == parts[2],
               let kind = PuzzleKind(rawValue: String(parts[3])),
               ExpeditionCosmos.v1Kinds.contains(kind),
               let id = JourneyTopology(started:started,calibrated:parts[0] == "v4").mapID(galaxy),
               ExpeditionCosmos(id: id).kinds.contains(kind) {
                return (id, kind)
            }
            guard parts.count == 3, parts[0] == "w1",
                  let number = Int(parts[1]), (0...3_000_000).contains(number),
                  String(number) == parts[1], let kind = PuzzleKind(rawValue: String(parts[2])),
                  ExpeditionCosmos.v1Kinds.contains(kind) else { return nil }
            let monday = DayKey(dayNumber: number)
            guard monday.isoWeekday == 1 else { return nil }
            return (.weeklyV1(monday: monday), kind)
        }
    }

    private static let v1Systems: [Expedition.StarSystem] = [
        .init(id: "lumen", name: "Lumen", blurb: "Number grids, where every digit has its place.",
              kinds: [.sudoku, .latinSquare, .futoshiki, .magicSquare, .kropki], center: .init(x: 310, y: 1680)),
        .init(id: "vesper", name: "Vesper", blurb: "A new constellation of puzzles.",
              kinds: [.takuzu, .nonogram, .lightUp, .loneNumbers, .queens], center: .init(x: 690, y: 1320)),
        .init(id: "halcyon", name: "Halcyon", blurb: "A new constellation of puzzles.",
              kinds: [.jigsawSudoku, .sumCages, .cageMath, .skyscrapers, .mapColouring], center: .init(x: 310, y: 960)),
        .init(id: "orrery", name: "Orrery", blurb: "A new constellation of puzzles.",
              kinds: [.maze, .knightsTour, .shapeFit], center: .init(x: 690, y: 600)),
        .init(id: "far-reach", name: "Far Reach", blurb: "A new constellation of puzzles.",
              kinds: [.pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs], center: .init(x: 330, y: 240)),
    ]
    private static let v1Kinds = v1Systems.flatMap(\.kinds)
    private static let v1Difficulties: [Difficulty] = [.easy, .easy, .medium, .medium, .hard]

    public let id: ID
    public let systems: [Expedition.StarSystem]
    private let mirrored: Bool
    private let generatedSites: [PuzzleKind: [Difficulty]]
    public static let cooldown: TimeInterval = 7 * 24 * 60 * 60
    public static let completionReward = 50
    /// Frozen planning weights, in seconds; based on the achievement work model's
    /// per-cell/per-move costs and increasing board sizes. Not a timed-play requirement.
    public static func voyageWorkSeconds(_ difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner: 45
        case .easy: 75
        case .medium: 120
        case .hard: 180
        case .expert: 240
        }
    }

    public init(id: ID) {
        self.id = id
        switch id {
        case .curated, .calibratedCuratedV4:
            systems = Expedition.systems
            mirrored = false
            if id.isCalibrated {
                generatedSites = Dictionary(uniqueKeysWithValues: Expedition.kinds.map { kind in
                    (kind,Expedition.siteDifficulties.compactMap { CalibratedModePolicy.odysseyBand(kind:kind,desired:$0) }.sorted())
                })
            } else { generatedSites = [:] }
        case .weeklyV1(let monday):
            // Keep the original free puzzle types free and paid puzzle types paid. V1 uses
            // exactly the original system capacities and safe map geometry.
            var rng = SeededRandom(seed: Seeds.combine(0x434F_534D_4F53_0001,
                                                       UInt64(bitPattern: Int64(monday.dayNumber))))
            let free = rng.shuffled(Self.v1Systems[0].kinds)
            let paid = rng.shuffled(Self.v1Systems.dropFirst().flatMap(\.kinds))
            let mirror = (monday.dayNumber / 7).isMultiple(of: 2)
            mirrored = mirror
            generatedSites = [:]
            var offset = 0
            systems = Self.v1Systems.enumerated().map { index, template in
                let n = template.kinds.count
                let kinds = index == 0 ? free : Array(paid[offset..<(offset+n)])
                if index != 0 { offset += n }
                let center = Expedition.MapPoint(x: mirror ? 1000 - template.center.x : template.center.x,
                                                 y: template.center.y)
                return .init(id: template.id, name: template.name, blurb: template.blurb,
                             kinds: kinds, center: center)
            }
        case .voyageV2(let started), .journeyV3(let started, _), .journeyV4(let started,_):
            let seed: UInt64
            if let location = id.journeyLocation {
                let galaxy = location.galaxy
                guard (0...253_402_300_799).contains(started), JourneyTopology(started:started,calibrated:location.calibrated).galaxy(galaxy) != nil else {
                    systems = []
                    mirrored = false
                    generatedSites = [:]
                    return
                }
                let recipe: UInt64 = location.calibrated ? 0x434F_534D_4F53_0004 : 0x434F_534D_4F53_0003
                seed = Seeds.combine(recipe, UInt64(bitPattern: started), UInt64(galaxy))
            } else {
                seed = Seeds.combine(0x434F_534D_4F53_0002, UInt64(bitPattern: started))
            }
            var rng = SeededRandom(seed: seed)
            let count = 4 + rng.int(below: 2)
            let mirror = rng.int(below: 2) == 0
            mirrored = mirror
            let free = rng.shuffled(Self.v1Systems[0].kinds)
            let paid = rng.shuffled(Self.v1Systems.dropFirst().flatMap(\.kinds))
            var offset = 0
            var route: [Expedition.StarSystem] = []
            var sites: [PuzzleKind: [Difficulty]] = [:]
            for index in 0..<count {
                let template = Self.v1Systems[index]
                let capacity = index == 0 ? free.count : 3 + rng.int(below: 2)
                let kinds = index == 0 ? free : Array(paid[offset..<(offset + capacity)])
                if index != 0 { offset += capacity }
                let center = Expedition.MapPoint(x: mirror ? 1000 - template.center.x : template.center.x,
                    y: 1680 - Double(index) * 1440 / Double(count - 1))
                let stars = 1 + rng.int(below: 2)
                route.append(.init(id: template.id, name: template.name, blurb: template.blurb,
                                   kinds: kinds, center: center, starCount: stars))
                let tier = index == count - 1 ? 4 : index * 4 / (count - 1)
                for kind in kinds {
                    let lower = max(0, tier - 1)
                    var levels = [Difficulty.allCases[lower], Difficulty.allCases[tier]]
                    // Include all tiers even when the number of systems varies.
                    if index == count - 1 { levels.append(.expert) }
                    sites[kind] = id.isCalibrated
                        ? levels.compactMap { CalibratedModePolicy.odysseyBand(kind:kind,desired:$0) }.sorted()
                        : levels.sorted()
                }
            }
            // The integer work budget is deterministic and bounded independent of solve speed.
            // Add sites to different planets; sort each planet's difficulty curve afterwards.
            // Every desired global band should occur somewhere in the
            // new Cosmos, not on every planet. Existing legacy geometry and
            // seed sequence stay untouched. Never add an unavailable tier.
            if id.isCalibrated {
                for tier in Difficulty.allCases where !sites.values.contains(where:{$0.contains(tier)}) {
                    if let existing = route.dropFirst().reversed().flatMap(\.kinds).first(where: {
                        CalibratedPuzzleGenerator.supports(tier,for:$0)
                    }) { sites[existing,default:[]].append(tier) }
                    else if let extra = paid.first(where:{
                        sites[$0] == nil && CalibratedPuzzleGenerator.supports(tier,for:$0)
                    }), let last = route.last {
                        route[route.count-1] = .init(id:last.id,name:last.name,blurb:last.blurb,
                            kinds:last.kinds+[extra],center:last.center,starCount:last.starCount)
                        let first = CalibratedPuzzleGenerator.availableDifficulties(for:extra).first ?? tier
                        sites[extra] = [first,tier].sorted()
                    }
                }
            }
            let target = 14_400 + rng.int(below: 6_961)
            let allKinds = route.flatMap(\.kinds)
            var effort = sites.values.flatMap { $0 }.reduce(0) { $0 + Self.voyageWorkSeconds($1) }
            while effort < target {
                let kind = allKinds[rng.int(below: allKinds.count)]
                let existing = sites[kind]!
                let tier = existing.last!
                let level = rng.int(below: 3) == 0 ? existing.first! : tier
                sites[kind, default: []].append(level)
                effort += Self.voyageWorkSeconds(level)
            }
            for kind in allKinds { sites[kind]?.sort() }
            systems = route
            generatedSites = sites
        }
    }

    public var kinds: [PuzzleKind] { systems.flatMap(\.kinds) }
    public var siteDifficulties: [Difficulty] {
        (id == .curated || id == .calibratedCuratedV4) ? Expedition.siteDifficulties : Self.v1Difficulties
    }
    public func siteDifficulties(for kind: PuzzleKind) -> [Difficulty] {
        generatedSites[kind] ?? siteDifficulties
    }
    public var totalSites: Int { kinds.reduce(0) { $0 + siteDifficulties(for: $1).count } }
    public var estimatedWorkSeconds: Int {
        kinds.flatMap { siteDifficulties(for: $0) }.reduce(0) { $0 + Self.voyageWorkSeconds($1) }
    }
    public var isVoyage: Bool { id.startedAt != nil }
    public func requiredSites(inSystem index: Int) -> Int {
        guard systems.indices.contains(index) else { return 0 }
        return isVoyage ? systems[index].kinds.reduce(0) { $0 + siteDifficulties(for: $1).count } : Expedition.sitesToChartNextSystem
    }

    public func systemIndex(of kind: PuzzleKind) -> Int? {
        systems.firstIndex { $0.kinds.contains(kind) }
    }

    public func system(of kind: PuzzleKind) -> Expedition.StarSystem? {
        systemIndex(of: kind).map { systems[$0] }
    }

    public func position(of kind: PuzzleKind) -> Expedition.MapPoint {
        if id == .curated || id == .calibratedCuratedV4 { return Expedition.position(of: kind) }
        guard let index = systemIndex(of: kind), let slot = systems[index].kinds.firstIndex(of: kind) else {
            return .init(x: 500, y: 960)
        }
        let system = systems[index]
        let turn = index.isMultiple(of: 2) ? 1.0 : -1.0
        let angle = (-90.0 + 30.0 * turn + 360.0 / Double(system.kinds.count) * Double(slot)) * .pi / 180
        let radius = 165.0 + (slot.isMultiple(of: 2) ? 0 : 28)
        return .init(x: system.center.x + (mirrored ? -1 : 1) * radius * cos(angle),
                     y: system.center.y + radius * sin(angle))
    }

    public func packID(for kind: PuzzleKind) -> String { id.packID(for: kind) }

    public func pack(for kind: PuzzleKind) -> PuzzlePack? {
        if id == .curated { return Expedition.pack(for: kind) }
        guard let system = system(of: kind), let index = systemIndex(of: kind) else { return nil }
        let packID = id.packID(for: kind)
        let levels = siteDifficulties(for: kind).enumerated().map { site, difficulty in
            PackLevel(ref: .init(packID: packID, index: site), kind: kind, difficulty: difficulty,
                      seed: Seeds.combine(Seeds.code(for: packID), UInt64(site)), size: nil)
        }
        var stages: [PuzzlePack.Stage] = []
        for difficulty in siteDifficulties(for: kind) {
            if let last = stages.last, last.difficulty == difficulty {
                stages[stages.count - 1] = .init(kind: kind, difficulty: difficulty, count: last.count + 1, size: nil)
            } else {
                stages.append(.init(kind: kind, difficulty: difficulty, count: 1, size: nil))
            }
        }
        return .init(id: packID, name: kind.displayName, regionID: "expedition-\(index)",
                     origin: "\(system.name) system", blurb: kind.tagline, stages: stages, levels: levels)
    }

    public func sitesSolved(inSystem index: Int, solved: (String) -> Set<Int>) -> Int {
        guard systems.indices.contains(index) else { return 0 }
        return systems[index].kinds.reduce(0) { total, kind in
            total + solved(packID(for: kind)).filter { siteDifficulties(for: kind).indices.contains($0) }.count
        }
    }

    public func sitesSolved(solved: (String) -> Set<Int>) -> Int {
        systems.indices.reduce(0) { $0 + sitesSolved(inSystem: $1, solved: solved) }
    }

    public func isComplete(solved: (String) -> Set<Int>) -> Bool {
        totalSites > 0 && sitesSolved(solved: solved) == totalSites
    }

    public func openSystems(solved: (String) -> Set<Int>) -> Int {
        var open = 1
        while open < systems.count, sitesSolved(inSystem: open - 1, solved: solved) >= requiredSites(inSystem: open - 1) { open += 1 }
        return open
    }

    public func isOpen(_ kind: PuzzleKind, solved: (String) -> Set<Int>) -> Bool {
        guard let index = systemIndex(of: kind) else { return false }
        return index < openSystems(solved: solved)
    }

    public func isOpen(_ ref: PackLevelRef, solved: (String) -> Set<Int>) -> Bool {
        guard let parsed = ID.parse(packID: ref.packID), parsed.id == id,
              siteDifficulties(for: parsed.kind).indices.contains(ref.index), isOpen(parsed.kind, solved: solved) else { return false }
        let done = solved(ref.packID)
        return ref.index == 0 || done.contains(ref.index) || done.contains(ref.index - 1)
    }

    public func suggestedPlanet(solved: (String) -> Set<Int>,
                                canEnter: (Expedition.StarSystem) -> Bool = { _ in true }) -> PuzzleKind {
        let reachable = systems.prefix(openSystems(solved: solved)).filter(canEnter).flatMap(\.kinds)
        return reachable.first { kind in
            !Set(siteDifficulties(for: kind).indices).isSubset(of: solved(packID(for: kind)))
        } ?? reachable.last ?? .sudoku
    }
}

/// Only activated weekly identities need persisting. The old pack progress remains the source
/// of truth for completion; all identities before the current one are completed.
public struct ExpeditionCosmosHistory: Codable, Hashable, Sendable {
    public private(set) var activated: [ExpeditionCosmos.ID] = []

    private var calibratedInitial: Bool?
    public init(calibrated: Bool = false) { calibratedInitial = calibrated ? true : nil }

    public var initial: ExpeditionCosmos.ID { calibratedInitial == true ? .calibratedCuratedV4 : .curated }
    public var current: ExpeditionCosmos.ID { activated.last ?? initial }

    public var completed: [ExpeditionCosmos.ID] {
        guard !activated.isEmpty else { return [] }
        return [initial] + Array(activated.dropLast())
    }

    public var nextVoyageAt: Date? {
        if let start = current.startedAt { return start.addingTimeInterval(ExpeditionCosmos.cooldown) }
        // Legacy weekly maps retain their old eligibility boundary.
        return current.monday?.offset(by: 7).date()
    }

    @discardableResult
    public mutating func advanceVoyageIfEligible(now: Date, solved: (String) -> Set<Int>) -> ExpeditionCosmos.ID? {
        if current.journeyLocation != nil || current.isCalibrated { return nil }
        guard ExpeditionCosmos(id: current).isComplete(solved: solved),
              nextVoyageAt.map({ now >= $0 }) ?? true else { return nil }
        let seconds = now.timeIntervalSince1970.rounded(.down)
        guard seconds >= 0, seconds <= 253_402_300_799 else { return nil }
        let next = ExpeditionCosmos.ID.voyageV2(started: Int64(seconds))
        guard !activated.contains(next) else { return nil }
        activated.append(next)
        return next
    }

    /// The next map in a nested journey opens immediately after a genuine full galaxy.
    /// A *new Cosmos* still requires the current Cosmos to be fully solved and the
    /// original start-anchored weekly cooldown; never require a timer between galaxies.
    public var nextJourneyAt: Date? {
        if let location = current.journeyLocation,
           (0..<6).contains(location.galaxy),
           JourneyTopology(started:location.started,calibrated:location.calibrated).mapID(location.galaxy+1) != nil { return nil }
        return nextVoyageAt
    }

    @discardableResult
    public mutating func advanceJourneyIfEligible(now: Date, calibrated: Bool = false, solved: (String) -> Set<Int>) -> ExpeditionCosmos.ID? {
        guard ExpeditionCosmos(id: current).isComplete(solved: solved) else { return nil }
        let next: ExpeditionCosmos.ID
        if let location = current.journeyLocation {
            let started = location.started, galaxy = location.galaxy
            let root = JourneyTopology(started:started,calibrated:location.calibrated)
            let admitted = Set(activated)
            // Require a contiguous, genuinely completed prefix. Even a damaged imported
            // history must not skip or re-create a prior region.
            guard let currentMap = root.mapID(galaxy), currentMap == current,
                  now >= Date(timeIntervalSince1970: Double(started)),
                  root.galaxies.prefix(galaxy + 1).allSatisfy({ region in
                      guard let id = root.mapID(region.index), admitted.contains(id) else { return false }
                      return ExpeditionCosmos(id: id).isComplete(solved: solved)
                  }) else { return nil }
            if let sibling = root.mapID(galaxy + 1) {
                next = sibling
            } else {
                guard root.isComplete(solved: solved),
                      nextJourneyAt.map({ now >= $0 }) ?? true else { return nil }
                let seconds = now.timeIntervalSince1970.rounded(.down)
                guard seconds >= 0, seconds <= 253_402_300_799 else { return nil }
                next = (calibrated || current.isCalibrated) ? .journeyV4(started:Int64(seconds),galaxy:0) : .journeyV3(started:Int64(seconds),galaxy:0)
            }
        } else {
            guard nextJourneyAt.map({ now >= $0 }) ?? true else { return nil }
            let seconds = now.timeIntervalSince1970.rounded(.down)
            guard seconds >= 0, seconds <= 253_402_300_799 else { return nil }
            next = (calibrated || current.isCalibrated) ? .journeyV4(started:Int64(seconds),galaxy:0) : .journeyV3(started:Int64(seconds),galaxy:0)
        }
        guard !activated.contains(next) else { return nil }
        activated.append(next)
        return next
    }

    /// The complete hierarchy is based on genuinely solved leaves, not claimed history or
    /// a cached display label. Looking back at an archived map cannot downgrade it.
    public func chapter(solved: (String) -> Set<Int>) -> JourneyChapter {
        let maps = [initial] + activated
        var completePlanets = 0
        var completeSystems = 0
        var completeGalaxies = 0
        var rootStarts = [Int64:Bool]()
        for id in maps {
            let map = ExpeditionCosmos(id: id)
            completePlanets += map.kinds.filter { kind in
                Set(map.siteDifficulties(for: kind).indices).isSubset(of: solved(map.packID(for: kind)))
            }.count
            completeSystems += map.systems.filter { system in
                system.kinds.allSatisfy { kind in
                    Set(map.siteDifficulties(for: kind).indices).isSubset(of: solved(map.packID(for: kind)))
                }
            }.count
            if map.isComplete(solved: solved) { completeGalaxies += 1 }
            if let location = id.journeyLocation { rootStarts[location.started] = location.calibrated }
        }
        let admitted = Set(maps)
        let completedRoots = rootStarts.filter { started,calibrated in
            let root = JourneyTopology(started:started,calibrated:calibrated)
            return root.galaxies.allSatisfy { region in
                root.mapID(region.index).map { admitted.contains($0) } ?? false
            } && root.isComplete(solved: solved)
        }.count
        if completedRoots >= 2 { return .odyssey }
        if completedRoots >= 1 { return .voyage }
        if completeGalaxies >= 2 { return .traverse }
        if completeSystems >= 2 { return .expedition }
        if completePlanets >= 1 { return .probe }
        return .inception
    }

    /// A missed week doesn't create a backlog, and clock rollback can't unlock an older Cosmos.
    /// Returns the identity newly activated, or nil if completion/week eligibility is not met.
    @discardableResult
    mutating func advanceIfEligible(today: DayKey, solved: (String) -> Set<Int>) -> ExpeditionCosmos.ID? {
        guard current.startedAt == nil, !current.isCalibrated, ExpeditionCosmos(id: current).isComplete(solved: solved) else { return nil }
        let next = ExpeditionCosmos.ID.weekly(containing: today)
        if let last = current.monday, let monday = next.monday, monday <= last { return nil }
        activated.append(next)
        return next
    }
}
