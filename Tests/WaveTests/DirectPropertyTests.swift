//
//  DirectPropertyTests.swift
//  Wave
//

import QuartzCore
import XCTest
@testable import Wave

#if os(iOS)
import UIKit
#endif

final class DirectPropertyTests: XCTestCase {
    private final class ObservedLayer: CALayer {
        var reads = 0
        override var cornerRadius: CGFloat {
            get {
                reads += 1
                return super.cornerRadius
            }
            set { super.cornerRadius = newValue }
        }
    }

    func testImplicitLayerWritesDoNotRepeatThePropertyLookup() {
        func reads(explicit: Bool) -> Int {
            let layer = ObservedLayer()
            let animator = layer.animator
            layer.reads = 0
            if explicit {
                Wave.animate(withSpring: .defaultNonAnimated) { animator.cornerRadius = 8 }
            } else {
                animator.cornerRadius = 8
            }
            let count = layer.reads
            XCTAssertEqual(layer.cornerRadius, 8)
            return count
        }
        XCTAssertEqual(reads(explicit: false), reads(explicit: true))
    }

    func testDirectLayerInterruptionFinishesBeforeCallbackCanWriteAgain() {
        let layer = CALayer()
        var observed: [CGFloat] = []
        Wave.animate(withSpring: .defaultAnimated) {
            layer.animator.cornerRadius = 10
        } completion: { finished, retargeted in
            XCTAssertFalse(finished)
            XCTAssertTrue(retargeted)
            XCTAssertNil(AnimationController.shared.currentAnimationParameters)
            observed.append(layer.cornerRadius)
            layer.animator.cornerRadius = 30
        }
        layer.animator.cornerRadius = 20
        XCTAssertEqual(observed, [20])
        XCTAssertEqual(layer.cornerRadius, 30)
        XCTAssertTrue(layer.animators.isEmpty)
    }

    #if os(iOS)
    private final class ObservedView: UIView {
        var reads = 0
        override var center: CGPoint {
            get {
                reads += 1
                return super.center
            }
            set { super.center = newValue }
        }
    }

    func testImplicitViewWritesDoNotRepeatThePropertyLookup() {
        func reads(explicit: Bool) -> Int {
            let view = ObservedView()
            let animator = view.animator
            view.reads = 0
            let point = CGPoint(x: 2, y: 8)
            if explicit {
                Wave.animate(withSpring: .defaultNonAnimated) { animator.center = point }
            } else {
                animator.center = point
            }
            let count = view.reads
            XCTAssertEqual(view.center, point)
            return count
        }
        XCTAssertEqual(reads(explicit: false), reads(explicit: true))
    }
    #endif
}
