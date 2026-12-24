//
//  SpringTests.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import XCTest
import QuartzCore
@testable import Wave

final class SpringTests: XCTestCase {

    let epsilon = 0.0001
    let dt = (1.0 / 60.0)

    func testCriticallyDampedSpring() throws {
        let s = Spring(dampingRatio: 1.0, response: 0.8)

        XCTAssertEqual(s.dampingRatio, 1.0)
        XCTAssertEqual(s.response, 0.8)
        XCTAssertEqual(s.mass, 1.0)

        XCTAssertEqual(s.stiffness, 61.6850, accuracy: epsilon)
        XCTAssertEqual(s.dampingCoefficient, 15.7079, accuracy: epsilon)

        let durationBoost = 1.25
        XCTAssertEqual(s.settlingDuration, 1.17269 * durationBoost, accuracy: epsilon)
    }

    func testUnderdampedSpring() throws {
        let s = Spring(dampingRatio: 0.6, response: 0.8)

        XCTAssertEqual(s.dampingRatio, 0.6)
        XCTAssertEqual(s.response, 0.8)
        XCTAssertEqual(s.mass, 1.0)

        XCTAssertEqual(s.stiffness, 61.6850, accuracy: epsilon)
        XCTAssertEqual(s.dampingCoefficient, 9.4247, accuracy: epsilon)

        XCTAssertEqual(s.settlingDuration, 1.9544, accuracy: epsilon)
    }

    func testResponseAndStiffness() throws {
        let dampingRatio = 0.6
        let a = Spring(dampingRatio: dampingRatio, response: 0.8)
        let b = Spring(dampingRatio: dampingRatio, stiffness: a.stiffness)
        let c = Spring(dampingRatio: dampingRatio, response: a.response)

        XCTAssertEqual(a, b)
        XCTAssertEqual(b, c)
    }

    func testStiffnessAndResponseAreInversesForNonUnitMass() {
        for mass: CGFloat in [0.25, 1, 4] {
            let byPeriod = Spring(dampingRatio: 0.6, response: 0.8, mass: mass)
            let byStiffness = Spring(dampingRatio: 0.6, stiffness: byPeriod.stiffness, mass: mass)
            XCTAssertEqual(byStiffness.response, byPeriod.response, accuracy: 1e-10)
            XCTAssertEqual(byStiffness.dampingCoefficient, byPeriod.dampingCoefficient, accuracy: 1e-10)
            XCTAssertEqual(byStiffness.settlingDuration, byPeriod.settlingDuration, accuracy: 1e-10)

            func step(_ spring: Spring) -> (value: CGFloat, velocity: CGFloat) {
                CGFloat.updateValue(spring: spring, value: 0.25, target: 1, velocity: 2, dt: dt)
            }
            XCTAssertEqual(step(byStiffness).value, step(byPeriod).value, accuracy: 1e-10)
            XCTAssertEqual(step(byStiffness).velocity, step(byPeriod).velocity, accuracy: 1e-10)
        }
    }

    func testZeroResponseSpring() throws {
        let zeroResponseSpring = Spring(dampingRatio: 1.0, response: 0.0)
        XCTAssertEqual(zeroResponseSpring.response, 0)
        XCTAssertEqual(zeroResponseSpring.stiffness, .infinity)
        XCTAssertEqual(zeroResponseSpring.settlingDuration, 1.0)
    }

    func testAnimationModeSelectsSpring() {
        let spring = Spring(dampingRatio: 0.8, response: 0.41)
        let controller = AnimationController.shared

        Wave.animate(withSpring: spring, mode: .nonAnimated) {
            XCTAssertEqual(controller.currentAnimationParameters?.spring, .defaultNonAnimated)
        }

        Wave.animate(withSpring: spring) {
            XCTAssertEqual(controller.currentAnimationParameters?.spring, spring)
        }
    }

    func testNonAnimatedStartPublishesSynchronously() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        var values: [CGFloat] = []
        animator.valueChanged = { values.append($0) }

        let start: () -> Void = animator.start
        start()

        XCTAssertEqual(values, [1])
    }

    func testRestartFromFinishedCompletion() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var finishedValues: [CGFloat] = []

        animator.completion = { [unowned animator] event in
            guard case .finished(let value) = event else {
                XCTFail("Starting a new run should not retarget the finished run")
                return
            }

            XCTAssertEqual(animator.state, .ended)
            XCTAssertNil(animator.runningTime)
            XCTAssertEqual(animator.velocity, .zero)
            finishedValues.append(value)

            if value == 1 {
                animator.target = 2
                animator.velocity = 3
                animator.start()
            }
        }

        func finishCurrentRun() {
            // Advance to the final frame without waiting on the display link.
            animator.runningTime? += animator.settlingTime
            animator.updateAnimation(dt: dt)
        }

        animator.start()
        finishCurrentRun()

        XCTAssertEqual(animator.state, .running)
        XCTAssertEqual(animator.value, 1)
        XCTAssertEqual(animator.velocity, 3)

        finishCurrentRun()
        XCTAssertEqual(finishedValues, [1, 2])
        XCTAssertEqual(animator.state, .ended)
        XCTAssertEqual(animator.value, 2)
    }

    func testRestartImmediatelyAfterStop() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        animator.velocity = 3
        animator.start()
        animator.stop()

        XCTAssertEqual(animator.value, 0)
        XCTAssertEqual(animator.target, 1)
        XCTAssertEqual(animator.state, .ended)
        XCTAssertNil(animator.runningTime)
        XCTAssertEqual(animator.velocity, .zero)

        animator.velocity = 7
        animator.start()

        XCTAssertEqual(animator.state, .running)
        XCTAssertNotNil(animator.runningTime)
        XCTAssertEqual(animator.velocity, 7)
        animator.stop()
    }

    func testImmediateStopOnlyFinishesRunningAnimations() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var finishedValues: [CGFloat] = []
        animator.completion = { event in
            if case .finished(let value) = event {
                finishedValues.append(value)
            }
        }

        animator.stop()
        XCTAssertEqual(animator.state, .inactive)
        XCTAssertTrue(finishedValues.isEmpty)

        animator.start()
        animator.stop()
        animator.velocity = 7
        animator.stop()
        XCTAssertEqual(finishedValues, [0])
        XCTAssertEqual(animator.velocity, 7)

        animator.start()
        animator.stop()
        XCTAssertEqual(finishedValues, [0, 0])
    }

    func testDeferredStopLeavesTheNextRunAlone() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var callbacks = 0
        animator.completion = { _ in callbacks += 1 }

        animator.stop(immediately: false)
        XCTAssertEqual(animator.target, 1)
        XCTAssertEqual(callbacks, 0)
        animator.start()
        animator.stop()
        animator.target = 2
        animator.velocity = 7
        animator.stop(immediately: false)
        XCTAssertEqual(animator.target, 2)
        XCTAssertEqual(animator.velocity, 7)
        XCTAssertEqual(callbacks, 1)
    }

    func testStopDuringFinalValueChangeFinishesOnce() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        var finishedValues: [CGFloat] = []
        animator.valueChanged = { [unowned animator] _ in
            animator.stop()
        }
        animator.completion = { event in
            if case .finished(let value) = event {
                finishedValues.append(value)
            }
        }

        animator.start()
        XCTAssertEqual(finishedValues, [1])
    }

    func testRetargetFromFinalValueChange() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var finishedValues: [CGFloat] = []
        animator.completion = { event in
            if case .finished(let value) = event {
                finishedValues.append(value)
            }
        }
        animator.valueChanged = { [unowned animator] value in
            if value == 1 {
                animator.target = 2
            }
        }

        animator.start()
        animator.runningTime? += animator.settlingTime
        animator.updateAnimation(dt: dt)
        XCTAssertTrue(finishedValues.isEmpty)
        XCTAssertEqual(animator.state, .running)
        XCTAssertEqual(animator.target, 2)

        animator.runningTime? += animator.settlingTime
        animator.updateAnimation(dt: dt)
        XCTAssertEqual(finishedValues, [2])
        XCTAssertEqual(animator.value, 2)
    }

    func testRestartAtSameTargetFromFinalValueChange() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        var finishedValues: [CGFloat] = []
        animator.completion = { event in
            if case .finished(let value) = event {
                finishedValues.append(value)
            }
        }
        animator.valueChanged = { [unowned animator] _ in
            animator.valueChanged = nil
            animator.stop()
            animator.spring = .defaultAnimated
            animator.velocity = 7
            animator.start()
        }

        animator.start()
        XCTAssertEqual(finishedValues, [1])
        XCTAssertEqual(animator.state, .running)
        XCTAssertEqual(animator.velocity, 7)
        animator.stop()
    }

    func testCleanupPreservesVelocityAssignedAfterStop() {
        func firstStep(afterCleanup: Bool) -> CGFloat? {
            let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
            animator.start()
            animator.stop()
            animator.value = 0.25
            animator.target = 1.5
            animator.velocity = 24
            if afterCleanup {
                AnimationController.shared.updateAnimations(dt: dt)
                XCTAssertEqual(animator.state, .inactive)
            }

            animator.start()
            XCTAssertEqual(animator.velocity, 24)
            animator.updateAnimation(dt: dt)
            animator.stop()
            return animator.value
        }

        XCTAssertEqual(firstStep(afterCleanup: false), firstStep(afterCleanup: true))
    }

    func testCleanupPreservesVelocityAssignedInCompletion() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        animator.completion = { [unowned animator] _ in
            XCTAssertEqual(animator.velocity, .zero)
            animator.velocity = 24
        }
        animator.start()
        animator.runningTime? += animator.settlingTime
        animator.updateAnimation(dt: dt)
        AnimationController.shared.updateAnimations(dt: dt)

        XCTAssertEqual(animator.state, .inactive)
        XCTAssertEqual(animator.velocity, 24)
        animator.cancel()
        XCTAssertEqual(animator.velocity, .zero)
    }

    func testInitialAndFrameUpdatesDisableImplicitActions() {
        CATransaction.begin()
        CATransaction.setDisableActions(false)
        defer { CATransaction.commit() }

        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var flags: [Bool] = []
        animator.valueChanged = { _ in flags.append(CATransaction.disableActions()) }
        animator.start()
        AnimationController.shared.updateAnimations(dt: dt)
        animator.target = 2
        animator.start()
        animator.stop()

        XCTAssertEqual(flags, [true, true, true])
        XCTAssertFalse(CATransaction.disableActions())
    }

    func testInitialUpdateIsolatesTheCallersDisabledTransaction() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setAnimationDuration(1)
        defer { CATransaction.commit() }

        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        animator.valueChanged = { _ in
            XCTAssertTrue(CATransaction.disableActions())
            CATransaction.setAnimationDuration(2)
        }
        animator.start()

        XCTAssertTrue(CATransaction.disableActions())
        XCTAssertEqual(CATransaction.animationDuration(), 1)
    }

    func testAnimationBlockDisablesActionsAndRestoresOuterTransaction() {
        CATransaction.begin()
        CATransaction.setDisableActions(false)
        defer { CATransaction.commit() }

        Wave.animate(withSpring: .defaultNonAnimated) {
            XCTAssertTrue(CATransaction.disableActions())
        } completion: { _, _ in
            XCTAssertTrue(CATransaction.disableActions())
        }
        XCTAssertFalse(CATransaction.disableActions())
    }

    func testResponseDuration() throws {
        let tightSpring = Spring(dampingRatio: 1.0, response: 0.2)
        let looseSpring = Spring(dampingRatio: 1.0, response: 0.8)
        XCTAssertGreaterThan(looseSpring.settlingDuration, tightSpring.settlingDuration)
    }

    func testEqualSprings() throws {
        let a = Spring(dampingRatio: 0.6, response: 0.8)
        let b = Spring(dampingRatio: 0.6, response: 0.8)

        XCTAssertEqual(a, b)
    }

    func testEqualityIncludesTheDampingAppliedToMotion() {
        let byResponse = Spring(dampingRatio: 1, response: 0.2)
        let byStiffness = Spring(dampingRatio: 1, stiffness: byResponse.stiffness)
        XCTAssertEqual(byResponse.response, byStiffness.response)
        XCTAssertNotEqual(byResponse.dampingCoefficient, byStiffness.dampingCoefficient)
        XCTAssertNotEqual(byResponse, byStiffness)

        let immediate = Spring(dampingRatio: 0, response: 0)
        XCTAssertEqual(immediate, immediate)
        XCTAssertEqual(immediate.dampingCoefficient, 0)
    }

    func testSpringCalculationPerformance() throws {
        // This is an example of a performance test case.
        self.measure {
            let spring = Spring(dampingRatio: 0.15, response: 10)
            let scalarAnimator = SpringAnimator<CGFloat>(spring: spring, value: 0, target: 100)
            // 97 seconds
            let settlingDuration = spring.settlingDuration

            // 5863 frames at 60fps
            let frames = Int(settlingDuration * 60)

            // Executes 5863 frames in 0.004 seconds (4ms)
            // or 1,465,750 spring calculations per second
            //
            for _ in 0...frames {
                scalarAnimator.updateAnimation(dt: dt)
            }
        }
    }

}
