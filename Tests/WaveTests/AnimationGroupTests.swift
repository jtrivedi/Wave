//
//  AnimationGroupTests.swift
//  Wave
//

#if os(iOS)
import UIKit
import XCTest
@testable import Wave

final class AnimationGroupTests: XCTestCase {
    func testCompletionThatWritesAnotherPropertyRunsOnce() {
        let view = UIView()
        var completions = 0
        Wave.animate(withSpring: .defaultNonAnimated) {
            view.animator.center = CGPoint(x: 10, y: 20)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            completions += 1
            if completions == 1 {
                view.animator.scale = CGPoint(x: 1.5, y: 1.5)
            }
        }

        XCTAssertEqual(completions, 1)
        XCTAssertEqual(view.transform.a, 1.5)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testRetargetCallbackThatWritesTheSamePropertyRunsOnce() {
        let view = UIView()
        var retargets = 0
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 10, y: 0)
        } completion: { finished, retargeted in
            XCTAssertFalse(finished)
            XCTAssertTrue(retargeted)
            retargets += 1
            if retargets == 1 {
                view.animator.center = CGPoint(x: 30, y: 0)
            }
        }

        Wave.animate(withSpring: .defaultNonAnimated) {
            view.animator.center = CGPoint(x: 20, y: 0)
        }
        XCTAssertEqual(retargets, 1)
        XCTAssertEqual(view.center.x, 30)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testImmediateCompletionSeesTheEntireBlock() {
        let view = UIView()
        var events: [String] = []
        Wave.animate(withSpring: .defaultNonAnimated) {
            view.animator.center = CGPoint(x: 10, y: 20)
            view.animator.scale = CGPoint(x: 0.4, y: 0.4)
            events.append("writes finished")
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            XCTAssertNil(AnimationController.shared.currentAnimationParameters)
            XCTAssertEqual(view.transform.a, 0.4)
            events.append("completed")
        }
        XCTAssertEqual(events, ["writes finished", "completed"])
    }

    func testNestedCompletionWritesOutsideBothBlocks() {
        let view = UIView()
        var count = 0
        Wave.animate(withSpring: .defaultAnimated) {
            Wave.animate(withSpring: .defaultNonAnimated) {
                view.animator.center = CGPoint(x: 10, y: 0)
            } completion: { _, _ in
                count += 1
                XCTAssertNil(AnimationController.shared.currentAnimationParameters)
                view.animator.scale = CGPoint(x: 2, y: 2)
            }
            XCTAssertEqual(AnimationController.shared.currentAnimationParameters?.mode, .animated)
        }

        XCTAssertEqual(count, 1)
        XCTAssertEqual(view.transform.a, 2)
        XCTAssertTrue(view.animators.isEmpty)
    }

    private func finish<T>(_ animator: SpringAnimator<T>) {
        animator.runningTime? += animator.settlingTime
        animator.updateAnimation(dt: 1.0 / 60.0)
    }

    func testGroupWaitsForViewAndLayerInEitherOrder() throws {
        for centerFirst in [true, false] {
            let view = UIView()
            var completions = 0
            Wave.animate(withSpring: .defaultAnimated) {
                view.animator.center = CGPoint(x: 40, y: 10)
                view.layer.animator.cornerRadius = 12
            } completion: { finished, retargeted in
                XCTAssertTrue(finished)
                XCTAssertFalse(retargeted)
                XCTAssertEqual(view.center.x, 40)
                XCTAssertEqual(view.layer.cornerRadius, 12)
                XCTAssertTrue(view.animators.isEmpty)
                XCTAssertTrue(view.layer.animators.isEmpty)
                completions += 1
            }

            let center = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
            let corner = try XCTUnwrap(view.layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>)
            if centerFirst { finish(center) } else { finish(corner) }
            XCTAssertEqual(completions, 0)
            if centerFirst { finish(corner) } else { finish(center) }
            XCTAssertEqual(completions, 1)
        }
    }

    func testRepeatedWritesWithinOneGroupFinishAtTheLastTarget() throws {
        let view = UIView()
        var completions = 0
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 10, y: 0)
            view.animator.center = CGPoint(x: 20, y: 0)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            XCTAssertEqual(view.center.x, 20)
            completions += 1
        }

        XCTAssertEqual(completions, 0)
        finish(try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>))
        XCTAssertEqual(completions, 1)
    }

    func testRetargetingOneMemberCancelsOnlyItsOldGroup() throws {
        let first = UIView()
        let second = UIView()
        var events: [String] = []
        Wave.animate(withSpring: .defaultAnimated) {
            first.animator.center = CGPoint(x: 10, y: 0)
            second.animator.center = CGPoint(x: 20, y: 0)
        } completion: { finished, retargeted in
            XCTAssertFalse(finished)
            XCTAssertTrue(retargeted)
            events.append("interrupted")
        }

        Wave.animate(withSpring: .defaultAnimated) {
            first.animator.center = CGPoint(x: 30, y: 0)
        } completion: { finished, retargeted in
            XCTAssertTrue(finished)
            XCTAssertFalse(retargeted)
            events.append("replacement")
        }

        XCTAssertEqual(events, ["interrupted"])
        finish(try XCTUnwrap(second.animators[.frameCenter] as? SpringAnimator<CGPoint>))
        XCTAssertEqual(events, ["interrupted"])
        finish(try XCTUnwrap(first.animators[.frameCenter] as? SpringAnimator<CGPoint>))
        XCTAssertEqual(events, ["interrupted", "replacement"])
    }

    func testSuccessiveRetargetsReuseBindingsWithFreshVelocityAndCompletion() throws {
        let view = UIView()
        var interrupted: [Int] = []
        var finished: [Int] = []
        var center: SpringAnimator<CGPoint>?
        var radius: SpringAnimator<CGFloat>?
        for index in 1...20 {
            let velocity = CGPoint(x: index, y: -index)
            let spring = index.isMultiple(of: 2) ? Spring.defaultAnimated : .defaultInteractive
            Wave.animate(withSpring: spring, gestureVelocity: velocity) {
                view.animator.center = CGPoint(x: index, y: index)
                view.layer.animator.cornerRadius = CGFloat(index)
            } completion: { success, retargeted in
                if success { finished.append(index) }
                if retargeted { interrupted.append(index) }
            }
            let position = try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>)
            let corner = try XCTUnwrap(view.layer.animators[.cornerRadius] as? SpringAnimator<CGFloat>)
            if index == 1 {
                center = position
                radius = corner
            }
            XCTAssertTrue(center === position)
            XCTAssertTrue(radius === corner)
            XCTAssertEqual(position.velocity, velocity)
            XCTAssertTrue(position.spring === spring)
            XCTAssertTrue(corner.spring === spring)
            AnimationController.shared.updateAnimations(dt: 1.0 / 60)
        }
        XCTAssertEqual(interrupted, Array(1..<20))
        XCTAssertTrue(finished.isEmpty)
        finish(try XCTUnwrap(radius))
        finish(try XCTUnwrap(center))
        XCTAssertEqual(finished, [20])
        XCTAssertEqual(view.center, CGPoint(x: 20, y: 20))
        XCTAssertEqual(view.layer.cornerRadius, 20)
        XCTAssertTrue(view.animators.isEmpty)
        XCTAssertTrue(view.layer.animators.isEmpty)
    }

    func testEmptyAndUnchangedGroupsFinishAndReleaseTheirHandlers() {
        let view = UIView()
        for empty in [true, false] {
            var completions = 0
            var token: NSObject? = NSObject()
            weak var captured = token

            Wave.animate(withSpring: .defaultAnimated) {
                if !empty { view.animator.center = view.center }
            } completion: { [token] finished, retargeted in
                XCTAssertNotNil(token)
                XCTAssertTrue(finished)
                XCTAssertFalse(retargeted)
                XCTAssertNil(AnimationController.shared.currentAnimationParameters)
                completions += 1
            }

            token = nil
            XCTAssertNil(captured)
            XCTAssertEqual(completions, 1)
            XCTAssertTrue(view.animators.isEmpty)
        }
    }

    func testNestedEmptyGroupDoesNotFinishAnUnrelatedAnimation() throws {
        let view = UIView()
        var events: [String] = []

        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.center = CGPoint(x: 40, y: 20)
            Wave.animate(withSpring: .defaultAnimated) {} completion: { _, _ in
                events.append("empty")
            }
            XCTAssertTrue(events.isEmpty)
        } completion: { _, _ in
            events.append("animated")
        }

        XCTAssertEqual(events, ["empty"])
        finish(try XCTUnwrap(view.animators[.frameCenter] as? SpringAnimator<CGPoint>))
        XCTAssertEqual(events, ["empty", "animated"])
    }

    func testExplicitFrameAndBoundsInterruptionsSeeCompleteGeometry() {
        for isFrame in [true, false] {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
            let animated = CGRect(x: 20, y: 40, width: 60, height: 80)
            let replacement = CGRect(x: 5, y: 15, width: 20, height: 30)
            let fromCallback = CGRect(x: 8, y: 16, width: 24, height: 32)
            var observations: [CGRect] = []

            func write(_ rect: CGRect) {
                if isFrame { view.animator.frame = rect } else { view.animator.bounds = rect }
            }

            Wave.animate(withSpring: .defaultAnimated) {
                write(animated)
            } completion: { finished, retargeted in
                XCTAssertFalse(finished)
                XCTAssertTrue(retargeted)
                XCTAssertNil(AnimationController.shared.currentAnimationParameters)
                observations.append(isFrame ? view.frame : view.bounds)
                write(fromCallback)
            }

            write(replacement)
            XCTAssertEqual(isFrame ? view.frame : view.bounds, replacement)
            XCTAssertTrue(observations.isEmpty)
            AnimationController.shared.updateAnimations(dt: 1.0 / 60)
            XCTAssertNotEqual(isFrame ? view.frame : view.bounds, replacement)
            XCTAssertTrue(observations.isEmpty)

            Wave.animate(withSpring: .defaultNonAnimated) { write(replacement) }
            XCTAssertEqual(observations, [replacement])
            XCTAssertEqual(isFrame ? view.frame : view.bounds, fromCallback)
            XCTAssertTrue(view.animators.isEmpty)
        }
    }
}
#endif
