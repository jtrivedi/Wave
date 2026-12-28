//
//  PublicAPITests.swift
//  Wave
//

import SwiftUI
import Wave
import XCTest

final class PublicAPITests: XCTestCase {
    func testQualifiedSpringIsTheSameTypeAsWaveSpring() {
        let spring = Wave.Spring(dampingRatio: 0.68, response: 0.8)
        let named: WaveSpring = spring
        let qualified: Wave.Spring = named
        XCTAssertTrue(SpringAnimator<CGFloat>(spring: qualified).spring === spring)
        XCTAssertTrue(Wave.Spring.defaultAnimated === WaveSpring.defaultAnimated)
    }

    func testWaveSpringIsAvailableAlongsideSwiftUI() {
        let spring = WaveSpring(dampingRatio: 0.8, response: 0.4)
        let animator = SpringAnimator<CGFloat>(spring: spring, value: 0, target: 1)
        XCTAssertTrue(animator.spring === spring)
        animator.spring = WaveSpring.defaultAnimated
        XCTAssertTrue(animator.spring === WaveSpring.defaultAnimated)
    }
}
