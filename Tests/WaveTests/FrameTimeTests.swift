//
//  FrameTimeTests.swift
//  Wave
//

import XCTest
import QuartzCore
@testable import Wave

final class FrameTimeTests: XCTestCase {
    private let release = Spring(dampingRatio: 0.92, response: 0.4)
    private let start: CGFloat = 0.509835203
    private let speed: CGFloat = 1.2

    private func makeAnimator() -> SpringAnimator<CGFloat> {
        let animator = SpringAnimator<CGFloat>(spring: release, value: start, target: 1)
        animator.velocity = speed
        animator.updateAnimation(dt: 0)
        return animator
    }

    func testUninterruptedStepsAgreeWithExistingSpringAt60And120Hz() {
        for hz in [60, 120] {
            let animator = makeAnimator()
            let dt = 1.0 / Double(hz)
            var x = start
            var v = speed
            for i in 1...(hz / 2) {
                (x, v) = CGFloat.updateValue(spring: release, value: x, target: 1, velocity: v, dt: dt)
                animator.updateAnimation(dt: dt, frameTarget: 1000 + Double(i) * dt)
                XCTAssertEqual(animator.value!, x, accuracy: 1e-8)
                XCTAssertEqual(animator.velocity, v, accuracy: 1e-8)
            }
        }
    }

    func testMissedFramesPublishOnceAndFollowRegularTrajectory() {
        for hz in [60, 120] {
            let dt = 1.0 / Double(hz)
            let animator = makeAnimator()
            var publications = [CGFloat]()
            var finishes = 0
            animator.valueChanged = { publications.append($0) }
            animator.completion = { if case .finished = $0 { finishes += 1 } }
            var x = start
            var v = speed
            var previous = 0
            for frame in [1, 9, 18, 26, 34, 43].map({ $0 * hz / 60 }) {
                if previous == 0 { previous = frame - 1 }
                for _ in previous..<frame {
                    (x, v) = CGFloat.updateValue(spring: release, value: x, target: 1, velocity: v, dt: dt)
                }
                previous = frame
                animator.updateAnimation(dt: dt, frameTarget: 1000 + Double(frame) * dt)
                if frame < hz * 2 / 3 {
                    XCTAssertEqual(animator.value!, x, accuracy: 1e-8)
                    XCTAssertEqual(animator.velocity, v, accuracy: 1e-8)
                }
            }
            XCTAssertEqual(publications.count, 6)
            XCTAssertGreaterThan(publications[4], 0.999)
            XCTAssertEqual(publications.last, 1)
            XCTAssertEqual(finishes, 1)
            XCTAssertEqual(animator.state, .ended)
            XCTAssertEqual(animator.velocity, 0)
        }
    }

    func testRetargetDropsPreviousFrameHistory() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        animator.updateAnimation(dt: dt, frameTarget: 1000)
        animator.updateAnimation(dt: dt, frameTarget: 1000.2)
        animator.target = 0
        let step = CGFloat.updateValue(spring: release, value: animator.value!, target: 0,
                                       velocity: animator.velocity, dt: dt)
        animator.updateAnimation(dt: dt, frameTarget: 1000.4)
        XCTAssertEqual(animator.value!, step.value, accuracy: 1e-8)
        XCTAssertEqual(animator.velocity, step.velocity, accuracy: 1e-8)
        XCTAssertEqual(animator.state, .running)
    }

    func testLargeTimeJumpHasBoundedCostAndProgress() {
        let dt = 1.0 / 120
        let animator = makeAnimator()
        animator.updateAnimation(dt: dt, frameTarget: 1000)
        var x = animator.value!
        var v = animator.velocity
        for _ in 0..<30 {
            (x, v) = CGFloat.updateValue(spring: release, value: x, target: 1, velocity: v, dt: dt)
        }
        animator.updateAnimation(dt: dt, frameTarget: 4600)
        XCTAssertEqual(animator.value!, x, accuracy: 1e-8)
        XCTAssertEqual(animator.velocity, v, accuracy: 1e-8)
        XCTAssertEqual(animator.state, .running)
    }

    func testChangingRefreshRateUsesDisplayTargets() {
        let animator = makeAnimator()
        var x = start
        var v = speed
        var time = 500.0
        for hz in [120, 120, 60, 60, 80, 120, 60] {
            let dt = 1.0 / Double(hz)
            time += dt
            (x, v) = CGFloat.updateValue(spring: release, value: x, target: 1, velocity: v, dt: dt)
            animator.updateAnimation(dt: dt, frameTarget: time)
            XCTAssertEqual(animator.value!, x, accuracy: 1e-8)
            XCTAssertEqual(animator.velocity, v, accuracy: 1e-8)
        }
    }

    func testRestartAfterCancellationDoesNotInheritPreviousClock() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        animator.updateAnimation(dt: dt, frameTarget: 1000)
        animator.updateAnimation(dt: dt, frameTarget: 1000.2)
        animator.cancel()
        animator.value = start
        animator.velocity = speed
        animator.updateAnimation(dt: dt, frameTarget: 1100)
        let step = CGFloat.updateValue(spring: release, value: start, target: 1, velocity: speed, dt: dt)
        XCTAssertEqual(animator.value!, step.value, accuracy: 1e-8)
        XCTAssertEqual(animator.velocity, step.velocity, accuracy: 1e-8)
    }

    func testOrdinaryFramesSettleFromSimulatedProgress() {
        for hz in [60, 80, 90, 120] {
            let animator = makeAnimator()
            let dt = 1.0 / Double(hz)
            let frames = Int(ceil(animator.settlingTime / dt))
            var calls = 0
            var finishes = 0
            animator.valueChanged = { _ in calls += 1 }
            animator.completion = { if case .finished = $0 { finishes += 1 } }
            for n in 1...frames {
                animator.updateAnimation(dt: dt, frameTarget: 40 + Double(n) * dt)
                if n < frames { XCTAssertEqual(animator.state, .running) }
            }
            XCTAssertEqual(calls, frames)
            XCTAssertEqual(finishes, 1)
            XCTAssertEqual(animator.state, .ended)
            XCTAssertEqual(animator.value, 1)
        }
    }

    func testRestartFromCompletionCannotInheritTheGap() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        var finishes = 0
        animator.completion = { [unowned animator] event in
            if case .finished = event {
                finishes += 1
                animator.target = 2
                animator.velocity = 3
                animator.start()
            }
        }
        defer {
            animator.completion = nil
            animator.stop()
        }
        for t in [100.0, 100.22, 100.44, 100.66] {
            animator.updateAnimation(dt: dt, frameTarget: t)
        }
        XCTAssertEqual(finishes, 1)
        let step = CGFloat.updateValue(spring: release, value: 1, target: 2, velocity: 3, dt: dt)
        animator.updateAnimation(dt: dt, frameTarget: 101)
        XCTAssertEqual(animator.value!, step.value, accuracy: 1e-8)
        XCTAssertEqual(animator.velocity, step.velocity, accuracy: 1e-8)
    }

    func testTwoDifferentStartTimesDoNotShareBacklog() {
        let first = makeAnimator()
        let second = makeAnimator()
        let dt = 1.0 / 60
        first.updateAnimation(dt: dt, frameTarget: 100)
        first.updateAnimation(dt: dt, frameTarget: 100.15)
        second.updateAnimation(dt: dt, frameTarget: 100.15)

        let reference = CGFloat.updateValue(spring: release, value: start, target: 1, velocity: speed, dt: dt)
        XCTAssertEqual(second.value!, reference.value, accuracy: 1e-8)
        XCTAssertGreaterThan(first.value!, second.value!)
    }

    func testStartingWithANewSpringAtTheSameTargetGetsAFreshWindow() {
        let animator = SpringAnimator<CGFloat>(spring: Spring(dampingRatio: 1, response: 2.5), value: 0, target: 1)
        var values: [CGFloat] = []
        var events: [String] = []
        animator.valueChanged = { values.append($0) }
        animator.completion = { event in
            switch event {
            case .retargeted: events.append("retargeted")
            case .finished: events.append("finished")
            }
        }
        let dt = 1.0 / 60
        animator.start()
        for frame in 1...24 { animator.updateAnimation(dt: dt, frameTarget: 10 + Double(frame) * dt) }
        let x = animator.value!
        let velocity = animator.velocity
        XCTAssertLessThan(x, 0.5)

        animator.spring = .defaultInteractive
        animator.target = 1
        animator.start()
        XCTAssertEqual(values.last, x)
        XCTAssertEqual(animator.velocity, velocity)
        XCTAssertEqual(animator.runningTime, 0)
        XCTAssertTrue(events.isEmpty)

        let first = CGFloat.updateValue(spring: .defaultInteractive, value: x, target: 1, velocity: velocity, dt: dt)
        animator.updateAnimation(dt: dt, frameTarget: 11)
        XCTAssertEqual(values.last!, first.value, accuracy: 1e-8)
        for frame in 1...30 { AnimationController.shared.updateAnimations(dt: dt, frameTarget: 11 + Double(frame) * dt) }
        XCTAssertEqual(values.last, 1)
        XCTAssertEqual(events, ["finished"])
    }

    func testStartingWithFreshVelocityAtTheSameTargetKeepsTheRelease() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultInteractive, value: 0, target: 1)
        var finishes = 0
        animator.completion = { if case .finished = $0 { finishes += 1 } }
        let dt = 1.0 / 60
        animator.start()
        for _ in 0..<21 { AnimationController.shared.updateAnimations(dt: dt) }
        XCTAssertEqual(animator.state, .running)
        let position = animator.value

        animator.velocity = 20
        animator.target = 1
        animator.start()
        XCTAssertEqual(animator.value, position)
        XCTAssertEqual(animator.velocity, 20)
        XCTAssertEqual(animator.runningTime, 0)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertEqual(finishes, 0)
        XCTAssertGreaterThan(animator.value!, 1.01)
        for _ in 0..<30 { AnimationController.shared.updateAnimations(dt: dt) }
        XCTAssertEqual(animator.value, 1)
        XCTAssertEqual(finishes, 1)
    }

    func testStartingAtANewPositionKeepsTheExistingTarget() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultInteractive, value: 0, target: 1)
        let dt = 1.0 / 60
        animator.start()
        for _ in 0..<21 { AnimationController.shared.updateAnimations(dt: dt) }
        let velocity = animator.velocity

        animator.value = 0.25
        animator.start()
        XCTAssertEqual(animator.value, 0.25)
        XCTAssertEqual(animator.velocity, velocity)
        XCTAssertEqual(animator.runningTime, 0)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertLessThan(animator.value!, 0.75)
        XCTAssertEqual(animator.state, .running)
        animator.stop()
        AnimationController.shared.updateAnimations(dt: dt)
    }

    func testChangingVelocityWithoutStartingDoesNotExtendTheTimer() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        animator.updateAnimation(dt: dt)
        animator.velocity = 2
        animator.updateAnimation(dt: dt)
        animator.start()
        XCTAssertEqual(animator.runningTime, dt * 2)
        animator.stop()
        AnimationController.shared.updateAnimations(dt: dt)
    }

    func testReassigningEquivalentSpringBeforeStartDoesNotExtendMotion() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        var finishes = 0
        animator.completion = { if case .finished = $0 { finishes += 1 } }
        for _ in 0..<60 {
            animator.spring = Spring(dampingRatio: 0.92, response: 0.4)
            animator.start()
            AnimationController.shared.updateAnimations(dt: dt)
            if finishes > 0 { break }
        }
        XCTAssertEqual(finishes, 1)
        XCTAssertEqual(animator.value, 1)
        animator.stop()
    }

    func testRepeatedStartPublishesWithoutLosingElapsedTime() {
        let animator = makeAnimator()
        defer { animator.stop() }
        var published: [CGFloat] = []
        animator.valueChanged = { published.append($0) }
        let dt = 1.0 / 60
        animator.updateAnimation(dt: dt, frameTarget: 10)
        animator.start()
        animator.updateAnimation(dt: dt, frameTarget: 10.1)
        var value = start
        var velocity = speed
        for _ in 0..<7 {
            (value, velocity) = CGFloat.updateValue(spring: release, value: value, target: 1, velocity: velocity, dt: dt)
        }
        XCTAssertEqual(published.count, 3)
        XCTAssertEqual(published.first, published.dropFirst().first)
        XCTAssertEqual(published.last!, value, accuracy: 1e-8)
    }

    func testSmallTimestampNoiseDoesNotSplitANormalStepInHalf() {
        for hz in [60, 120] {
            let animator = makeAnimator()
            let dt = 1.0 / Double(hz)
            let remainder = 0.00001
            animator.updateAnimation(dt: dt, frameTarget: 10)
            let regular = CGFloat.updateValue(spring: release, value: animator.value!, target: 1,
                                              velocity: animator.velocity, dt: dt)
            let expected = CGFloat.updateValue(spring: release, value: regular.value, target: 1,
                                               velocity: regular.velocity, dt: remainder)
            animator.updateAnimation(dt: dt, frameTarget: 10 + dt + remainder)
            XCTAssertEqual(animator.value!, expected.value, accuracy: 1e-8)
            XCTAssertEqual(animator.velocity, expected.velocity, accuracy: 1e-8)
        }
    }

    func testInvalidDuplicateAndResetFrameTimestamps() {
        let animator = makeAnimator()
        let dt = 1.0 / 60
        var calls = 0
        animator.valueChanged = { _ in calls += 1 }
        animator.updateAnimation(dt: dt, frameTarget: 100)
        let first = animator.value!
        animator.updateAnimation(dt: dt, frameTarget: 100)
        animator.updateAnimation(dt: dt, frameTarget: .nan)
        animator.updateAnimation(dt: .infinity, frameTarget: 101)
        XCTAssertEqual(animator.value, first)
        XCTAssertEqual(calls, 1)

        // A display clock can start over. Discard the old history and keep advancing.
        animator.updateAnimation(dt: dt, frameTarget: 1)
        animator.updateAnimation(dt: dt, frameTarget: 1 + dt)
        XCTAssertEqual(calls, 3)
        XCTAssertEqual(animator.runningTime!, 3 * dt, accuracy: 1e-8)
    }

    private struct CountedStep: SpringInterpolatable {
        var scaledIntegral: Self { self }

        static func updateValue(spring: Spring, value: CGFloat, target: CGFloat,
                                velocity: CGFloat, dt: TimeInterval) -> (value: CGFloat, velocity: CGFloat) {
            (value + dt, velocity + 1)
        }
    }

    func testLargeGapBoundsCustomIntegrationAndPublishesOnlyOncePerFrame() {
        let animator = SpringAnimator<CountedStep>(spring: release, value: 0, target: 1)
        var calls = 0
        animator.valueChanged = { _ in calls += 1 }
        let dt = 1.0 / 120
        animator.updateAnimation(dt: dt, frameTarget: 100)
        animator.updateAnimation(dt: dt, frameTarget: 3700)
        XCTAssertEqual(animator.velocity, 31)
        XCTAssertEqual(animator.value!, dt + 0.25, accuracy: 1e-8)
        XCTAssertEqual(calls, 2)
    }
}
