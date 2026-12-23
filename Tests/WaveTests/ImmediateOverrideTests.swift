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
        for explicit in [true, false] {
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

            if explicit {
                Wave.animate(withSpring: .defaultAnimated, mode: .nonAnimated) {
                    set(view, target)
                } completion: { finished, retargeted in
                    XCTAssertTrue(finished, file: file, line: line)
                    XCTAssertFalse(retargeted, file: file, line: line)
                    XCTAssertEqual(read(view), target, file: file, line: line)
                    events.append("snapped")
                }
            } else {
                set(view, target)
            }

            XCTAssertEqual(events, explicit ? ["interrupted", "snapped"] : ["interrupted"], file: file, line: line)
            XCTAssertEqual(read(view), target, file: file, line: line)
            XCTAssertTrue(view.animators.isEmpty, file: file, line: line)
            XCTAssertTrue(view.layer.animators.isEmpty, file: file, line: line)
            AnimationController.shared.updateAnimations(dt: dt)
            XCTAssertEqual(read(view), target, file: file, line: line)
        }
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
        view.animator.bounds.origin = .zero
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
        let startTime = spring.startTime

        Wave.animate(withSpring: .defaultAnimated) { view.animator.center = target }

        XCTAssertEqual(spring.velocity, velocity)
        XCTAssertEqual(spring.startTime, startTime)
        XCTAssertEqual(completions, 0)
        view.animator.center = .zero
    }
}
#endif
