//
//  ImplicitActionTests.swift
//  Wave
//

import QuartzCore
import XCTest
@testable import Wave

final class ImplicitActionTests: XCTestCase {
    private final class Probe: NSObject, CAAction {
        var calls = 0

        func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {
            calls += 1
        }
    }

    private func checkActions(_ body: (CALayer) -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(false)
        CATransaction.setAnimationDuration(3)
        defer { CATransaction.commit() }

        // An actual CAAction catches a missed scope even when model values look correct.
        let layer = CALayer()
        let probe = Probe()
        layer.actions = ["cornerRadius": probe]
        layer.cornerRadius = 1
        XCTAssertEqual(probe.calls, 1)

        body(layer)

        XCTAssertEqual(probe.calls, 1)
        XCTAssertFalse(CATransaction.disableActions())
        XCTAssertEqual(CATransaction.animationDuration(), 3)
        layer.cornerRadius = 99
        XCTAssertEqual(probe.calls, 2)
    }

    func testOutOfBlockLayerWritePreservesMotionAndSuppressesActions() {
        checkActions { layer in
            var finishes = 0
            Wave.animate(withSpring: .defaultInteractive) {
                layer.animator.cornerRadius = 10
            } completion: { finished, retargeted in
                XCTAssertTrue(finished)
                XCTAssertFalse(retargeted)
                finishes += 1
            }
            layer.animator.cornerRadius = 20
            XCTAssertEqual(layer.cornerRadius, 20)
            XCTAssertEqual(layer.animator.cornerRadius, 10)
            XCTAssertEqual(finishes, 0)
            for _ in 0..<30 { AnimationController.shared.updateAnimations(dt: 1.0 / 60) }
            XCTAssertEqual(finishes, 1)
            XCTAssertEqual(layer.cornerRadius, 10)
        }
    }

    func testRepeatedBlocksRespectTheCallersTransaction() {
        for disabled in [false, true] {
            CATransaction.begin()
            let timing = CAMediaTimingFunction(name: .easeIn)
            var source = ""
            CATransaction.setAnimationTimingFunction(timing)
            CATransaction.setAnimationDuration(3)
            CATransaction.setDisableActions(disabled)
            CATransaction.setCompletionBlock { source = "caller" }
            let layer = CALayer()
            for index in 1...20 {
                Wave.animate(withSpring: .defaultNonAnimated) {
                    XCTAssertTrue(CATransaction.disableActions())
                    layer.animator.cornerRadius = CGFloat(index)
                    CATransaction.setAnimationTimingFunction(nil)
                    CATransaction.setAnimationDuration(10)
                    CATransaction.setCompletionBlock { source = "animation" }
                    CATransaction.setDisableActions(false)
                } completion: { _, _ in
                    XCTAssertTrue(CATransaction.disableActions())
                    CATransaction.setCompletionBlock { source = "completion" }
                }
                XCTAssertEqual(layer.cornerRadius, CGFloat(index))
                XCTAssertEqual(CATransaction.disableActions(), disabled)
                XCTAssertEqual(CATransaction.animationDuration(), 3)
                XCTAssertEqual(CATransaction.animationTimingFunction(), timing)
                source = ""
                CATransaction.completionBlock()?()
                XCTAssertEqual(source, "caller")
            }
            CATransaction.setCompletionBlock(nil)
            CATransaction.commit()
        }
    }

    func testAnimationClosureAndImmediateCompletionSuppressImplicitActions() {
        checkActions { layer in
            var calls = 0
            Wave.animate(withSpring: .defaultNonAnimated) {
                layer.cornerRadius = 2
                layer.animator.cornerRadius = 3
                CATransaction.setAnimationDuration(4)
            } completion: { finished, _ in
                calls += 1
                XCTAssertTrue(finished)
                XCTAssertEqual(layer.cornerRadius, 3)
                XCTAssertNotEqual(CATransaction.animationDuration(), 4)
                layer.cornerRadius = 4
                CATransaction.setAnimationDuration(5)
            }
            XCTAssertEqual(calls, 1)
        }
    }

    func testEmptyAndInterruptedCompletionsEachGetTheirOwnScope() {
        checkActions { layer in
            var events: [String] = []
            Wave.animate(withSpring: .defaultAnimated) {
                layer.animator.cornerRadius = 10
            } completion: { _, interrupted in
                XCTAssertTrue(interrupted)
                layer.cornerRadius = 4
                CATransaction.setDisableActions(false)
                CATransaction.setAnimationDuration(8)
                events.append("interrupted")
            }

            Wave.animate(withSpring: .defaultNonAnimated) {
                layer.animator.cornerRadius = 3
                Wave.animate(withSpring: .defaultAnimated) {} completion: { finished, _ in
                    XCTAssertTrue(finished)
                    XCTAssertNotEqual(CATransaction.animationDuration(), 8)
                    layer.cornerRadius = 5
                    events.append("empty")
                }
                XCTAssertTrue(events.isEmpty)
            }
            XCTAssertEqual(events, ["interrupted", "empty"])
            XCTAssertEqual(layer.cornerRadius, 5)
        }
    }

    func testStandaloneRetargetAndStopCallbacksSuppressImplicitActions() {
        checkActions { layer in
            let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
            var events: [String] = []
            animator.valueChanged = { _ in
                layer.cornerRadius += 1
                events.append("value")
            }
            animator.completion = { event in
                switch event {
                case .retargeted: events.append("retarget")
                case .finished: events.append("finish")
                }
                layer.cornerRadius += 1
                CATransaction.setAnimationDuration(8)
            }
            animator.start()
            animator.target = 2
            animator.stop(immediately: false)
            animator.stop()
            animator.stop()
            XCTAssertEqual(events, ["value", "retarget", "retarget", "finish"])
            AnimationController.shared.updateAnimations(dt: 1.0 / 60)
        }
    }

    func testFinalPublishCannotEnableImplicitActionsInCompletion() {
        checkActions { layer in
            let animator = SpringAnimator<CGFloat>(spring: .defaultNonAnimated, value: 0, target: 1)
            animator.valueChanged = { _ in
                layer.cornerRadius = 2
                CATransaction.setDisableActions(false)
            }
            animator.completion = { _ in
                layer.cornerRadius = 3
            }
            animator.start()
            XCTAssertEqual(layer.cornerRadius, 3)
        }
    }

    func testPropertyFramesAndNaturalCompletionSuppressImplicitActions() {
        checkActions { layer in
            var completions = 0
            Wave.animate(withSpring: .defaultInteractive) {
                layer.animator.cornerRadius = 10
            } completion: { finished, _ in
                XCTAssertTrue(finished)
                layer.cornerRadius = 12
                completions += 1
            }
            for _ in 0..<40 { AnimationController.shared.updateAnimations(dt: 1.0 / 60) }
            XCTAssertEqual(completions, 1)
            XCTAssertEqual(layer.cornerRadius, 12)
        }
    }
}
