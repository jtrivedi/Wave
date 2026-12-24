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
        var writes: [(cached: Bool, disabled: Bool)] = []
        override var cornerRadius: CGFloat {
            get {
                reads += 1
                return super.cornerRadius
            }
            set {
                writes.append((animators[.cornerRadius] != nil, CATransaction.disableActions()))
                super.cornerRadius = newValue
            }
        }
    }

    func testImmediateLayerColorsKeepTheirOwnRGBWhenCleared() throws {
        let layer = CALayer()
        layer.animator.backgroundColor = WaveColor.red.cgColor
        layer.animator.borderColor = WaveColor.green.cgColor
        layer.animator.shadowColor = WaveColor.blue.cgColor
        Wave.animate(withSpring: .defaultNonAnimated) {
            layer.animator.backgroundColor = WaveColor.clear.cgColor
            layer.animator.borderColor = WaveColor.clear.cgColor
            layer.animator.shadowColor = WaveColor.clear.cgColor
        }
        for (result, source) in [(layer.backgroundColor, WaveColor.red),
                                 (layer.borderColor, WaveColor.green),
                                 (layer.shadowColor, WaveColor.blue)] {
            let actual = WaveColor(_cgColor: try XCTUnwrap(result))
            XCTAssertEqual(actual.rgbaComponents, source.withAlphaComponent(0).rgbaComponents)
        }
        XCTAssertTrue(layer.animators.isEmpty)
    }

    #if os(macOS)
    func testGrayscaleColorCanBeInterpolatedOnMac() {
        let color = WaveColor(white: 0.5, alpha: 0.25)
        let result = WaveColor.interpolate(from: color, to: .white, with: 0.5).rgbaComponents
        XCTAssertEqual(result.a, 0.625, accuracy: 0.001)
        XCTAssertEqual(result.r, result.g, accuracy: 0.001)
        XCTAssertEqual(result.g, result.b, accuracy: 0.001)
        XCTAssertGreaterThan(result.r, 0.5)
        XCTAssertLessThan(result.r, 1)
    }
    #endif

    func testImmediateLayerWritesNeedNoTemporaryAnimator() {
        let layer = ObservedLayer()
        layer.animator.cornerRadius = 3
        var count = 0
        Wave.animate(withSpring: .defaultNonAnimated) {
            layer.animator.cornerRadius = 10
            layer.animator.borderWidth = 2
            layer.animator.shadowOffset = CGSize(width: -3, height: 5)
            XCTAssertEqual(count, 0)
        } completion: { ok, changed in
            XCTAssertTrue(ok)
            XCTAssertFalse(changed)
            XCTAssertEqual(layer.cornerRadius, 10)
            XCTAssertEqual(layer.borderWidth, 2)
            XCTAssertEqual(layer.shadowOffset, CGSize(width: -3, height: 5))
            count += 1
        }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(layer.writes.map { $0.cached }, [false, false])
        XCTAssertTrue(layer.writes.allSatisfy { $0.disabled })
        XCTAssertTrue(layer.animators.isEmpty)
    }

    func testImmediateLayerWritesStillClampValues() {
        let layer = CALayer()
        layer.animator.opacity = -2
        layer.animator.shadowOpacity = 2
        layer.animator.shadowRadius = -3
        XCTAssertEqual(layer.opacity, 0)
        XCTAssertEqual(layer.shadowOpacity, 1)
        XCTAssertEqual(layer.shadowRadius, 0)
        XCTAssertTrue(layer.animators.isEmpty)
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

    func testOnlyExplicitLayerInterruptionLetsTheCallbackWriteAgain() {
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
        XCTAssertTrue(observed.isEmpty)
        XCTAssertEqual(layer.cornerRadius, 20)
        XCTAssertEqual(layer.animator.cornerRadius, 10)
        AnimationController.shared.updateAnimations(dt: 1.0 / 60)
        XCTAssertLessThan(layer.cornerRadius, 10)
        XCTAssertTrue(observed.isEmpty)
        Wave.animate(withSpring: .defaultNonAnimated) { layer.animator.cornerRadius = 20 }
        XCTAssertEqual(observed, [20])
        XCTAssertEqual(layer.cornerRadius, 30)
        XCTAssertTrue(layer.animators.isEmpty)
    }

    #if os(iOS)
    private final class ObservedView: UIView {
        var reads = 0
        var writes: [(cached: Bool, disabled: Bool)] = []
        override var center: CGPoint {
            get {
                reads += 1
                return super.center
            }
            set {
                writes.append((animators[.frameCenter] != nil, CATransaction.disableActions()))
                super.center = newValue
            }
        }
    }

    func testImmediateCenterWritesNeedNoTemporaryAnimator() {
        let view = ObservedView()
        view.animator.center = CGPoint(x: 10, y: 20)
        var finished = 0
        Wave.animate(withSpring: .defaultAnimated, mode: .nonAnimated) {
            view.animator.center = CGPoint(x: 30, y: 40)
            XCTAssertEqual(finished, 0)
        } completion: { ok, retargeted in
            XCTAssertTrue(ok)
            XCTAssertFalse(retargeted)
            XCTAssertEqual(view.center, CGPoint(x: 30, y: 40))
            finished += 1
        }
        XCTAssertEqual(finished, 1)
        XCTAssertEqual(view.writes.map { $0.cached }, [false, false])
        XCTAssertTrue(view.writes.allSatisfy { $0.disabled })
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testImmediateViewGeometryPreservesTransformComponents() {
        let view = UIView()
        view.animator.bounds = CGRect(x: 1, y: 2, width: 50, height: 40)
        // The x axis has length 5. The y axis projects 1 along x and 2 perpendicular to it.
        view.transform = CGAffineTransform(a: 3, b: 4, c: -1, d: 2, tx: 8, ty: 9)
        view.animator.scale = CGPoint(x: -1, y: 1.5)
        // Clamping x collapses the whole axis. The y axis keeps its direction at 3/4 size.
        let scaled = view.transform
        XCTAssertEqual(scaled.a, 0)
        XCTAssertEqual(scaled.b, 0)
        XCTAssertEqual(scaled.c, -0.75, accuracy: 1e-10)
        XCTAssertEqual(scaled.d, 1.5, accuracy: 1e-10)
        XCTAssertEqual(scaled.tx, 8)
        XCTAssertEqual(scaled.ty, 9)
        view.animator.translation = CGPoint(x: -19, y: 12)
        XCTAssertEqual(view.transform, CGAffineTransform(a: 0, b: 0, c: scaled.c, d: scaled.d, tx: -19, ty: 12))
        XCTAssertEqual(view.bounds, CGRect(x: 1, y: 2, width: 50, height: 40))
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testImmediateViewColorUsesTheSameResolvedComponentsAsASpring() {
        let view = UIView()
        let dynamic = UIColor { $0.userInterfaceStyle == .dark ? .blue : .red }
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            view.animator.backgroundColor = dynamic
        }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(view.backgroundColor?.resolvedColor(with: dark).rgbaComponents, UIColor.red.rgbaComponents)
        view.animator.backgroundColor = .clear
        XCTAssertEqual(view.backgroundColor?.rgbaComponents, UIColor.red.withAlphaComponent(0).rgbaComponents)
        XCTAssertTrue(view.animators.isEmpty)
    }

    func testStaticBackgroundReplacesDynamicColorWithMatchingLightAppearance() {
        let dynamic = UIColor { $0.userInterfaceStyle == .dark ? .blue : .red }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        for inBlock in [false, true] {
            let view = UIView()
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                view.backgroundColor = dynamic
                XCTAssertEqual(view.backgroundColor?.resolvedColor(with: dark), .blue)
                if inBlock {
                    var completed = false
                    Wave.animate(withSpring: .defaultAnimated) {
                        view.animator.backgroundColor = .red
                    } completion: { finished, _ in completed = finished }
                    XCTAssertTrue(completed)
                } else {
                    view.animator.backgroundColor = .red
                }
            }
            XCTAssertEqual(view.backgroundColor?.resolvedColor(with: dark).rgbaComponents, UIColor.red.rgbaComponents)
            XCTAssertTrue(view.animators.isEmpty)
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
