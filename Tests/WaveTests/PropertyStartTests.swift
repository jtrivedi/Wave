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

        view.animator.center = CGPoint(x: 40, y: 5)
        view.animator.scale = CGPoint(x: 3, y: 3)
        XCTAssertEqual(view.centers.last, CGPoint(x: 40, y: 5))
        XCTAssertEqual(view.scales.last, 3)
        XCTAssertTrue(view.disabled.allSatisfy { $0 })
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
        view.animator.center = .zero
        view.animator.scale = CGPoint(x: 1, y: 1)
    }

    func testInitialNegativeScaleStillGetsClamped() {
        let view = ObservedView()
        view.transform = CGAffineTransform(scaleX: -1, y: 1)
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.scale = CGPoint(x: 2, y: 2)
        }
        XCTAssertEqual(view.transform.a, 0)
        XCTAssertEqual(view.transform.d, 1)
        view.animator.scale = CGPoint(x: 1, y: 1)
    }

    func testChangingToAnAlreadySettledSpringStillPublishesTheTarget() throws {
        let view = ObservedView()
        let target = CGPoint(x: 2, y: 2)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.scale = target }
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        scale.runningTime? += Spring.defaultInteractive.settlingDuration
        var completions = 0
        Wave.animate(withSpring: .defaultInteractive) {
            view.animator.scale = target
        } completion: { ok, _ in
            if ok { completions += 1 }
        }
        XCTAssertEqual(view.transform.a, 2)
        XCTAssertEqual(completions, 1)
        XCTAssertTrue(view.animators.isEmpty)
    }
}
#endif
