//
//  SpringStep.swift
//  Wave
//

import Foundation

/// Advances a spring toward a fixed target over one time interval.
/// All components of a point, size, rectangle or color share these four coefficients.
struct SpringStep {
    private let positionScale, positionFromVelocity: CGFloat
    private let velocityScale, velocityFromPosition: CGFloat

    init(_ spring: Spring, dt: TimeInterval) {
        // Zero response snaps to the target, including on the initial update.
        if spring.response == 0 {
            (positionScale, positionFromVelocity) = (0, 0)
            (velocityScale, velocityFromPosition) = (0, 0)
            return
        }

        let omega = spring.angularFrequency
        let time = omega * CGFloat(dt)

        // At zero frequency there's no restoring force or damping.
        if time == 0 {
            (positionScale, positionFromVelocity) = (1, CGFloat(dt))
            (velocityScale, velocityFromPosition) = (1, 0)
            return
        }

        // With time measured in radians, the displacement satisfies x″ + 2ζx′ + x = 0.
        // The impulse response starts at zero with unit velocity in this time scale.
        let ratio = spring.dampingRatio
        let impulse: CGFloat
        if ratio < 1 {
            let frequency = sqrt(1 - ratio * ratio)
            let decay = exp(-ratio * time)
            let cosine = decay * cos(frequency * time)
            impulse = decay * sin(frequency * time) / frequency
            positionScale = cosine + ratio * impulse
            velocityScale = cosine - ratio * impulse
        } else if ratio == 1 {
            // Critical limit as the oscillation frequency goes to zero.
            let decay = exp(-time)
            impulse = time * decay
            positionScale = decay + impulse
            velocityScale = decay - impulse
        } else {
            // The slow decay rate is ratio - root, written to avoid cancellation.
            let root = Spring.overdampedRoot(ratio)
            let slowRate = 1 / (ratio + root)
            let slow = exp(-time * slowRate)
            // expm1 preserves the difference between the two decays near critical damping.
            let difference = -slow * expm1(-2 * time * root)
            impulse = (difference / 2) / root
            positionScale = slow + slowRate * impulse
            velocityScale = (slow - difference) - slowRate * impulse
        }

        positionFromVelocity = impulse / omega
        velocityFromPosition = -omega * impulse
    }

    func advance(_ value: CGFloat, toward target: CGFloat, velocity: CGFloat) -> (value: CGFloat, velocity: CGFloat) {
        let displacement = value - target
        // Choose the nearer endpoint to avoid cancellation at the start and end.
        let position = positionScale > 0.5
            ? value + (positionScale - 1) * displacement
            : target + positionScale * displacement
        return (position + positionFromVelocity * velocity,
                velocityFromPosition * displacement + velocityScale * velocity)
    }
}
