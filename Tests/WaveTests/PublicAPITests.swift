//
//  PublicAPITests.swift
//  Wave
//

import SwiftUI
import Wave
import XCTest

final class PublicAPITests: XCTestCase {
    func testWaveSpringIsAvailableAlongsideSwiftUI() {
        let spring = WaveSpring(dampingRatio: 0.8, response: 0.4)
        let animator = SpringAnimator<CGFloat>(spring: spring, value: 0, target: 1)
        XCTAssertTrue(animator.spring === spring)
        animator.spring = WaveSpring.defaultAnimated
        XCTAssertTrue(animator.spring === WaveSpring.defaultAnimated)
    }
}
