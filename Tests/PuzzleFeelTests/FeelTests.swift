import Foundation
@testable import PuzzleFeel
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

    func testInvalidOrOversizedCuesAreSilent() {
        let silent = SoundSynth.wav([])
        let invalid: [SoundTone] = [
            SoundTone(-1, 0.1, 440), SoundTone(.nan, 0.1, 440), SoundTone(.infinity, 0.1, 440),
            SoundTone(0, -0.1, 440), SoundTone(0, .nan, 440), SoundTone(0, .infinity, 440),
            SoundTone(0, 1e12, 440), SoundTone(4.9, 0.2, 440),
            SoundTone(0, 0.1, .nan), SoundTone(0, 0.1, -1), SoundTone(0, 0.1, 440, .infinity),
            SoundTone(0, 0.1, 440, nil, .nan), SoundTone(0, 0.1, 440, nil, 2),
        ]
        for tone in invalid {
            XCTAssertEqual(SoundSynth.wav([tone]), silent, "\(tone)")
        }
        let good = [SoundTone(0, 0.1, 440)]
        for value in [Double.nan, .infinity, -1, 100] {
            XCTAssertEqual(SoundSynth.wav(good, pitch: value), silent)
            XCTAssertEqual(SoundSynth.wav(good, brightness: value), silent)
        }
        XCTAssertEqual(SoundSynth.wav(Array(repeating: good[0], count: SoundSynth.maximumTones + 1)), silent)
    }

    func testEveryBoardCueStaysAudible() {
        for event in BoardFeel.allCases {
            XCTAssertTrue(SoundSynth.wav(event.tones).dropFirst(44).contains { $0 != 0 }, event.rawValue)
        }
    }

    private struct Numbered: FeelEvent {
        let number: Int
        var interval = 10.0
        var spec: HapticSpec { HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: interval) }
        var tones: [SoundTone] { [] }
    }

    func testGateMemoryIsBoundedAndKeepsRepeatTimingAndShield() {
        var gate = FeelGate()
        XCTAssertTrue(gate.admit(BoardFeel.solved, at: 0))
        for number in 0..<1000 {
            XCTAssertTrue(gate.admit(Numbered(number: number, interval: 0.1), at: 1 + Double(number)))
        }
        XCTAssertLessThanOrEqual(gate.rememberedEvents, FeelGate.capacity)
        XCTAssertTrue(gate.admit(Numbered(number: -1), at: 2000))
        XCTAssertFalse(gate.admit(Numbered(number: -1), at: 2009))
        XCTAssertTrue(gate.admit(Numbered(number: -1), at: 2010))

        var shielded = FeelGate()
        XCTAssertTrue(shielded.admit(BoardFeel.solved, at: 0))
        for number in 0..<200 { XCTAssertFalse(shielded.admit(Numbered(number: number), at: 0.1)) }
        XCTAssertFalse(shielded.admit(BoardFeel.select, at: 0.5))
    }

    func testInvalidSpecTimingBecomesZero() {
        for value in [Double.nan, .infinity, -1] {
            let spec = HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: value, hold: value)
            XCTAssertEqual(spec.minimumInterval, 0)
            XCTAssertEqual(spec.hold, 0)
            let pulse = HapticPulse(at: value, intensity: value, sharpness: value, duration: value)
            XCTAssertEqual(pulse, HapticPulse(at: 0, intensity: 0, sharpness: 0))
        }
    }
}
