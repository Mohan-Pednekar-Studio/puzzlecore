import Foundation

// The shared feel of the puzzle games: what a vibration and a cue are, described without any
// platform API. App code names an event; `FeelPlayer` turns it into a vibration and a sound.
// A game with moments of its own (flights, leagues) conforms its own enum to `FeelEvent`.

/// `value` if it is finite and in `0...limit`, otherwise zero. The range check is false for NaN.
private func within(_ value: Double, _ limit: Double) -> Double { (0...limit).contains(value) ? value : 0 }

/// How much an event matters. Higher tiers win over lower ones and briefly shield themselves.
public enum HapticTier: Int, Comparable, Sendable {
    case ambient, feedback, signal, celebration
    public static func < (lhs: HapticTier, rhs: HapticTier) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum HapticImpact: String, Sendable { case light, medium, heavy, soft, rigid }
public enum HapticNotification: String, Sendable { case success, warning, error }

/// One beat of a custom pattern. `duration == 0` is a transient tap.
public struct HapticPulse: Hashable, Sendable {
    public let time: TimeInterval
    public let intensity: Double
    public let sharpness: Double
    public let duration: TimeInterval

    /// Values that aren't finite or are out of range become zero.
    public init(at time: TimeInterval, intensity: Double, sharpness: Double, duration: TimeInterval = 0) {
        self.time = within(time, 5)
        self.intensity = within(intensity, 1)
        self.sharpness = within(sharpness, 1)
        self.duration = within(duration, 5)
    }
}

public indirect enum HapticPattern: Hashable, Sendable {
    case selection
    case impact(HapticImpact, intensity: Double)
    case notification(HapticNotification)
    case custom([HapticPulse], fallback: HapticPattern)

    public var duration: TimeInterval {
        guard case .custom(let pulses, _) = self else { return 0 }
        return pulses.map { $0.time + $0.duration }.max() ?? 0
    }
}

public struct HapticSpec: Hashable, Sendable {
    public let tier: HapticTier
    public let pattern: HapticPattern
    /// Played instead of `pattern` when the player asks for less motion.
    public let reducedPattern: HapticPattern
    /// The same event doesn't repeat faster than this.
    public let minimumInterval: TimeInterval
    /// After playing, events of a lower tier are dropped for this long.
    public let hold: TimeInterval

    public init(tier: HapticTier, pattern: HapticPattern, reducedPattern: HapticPattern? = nil,
                minimumInterval: TimeInterval = 0.05, hold: TimeInterval = 0) {
        self.tier = tier
        self.pattern = pattern
        self.reducedPattern = reducedPattern ?? pattern
        self.minimumInterval = within(minimumInterval, 60)
        self.hold = within(hold, 60)
    }
}

/// One oscillator sweep of a synthesized cue.
public struct SoundTone: Hashable, Sendable {
    public let at: Double
    public let length: Double
    public let from: Double
    public let to: Double
    public let gain: Double

    public init(_ at: Double, _ length: Double, _ from: Double, _ to: Double? = nil, _ gain: Double = 0.30) {
        self.at = at
        self.length = length
        self.from = from
        self.to = to ?? from
        self.gain = gain
    }
}

/// Anything a game can make the player feel and hear.
public protocol FeelEvent: Hashable, Sendable {
    var spec: HapticSpec { get }
    var tones: [SoundTone] { get }
}

/// The moments every puzzle game has.
public enum BoardFeel: String, CaseIterable, FeelEvent {
    /// Focus moved to a cell or piece.
    case select
    /// A value was written into the board.
    case place
    /// A value was removed.
    case clear
    /// A light annotation, such as a pencil note.
    case mark
    case undo
    case hint
    /// A move broke a rule, or isn't legal.
    case conflict
    case lineComplete
    case checkClean
    case solved
    /// A mode or switch changed, or a sheet opened.
    case toggle
    /// A primary action starts something.
    case confirm
    /// An action throws progress away.
    case destructive
    /// Something new opens or is earned.
    case reward
    /// A piece moved or a pit was sown.
    case move

    public var spec: HapticSpec {
        switch self {
        case .select:
            HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: 0.04)
        case .place:
            HapticSpec(tier: .feedback, pattern: .impact(.rigid, intensity: 0.6), minimumInterval: 0.04)
        case .clear:
            HapticSpec(tier: .feedback, pattern: .impact(.soft, intensity: 0.5), minimumInterval: 0.04)
        case .mark:
            HapticSpec(tier: .ambient, pattern: .impact(.soft, intensity: 0.35), minimumInterval: 0.04)
        case .undo:
            HapticSpec(tier: .feedback, pattern: .impact(.soft, intensity: 0.6), minimumInterval: 0.06)
        case .hint:
            // Shields itself from the move the hint goes on to make.
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.45, sharpness: 0.3),
                                         HapticPulse(at: 0.07, intensity: 0.7, sharpness: 0.6)],
                                        fallback: .impact(.medium, intensity: 0.6)),
                       minimumInterval: 0.15, hold: 0.2)
        case .conflict:
            HapticSpec(tier: .signal, pattern: .notification(.warning), minimumInterval: 0.25, hold: 0.2)
        case .lineComplete:
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.5, sharpness: 0.4),
                                         HapticPulse(at: 0.06, intensity: 0.85, sharpness: 0.7)],
                                        fallback: .impact(.medium, intensity: 0.9)),
                       minimumInterval: 0.12, hold: 0.12)
        case .checkClean:
            HapticSpec(tier: .signal, pattern: .notification(.success), minimumInterval: 0.3, hold: 0.3)
        case .solved:
            // Three rising taps that settle into a warm swell.
            HapticSpec(tier: .celebration,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.45, sharpness: 0.35),
                                         HapticPulse(at: 0.09, intensity: 0.65, sharpness: 0.5),
                                         HapticPulse(at: 0.18, intensity: 0.9, sharpness: 0.7),
                                         HapticPulse(at: 0.28, intensity: 0.6, sharpness: 0.2, duration: 0.3)],
                                        fallback: .notification(.success)),
                       reducedPattern: .notification(.success), minimumInterval: 1, hold: 0.8)
        case .toggle:
            HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: 0.05)
        case .confirm:
            HapticSpec(tier: .feedback, pattern: .impact(.medium, intensity: 0.7), minimumInterval: 0.2)
        case .destructive:
            HapticSpec(tier: .feedback, pattern: .impact(.heavy, intensity: 0.8), minimumInterval: 0.3)
        case .reward:
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.5, sharpness: 0.9),
                                         HapticPulse(at: 0.05, intensity: 0.65, sharpness: 0.9),
                                         HapticPulse(at: 0.1, intensity: 0.8, sharpness: 1)],
                                        fallback: .impact(.light, intensity: 1)),
                       reducedPattern: .impact(.light, intensity: 1), minimumInterval: 0.1, hold: 0.15)
        case .move:
            HapticSpec(tier: .feedback,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.7, sharpness: 0.7),
                                         HapticPulse(at: 0.08, intensity: 0.45, sharpness: 0.3)],
                                        fallback: .impact(.rigid, intensity: 0.7)),
                       minimumInterval: 0.08)
        }
    }

    public var tones: [SoundTone] {
        switch self {
        case .select: [SoundTone(0, 0.034, 700, 900, 0.12)]
        case .place: [SoundTone(0, 0.070, 520, 740, 0.26)]
        case .clear: [SoundTone(0, 0.075, 620, 380, 0.20)]
        case .mark: [SoundTone(0, 0.042, 980, 780, 0.10)]
        case .undo: [SoundTone(0, 0.09, 680, 400, 0.23)]
        case .hint: [SoundTone(0, 0.09, 580), SoundTone(0.09, 0.14, 880)]
        case .conflict: [SoundTone(0, 0.11, 330, 260, 0.23), SoundTone(0.09, 0.10, 220, nil, 0.12)]
        case .lineComplete: [SoundTone(0, 0.11, 660), SoundTone(0.08, 0.17, 990)]
        case .checkClean: [SoundTone(0, 0.11, 720), SoundTone(0.10, 0.20, 1080)]
        case .solved: [SoundTone(0, 0.15, 523), SoundTone(0.12, 0.19, 659), SoundTone(0.25, 0.27, 784)]
        case .toggle: [SoundTone(0, 0.045, 620, 820, 0.13)]
        case .confirm: [SoundTone(0, 0.12, 440, 660, 0.23)]
        case .destructive: [SoundTone(0, 0.15, 320, 160, 0.25)]
        case .reward: [SoundTone(0, 0.12, 660), SoundTone(0.09, 0.18, 880), SoundTone(0.19, 0.22, 1320, nil, 0.20)]
        case .move: [SoundTone(0, 0.06, 340, 460, 0.20), SoundTone(0.055, 0.085, 260, nil, 0.16)]
        }
    }
}

/// Keeps rapid taps from buzzing and small events from muddying a celebration.
public struct FeelGate {
    /// When each recent event may repeat. Bounded: events with associated values can be endless.
    private var quietUntil: [AnyHashable: TimeInterval] = [:]
    static let capacity = 64
    var rememberedEvents: Int { quietUntil.count }
    private var shieldTier: HapticTier?
    private var shieldUntil: TimeInterval = 0

    public init() {}

    public mutating func admit<Event: FeelEvent>(_ event: Event, at now: TimeInterval) -> Bool {
        let spec = event.spec
        if let tier = shieldTier, now < shieldUntil, spec.tier < tier { return false }
        let key = AnyHashable(event)
        if let until = quietUntil[key], now < until { return false }
        if quietUntil.count >= Self.capacity {
            quietUntil = quietUntil.filter { $0.value > now }
            // Still full: forget the one closest to repeating anyway.
            if quietUntil.count >= Self.capacity, let next = quietUntil.min(by: { $0.value < $1.value }) {
                quietUntil[next.key] = nil
            }
        }
        quietUntil[key] = now + spec.minimumInterval
        if spec.hold > 0, shieldTier.map({ now >= shieldUntil || spec.tier >= $0 }) ?? true {
            shieldTier = spec.tier
            shieldUntil = now + spec.hold
        }
        return true
    }
}

/// Original cues made from oscillators and envelopes: no recordings or downloads.
public enum SoundSynth {
    public static let sampleRate = 22_050
    /// Limits on a cue, far above any real one. A cue outside them is silent.
    public static let maximumDuration = 5.0
    public static let maximumTones = 64

    /// A mono PCM16 wave with short attack and release envelopes. Values that aren't finite or
    /// are out of range give a silent wave, never a trap or a huge allocation.
    public static func wav(_ tones: [SoundTone], pitch: Double = 1, brightness: Double = 0.10) -> Data {
        // Range checks are false for NaN and infinity.
        let frequencies = 0...Double(sampleRate / 2)
        let playable = tones.count <= maximumTones && (0...4).contains(pitch) && (0...1).contains(brightness)
            && tones.allSatisfy { tone in
                (0...maximumDuration).contains(tone.at) && (0...maximumDuration).contains(tone.length)
                    && tone.at + tone.length <= maximumDuration && frequencies.contains(tone.from)
                    && frequencies.contains(tone.to) && (0...1).contains(tone.gain)
            }
        let tones = playable ? tones : []
        let duration = tones.map { $0.at + $0.length }.max() ?? 0
        let count = Int(ceil(duration * Double(sampleRate))) + 1
        var mix = [Double](repeating: 0, count: count)
        for tone in tones {
            let start = Int((tone.at * Double(sampleRate)).rounded())
            let length = Int((tone.length * Double(sampleRate)).rounded())
            guard length > 1 else { continue }
            let attack = min(0.012, tone.length * 0.20), release = min(0.045, tone.length * 0.35)
            for offset in 0..<length where start + offset < count {
                let time = Double(offset) / Double(sampleRate)
                let edge = max(0, min(1, time / attack, (tone.length - time) / release))
                let envelope = edge * edge * exp(-2 * time / tone.length)
                let phase = 2 * Double.pi * pitch * (tone.from * time + (tone.to - tone.from) * time * time / (2 * tone.length))
                mix[start + offset] += tone.gain * envelope * (sin(phase) + brightness * sin(phase * 2))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); put(UInt32(36 + count * 2)); data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(sampleRate)); put(UInt32(sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(UInt32(count * 2))
        for sample in mix {
            put(Int16((max(-0.6, min(0.6, sample * 0.45)) * Double(Int16.max)).rounded()))
        }
        return data
    }
}
