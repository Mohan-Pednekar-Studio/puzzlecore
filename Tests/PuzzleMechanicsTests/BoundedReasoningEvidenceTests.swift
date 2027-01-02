import Foundation
import XCTest
@testable import PuzzleMechanics

final class BoundedReasoningEvidenceTests: XCTestCase {
    func testConsumerProofMatchesExistingNeutralEvidenceAtEveryBound() throws {
        let engine = LogicalDifficultyCalibration.self
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for kind: PuzzleKind in [.magicSquare, .mineLogic, .nonogram, .towerOfHanoi] {
            let p = PuzzleGenerator.generate(kind:kind, difficulty:.beginner, seed:42)
            for requested in [-1, 0, 10, 500, engine.ordinaryOperationLimit, Int.max] {
                let limit = min(max(0,requested),engine.ordinaryOperationLimit)
                let actual = engine.boundedAssess(p, operationLimit:requested)
                XCTAssertEqual(actual,engine.assess(p,operationLimit:limit),kind.rawValue)
                XCTAssertLessThanOrEqual(actual.proofOperations,limit)
            }
            for requested in [-1,0,500,engine.extendedOperationLimit,Int.max] {
                let limit = min(max(0,requested),engine.extendedOperationLimit)
                let actual = engine.boundedAssessSingular(p,operationLimit:requested)
                let expected = engine.assessSingular(p,operationLimit:limit)
                XCTAssertEqual(try encoder.encode(actual),try encoder.encode(expected),kind.rawValue)
                XCTAssertLessThanOrEqual(actual.operations,limit)
            }
        }
    }
}
