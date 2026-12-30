import PuzzleMechanics
import Foundation

/// Presentation-only normalized perspective. Nothing here admits a puzzle,
/// modifies rank or enters a scoring calculation.
public enum LeagueOrbitGeometry {
    public static let cameraDistance = 5.9
    public static let orbitRadius = 2.4
    public static let sphereRadius = 0.31
    public static let movingTilt = 7.8
    public static let settledTilt = 5.05678
    public static let ownedPull = 1.70203
    public static let tierCount = 10

    public struct Point: Equatable, Sendable {
        public let x: Double
        public let y: Double
        public let radius: Double
        public let depth: Double
    }

    public static func bounded(_ focus: Double) -> Double {
        max(0, min(Double(tierCount - 1), focus.isFinite ? focus : 0))
    }

    /// Ignore an outward drag at an endpoint: no movement means no departure detent.
    public static func canDepart(from start: Double, drag: Double) -> Bool {
        guard drag.isFinite else { return false }
        let position = bounded(start)
        return (drag < 0 && position < Double(tierCount - 1)) || (drag > 0 && position > 0)
    }

    /// Drag in tier units. Only a drag that begins at the settled owned
    /// sphere gets twice the travel for its first tier. Passing it does not.
    public static func focus(from start: Double, drag: Double, width: Double, magnetic: Bool) -> Double {
        guard drag.isFinite, width.isFinite, width > 0 else { return bounded(start) }
        let raw = -drag / (width * 0.19)
        let magnitude = abs(raw)
        let travel = magnetic ? (magnitude <= 2 ? magnitude / 2 : magnitude - 1) : magnitude
        return bounded(start + (raw < 0 ? -travel : travel))
    }

    /// One semantic event for an actual user-driven focus change. The
    /// stronger owned departure takes precedence on its first update; no
    /// event for inertia, automatic recentering, or rest (callers don't
    /// invoke this for those). The haptic service applies player preference
    /// and throttles taps if a fast sweep crosses several tiers at once.
    public static func dragFeedback(from previous: Double, to next: Double, departingOwned: Bool) -> HapticEvent? {
        guard previous.isFinite, next.isFinite else { return nil }
        let from = bounded(previous), to = bounded(next)
        guard from != to else { return nil }
        if departingOwned { return .confirm }
        return from.rounded() != to.rounded() ? .select : nil
    }

    /// Only the front owned sphere can move along its camera sightline.
    /// Its projected center stays unchanged as its physical radius appears
    /// larger; all ring nodes retain their equally spaced world positions.
    public static func project(index: Double, focus: Double, pull: Double, ownsFront: Bool) -> Point {
        let amount = max(0, min(1, pull))
        let tilt = (movingTilt + (settledTilt - movingTilt) * amount) * .pi / 180
        let theta = (index - focus) * 2 * .pi / Double(tierCount)
        let x = orbitRadius * sin(theta)
        let y = orbitRadius * cos(theta) * sin(tilt)
        let depth = orbitRadius * cos(theta) * cos(tilt)
        let distance = cameraDistance - depth
        let projectedX = cameraDistance * x / distance
        let projectedY = cameraDistance * y / distance
        // During a settle the own sphere is only pulled when aligned with
        // the camera axis; a fractional interpolation fades naturally.
        let front = max(0, 1 - abs(index - focus))
        let push = ownsFront ? ownedPull * amount * front : 0
        let shifted = distance - push
        let radius = cameraDistance * sphereRadius / sqrt(shifted * shifted - sphereRadius * sphereRadius)
        return Point(x: projectedX, y: projectedY, radius: radius, depth: depth + push)
    }
}
