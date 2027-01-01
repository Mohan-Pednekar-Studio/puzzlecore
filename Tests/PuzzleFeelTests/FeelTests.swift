import Foundation
import PuzzleFeel
import XCTest

final class FeelTests: XCTestCase {
    func testEveryEventHasAPatternAndAShortCue() {
        for event in BoardFeel.allCases {
            XCTAssertFalse(event.tones.isEmpty, event.rawValue)
            let wave = SoundSynth.wav(event.tones)
            XCTAssertEqual(String(decoding: wave.prefix(4), as: UTF8.self), "RIFF", event.rawValue)
            XCTAssertLessThan(wave.count, SoundSynth.sampleRate * 2, event.rawValue)
        }
    }

    func testGateDropsRepeatsAndShieldsACelebration() {
        var gate = FeelGate()
        XCTAssertTrue(gate.admit(BoardFeel.place, at: 10))
        XCTAssertFalse(gate.admit(BoardFeel.place, at: 10.01))
        XCTAssertTrue(gate.admit(BoardFeel.solved, at: 10.02))
        XCTAssertFalse(gate.admit(BoardFeel.select, at: 10.3))
        XCTAssertTrue(gate.admit(BoardFeel.select, at: 11))
    }

    func testAHintIsNotCutOffByTheMoveItMakes() {
        var gate = FeelGate()
        XCTAssertTrue(gate.admit(BoardFeel.hint, at: 10))
        XCTAssertFalse(gate.admit(BoardFeel.move, at: 10.01))
        XCTAssertFalse(gate.admit(BoardFeel.select, at: 10.01))
    }
}
