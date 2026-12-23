//
//  UIMathUtilitiesTests.swift
//  Wave
//

import XCTest
import Wave

final class UIMathUtilitiesTests: XCTestCase {
    func testClippedMapInterpolatesInEitherDirection() {
        let progress: [CGFloat] = [-1, 0, 0.25, 0.5, 0.75, 1, 2]
        for (start, end): (CGFloat, CGFloat) in [(600, 100), (100, 600)] {
            for (from, to): (CGFloat, CGFloat) in [(1, 0.5), (0.5, 1), (1, 1)] {
                for t in progress {
                    let input = start + (end - start) * t
                    let expected = from + (to - from) * min(1, max(0, t))
                    XCTAssertEqual(mapRange(input, start, end, from, to, clip: true), expected)
                    XCTAssertEqual(mapRange(value: input, inMin: start, inMax: end,
                                            outMin: from, outMax: to, clip: true), expected)
                }
            }
        }
    }

    func testUnclippedMapStillExtrapolates() {
        XCTAssertEqual(mapRange(1.5, 0, 1, 1, 0.5), 0.25)
        XCTAssertEqual(mapRange(Float(-1), 0, 1, 1, 0.5), 1.5)
        XCTAssertEqual(mapRange(0.5, 0, 1, 1, 0.5, clip: true), 0.75)
    }
}
