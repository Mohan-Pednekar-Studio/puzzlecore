@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class NavigationAccessoryPolicyTests: XCTestCase {
    func testPriorityAndSuppressingRedundantOrUnsafeCues() {
        func cue(_ playing: Bool = false, _ permitted: Bool = true, _ active: Bool = false,
                 _ onLeague: Bool = false, _ solo: Bool = false, _ atlas: Bool = false,
                 _ ready: Int = 0) -> NavigationAccessoryPolicy.Cue? {
            NavigationAccessoryPolicy.choose(playing: playing, permitted: permitted, activeLeague: active,
                onLeague: onLeague, soloResume: solo, onAtlas: atlas, readyDiscoveries: ready)
        }
        XCTAssertEqual(cue(false, true, true, false, true, true, 2), .leagueResume)
        XCTAssertNil(cue(false, true, true, true, true, true, 2))
        XCTAssertEqual(cue(false, true, false, false, true, true, 2), .soloResume)
        XCTAssertEqual(cue(false, true, false, false, false, true, 2), .discovery)
        XCTAssertNil(cue(false, true, false, false, false, false, 2))
        XCTAssertNil(cue(false, true, false, false, false, true, 0))
        XCTAssertNil(cue(true, true, true, false, true, true, 2))
        XCTAssertNil(cue(false, false, true, false, true, true, 2))
    }
}
