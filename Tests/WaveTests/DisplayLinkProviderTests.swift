//
//  DisplayLinkProviderTests.swift
//  Wave
//

import XCTest
@testable import Wave

#if os(iOS)
import UIKit

final class DisplayLinkProviderTests: XCTestCase {
    func testStartingTwiceKeepsOneLinkAndStoppingTwiceIsSafe() throws {
        let provider = CADisplayLinkProvider { _, _, _ in }
        defer { provider.stop() }
        XCTAssertFalse(provider.isRunning)
        provider.start()
        let first = try XCTUnwrap(provider.displayLinkProvider)
        defer { first.invalidate() }
        provider.start()
        XCTAssertTrue(provider.displayLinkProvider === first)
        XCTAssertTrue(provider.isRunning)

        provider.stop()
        provider.stop()
        XCTAssertNil(provider.displayLinkProvider)
        XCTAssertFalse(provider.isRunning)

        provider.start()
        XCTAssertTrue(provider.isRunning)
        XCTAssertFalse(provider.displayLinkProvider === first)
    }

    func testStaleCallbackCannotAdvanceAReplacementLink() throws {
        var calls = 0
        let provider = CADisplayLinkProvider { _, _, _ in calls += 1 }
        defer { provider.stop() }
        provider.start()
        let first = try XCTUnwrap(provider.displayLinkProvider)
        provider.stop()
        provider.displayLinkFired(first)
        XCTAssertEqual(calls, 0)

        provider.start()
        let replacement = try XCTUnwrap(provider.displayLinkProvider)
        provider.displayLinkFired(first)
        XCTAssertEqual(calls, 0)
        provider.displayLinkFired(replacement)
        XCTAssertEqual(calls, 1)
    }

    func testRealLinkCanStopFromItsCallback() {
        let delivered = expectation(description: "A single display refresh")
        delivered.assertForOverFulfill = true
        var provider: CADisplayLinkProvider!
        provider = CADisplayLinkProvider { dt, target, _ in
            XCTAssertTrue(target.isFinite)
            XCTAssertGreaterThan(dt, 0)
            provider.stop()
            delivered.fulfill()
        }
        defer {
            provider.stop()
            provider = nil
        }
        provider.start()
        wait(for: [delivered], timeout: 2)
        XCTAssertFalse(provider.isRunning)
    }
}
#elseif os(macOS)
import CoreGraphics
import CoreVideo

final class DisplayLinkProviderTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        var displays: UInt32 = 0
        try XCTSkipUnless(CGGetActiveDisplayList(0, nil, &displays) == .success && displays > 0,
                          "Core Video needs an active display")
    }

    func testStartKeepsOneActiveCoreVideoLink() throws {
        let provider = CVDisplayLinkProvider { _, _, _ in }
        defer { provider.stop() }
        provider.start()
        let first = try XCTUnwrap(provider.displayLinkProvider)
        defer {
            if CVDisplayLinkIsRunning(first) { CVDisplayLinkStop(first) }
        }
        XCTAssertTrue(provider.isRunning)
        provider.start()
        XCTAssertTrue(first === provider.displayLinkProvider)
        provider.stop()
        provider.stop()
        XCTAssertFalse(provider.isRunning)
        XCTAssertFalse(CVDisplayLinkIsRunning(first))

        provider.start()
        XCTAssertTrue(provider.isRunning)
        XCTAssertFalse(first === provider.displayLinkProvider)
    }

    func testCoreVideoCallbackCanStartAnotherBlockAndRestart() {
        let finished = expectation(description: "First and second runs")
        finished.expectedFulfillmentCount = 2
        let animator = SpringAnimator<CGFloat>(spring: .defaultAnimated, value: 0, target: 1)
        var callbacks: [CGFloat] = []
        animator.completion = { [unowned animator] event in
            guard case .finished(let value) = event else { return }
            XCTAssertTrue(Thread.isMainThread)
            Wave.animate(withSpring: .defaultNonAnimated) {} completion: { ok, retargeted in
                XCTAssertTrue(ok)
                XCTAssertFalse(retargeted)
                callbacks.append(value)
                finished.fulfill()
            }
            if value == 1 {
                animator.target = 2
                animator.start()
                animator.runningTime? += animator.settlingTime
            }
        }
        animator.start()
        animator.runningTime? += animator.settlingTime
        wait(for: [finished], timeout: 2)
        XCTAssertEqual(callbacks, [1, 2])
        XCTAssertEqual(animator.state, .inactive)
        XCTAssertFalse(AnimationController.shared.displayLinkProvider.isRunning)
    }

    func testCoreVideoDeliversFramesOnTheMainThread() {
        let delivered = expectation(description: "Core Video frame")
        delivered.assertForOverFulfill = false
        let provider = CVDisplayLinkProvider { dt, target, capturedAt in
            XCTAssertNotNil(capturedAt)
            XCTAssertTrue(target.isFinite)
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertTrue(dt.isFinite)
            XCTAssertGreaterThan(dt, 0)
            delivered.fulfill()
        }
        defer { provider.stop() }
        provider.start()
        wait(for: [delivered], timeout: 2)
    }
}
#endif
