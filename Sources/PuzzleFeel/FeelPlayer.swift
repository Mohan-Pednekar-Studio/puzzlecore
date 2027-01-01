#if os(iOS)
import AVFoundation
import CoreHaptics
import UIKit

/// The one door to haptics and sound. The app supplies the player's two switches and where it
/// keeps them; this applies Reduce Motion, the Silent switch and the repeat and priority rules.
@MainActor
public final class FeelPlayer {
    private let isHapticsOn: @MainActor () -> Bool
    private let isSoundOn: @MainActor () -> Bool
    private let haptics: SystemHaptics
    private var gate = FeelGate()
    private var sound: AVAudioPlayer?
    private var soundTier: HapticTier = .ambient
    private var cache: [AnyHashable: Data] = [:]
    private var hapticEnds: TimeInterval = 0

    public init(isHapticsOn: @escaping @MainActor () -> Bool, isSoundOn: @escaping @MainActor () -> Bool) {
        self.isHapticsOn = isHapticsOn
        self.isSoundOn = isSoundOn
        haptics = SystemHaptics()
    }

    public func play<Event: FeelEvent>(_ event: Event) {
        let now = ProcessInfo.processInfo.systemUptime
        let spec = event.spec
        guard gate.admit(event, at: now) else { return }
        if isSoundOn() { playSound(event) }
        guard isHapticsOn() else { return }
        let pattern = UIAccessibility.isReduceMotionEnabled ? spec.reducedPattern : spec.pattern
        // Whatever the gate lets through replaces a pattern still playing, never overlaps it.
        if now < hapticEnds { haptics.stop() }
        hapticEnds = now + pattern.duration
        haptics.play(pattern)
    }

    private func playSound<Event: FeelEvent>(_ event: Event) {
        // A cue's audible tail may outlast its haptic: a smaller event never cuts it off.
        if let sound, sound.isPlaying, event.spec.tier < soundTier { return }
        let key = AnyHashable(event)
        let data = cache[key] ?? SoundSynth.wav(event.tones)
        // A game may make events with their own values, so the cache is bounded.
        if cache.count >= 64 { cache.removeAll(keepingCapacity: true) }
        cache[key] = data
        do {
            // Ambient mixes with the player's other audio and respects the Silent switch.
            let session = AVAudioSession.sharedInstance()
            if session.category != .ambient || session.mode != .default {
                try session.setCategory(.ambient, mode: .default, options: [])
            }
            sound?.stop()
            sound = try AVAudioPlayer(data: data)
            soundTier = event.spec.tier
            sound?.play()
        } catch {
            sound = nil // Audio failure never affects gameplay.
        }
    }
}

/// UIKit generators for the system primitives, Core Haptics for custom patterns, with the
/// primitive fallback where the hardware can't play them.
@MainActor
private final class SystemHaptics {
    private let supportsCustomPatterns = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var custom: (any CHHapticPatternPlayer)?
    private let selection: UISelectionFeedbackGenerator
    private let notification: UINotificationFeedbackGenerator
    private var impacts: [HapticImpact: UIImpactFeedbackGenerator] = [:]

    init() {
        selection = UISelectionFeedbackGenerator()
        notification = UINotificationFeedbackGenerator()
    }

    func play(_ pattern: HapticPattern) {
        switch pattern {
        case .selection:
            selection.selectionChanged()
        case .impact(let weight, let intensity):
            impact(weight).impactOccurred(intensity: CGFloat(intensity))
        case .notification(let kind):
            notification.notificationOccurred(kind.feedbackType)
        case .custom(let pulses, let fallback):
            if !playCustom(pulses) { play(fallback) }
        }
    }

    func stop() {
        try? custom?.stop(atTime: CHHapticTimeImmediate)
        custom = nil
    }

    private func impact(_ weight: HapticImpact) -> UIImpactFeedbackGenerator {
        if let generator = impacts[weight] { return generator }
        let generator = UIImpactFeedbackGenerator(style: weight.feedbackStyle)
        impacts[weight] = generator
        return generator
    }

    private func playCustom(_ pulses: [HapticPulse]) -> Bool {
        guard supportsCustomPatterns else { return false }
        do {
            if engine == nil {
                let created = try CHHapticEngine()
                created.playsHapticsOnly = true
                created.isAutoShutdownEnabled = true
                engine = created
            }
            // The engine shuts itself down when idle; starting a running one is cheap.
            try engine?.start()
            let events = pulses.map { pulse in
                let parameters = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(pulse.intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(pulse.sharpness)),
                ]
                return pulse.duration > 0
                    ? CHHapticEvent(eventType: .hapticContinuous, parameters: parameters,
                                    relativeTime: pulse.time, duration: pulse.duration)
                    : CHHapticEvent(eventType: .hapticTransient, parameters: parameters, relativeTime: pulse.time)
            }
            custom = try engine?.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try custom?.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            engine = nil
            return false
        }
    }
}

private extension HapticImpact {
    var feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle {
        switch self {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        case .soft: .soft
        case .rigid: .rigid
        }
    }
}

private extension HapticNotification {
    var feedbackType: UINotificationFeedbackGenerator.FeedbackType {
        switch self {
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }
}
#endif
