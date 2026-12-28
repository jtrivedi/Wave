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
        link = CountingDisplayLink { [controller] dt, frameTarget, _ in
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

    #if os(macOS)
    func testPendingFramesScheduleOneDeliveryOfTheLatestTimestamp() throws {
        let pending = PendingDisplayFrame()
        let latest = DispatchTime.now()
        XCTAssertTrue(pending.offer((dt, 10, latest - .milliseconds(500))))
        XCTAssertFalse(pending.offer((dt / 2, 10.5, latest)))
        let frame = try XCTUnwrap(pending.take())
        XCTAssertEqual(frame.dt, dt / 2)
        XCTAssertEqual(frame.target, 10.5)
        XCTAssertEqual(frame.capturedAt, latest)
        XCTAssertNil(pending.take())
        XCTAssertTrue(pending.offer((dt, 11, .now())))
    }

    func testQueuedFrameOnlyAdvancesSpringsRunningAtCapture() {
        let first = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        let second = SpringAnimator<CGFloat>(spring: .defaultInteractive, value: 0, target: 1)
        defer {
            first.stop()
            second.stop()
        }
        first.start()
        let capturedAt = first.runStartedAt
        second.start()

        controller.updateAnimations(dt: dt, frameTarget: 10, capturedAt: capturedAt)
        XCTAssertEqual(first.runningTime, dt)
        XCTAssertEqual(second.runningTime, 0)
        XCTAssertEqual(second.value, 0)

        // Only the original spring should catch up after the main queue stalls.
        controller.updateAnimations(dt: dt, frameTarget: 10.2, capturedAt: second.runStartedAt)
        XCTAssertEqual(first.runningTime ?? 0, dt + 0.2, accuracy: 1e-8)
        XCTAssertEqual(second.runningTime, dt)
    }

    func testRetargetBetweenCaptureAndDeliveryKeepsAnActiveSpringMoving() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultInteractive, value: 0, target: 1)
        defer { animator.stop() }
        animator.start()
        controller.updateAnimations(dt: dt, frameTarget: 10, capturedAt: .now())

        var updates = 0
        animator.valueChanged = { _ in updates += 1 }
        for frame in 1...12 {
            // Another display link can move the target after Core Video samples the frame.
            let capturedAt = DispatchTime.now()
            let previous = animator.value!
            animator.target = CGFloat(frame + 1)
            controller.updateAnimations(dt: dt, frameTarget: 10 + Double(frame) * dt, capturedAt: capturedAt)
            XCTAssertGreaterThan(animator.value!, previous)
        }
        XCTAssertEqual(updates, 12)

        // The stale timestamp must not seed a catch-up step for the new target.
        controller.updateAnimations(dt: dt, frameTarget: 11, capturedAt: .now())
        XCTAssertEqual(animator.runningTime, 2 * dt)
    }

    func testRestartAndRetargetStillRejectAFrameCapturedBeforeTheRestart() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        defer { animator.stop() }
        animator.start()
        controller.updateAnimations(dt: dt, frameTarget: 10, capturedAt: .now())
        let capturedAt = DispatchTime.now()
        animator.stop()
        animator.start()
        animator.target = 2
        controller.updateAnimations(dt: dt, frameTarget: 10 + dt, capturedAt: capturedAt)
        XCTAssertEqual(animator.runningTime, 0)
        controller.updateAnimations(dt: dt, frameTarget: 11, capturedAt: .now())
        XCTAssertEqual(animator.runningTime, dt)
    }

    func testQueuedFrameCannotSeedTheClockAfterRetargeting() {
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        defer { animator.stop() }
        animator.start()
        let capturedAt = animator.runStartedAt
        animator.target = 2
        controller.updateAnimations(dt: dt, frameTarget: 10, capturedAt: capturedAt)
        XCTAssertEqual(animator.runningTime, 0)
        controller.updateAnimations(dt: dt, frameTarget: 10.5, capturedAt: animator.runStartedAt)
        XCTAssertEqual(animator.runningTime, dt)
    }
    #endif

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

    func testSharedLinkStopsWhenTheLastSpringSettles() {
        func start(_ spring: Spring) -> SpringAnimator<CGFloat> {
            let animator = SpringAnimator<CGFloat>(spring: spring, value: 0, target: 1)
            animator.start()
            return animator
        }

        let overdamped = Spring(dampingRatio: 2, response: 0.06)
        weak var fast: SpringAnimator<CGFloat>?
        weak var slow: SpringAnimator<CGFloat>?
        fast = start(Spring(dampingRatio: 1, response: 0.001))
        slow = start(overdamped)
        XCTAssertEqual(controller.scheduledAnimationCount, 2)

        link.tick(dt)
        XCTAssertNil(fast)
        XCTAssertNotNil(slow)
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)

        for _ in 0..<Int(overdamped.settlingDuration / dt) { link.tick(dt) }
        XCTAssertNil(slow)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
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
            controller.updateAnimations(dt: dt, frameTarget: Double(frame) * dt, capturedAt: .now())
            XCTAssertEqual(publishes, 2 * frame)
            XCTAssertGreaterThan(follower?.value ?? 0, previous)
        }
        a.valueChanged = nil
        b.valueChanged = nil
    }
}

// MARK: - Property animations and callbacks

extension AnimationControllerTests {
    func testRepeatedClearKeepsTheOriginalFadeAndStaysIdleAfterwards() {
        let layer = CALayer()
        let red = WaveColor.red.cgColor
        layer.backgroundColor = red
        layer.borderColor = red
        layer.shadowColor = red
        #if os(iOS)
        let view = UIView()
        view.backgroundColor = .red
        #endif
        func clear() {
            layer.animator.backgroundColor = WaveColor.clear.cgColor
            layer.animator.borderColor = WaveColor.clear.cgColor
            layer.animator.shadowColor = WaveColor.clear.cgColor
            #if os(iOS)
            view.animator.backgroundColor = .clear
            #endif
        }
        var results = [Bool]()
        Wave.animate(withSpring: .defaultInteractive, animations: clear) { finished, _ in
            results.append(finished)
        }
        link.tick(dt)
        for _ in 0..<60 {
            Wave.animate(withSpring: .defaultInteractive, animations: clear)
            link.tick(dt)
        }

        XCTAssertEqual(results, [true])
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)

        // An explicit snap still interrupts a fade to the same color.
        layer.backgroundColor = red
        Wave.animate(withSpring: .defaultInteractive, animations: clear)
        link.tick(dt)
        Wave.animate(withSpring: .defaultNonAnimated, animations: clear)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(layer.backgroundColor?.alpha, 0)
    }

    func testUnchangedOpacityUsesLayerPrecisionWithoutWakingTheLink() {
        let layer = CALayer()
        layer.opacity = 0.3
        layer.shadowOpacity = 0.3
        #if os(iOS)
        let view = UIView()
        view.alpha = 0.3
        #endif
        var completed = false
        Wave.animate(withSpring: .defaultAnimated) {
            layer.animator.opacity = 0.3
            layer.animator.shadowOpacity = 0.3
            #if os(iOS)
            view.animator.alpha = 0.3
            #endif
        } completion: { finished, _ in
            completed = finished
        }
        XCTAssertTrue(completed)
        XCTAssertEqual(link.starts, 0)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)

        let next = CGFloat(layer.opacity.nextUp)
        Wave.animate(withSpring: .defaultAnimated) { layer.animator.opacity = next }
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        Wave.animate(withSpring: .defaultNonAnimated) { layer.animator.opacity = next }
        XCTAssertEqual(CGFloat(layer.opacity), next)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
    }

    func testLayerDeallocationCancelsUndampedMotionAndReleasesCompletion() {
        final class Token {}
        weak var owner: CALayer?
        weak var heldToken: Token?
        weak var motion: SpringAnimator<CGFloat>?
        var callbacks = 0
        autoreleasepool {
            let layer = CALayer()
            owner = layer
            let token = Token()
            heldToken = token
            Wave.animate(withSpring: Spring(dampingRatio: 0, response: 1)) {
                layer.animator.cornerRadius = 10
                layer.animator.opacity = 0.5
            } completion: { [token] finished, retargeted in
                _ = token
                XCTAssertFalse(finished)
                XCTAssertFalse(retargeted)
                callbacks += 1
            }
            motion = layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>
            XCTAssertEqual(controller.scheduledAnimationCount, 2)
        }
        XCTAssertNil(owner)
        XCTAssertNotNil(heldToken)
        XCTAssertNotNil(motion)
        link.tick(dt)
        XCTAssertNil(motion)
        XCTAssertNil(heldToken)
        XCTAssertEqual(callbacks, 1)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.stops, 1)
    }

    func testLossOfOneOwnerLeavesSurvivingPropertiesRunning() {
        let survivor = CALayer()
        var keptProxy: LayerAnimator?
        var cancellations = 0
        autoreleasepool {
            let layer = CALayer()
            keptProxy = layer.animator
            Wave.animate(withSpring: .defaultAnimated) {
                layer.animator.cornerRadius = 10
                survivor.animator.shadowRadius = 20
            } completion: { finished, retargeted in
                XCTAssertFalse(finished)
                XCTAssertFalse(retargeted)
                cancellations += 1
            }
        }
        XCTAssertNil(keptProxy?.layer)
        withExtendedLifetime(keptProxy) { link.tick(dt) }
        XCTAssertEqual(cancellations, 1)
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        XCTAssertTrue(link.isRunning)
        for _ in 0...Int(Spring.defaultAnimated.settlingDuration / dt) { link.tick(dt) }
        XCTAssertEqual(survivor.shadowRadius, 20)
        XCTAssertTrue(survivor.animators.isEmpty)
        XCTAssertEqual(cancellations, 1)
        XCTAssertEqual(link.stops, 1)
    }

    func testPeerValueCallbacksDoNotShareTransactionChanges() {
        let animators = (0..<2).map { _ in SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1) }
        var calls = 0
        for animator in animators {
            animator.start()
            animator.valueChanged = { _ in
                calls += 1
                XCTAssertTrue(CATransaction.disableActions())
                XCTAssertNotEqual(CATransaction.animationDuration(), 32)
                CATransaction.setDisableActions(false)
                CATransaction.setAnimationDuration(32)
            }
        }
        link.tick(dt)
        XCTAssertEqual(calls, 2)
        for animator in animators { animator.stop() }
    }

    func testPeerGroupCompletionsDoNotShareTransactionChanges() throws {
        let layers = [CALayer(), CALayer()]
        var calls = 0
        for layer in layers {
            Wave.animate(withSpring: .defaultAnimated) {
                layer.animator.cornerRadius = 20
            } completion: { finished, _ in
                XCTAssertTrue(finished)
                calls += 1
                XCTAssertNotEqual(CATransaction.animationDuration(), 32)
                CATransaction.setDisableActions(false)
                CATransaction.setAnimationDuration(32)
            }
            let animator = try XCTUnwrap(layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>)
            animator.runningTime? += animator.settlingTime
        }
        withExtendedLifetime(layers) { link.tick(dt) }
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(link.stops, 1)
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

    #if os(iOS)
    func testOneViewSetterCannotEnableActionsOnAnotherView() {
        final class ObservedView: UIView {
            var actionsDisabled: [Bool] = []
            override var center: CGPoint {
                didSet {
                    actionsDisabled.append(CATransaction.disableActions())
                    CATransaction.setDisableActions(false)
                }
            }
        }
        let views = [ObservedView(), ObservedView()]
        Wave.animate(withSpring: .defaultAnimated) {
            for view in views {
                view.animator.center = CGPoint(x: 20, y: 20)
            }
        }
        link.tick(dt)
        for view in views {
            XCTAssertEqual(view.actionsDisabled, [true])
            Wave.animate(withSpring: .defaultNonAnimated) { view.animator.center = .zero }
        }
    }

    func testViewDeallocationWithRetainedProxyStopsLink() {
        var keptProxy: ViewAnimator?
        autoreleasepool {
            let view = UIView()
            keptProxy = view.animator
            Wave.animate(withSpring: .defaultAnimated) {
                view.animator.center = CGPoint(x: 30, y: 40)
                view.animator.scale = CGPoint(x: 2, y: 2)
            }
        }
        XCTAssertNil(keptProxy?.view)
        withExtendedLifetime(keptProxy) { link.tick(dt) }
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.stops, 1)
    }

    func testExplicitAndImplicitWritesNeverStartTheLink() {
        let view = UIView()
        var completions = 0
        for index in 1...20 {
            let point = CGPoint(x: index, y: index)
            view.animator.center = point
            XCTAssertEqual(view.center, point)
            Wave.animate(withSpring: .defaultAnimated, mode: .nonAnimated) {
                view.animator.center = .zero
                view.layer.animator.cornerRadius = CGFloat(index)
            } completion: { _, _ in
                XCTAssertEqual(view.center, .zero)
                XCTAssertEqual(view.layer.cornerRadius, CGFloat(index))
                completions += 1
            }
        }
        XCTAssertEqual(completions, 20)
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 0)
        XCTAssertEqual(link.stops, 0)
    }

    func testInterruptionLeavesOtherSpringsScheduled() {
        let view = UIView()
        let target = CGPoint(x: 100, y: 0)
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = target
            view.layer.animator.cornerRadius = 20
        }
        link.tick(dt)
        let radius = view.layer.cornerRadius
        view.animator.center = target
        view.layer.animator.cornerRadius = 5
        XCTAssertEqual(controller.scheduledAnimationCount, 2)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)

        link.tick(dt)
        XCTAssertNotEqual(view.center, target)
        XCTAssertNotEqual(view.layer.cornerRadius, 5)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.center = target }
        XCTAssertEqual(controller.scheduledAnimationCount, 1)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 0)

        link.tick(dt)
        XCTAssertGreaterThan(view.layer.cornerRadius, radius)
        XCTAssertEqual(view.center, target)
        Wave.animate(withSpring: .defaultNonAnimated) { view.layer.animator.cornerRadius = 20 }
        XCTAssertEqual(controller.scheduledAnimationCount, 0)
        XCTAssertEqual(link.starts, 1)
        XCTAssertEqual(link.stops, 1)
    }
    #endif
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
        if isRunning { callback(dt, timestamp, nil) }
    }
}
