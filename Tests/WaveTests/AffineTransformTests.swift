//
//  AffineTransformTests.swift
//  Wave
//

#if os(iOS)
import UIKit
import XCTest
@testable import Wave

final class AffineTransformTests: XCTestCase {
    private let dt = 1.0 / 60
    private let scale = CGPoint(x: 1.5, y: 0.4)
    private let offset = CGPoint(x: 30, y: -12)
    private let angle = CGFloat.pi * 0.75

    // Compare the mapped origin and unit axes, including the off-diagonal terms.
    private func check(_ view: UIView, scale: CGPoint, angle: CGFloat, offset: CGPoint,
                       file: StaticString = #filePath, line: UInt = #line) {
        let expected = CGAffineTransform(translationX: offset.x, y: offset.y)
            .rotated(by: angle).scaledBy(x: scale.x, y: scale.y)
        let actual = view.transform
        for point in [CGPoint.zero, CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)] {
            XCTAssertEqual(point.applying(actual).x, point.applying(expected).x, accuracy: 1e-10, file: file, line: line)
            XCTAssertEqual(point.applying(actual).y, point.applying(expected).y, accuracy: 1e-10, file: file, line: line)
        }
    }

    func testTransformOrderIsIndependentOfAssignmentOrder() {
        let view = UIView()
        view.animator.rotation = .pi / 2
        view.animator.translation = offset
        view.animator.scale = scale
        check(view, scale: scale, angle: .pi / 2, offset: offset)

        view.transform = .identity
        view.animator.scale = scale
        view.animator.translation = offset
        view.animator.rotation = .pi / 2
        check(view, scale: scale, angle: .pi / 2, offset: offset)
    }

    func testExternalRotationWithCollapsedXAxis() {
        let view = UIView()
        view.animator.rotation = 4 * .pi
        view.transform = CGAffineTransform(rotationAngle: -angle).scaledBy(x: 0, y: 3)
        XCTAssertEqual(view.animator.rotation, -angle, accuracy: 1e-10)
        view.animator.scale = scale
        check(view, scale: scale, angle: -angle, offset: .zero)
    }

    func testReassigningExternalRotationAndScaleFinishesImmediately() {
        // atan2 and hypot can each round-trip a component one ULP away.
        for radians: CGFloat in [.pi / 4, 0.3] {
            let view = UIView()
            view.transform = CGAffineTransform(rotationAngle: radians)
            var finished = false
            Wave.animate(withSpring: .defaultAnimated) {
                view.animator.rotation = radians
                view.animator.scale = CGPoint(x: 1, y: 1)
            } completion: { success, _ in finished = success }
            XCTAssertTrue(finished)
            XCTAssertTrue(view.animators.isEmpty)
        }
    }

    func testOnlyDecomposedValuesTolerateRounding() {
        let view = UIView()
        view.transform = CGAffineTransform(rotationAngle: .pi / 4)
        view.animator.scale = scale
        Wave.animate(withSpring: .defaultAnimated) { view.animator.rotation = .pi / 4 }
        XCTAssertTrue(view.animators.isEmpty)

        // Explicit Wave values are exact, even when the difference is one ULP.
        view.animator.scale.x = scale.x.nextUp
        XCTAssertEqual(view.animator.scale.x, scale.x.nextUp)
    }

    func testRotationRoundingDoesNotSuppressAnActiveOverride() {
        let view = UIView()
        view.transform = CGAffineTransform(rotationAngle: .pi / 4)
        Wave.animate(withSpring: .defaultAnimated) { view.animator.rotation = .pi }
        XCTAssertNotNil(view.animators[.rotation])
        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.rotation = .pi / 4 }
        XCTAssertNil(view.animators[.rotation])
        XCTAssertEqual(view.animator.rotation, .pi / 4)
    }

    func testAbsoluteRotationAndScalePreserveSkew() {
        let view = UIView()
        // Local axes (2, 0) and (1.5, 3), rotated a quarter turn.
        view.transform = CGAffineTransform(a: 0, b: 2, c: -3, d: 1.5, tx: 8, ty: 9)
        XCTAssertEqual(view.animator.rotation, .pi / 2, accuracy: 1e-10)
        XCTAssertEqual(view.animator.scale, CGPoint(x: 2, y: 3))
        view.animator.rotation = 0
        XCTAssertEqual(view.transform, CGAffineTransform(a: 2, b: 0, c: 1.5, d: 3, tx: 8, ty: 9))
        view.animator.scale = .zero
        view.animator.scale = CGPoint(x: 3, y: 4)
        XCTAssertEqual(view.transform, CGAffineTransform(a: 3, b: 0, c: 2, d: 4, tx: 8, ty: 9))
    }

    func testRotationPreservesMirroredAxes() {
        for mirror in [CGPoint(x: -2, y: 3), CGPoint(x: 2, y: -3)] {
            let view = UIView()
            view.transform = CGAffineTransform(rotationAngle: .pi / 6).scaledBy(x: mirror.x, y: mirror.y)
            XCTAssertEqual(view.animator.rotation, .pi / 6, accuracy: 1e-10)
            view.animator.rotation = angle
            check(view, scale: mirror, angle: angle, offset: .zero)
        }
    }

    func testParallelAxesRotateAndShrinkTogether() throws {
        let view = UIView()
        view.transform = CGAffineTransform(a: 0, b: 2, c: 0, d: -3, tx: 8, ty: 9)
        view.animator.rotation = 0
        XCTAssertEqual(view.transform, CGAffineTransform(a: 2, b: 0, c: -3, d: 0, tx: 8, ty: 9))

        Wave.animate(withSpring: .defaultAnimated) { view.animator.scale = .zero }
        let scaling = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertGreaterThan(view.transform.a, 0)
        XCTAssertLessThan(view.transform.a, 2)
        XCTAssertEqual(view.transform.c, -1.5 * view.transform.a, accuracy: 1e-10)
        scaling.runningTime = scaling.settlingTime
        AnimationController.shared.updateAnimations(dt: dt)
        XCTAssertEqual(view.transform, CGAffineTransform(a: 0, b: 0, c: 0, d: 0, tx: 8, ty: 9))
    }

    func testConcurrentSpringsComposeDisplayedValues() throws {
        let view = UIView()
        view.transform = CGAffineTransform(rotationAngle: -.pi / 3).scaledBy(x: 2, y: 1)
        Wave.animate(withSpring: .defaultAnimated) {
            view.animator.scale = scale
            view.animator.rotation = angle
            view.animator.translation = offset
        }
        let rotation = try XCTUnwrap(view.animators[.rotation] as? SpringAnimator<CGFloat>)
        let scaling = try XCTUnwrap(view.animators[.scale] as? SpringAnimator<CGPoint>)
        let translation = try XCTUnwrap(view.animators[.translation] as? SpringAnimator<CGPoint>)
        XCTAssertEqual(try XCTUnwrap(rotation.value), -.pi / 3, accuracy: 1e-10)
        AnimationController.shared.updateAnimations(dt: dt)
        check(view, scale: try XCTUnwrap(scaling.value), angle: try XCTUnwrap(rotation.value),
              offset: try XCTUnwrap(translation.value))

        // The other springs must keep the final angle after rotation finishes.
        rotation.runningTime = rotation.settlingTime
        AnimationController.shared.updateAnimations(dt: dt)
        check(view, scale: try XCTUnwrap(scaling.value), angle: angle, offset: try XCTUnwrap(translation.value))
        scaling.runningTime = scaling.settlingTime
        translation.runningTime = translation.settlingTime
        AnimationController.shared.updateAnimations(dt: dt)
        check(view, scale: scale, angle: angle, offset: offset)
    }

    func testRetargetingAcrossPiPreservesVelocityAndFullTurns() throws {
        let view = UIView()
        let turn = 2 * CGFloat.pi
        Wave.animate(withSpring: .defaultAnimated) { view.animator.rotation = turn }
        let rotation = try XCTUnwrap(view.animators[.rotation] as? SpringAnimator<CGFloat>)
        for _ in 0..<20 { AnimationController.shared.updateAnimations(dt: dt) }
        let value = try XCTUnwrap(rotation.value)
        XCTAssertGreaterThan(value, .pi)
        let velocity = rotation.velocity
        XCTAssertGreaterThan(velocity, 0)
        let before = view.transform
        Wave.animate(withSpring: .defaultInteractive) { view.animator.rotation += turn }
        XCTAssertTrue(view.animators[.rotation] as? SpringAnimator<CGFloat> === rotation)
        XCTAssertEqual(rotation.velocity, velocity)
        XCTAssertEqual(rotation.value, value)
        XCTAssertEqual(view.transform, before)
        XCTAssertEqual(view.animator.rotation, 2 * turn)

        Wave.animate(withSpring: .defaultNonAnimated) { view.animator.rotation = 2 * turn }
        view.animator.scale = .zero
        view.animator.scale = scale
        XCTAssertEqual(view.animator.rotation, 2 * turn)
    }
}
#endif
