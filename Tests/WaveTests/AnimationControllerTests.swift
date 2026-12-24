//
//  AnimationControllerTests.swift
//  Wave
//

import QuartzCore
import XCTest
@testable import Wave
#if os(iOS)
import UIKit
#endif

final class AnimationControllerTests: XCTestCase {
    private let controller = AnimationController.shared
    private let dt = 1.0 / 60.0
    private var original: DisplayLinkProviding!
    private var link: CountingDisplayLink!

    override func setUp() {
        super.setUp()
        controller.updateAnimations(dt: dt)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        original = controller.displayLinkProvider
        link = CountingDisplayLink { [controller] dt, frameTarget in
            controller.updateAnimations(dt: dt, frameTarget: frameTarget)
        }
        controller.displayLinkProvider = link
    }

    override func tearDown() {
        link.tick(dt)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        controller.displayLinkProvider = original
        super.tearDown()
    }

    func testImmediateSpringNeverStartsTheLink() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        var events: [String] = []
        animator.valueChanged = { _ in events.append("value") }
        animator.completion = { [unowned animator] _ in
            XCTAssertEqual(animator.state, .ended)
            animator.velocity = 24
            events.append("finish")
        }
        animator.start()

        XCTAssertEqual(events, ["value", "finish"])
        XCTAssertEqual(animator.velocity, 24)
        XCTAssertEqual(animator.state, .inactive)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 0)
        XCTAssertEqual(link.stops, 0)
    }

    func testStoppingInFirstPublishDoesNotStartTheLink() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        animator.valueChanged = { [unowned animator] _ in animator.stop() }
        animator.start()

        XCTAssertEqual(animator.state, .inactive)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 0)
    }

    func testImmediateCompletionCanStartARealRun() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
        var finishes: [CGFloat] = []
        animator.completion = { [unowned animator] event in
            guard case .finished(let value) = event else { return }
            finishes.append(value)
            if value == 1 {
                animator.spring = .defaultAnimated
                animator.target = 2
                animator.velocity = 7
                animator.start()
            }
        }
        animator.start()
        XCTAssertEqual(animator.state, .running)
        XCTAssertEqual(animator.velocity, 7)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(controller.scheduledAnimationCount, 1)

        animator.runningTime? += animator.settlingTime
        link.tick(dt)
        XCTAssertEqual(finishes, [1, 2])
        XCTAssertEqual(link.stops, 1)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
    }

    func testCancelledAnimatorStaysInactiveOnTheNextTick() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var count = 0
        animator.valueChanged = { _ in count += 1 }
        animator.start()
        animator.cancel()
        link.tick(dt)

        XCTAssertEqual(count, 1)
        XCTAssertEqual(animator.state, .inactive)
        XCTAssertEqual(link.stops, 1)
        animator.stop()
    }

    func testFinalFrameCanRestartWithoutLinkChurn() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        animator.completion = { [unowned animator] event in
            if case .finished(1) = event {
                animator.target = 2
                animator.start()
            }
        }
        animator.start()
        animator.runningTime? += animator.settlingTime
        link.tick(dt)

        XCTAssertEqual(animator.state, .running)
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)
        animator.runningTime? += animator.settlingTime
        link.tick(dt)
        XCTAssertEqual(animator.value, 2)
        XCTAssertEqual(animator.state, .inactive)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
    }

    func testOneFrameCanStopItsPeersAndStartAnotherAnimator() {
        let first = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        let second = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 1, target: 0)
        let next = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 2)
        first.start()
        second.start()

        var frames = 0
        var nextValues: [CGFloat] = []
        next.valueChanged = { nextValues.append($0) }
        // Whichever animator ticks first stops both. The other must not be revived by the snapshot.
        let endPair: (CGFloat) -> Void = { [unowned first, unowned second] _ in
            frames += 1
            first.stop()
            second.stop()
            next.start()
        }
        first.valueChanged = endPair
        second.valueChanged = endPair
        link.tick(dt)
        XCTAssertEqual(frames, 1)
        XCTAssertEqual(nextValues, [0])
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)

        link.tick(dt)
        XCTAssertEqual(nextValues.count, 2)
        XCTAssertGreaterThan(next.value!, 0)
        next.stop()
    }

    func testDeferredStopKeepsVelocityAndLinkUntilFinish() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        animator.velocity = 4
        var events: [String] = []
        animator.completion = { event in
            switch event {
            case .retargeted: events.append("retarget")
            case .finished: events.append("finish")
            }
        }
        animator.start()
        animator.stop(immediately: false)
        XCTAssertEqual(animator.velocity, 4)
        XCTAssertEqual(animator.target, 0)
        link.tick(dt)
        XCTAssertGreaterThan(animator.value!, 0)
        XCTAssertEqual(events, ["retarget"])
        XCTAssertTrue(link.isRunning)

        animator.runningTime? += animator.settlingTime
        link.tick(dt)
        XCTAssertEqual(animator.value, 0)
        XCTAssertEqual(events, ["retarget", "finish"])
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
    }

    func testPeerRestartDuringFrameWaitsUntilNextTick() {
        let first = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        let second = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        first.start()
        second.start()
        // Dictionary order is immaterial. The first callback changes the other run.
        var changed: SpringAnimator<CGFloat>?
        var publishes = 0
        func change(_ peer: SpringAnimator<CGFloat>) {
            publishes += 1
            guard changed == nil else { return }
            changed = peer
            peer.stop()
            peer.target = 2
            peer.velocity = 3
            peer.start()
        }
        first.valueChanged = { [unowned second] _ in change(second) }
        second.valueChanged = { [unowned first] _ in change(first) }
        defer {
            first.valueChanged = nil
            second.valueChanged = nil
            first.stop()
            second.stop()
        }

        link.tick(dt)
        XCTAssertEqual(publishes, 2) // start() publishes synchronously.
        XCTAssertEqual(changed?.value, 0)
        XCTAssertEqual(changed?.velocity, 3)
        XCTAssertEqual(changed?.runningTime, 0)

        link.tick(dt)
        XCTAssertEqual(publishes, 4)
        XCTAssertEqual(changed?.runningTime, dt)
        XCTAssertGreaterThan(changed?.value ?? 0, 0)
        XCTAssertEqual(controller.scheduledAnimationCount, 2)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)
    }

    func testRetargetingAFollowerEveryFrameKeepsBothMoving() {
        let a = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        let b = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        a.start()
        b.start()
        defer {
            a.stop()
            b.stop()
        }

        // Let the first callback drive the other animator, regardless of dictionary order.
        var follower: SpringAnimator<CGFloat>?
        var publishes = 0
        func drive(_ peer: SpringAnimator<CGFloat>, to value: CGFloat) {
            publishes += 1
            if follower == nil { follower = peer }
            if peer === follower { peer.target = value }
        }
        a.valueChanged = { [unowned b] in drive(b, to: $0) }
        b.valueChanged = { [unowned a] in drive(a, to: $0) }

        for frame in 1...10 {
            let previous = follower?.value ?? 0
            link.tick(dt)
            XCTAssertEqual(publishes, 2 * frame)
            XCTAssertGreaterThan(follower?.value ?? 0, previous)
        }
        a.valueChanged = nil
        b.valueChanged = nil
    }

    func testMissingInputAtNextTickCancelsWithoutStaleMomentum() {
        for clearTarget in [true, false] {
            let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 10)
            var events = 0
            animator.completion = { _ in events += 1 }
            animator.start()
            link.tick(dt)
            XCTAssertGreaterThan(animator.velocity, 0)
            if clearTarget { animator.target = nil } else { animator.value = nil }
            link.tick(dt)
            XCTAssertEqual(events, 0)
            XCTAssertEqual(animator.state, .inactive)
            XCTAssertNil(animator.runningTime)
            XCTAssertEqual(animator.velocity, 0)
            XCTAssertEqual(controller.scheduledAnimationCount, 0)
            XCTAssertFalse(link.isRunning)

            animator.value = 0
            animator.target = 20
            animator.start()
            XCTAssertEqual(animator.runningTime, 0)
            XCTAssertEqual(animator.velocity, 0)
            animator.stop()
            link.tick(dt)
            XCTAssertEqual(events, 1)
        }
    }

    func testLayerCanStartAnotherRunFromGroupCompletion() {
        let layer = CALayer()
        var values: [CGFloat] = []
        Wave.animate(withSpring: .defaultInteractive) {
            layer.animator.cornerRadius = 12
        } completion: { finished, _ in
            XCTAssertTrue(finished)
            XCTAssertTrue(layer.animators.isEmpty)
            values.append(layer.cornerRadius)
            Wave.animate(withSpring: .defaultInteractive) {
                layer.animator.cornerRadius = 5
            } completion: { finished, _ in
                XCTAssertTrue(finished)
                XCTAssertTrue(layer.animators.isEmpty)
                values.append(layer.cornerRadius)
            }
        }
        for _ in 0..<48 { link.tick(dt) }
        XCTAssertEqual(values, [12, 5])
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
    }
}

private final class CountingDisplayLink: DisplayLinkProviding {
    private let callback: DisplayLinkCallback
    private var timestamp: TimeInterval = 0
    private(set) var isRunning = false
    private(set) var starts = 0
    private(set) var stops = 0

    init(frameCallback: @escaping DisplayLinkCallback) {
        callback = frameCallback
    }

    func start() {
        starts += 1
        isRunning = true
    }

    func stop() {
        stops += 1
        isRunning = false
    }

    func tick(_ dt: TimeInterval) {
        timestamp += dt
        if isRunning { callback(dt, timestamp) }
    }
}
