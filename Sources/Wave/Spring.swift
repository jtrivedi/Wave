//
//  Spring.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import CoreGraphics
import QuartzCore

/// An unambiguous name for Wave's `Spring` when importing SwiftUI.
public typealias WaveSpring = Spring

/**
 `Spring` determines the timing curve and settling duration of an animation.
 
 Springs are created by providing a `dampingRatio` greater than or equal to zero, and _either_ a `response` or `stiffness` value. See the initializers ``init(dampingRatio:response:mass:)`` and ``init(dampingRatio:stiffness:mass:)`` for usage information.
 */
public class Spring: Equatable {

    // MARK: - Spring Properties

    /**
     The amount of oscillation the spring will exhibit (i.e. "springiness").
     */
    public let dampingRatio: CGFloat

    /**
     Represents the frequency response of the spring. This value affects how
     quickly the spring animation reaches its target value.
     */
    public let response: CGFloat

    /**
     The spring constant `k`. Used as an alternative to `response`.
     */
    public let stiffness: CGFloat

    /**
     The mass "attached" to the spring. The default value of `1.0` rarely needs to be modified.
     */
    public let mass: CGFloat

    /**
     The viscous damping coefficient `c`. This value is derived.
     */
    public let dampingCoefficient: CGFloat

    /**
     The time the spring will take to settle or "complete". This value is derived.
     */
    public let settlingDuration: TimeInterval

    /// Undamped natural frequency in radians per second.
    let angularFrequency: CGFloat

    private static let DefaultSettlingPercentage = 0.0001

    // MARK: - Spring Initialization

    /**
     Creates a spring with the given damping ratio and stiffness.
     
     - parameter dampingRatio: The amount of oscillation the spring will exhibit (i.e. "springiness").
     A value of `1.0` (critically damped) will cause the spring to smoothly reach its target value without any oscillation.
     Values closer to `0.0` (underdamped) will increase oscillation (and overshoot the target) before settling.
     
     - parameter stiffness: Represents the spring constant, `k`. This value affects how
     quickly the spring animation reaches its target value.  Using `stiffness` values is an alternative to
     configuring springs with a `response` value.
     
     - parameter mass: The mass "attached" to the spring. The default value of `1.0` rarely needs to be modified.
     */
    public init(dampingRatio: CGFloat, stiffness: CGFloat, mass: CGFloat = 1.0) {
        precondition(stiffness > 0)
        precondition(dampingRatio >= 0)
        precondition(mass > 0)

        self.dampingRatio = dampingRatio
        self.stiffness = stiffness
        self.mass = mass
        self.angularFrequency = sqrt(stiffness / mass)
        self.response = 2 * .pi / angularFrequency
        self.dampingCoefficient = response == 0 ? 0 : 2 * mass * dampingRatio * angularFrequency
        self.settlingDuration = Spring.settlingTime(dampingRatio: dampingRatio, angularFrequency: angularFrequency)
    }

    /**
     Creates a spring with the given damping ratio and frequency response.
     
     - parameter dampingRatio: The amount of oscillation the spring will exhibit (i.e. "springiness").
     A value of `1.0` (critically damped) will cause the spring to smoothly reach its target value without any oscillation.
     Values closer to `0.0` (underdamped) will increase oscillation (and overshoot the target) before settling.
     
     - parameter response: Represents the frequency response of the spring. This value affects how
     quickly the spring animation reaches its target value. The frequency response is the duration of one period
     in the spring's undamped system, measured in seconds.
     Values closer to `0` create a very fast animation, while values closer to `1.0` create a relatively slower animation.
     
     - parameter mass: The mass "attached" to the spring. The default value of `1.0` rarely needs to be modified.
     */
    public init(dampingRatio: CGFloat, response: CGFloat, mass: CGFloat = 1.0) {
        precondition(dampingRatio >= 0)
        precondition(response >= 0)
        precondition(mass > 0)

        self.dampingRatio = dampingRatio
        self.mass = mass
        self.angularFrequency = 2 * .pi / response
        // A period too short to represent its frequency is effectively instantaneous.
        self.response = angularFrequency.isInfinite ? 0 : response
        self.stiffness = angularFrequency * angularFrequency * mass
        self.dampingCoefficient = self.response == 0 ? 0 : 2 * mass * dampingRatio * angularFrequency
        self.settlingDuration = Spring.settlingTime(dampingRatio: dampingRatio, angularFrequency: angularFrequency)
    }

    // MARK: - Default Springs

    /// A reasonable, slightly underdamped spring to use for interactive animations (like dragging an item around).
    static public let defaultInteractive = Spring(dampingRatio: 0.8, response: 0.20)

    /// A reasonable, critically damped spring to use for non-interactive animations.
    static public let defaultAnimated    = Spring(dampingRatio: 1.0, response: 0.82)

    /// A placeholder spring to use when using the `nonAnimated` mode. See `AnimationMode` for more info.
    static public let defaultNonAnimated = Spring(dampingRatio: 1.0, response: 0.0)

    // MARK: - Equatable

    public static func == (lhs: Spring, rhs: Spring) -> Bool {
        lhs.dampingRatio == rhs.dampingRatio && lhs.response == rhs.response && lhs.mass == rhs.mass
    }

    // MARK: - Settling

    private static func settlingTime(dampingRatio: CGFloat, angularFrequency: CGFloat) -> TimeInterval {
        // Preserve the placeholder duration for non-animated springs.
        if angularFrequency.isInfinite { return 1 }
        if dampingRatio == 0 { return .infinity }

        let decayTime = -log(DefaultSettlingPercentage) / angularFrequency
        // Allow for the linear term in a critically damped spring.
        let criticalDuration = 1.25 * decayTime

        if dampingRatio < 1 {
            // Near critical damping the decay estimate can cut off the first approach.
            // Allow time for the first peak from rest, up to the critical duration.
            let firstPeak = .pi / (angularFrequency * sqrt(1 - dampingRatio * dampingRatio))
            return max(decayTime / dampingRatio, min(firstPeak, criticalDuration))
        }

        // Above critical damping the slower of the two exponentials sets the pace.
        return criticalDuration * (dampingRatio + overdampedRoot(dampingRatio))
    }

    static func overdampedRoot(_ ratio: CGFloat) -> CGFloat {
        // Factor ζ² - 1 to avoid squaring a very large damping ratio.
        sqrt(ratio - 1) * sqrt(ratio + 1)
    }
}

extension Spring: CustomStringConvertible {
    public var description: String {
"""
Spring(
    // Parameters
    dampingRatio: \(dampingRatio)
    response: \(response)
    mass: \(mass)

    // Derived
    settlingDuration: \(String(format: "%.3f", settlingDuration))
    stiffness: \(String(format: "%.3f", stiffness))
    animated: \(response != .zero)
)
"""
    }
}
