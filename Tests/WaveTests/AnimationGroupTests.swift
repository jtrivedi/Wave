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
        XCTAssertTrue(view.animators.isEmpty)
    }
}
#endif
