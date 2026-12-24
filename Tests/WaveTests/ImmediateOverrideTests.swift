//
//  ImmediateOverrideTests.swift
//  Wave
//

#if os(iOS)
import UIKit
import XCTest
@testable import Wave

final class ImmediateOverrideTests: XCTestCase {
    private let dt = 1.0 / 60.0

    private func checkOverride<Value: Equatable>(
        _ target: Value,
        set: (UIView, Value) -> Void,
        read: @escaping (UIView) -> Value,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        var events: [String] = []
        Wave.animate(withSpring: .defaultAnimated) {
            set(view, target)
        } completion: { finished, retargeted in
            XCTAssertFalse(finished, file: file, line: line)
            XCTAssertTrue(retargeted, file: file, line: line)
            events.append("interrupted")
        }
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertNotEqual(read(view), target, file: file, line: line)

        set(view, target)
        XCTAssertEqual(read(view), target, file: file, line: line)
        XCTAssertTrue(events.isEmpty, file: file, line: line)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertNotEqual(read(view), target, file: file, line: line)
        XCTAssertTrue(events.isEmpty, file: file, line: line)

        Wave.animate(withSpring: .defaultAnimated, mode: .nonAnimated) {
            set(view, target)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished, file: file, line: line)
            XCTAssertFalse(retargeted, file: file, line: line)
            XCTAssertEqual(read(view), target, file: file, line: line)
            events.append("snapped")
        }
        XCTAssertEqual(events, ["interrupted", "snapped"], file: file, line: line)
        XCTAssertEqual(read(view), target, file: file, line: line)
        XCTAssertTrue(view.animators.isEmpty, file: file, line: line)
        XCTAssertTrue(view.layer.animators.isEmpty, file: file, line: line)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertEqual(read(view), target, file: file, line: line)
    }

    func testDirectCenterWriteMatchesAPlainWriteUntilTheOriginalSpringFinishes() throws {
        let target = CGPoint(x: 100, y: 50)
        for temporary in [target, CGPoint(x: 200, y: -40)] {
            let view = UIView()
            let control = UIView()
            var completions = 0
            Wave.animate(withSpring: .defaultAnimated) {
                view.animator.center = target
            } completion: { finished, retargeted in
                XCTAssertTrue(finished)
                XCTAssertFalse(retargeted)
                completions += 1
            }
            Wave.animate(withSpring: .defaultAnimated) { control.animator.center = target }
            let animator = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
            AnimationController.shared.updateAnimations(dt: dt)
            let previous = (animator.value, animator.velocity, animator.runningTime, animator.runID)

            view.animator.center = temporary
            control.center = temporary

            XCTAssertEqual(view.center, temporary)
            XCTAssertEqual(view.animator.center, target)
            XCTAssertEqual(animator.value, previous.0)
            XCTAssertEqual(animator.velocity, previous.1)
            XCTAssertEqual(animator.runningTime, previous.2)
            XCTAssertEqual(animator.runID, previous.3)
            XCTAssertEqual(completions, 0)
            for _ in 0..<120 {
                AnimationController.shared.updateAnimations(dt: dt)
                XCTAssertEqual(view.center, control.center)
                if control.animators.isEmpty { break }
            }
            XCTAssertEqual(view.center, target)
            XCTAssertTrue(view.animators.isEmpty)
            XCTAssertEqual(completions, 1)
        }
    }

    func testDirectOriginUsesTheVisibleSizeDuringAResize() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let target = CGRect(x: 80, y: 40, width: 200, height: 100)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.frame = target }
        AnimationController.shared.updateAnimations(dt: dt)
        let size = view.bounds.size
        let temporary = CGPoint(x: 60, y: 70)
        view.animator.origin = temporary
        XCTAssertEqual(view.frame.minX, temporary.x, accuracy: 0.001)
        XCTAssertEqual(view.frame.minY, temporary.y, accuracy: 0.001)
        XCTAssertEqual(view.bounds.size, size)
        XCTAssertEqual(view.animator.frame, target)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertNotEqual(view.frame.origin, temporary)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.frame = target }
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testDirectFrameOriginEditPreservesMovingSize() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let target = CGSize(width: 300, height: 300)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.bounds.size = target }
        AnimationController.shared.updateAnimations(dt: dt)
        let size = view.bounds.size

        let origin = CGPoint(x: 10, y: 30)
        view.animator.frame.origin = origin
        XCTAssertEqual(view.frame.minX, origin.x, accuracy: 0.001)
        XCTAssertEqual(view.frame.minY, origin.y, accuracy: 0.001)
        XCTAssertEqual(view.bounds.size, size)
        XCTAssertEqual(view.animator.bounds.size, target)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.bounds.width, size.width)
        XCTAssertLessThan(view.bounds.width, target.width)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.bounds.size = target }
    }

    func testDirectFrameSizeEditUsesVisibleOriginWhileMoving() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let target = CGPoint(x: 250, y: 350)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.center = target }
        AnimationController.shared.updateAnimations(dt: dt)
        let origin = view.frame.origin

        let size = CGSize(width: 80, height: 60)
        view.animator.frame.size = size
        XCTAssertEqual(view.frame.minX, origin.x, accuracy: 0.001)
        XCTAssertEqual(view.frame.minY, origin.y, accuracy: 0.001)
        XCTAssertEqual(view.bounds.size, size)
        XCTAssertEqual(view.animator.center, target)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.frame.minX, origin.x)
        XCTAssertLessThan(view.center.x, target.x)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.center = target }
    }

    func testDirectBoundsSizeEditPreservesMovingOrigin() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let target = CGPoint(x: 70, y: 80)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.bounds.origin = target }
        AnimationController.shared.updateAnimations(dt: dt)
        let origin = view.bounds.origin

        let size = CGSize(width: 300, height: 300)
        view.animator.bounds.size = size
        XCTAssertEqual(view.bounds, CGRect(origin: origin, size: size))
        XCTAssertEqual(view.animator.bounds.origin, target)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.bounds.origin.x, origin.x)
        XCTAssertLessThan(view.bounds.origin.x, target.x)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.bounds = .zero }
    }

    func testDirectBoundsOriginEditPreservesMovingSize() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        let target = CGSize(width: 240, height: 240)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.bounds.size = target }
        AnimationController.shared.updateAnimations(dt: dt)
        let size = view.bounds.size

        let origin = CGPoint(x: 20, y: 30)
        view.animator.bounds.origin = origin
        XCTAssertEqual(view.bounds, CGRect(origin: origin, size: size))
        XCTAssertEqual(view.animator.bounds.size, target)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.bounds.width, size.width)
        XCTAssertLessThan(view.bounds.width, target.width)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.bounds = .zero }
    }

    func testPositionAndBoundsCanSnapToTheirCurrentTargets() {
        let point = CGPoint(x: 80, y: 120)
        let rect = CGRect(x: 25, y: 40, width: 60, height: 80)
        checkOverride(point, set: { $0.animator.center = $1 }, read: { $0.center })
        checkOverride(point, set: { $0.animator.origin = $1 }, read: { $0.frame.origin })
        checkOverride(rect, set: { $0.animator.frame = $1 }, read: { $0.frame })
        checkOverride(rect, set: { $0.animator.bounds = $1 }, read: { $0.bounds })
    }

    func testSnapStopsAnAnimatorPassingThroughItsTarget() throws {
        let view = UIView()
        let target = CGPoint(x: 100, y: 0)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.center = target }
        let spring = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        spring.value = target
        spring.velocity = CGPoint(x: 15, y: 0)
        spring.updateAnimation(dt: 0)

        view.animator.center = target
        XCTAssertEqual(spring.velocity.x, 15)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.center.x, target.x)

        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.center = target }
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertEqual(view.center, target)
        XCTAssertEqual(spring.velocity, .zero)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testFrameOverrideDoesNotStopAnIndependentBoundsOrigin() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.bounds.origin = CGPoint(x: 10, y: 15)
        }
        view.animator.frame = CGRect(x: 25, y: 40, width: 60, height: 80)

        XCTAssertEqual(view.animators[.boundsOrigin]?.state, .running)
        XCTAssertEqual(view.bounds.origin, .zero)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.bounds.origin = .zero }
    }

    func testRepeatedAnimatedTargetKeepsTheOriginalSpringRunning() throws {
        let view = UIView()
        let target = CGPoint(x: 100, y: 0)
        var completions = 0
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = target
        } completion: { _, _ in completions += 1 }
        let spring = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        spring.updateAnimation(dt: dt)
        let velocity = spring.velocity
        let runningTime = spring.runningTime

        Wave.animate(withSpring: .defaultAnimated) { view.animator.center = target }

        XCTAssertEqual(spring.velocity, velocity)
        XCTAssertEqual(spring.runningTime, runningTime)
        XCTAssertEqual(completions, 0)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.center = .zero }
    }

    func testTranslationAndViewColorCanSnapToTheirCurrentTargets() {
        checkOverride(CGPoint(x: 12, y: 30), set: { $0.animator.translation = $1 },
                      read: { CGPoint(x: $0.transform.tx, y: $0.transform.ty) })
        checkOverride(UIColor.red, set: { $0.animator.backgroundColor = $1 },
                      read: { $0.backgroundColor ?? .clear })
    }

    func testLayerPropertiesCanSnapToTheirCurrentTargets() {
        checkOverride(CGFloat(0.25), set: { $0.animator.alpha = $1 },
                      read: { CGFloat($0.layer.opacity) })
        checkOverride(CGFloat(12), set: { $0.layer.animator.cornerRadius = $1 },
                      read: { $0.layer.cornerRadius })
        checkOverride(CGFloat(4), set: { $0.layer.animator.borderWidth = $1 },
                      read: { $0.layer.borderWidth })
        checkOverride(CGFloat(0.75), set: { $0.layer.animator.shadowOpacity = $1 },
                      read: { CGFloat($0.layer.shadowOpacity) })
        checkOverride(CGSize(width: 10, height: 12), set: { $0.layer.animator.shadowOffset = $1 },
                      read: { $0.layer.shadowOffset })
        checkOverride(CGFloat(15), set: { $0.layer.animator.shadowRadius = $1 },
                      read: { $0.layer.shadowRadius })
        checkOverride(UIColor.red.cgColor, set: { $0.layer.animator.backgroundColor = $1 },
                      read: { $0.layer.backgroundColor ?? UIColor.clear.cgColor })
        checkOverride(UIColor.green.cgColor, set: { $0.layer.animator.borderColor = $1 },
                      read: { $0.layer.borderColor ?? UIColor.clear.cgColor })
        checkOverride(UIColor.blue.cgColor, set: { $0.layer.animator.shadowColor = $1 },
                      read: { $0.layer.shadowColor ?? UIColor.clear.cgColor })
    }

    func testIdleScaleWriteSkipsWorkButStillCompletes() {
        let view = UIView()
        var completions = 0
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.scale = CGPoint(x: 1, y: 1)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            completions += 1
        }

        XCTAssertTrue(view.animators.isEmpty)
        XCTAssertEqual(completions, 1)
    }

    func testRunningScaleCanSnapToItsCurrentTarget() {
        checkOverride(CGPoint(x: 2, y: 3), set: { $0.animator.scale = $1 },
                      read: { CGPoint(x: $0.transform.a, y: $0.transform.d) })
    }

    func testSameScaleTargetCanChangeAnActiveSpring() throws {
        let view = UIView()
        let target = CGPoint(x: 2, y: 3)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.scale = target }
        let animator = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        animator.updateAnimation(dt: dt)
        let velocity = animator.velocity

        Wave.animate(withSpring: .defaultInteractive) { view.animator.scale = target }

        XCTAssertEqual(animator.spring, .defaultInteractive)
        XCTAssertEqual(animator.velocity, velocity)
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.scale = target }
    }

    func testUnderdampedMotionContinuesWithoutAnImmediateWrite() throws {
        let view = UIView()
        let spring = Spring(dampingRatio: 0.45, response: 0.5)
        var completions = 0
        Wave.animate(withSpring: spring) {
            view.animator.center = CGPoint(x: 100, y: 0)
            view.animator.scale = CGPoint(x: 2, y: 2)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            completions += 1
        }

        let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
        let scale = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        var overshot = false
        var returned = false
        for _ in 0..<36 {
            AnimationController.shared.updateAnimations(dt: dt)
            if view.center.x > 100 && view.transform.a > 2 { overshot = true }
            if overshot && view.center.x < 100 && view.transform.a < 2 { returned = true }
        }

        XCTAssertTrue(overshot)
        XCTAssertTrue(returned)
        XCTAssertEqual(completions, 0)
        center.runningTime? += center.settlingTime
        scale.runningTime? += scale.settlingTime
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertEqual(view.center.x, 100)
        XCTAssertEqual(view.transform.a, 2)
        XCTAssertEqual(completions, 1)
    }
}
#endif
