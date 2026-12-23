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

        view.animator.center = CGPoint(x: 20, y: 0)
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
}
#endif
