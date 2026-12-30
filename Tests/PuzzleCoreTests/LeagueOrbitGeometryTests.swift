@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class LeagueOrbitGeometryTests: XCTestCase {
    func testTenEqualSpheresAndRealPerspective() {
        XCTAssertEqual(League.allCases.count, LeagueOrbitGeometry.tierCount)
        let front = LeagueOrbitGeometry.project(index: 0, focus: 0, pull: 0, ownsFront: false)
        let back = LeagueOrbitGeometry.project(index: 5, focus: 0, pull: 0, ownsFront: false)
        XCTAssertGreaterThan(front.radius, back.radius)
        XCTAssertGreaterThan(abs(front.y - back.y), front.radius + back.radius,
            "The rear center is visible before settling on own league")
        for index in 1...4 {
            let left = LeagueOrbitGeometry.project(index: Double(index), focus: 0, pull: 0, ownsFront: false)
            let right = LeagueOrbitGeometry.project(index: Double(10-index), focus: 0, pull: 0, ownsFront: false)
            XCTAssertEqual(left.x, -right.x, accuracy: 1e-10)
            XCTAssertEqual(left.y, right.y, accuracy: 1e-10)
            XCTAssertEqual(left.radius, right.radius, accuracy: 1e-10)
        }
    }

    func testOwnedPullAlongSightlineAndEclipsedRear() {
        let normal = LeagueOrbitGeometry.project(index: 0, focus: 0, pull: 1, ownsFront: false)
        let owner = LeagueOrbitGeometry.project(index: 0, focus: 0, pull: 1, ownsFront: true)
        let back = LeagueOrbitGeometry.project(index: 5, focus: 0, pull: 1, ownsFront: false)
        XCTAssertEqual(owner.x, normal.x, accuracy: 1e-12)
        XCTAssertEqual(owner.y, normal.y, accuracy: 1e-12)
        XCTAssertEqual(owner.radius / normal.radius, 1.96, accuracy: 0.04)
        XCTAssertGreaterThan(owner.radius, abs(owner.y - back.y) + back.radius)
        for index in [4.0, 6.0] {
            let rear = LeagueOrbitGeometry.project(index: index, focus: 0, pull: 1, ownsFront: false)
            let distance = hypot(owner.x - rear.x, owner.y - rear.y)
            XCTAssertLessThan(distance, owner.radius + rear.radius, "Partial rear overlap")
            XCTAssertGreaterThan(distance, owner.radius - rear.radius, "Rear neighbor is not fully eclipsed")
            let a = owner.radius, b = rear.radius, d = distance
            let area = a*a*acos((d*d+a*a-b*b)/(2*d*a)) + b*b*acos((d*d+b*b-a*a)/(2*d*b))
                - 0.5*sqrt((-d+a+b)*(d+a-b)*(d-a+b)*(d+a+b))
            XCTAssertEqual(area / (.pi * b*b), 0.12, accuracy: 0.03)
        }
    }

    func testBoundedMotionAndInitialMagnetOnly() {
        XCTAssertFalse(LeagueOrbitGeometry.canDepart(from: 0, drag: 50))
        XCTAssertFalse(LeagueOrbitGeometry.canDepart(from: 9, drag: -50))
        XCTAssertFalse(LeagueOrbitGeometry.canDepart(from: 5, drag: 0))
        XCTAssertTrue(LeagueOrbitGeometry.canDepart(from: 0, drag: -50))
        XCTAssertTrue(LeagueOrbitGeometry.canDepart(from: 9, drag: 50))
        let w = 400.0
        XCTAssertEqual(LeagueOrbitGeometry.focus(from: 5, drag: -76, width: w, magnetic: false), 6, accuracy: 0.001)
        XCTAssertEqual(LeagueOrbitGeometry.focus(from: 5, drag: -76, width: w, magnetic: true), 5.5, accuracy: 0.001)
        XCTAssertEqual(LeagueOrbitGeometry.focus(from: 5, drag: -228, width: w, magnetic: true), 7, accuracy: 0.001)
        XCTAssertEqual(LeagueOrbitGeometry.focus(from: 8, drag: -900, width: w, magnetic: false), 9)
        XCTAssertEqual(LeagueOrbitGeometry.focus(from: 1, drag: 900, width: w, magnetic: false), 0)
    }

    func testDragFeedbackOnlyForRealUserTierCrossingOrOwnedDeparture() {
        // Browsing works before League entry, with no magnetic detent.
        XCTAssertNil(LeagueOrbitGeometry.dragFeedback(from: 0, to: 0.49, departingOwned: false))
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 0.49, to: 0.51, departingOwned: false), .select)
        XCTAssertNil(LeagueOrbitGeometry.dragFeedback(from: 0.51, to: 1.2, departingOwned: false))
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 1.2, to: 0.3, departingOwned: false), .select)
        // Fully settled owned departure is stronger once, even before crossing
        // a tier. Later crossing back through the same tier is ordinary.
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 3, to: 3.1, departingOwned: true), .confirm)
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 3.49, to: 3.51, departingOwned: false), .select)
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 3.6, to: 3.4, departingOwned: false), .select)
        // A fast first movement emits just the strongest event; a clamped
        // outward endpoint or unchanged focus never buzzes.
        XCTAssertEqual(LeagueOrbitGeometry.dragFeedback(from: 3, to: 4.7, departingOwned: true), .confirm)
        XCTAssertNil(LeagueOrbitGeometry.dragFeedback(from: 9, to: 9, departingOwned: true))
        XCTAssertNil(LeagueOrbitGeometry.dragFeedback(from: 0, to: -1, departingOwned: false))
        XCTAssertNil(LeagueOrbitGeometry.dragFeedback(from: .nan, to: 1, departingOwned: false))
    }
}
