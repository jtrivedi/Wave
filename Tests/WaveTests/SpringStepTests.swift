//
//  SpringStepTests.swift
//  Wave
//

import XCTest
@testable import Wave

final class SpringStepTests: XCTestCase {
    private func run(_ spring: Spring, steps: [Double], value: CGFloat = 0,
                     target: CGFloat = 1, velocity: CGFloat = 0) -> (CGFloat, CGFloat) {
        var x = value
        var v = velocity
        for dt in steps {
            (x, v) = CGFloat.updateValue(spring: spring, value: x, target: target, velocity: v, dt: dt)
        }
        return (x, v)
    }

    func testSameElapsedTimeGivesTheSamePositionAndVelocityAtDifferentCadences() {
        for spring in [Spring.defaultInteractive, .defaultAnimated,
                       Spring(dampingRatio: 0.92, response: 0.4),
                       Spring(dampingRatio: 1.8, stiffness: 150, mass: 2.5)] {
            let intervals = [
                Array(repeating: 1.0 / 60, count: 6),
                Array(repeating: 1.0 / 120, count: 12),
                [0.008, 0.012, 0.04, 0.015, 0.025]
            ]
            let (x, v) = run(spring, steps: [0.1], value: 0.51, velocity: 1.2)
            for steps in intervals {
                let (value, velocity) = run(spring, steps: steps, value: 0.51, velocity: 1.2)
                XCTAssertEqual(value, x, accuracy: 1e-11)
                XCTAssertEqual(velocity, v, accuracy: 1e-10)
            }
        }
    }

    func testBuiltInComponentsUseTheSameTransition() {
        let spring = Spring(dampingRatio: 0.92, response: 0.4)
        let dt = 0.083
        let x = CGRect(x: 10, y: 20, width: 31, height: 40)
        let goal = CGRect(x: 20, y: -10, width: 50, height: 11)
        let v = CGRect(x: 4, y: -7, width: 9, height: 1)
        let (rect, speed) = CGRect.updateValue(spring: spring, value: x, target: goal, velocity: v, dt: dt)
        let (point, pv) = CGPoint.updateValue(spring: spring, value: x.origin, target: goal.origin, velocity: v.origin, dt: dt)
        let (size, sv) = CGSize.updateValue(spring: spring, value: x.size, target: goal.size, velocity: v.size, dt: dt)
        XCTAssertEqual(rect, CGRect(origin: point, size: size))
        XCTAssertEqual(speed, CGRect(origin: pv, size: sv))

        let color = RGBAComponents(r: 10, g: 20, b: 31, a: 40)
        let target = RGBAComponents(r: 20, g: -10, b: 50, a: 11)
        let velocity = RGBAComponents(r: 4, g: -7, b: 9, a: 1)
        let (rgba, cv) = RGBAComponents.updateValue(spring: spring, value: color, target: target, velocity: velocity, dt: dt)
        XCTAssertEqual(rgba, RGBAComponents(r: point.x, g: point.y, b: size.width, a: size.height))
        XCTAssertEqual(cv, RGBAComponents(r: pv.x, g: pv.y, b: sv.width, a: sv.height))
    }

    func testTurnAtTheSameTimeAgreesAcrossDisplayRatesAndMissedFrames() {
        // Redirect at 50 ms and compare at 100 ms, with identical input times.
        func turn(hz: Int, frames: [Int]) -> (CGPoint, CGPoint) {
            let animator = SpringAnimator<CGPoint>(spring: .defaultInteractive,
                value: .zero, target: CGPoint(x: 0, y: -100))
            let dt = 1.0 / Double(hz)
            for frame in frames {
                animator.updateAnimation(dt: dt, frameTarget: Double(frame) * dt)
                if frame == hz / 20 {
                    let velocity = animator.velocity
                    animator.target = CGPoint(x: 100, y: -50)
                    XCTAssertEqual(animator.velocity, velocity)
                }
            }
            return (animator.value!, animator.velocity)
        }

        let (point, speed) = turn(hz: 120, frames: Array(1...12))
        // The first tick after retargeting (frame 7 at 120 Hz) uses one refresh.
        for (hz, frames) in [(60, Array(1...6)), (120, [1, 6, 7, 12])] {
            let (value, velocity) = turn(hz: hz, frames: frames)
            XCTAssertEqual(value.x, point.x, accuracy: 1e-10)
            XCTAssertEqual(value.y, point.y, accuracy: 1e-10)
            XCTAssertEqual(velocity.x, speed.x, accuracy: 1e-9)
            XCTAssertEqual(velocity.y, speed.y, accuracy: 1e-9)
        }
    }

    func testFastSpringsStayBoundedAndFinishOnce() {
        for response: CGFloat in [0.001, 0.01, 0.03, 0.06] {
            for ratio: CGFloat in [0.1, 0.8, 1, 2] {
                let spring = Spring(dampingRatio: ratio, response: response)
                let animator = SpringAnimator<CGFloat>(spring: spring, value: 0, target: 1)
                var completions = 0
                animator.completion = { if case .finished = $0 { completions += 1 } }
                let dt = 1.0 / 60
                let limit: CGFloat = ratio >= 1 ? 1 : 2
                let frames = Int(ceil(spring.settlingDuration / dt))
                for _ in 0..<frames {
                    animator.updateAnimation(dt: dt)
                    XCTAssertTrue((0...limit).contains(animator.value!), "\(spring)")
                    XCTAssertTrue(animator.velocity.isFinite)
                }
                XCTAssertEqual(animator.value, 1)
                XCTAssertEqual(completions, 1)
                XCTAssertEqual(animator.state, .ended)
            }
        }
    }

    func testCriticalDampingNeverTurnsIntoBounceAtLowResponses() {
        // Half a period from rest, the critical solution is 1 - (1 + π) exp(-π).
        for response: CGFloat in [0.001, 0.01, 0.06, 0.2, 0.82] {
            let spring = Spring(dampingRatio: 1, response: response)
            let (x, v) = run(spring, steps: [response / 2])
            XCTAssertEqual(x, 1 - (1 + .pi) * exp(-CGFloat.pi), accuracy: 1e-12)
            XCTAssertEqual(v * response, 2 * .pi * .pi * exp(-CGFloat.pi), accuracy: 1e-11)
        }
    }

    func testSpringsNearAndAboveCriticalDampingAreNearRestAtCompletion() {
        for ratio: CGFloat in [0.95, 0.98, 0.999, 1, 1.01, 2, 5, 1000, 1e155] {
            let spring = Spring(dampingRatio: ratio, response: 0.4)
            XCTAssertTrue(spring.settlingDuration.isFinite)
            let (x, v) = run(spring, steps: [spring.settlingDuration])
            XCTAssertEqual(x, 1, accuracy: 0.0002, "Damping ratio \(ratio)")
            XCTAssertEqual(v, 0, accuracy: 0.002, "Damping ratio \(ratio)")
        }
    }

    func testUndampedSpringReturnsAfterOnePeriod() {
        let spring = Spring(dampingRatio: 0, stiffness: 100)
        XCTAssertEqual(spring.settlingDuration, .infinity)
        let (x, v) = run(spring, steps: [spring.response], value: -0.5, velocity: 2)
        XCTAssertEqual(x, -0.5, accuracy: 1e-12)
        XCTAssertEqual(v, 2, accuracy: 1e-11)
    }

    func testCriticalDampingAndItsTwoLimitsAgree() {
        // Unit step response for a critically damped spring with angular frequency 10.
        let dt = 0.17
        let expectedX = 1 - (1 + 10 * dt) * exp(-10 * dt)
        let expectedV = 100 * dt * exp(-10 * dt)
        let critical = Spring(dampingRatio: 1, stiffness: 100)
        for ratio: CGFloat in [1 - 1e-12, 1, 1 + 1e-12] {
            let spring = Spring(dampingRatio: ratio, stiffness: 100)
            XCTAssertEqual(spring.settlingDuration, critical.settlingDuration, accuracy: 1e-5)
            let (x, v) = run(spring, steps: [dt])
            XCTAssertEqual(x, expectedX, accuracy: 1e-10)
            XCTAssertEqual(v, expectedV, accuracy: 1e-10)
        }
    }

    func testOverdampedSpringDoesNotOverflowOnLongFrames() {
        let spring = Spring(dampingRatio: 1000, stiffness: 10000)
        let (x, v) = run(spring, steps: [0.25])
        XCTAssertTrue(x.isFinite && x > 0 && x < 1)
        XCTAssertTrue(v.isFinite && v > 0 && v < 1)
    }

    func testZeroResponseAndOverflowingFrequenciesSnapImmediately() {
        for response: CGFloat in [0, -0.0, .leastNormalMagnitude, .leastNonzeroMagnitude] {
            let spring = Spring(dampingRatio: 1, response: response)
            XCTAssertEqual(spring, .defaultNonAnimated)
            XCTAssertEqual(spring.settlingDuration, 1)
            XCTAssertEqual(spring.dampingCoefficient, 0)
            for dt in [0, 1.0 / 60] {
                let (x, v) = run(spring, steps: [dt], value: -3, target: 8, velocity: 20)
                XCTAssertEqual(x, 8)
                XCTAssertEqual(v, 0)
            }
        }
    }

    func testInfiniteResponsePreservesVelocity() {
        for ratio: CGFloat in [0, 0.8, 1, 2] {
            let spring = Spring(dampingRatio: ratio, response: .infinity)
            let (x, v) = run(spring, steps: [0, 0.25], value: -3, target: 8, velocity: 20)
            XCTAssertEqual(x, 2)
            XCTAssertEqual(v, 20)
        }
    }

    func testZeroTimeIsAnExactIdentityEvenAcrossDifferentScales() {
        let (x, v) = run(.defaultInteractive, steps: [0], value: 1e-14, target: 1e8, velocity: -2)
        XCTAssertEqual(x, 1e-14)
        XCTAssertEqual(v, -2)
    }

    func testDampedMotionMatchesAnIndependentFineStepIntegration() {
        for ratio: CGFloat in [0.1, 0.8, 1, 1.2, 4] {
            let spring = Spring(dampingRatio: ratio, stiffness: 240, mass: 1.5)
            let (x, v) = run(spring, steps: [0.13], value: -4, target: 8, velocity: -3)
            let reference = integrate(spring, value: -4, target: 8, velocity: -3, duration: 0.13)
            XCTAssertEqual(x, reference.0, accuracy: 1e-10)
            XCTAssertEqual(v, reference.1, accuracy: 1e-9)
        }
    }

    // Independent fourth-order Runge–Kutta reference for m x'' + c x' + k (x - target) = 0.
    private func integrate(_ spring: Spring, value: CGFloat, target: CGFloat,
                           velocity: CGFloat, duration: CGFloat) -> (CGFloat, CGFloat) {
        func acceleration(_ x: CGFloat, _ v: CGFloat) -> CGFloat {
            (-spring.stiffness * (x - target) - spring.dampingCoefficient * v) / spring.mass
        }

        var x = value
        var v = velocity
        let h = duration / 2048
        for _ in 0..<2048 {
            let a1 = acceleration(x, v)
            let v2 = v + h * a1 / 2
            let a2 = acceleration(x + h * v / 2, v2)
            let v3 = v + h * a2 / 2
            let a3 = acceleration(x + h * v2 / 2, v3)
            let v4 = v + h * a3
            let a4 = acceleration(x + h * v3, v4)
            x += h * (v + 2 * v2 + 2 * v3 + v4) / 6
            v += h * (a1 + 2 * a2 + 2 * a3 + a4) / 6
        }
        return (x, v)
    }
}
