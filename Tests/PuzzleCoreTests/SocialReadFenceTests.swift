@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class SocialReadFenceTests: XCTestCase {
    func testOldAccountAndOldRequestCannotPublishEvenAfterSwitchingBack() throws {
        var fence = SocialReadFence()
        XCTAssertNil(fence.begin(identity: nil))
        XCTAssertTrue(fence.update(identity: "a"))
        let first = try XCTUnwrap(fence.begin(identity: "a"))
        XCTAssertTrue(fence.accepts(first, actualIdentity: "a"))
        XCTAssertFalse(fence.accepts(first, actualIdentity: "b"))
        let second = try XCTUnwrap(fence.begin(identity: "a"))
        XCTAssertFalse(fence.accepts(first, actualIdentity: "a"))
        XCTAssertTrue(fence.update(identity: nil))
        XCTAssertFalse(fence.accepts(second, actualIdentity: nil))
        XCTAssertTrue(fence.update(identity: "b"))
        let third = try XCTUnwrap(fence.begin(identity: "b"))
        XCTAssertTrue(fence.accepts(third, actualIdentity: "b"))
        XCTAssertTrue(fence.update(identity: "a"))
        XCTAssertFalse(fence.accepts(second, actualIdentity: "a"))
        XCTAssertNil(fence.begin(identity: "b"))
    }
    func testRepeatedSameAccountAndEmptySignIn() throws {
        var fence = SocialReadFence()
        XCTAssertFalse(fence.update(identity: ""))
        XCTAssertTrue(fence.update(identity: "a"))
        let token = try XCTUnwrap(fence.begin(identity: "a"))
        XCTAssertFalse(fence.update(identity: "a"))
        XCTAssertTrue(fence.accepts(token, actualIdentity: "a"))
    }
    func testWriteScopeRejectsChangedAccountAndReturningAccount() throws {
        XCTAssertNil(SocialAccountScope(identity: nil, revision: 0))
        XCTAssertNil(SocialAccountScope(identity: "", revision: 0))
        let scope = try XCTUnwrap(SocialAccountScope(identity: "a", revision: 4))
        XCTAssertTrue(scope.matches(identity: "a", revision: 4))
        XCTAssertFalse(scope.matches(identity: "b", revision: 5))
        XCTAssertFalse(scope.matches(identity: nil, revision: 5))
        XCTAssertFalse(scope.matches(identity: "a", revision: 6))
    }
}
