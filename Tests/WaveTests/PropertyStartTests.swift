//
//  PropertyStartTests.swift
//  Wave
//

#if os(iOS)
import XCTest
import UIKit
@testable import Wave

final class PropertyStartTests: XCTestCase {
    private final class ObservedView: UIView {
        var centers: [CGPoint] = []
        var scales: [CGFloat] = []
        var disabled: [Bool] = []

        override var center: CGPoint {
            didSet {
                centers.append(center)
                disabled.append(CATransaction.disableActions())
            }
        }

        override var transform: CGAffineTransform {
            didSet {
                scales.append(transform.a)
                disabled.append(CATransaction.disableActions())
            }
        }
    }

    func testAnimatedStartAndRetargetAvoidRewritingUnchangedGeometry() throws {
        let view = ObservedView()
        let controller = AnimationController.shared
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 20, y: 0)
            view.animator.scale = CGPoint(x: 2, y: 2)
        }
        XCTAssertTrue(view.centers.isEmpty)
        XCTAssertTrue(view.scales.isEmpty)
        controller.updateAnimations(dt: 1.0 / 60.0)
        let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        let v = scale.velocity
        let handoff = CGPoint(x: 130, y: 310)
        Wave.animate(withSpring: .defaultInteractive, gestureVelocity: handoff) {
            view.animator.center = CGPoint(x: 40, y: 5)
            view.animator.scale = CGPoint(x: 3, y: 3)
        }
        XCTAssertEqual(view.centers.count, 1)
        XCTAssertEqual(view.scales.count, 1)
        XCTAssertEqual(center.velocity, handoff)
        XCTAssertEqual(scale.velocity, v)
        XCTAssertEqual(center.spring, .defaultInteractive)
        XCTAssertEqual(scale.spring, .defaultInteractive)
        controller.updateAnimations(dt: 1.0 / 60.0)
        XCTAssertEqual(view.centers.count, 2)
        XCTAssertEqual(view.scales.count, 2)

        Wave.animate(withSpring: .defaultNonAnimated) {
            view.animator.center = CGPoint(x: 40, y: 5)
            view.animator.scale = CGPoint(x: 3, y: 3)
        }
        XCTAssertEqual(view.centers.last, CGPoint(x: 40, y: 5))
        XCTAssertEqual(view.scales.last, 3)
        XCTAssertTrue(view.disabled.allSatisfy { $0 })
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testGestureVelocityOnlyReachesThePositionalPartOfFrame() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let velocity = CGPoint(x: 120, y: -45)
        let frame = CGRect(x: 90, y: 80, width: 60, height: 40)
        Wave.animate(withSpring: .defaultInteractive, gestureVelocity: velocity) {
            view.animator.frame = frame
            view.animator.scale = CGPoint(x: 2, y: 2)
            view.animator.translation = CGPoint(x: 10, y: 30)
            view.layer.animator.cornerRadius = 12
        }

        let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        let size = try XCTUnwrap(view.animators[.boundsSize] as? SpringAnimator<CGSize>)
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        let translation = try XCTUnwrap(view.animators[.translation] as? SpringAnimator<CGPoint>)
        let radius = try XCTUnwrap(view.layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>)
        XCTAssertEqual(center.velocity, velocity)
        XCTAssertEqual(size.velocity, .zero)
        XCTAssertEqual(scale.velocity, .zero)
        XCTAssertEqual(translation.velocity, .zero)
        XCTAssertEqual(radius.velocity, .zero)
        for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: 1.0 / 60) }
        XCTAssertEqual(view.center, CGPoint(x: frame.midX, y: frame.midY))
        XCTAssertEqual(view.bounds.size, frame.size)
        XCTAssertTrue(view.animators.isEmpty)
        XCTAssertTrue(view.layer.animators.isEmpty)
    }

    func testReleaseAtCurrentCenterStartsMotionOnAnIdleView() {
        let view = UIView(frame: CGRect(x: 20, y: 10, width: 50, height: 40))
        let target = view.center
        let velocity = CGPoint(x: 600, y: 0)
        var completions = 0
        Wave.animate(withSpring: .defaultInteractive, gestureVelocity: velocity) {
            view.animator.frame = view.frame
            view.animator.scale = CGPoint(x: 1, y: 1)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            completions += 1
        }

        XCTAssertEqual(completions, 0)
        XCTAssertEqual(view.animators.count, 1)
        XCTAssertEqual(view.center, target)
        AnimationController.shared.updateAnimations(dt: 1.0 / 60)
        XCTAssertGreaterThan(view.center.x, target.x)
        XCTAssertEqual(view.animator.center, target)
        for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: 1.0 / 60) }
        XCTAssertEqual(view.center, target)
        XCTAssertEqual(completions, 1)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testZeroVelocityAtRestIsANoOp() {
        let view = UIView()
        var completed = false
        Wave.animate(withSpring: .defaultInteractive, gestureVelocity: .zero) {
            view.animator.center = view.center
        } completion: { finished, _ in completed = finished }
        XCTAssertTrue(completed)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testGestureHandoffToTheSameCenterTargetStartsFreshMotion() throws {
        for velocity in [CGPoint(x: 800, y: -400), .zero] {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
            let target = CGPoint(x: 100, y: 100)
            var events: [String] = []
            Wave.animate(withSpring: .defaultInteractive) {
                view.animator.center = target
            } completion: { _, retargeted in
                if retargeted { events.append("interrupted") }
            }
            let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
            let dt = 1.0 / 60
            for _ in 0..<21 { AnimationController.shared.updateAnimations(dt: dt) }
            XCTAssertEqual(center.state, .running)
            let before = view.center

            Wave.animate(withSpring: .defaultInteractive, gestureVelocity: velocity) {
                view.animator.origin = CGPoint(x: 90, y: 90)
            } completion: { finished, _ in
                if finished { events.append("release") }
            }

            XCTAssertEqual(view.center, before)
            XCTAssertEqual(center.velocity, velocity)
            XCTAssertEqual(center.runningTime, 0)
            XCTAssertEqual(events, ["interrupted"])
            AnimationController.shared.updateAnimations(dt: dt)
            XCTAssertEqual(center.state, .running)
            XCTAssertEqual(events, ["interrupted"])
            if velocity != .zero { XCTAssertGreaterThan(view.center.x, target.x) }
            for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: dt) }
            XCTAssertEqual(view.center, target)
            XCTAssertEqual(events, ["interrupted", "release"])
            XCTAssertTrue(view.animators.isEmpty)
        }
    }

    func testRetargetRepairsADirectChangeBeforeTheNextFrame() {
        let view = ObservedView()
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 20, y: 0)
            view.animator.scale = CGPoint(x: 2, y: 2)
        }
        AnimationController.shared.updateAnimations(dt: 1.0 / 60.0)
        let visibleCenter = view.center
        let visibleTransform = view.transform
        view.center = CGPoint(x: -1, y: -1)
        view.transform = .identity

        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 40, y: 5)
            view.animator.scale = CGPoint(x: 3, y: 3)
        }
        XCTAssertEqual(view.center, visibleCenter)
        XCTAssertEqual(view.transform, visibleTransform)
        XCTAssertEqual(Array(view.disabled.suffix(2)), [true, true])
        Wave.animate(withSpring: .defaultNonAnimated) {
            view.animator.center = .zero
            view.animator.scale = CGPoint(x: 1, y: 1)
        }
    }

    func testInitialNegativeScaleStillGetsClamped() {
        let view = ObservedView()
        view.transform = CGAffineTransform(scaleX: -1, y: 1)
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.scale = CGPoint(x: 2, y: 2)
        }
        XCTAssertEqual(view.transform.a, 0)
        XCTAssertEqual(view.transform.d, 1)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.scale = CGPoint(x: 1, y: 1) }
    }

    func testChangingOnlyTheSpringStartsAFreshSettlingWindow() throws {
        let view = UIView()
        let centerTarget = CGPoint(x: 100, y: 100)
        let scaleTarget = CGPoint(x: 2, y: 2)
        let dt = 1.0 / 60
        var events: [String] = []
        func writeTargets() {
            view.animator.center = centerTarget
            view.animator.scale = scaleTarget
            view.layer.animator.cornerRadius = 20
        }

        Wave.animate(withSpring: Spring(dampingRatio: 1, response: 2.5), animations: writeTargets) { _, interrupted in
            if interrupted { events.append("interrupted") }
        }
        let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        let radius = try XCTUnwrap(view.layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>)
        for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: dt) }
        let before = (view.center, view.transform, view.layer.cornerRadius)
        let speed = (center.velocity, scale.velocity, radius.velocity)
        XCTAssertGreaterThan(scale.runningTime ?? 0, Spring.defaultInteractive.settlingDuration)
        XCTAssertLessThan(view.transform.a, 1.5)

        Wave.animate(withSpring: .defaultInteractive, animations: writeTargets) { finished, _ in
            if finished { events.append("settled") }
        }

        XCTAssertEqual(view.center, before.0)
        XCTAssertEqual(view.transform, before.1)
        XCTAssertEqual(view.layer.cornerRadius, before.2)
        XCTAssertEqual(center.velocity, speed.0)
        XCTAssertEqual(scale.velocity, speed.1)
        XCTAssertEqual(radius.velocity, speed.2)
        XCTAssertEqual(center.runningTime, 0)
        XCTAssertEqual(scale.runningTime, 0)
        XCTAssertEqual(radius.runningTime, 0)
        XCTAssertEqual(events, ["interrupted"])
        for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: dt) }
        XCTAssertEqual(view.center, centerTarget)
        XCTAssertEqual(view.transform.a, 2)
        XCTAssertEqual(view.layer.cornerRadius, 20)
        XCTAssertEqual(events, ["interrupted", "settled"])
        view.animator.center = centerTarget
        view.layer.animator.cornerRadius = 20
    }

    func testIdenticalScaleWriteDoesNotStealTheRunningGroupsCompletion() {
        let view = UIView()
        let target = CGPoint(x: 2, y: 2)
        var events: [String] = []
        Wave.animate(withSpring: .defaultInteractive) {
            view.animator.scale = target
        } completion: { finished, _ in events.append(finished ? "settled" : "interrupted") }
        Wave.animate(withSpring: .defaultInteractive) {
            view.animator.scale = target
        } completion: { finished, _ in if finished { events.append("unchanged") } }
        XCTAssertEqual(events, ["unchanged"])
        for _ in 0..<24 { AnimationController.shared.updateAnimations(dt: 1.0 / 60) }
        XCTAssertEqual(events, ["unchanged", "settled"])
        XCTAssertEqual(view.transform.a, 2)
    }

    func testRestartingAnAlreadySettledPropertyStillPublishesTheTarget() throws {
        let view = ObservedView()
        let target = CGPoint(x: 2, y: 2)
        var completions = 0
        Wave.animate(withSpring: .defaultInteractive) {
            view.animator.scale = target
        } completion: { ok, _ in
            if ok { completions += 1 }
        }
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        scale.runningTime = scale.settlingTime
        scale.start(displayedValue: CGPoint(x: 1, y: 1))
        XCTAssertEqual(view.transform.a, 2)
        XCTAssertEqual(completions, 1)
        XCTAssertTrue(view.animators.isEmpty)
    }
}
#endif
