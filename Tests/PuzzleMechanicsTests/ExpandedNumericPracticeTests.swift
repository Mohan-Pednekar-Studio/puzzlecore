import Foundation
import XCTest
@testable import PuzzleMechanics

final class ExpandedNumericPracticeTests: XCTestCase {
    func testNewBandsUseActualAcceptedReplayAndNeverExposeAnswers() throws {
        typealias Wire = PracticeWireV2
        let candidates: [(Wire.Family, PuzzleKind, Difficulty, UInt64)] = [
            (.magicSquare,.magicSquare,.medium,3233525438824603705),
            (.magicSquare,.magicSquare,.hard,12648430),
            (.magicSquare,.magicSquare,.expert,6674314954967342638),
            (.knightsTour,.knightsTour,.expert,7100852740393843128),
            (.binaryPuzzle,.takuzu,.hard,12648430),
            (.binaryPuzzle,.takuzu,.expert,6674314954967342638),
            (.futoshiki,.futoshiki,.medium,12648430),
            (.futoshiki,.futoshiki,.hard,12648430),
            (.skyscrapers,.skyscrapers,.medium,7443394777625878551),
            (.skyscrapers,.skyscrapers,.hard,12648430),
            (.skyscrapers,.skyscrapers,.expert,7443394777625878551),
            (.cageMath,.cageMath,.medium,5930393134370291179),
            (.cageMath,.cageMath,.hard,16608084399260703952),
            (.sumCages,.sumCages,.medium,12648430),
            (.sumCages,.sumCages,.hard,12648430),
            (.jigsawSudoku,.jigsawSudoku,.medium,12648430),
            (.jigsawSudoku,.jigsawSudoku,.hard,12648430),
            (.dots,.kropki,.medium,12648430),
        ]
        for (family, kind, band, root) in candidates {
            let label = "\(family)/\(band)"
            XCTAssertTrue(family.supportedDifficulties.contains(band), label)
            let req = Wire.Request(family: family, operation:.generate,recipeVersion:family.recipeVersion,difficulty:band,seed:String(root))
            let bytes = Wire.handle(try JSONEncoder().encode(req))
            let response = try JSONDecoder().decode(Wire.Response.self,from:bytes)
            let visible = try XCTUnwrap(response.numeric, "\(label): \(String(decoding:bytes,as:UTF8.self))")
            let accepted = try XCTUnwrap(response.seed.flatMap(UInt64.init),label)
            let p = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:kind,difficulty:band,seed:accepted),label)
            XCTAssertEqual(visible.givens,p.givens,label)
            XCTAssertEqual(visible.symbols,p.symbols,label)
            func evaluate(_ entries:[Int?])->Wire.Response {
                Wire.execute(.init(family:family,operation:.evaluate,recipeVersion:family.recipeVersion,difficulty:band,seed:String(accepted),entries:entries))
            }
            XCTAssertEqual(evaluate(p.startEntries),response,label)
            XCTAssertTrue(try XCTUnwrap(evaluate(p.solution.map(Optional.some)).numeric,label).solved,label)
            XCTAssertEqual(evaluate([]).error,.invalidInput,label)
            XCTAssertFalse(String(decoding:bytes,as:UTF8.self).contains("\"solution\""),label)
            print("QUALIFIED \(label) accepted=\(accepted) size=\(p.size)")
        }
    }
}
