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
        let provider = CADisplayLinkProvider { _ in }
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
        let provider = CADisplayLinkProvider { _ in calls += 1 }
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
        provider = CADisplayLinkProvider { dt in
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
#endif
