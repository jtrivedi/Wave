//
//  SpringInterpolatableTests.swift
//  Wave
//

import Wave
import XCTest

final class SpringInterpolatableTests: XCTestCase {
    private struct CameraPose: SpringInterpolatable {
        var center: CGPoint
        var zoom: CGFloat

        static var zero: Self { Self(center: .zero, zoom: 0) }
        static var springComponents: Components { [\.center.x, \.center.y, \.zoom] }
    }

    func testCustomValueMatchesAnimatingItsPropertiesSeparately() {
        let start = CameraPose(center: CGPoint(x: 15, y: -40), zoom: 1)
        let target = CameraPose(center: CGPoint(x: -50, y: 130), zoom: 2.5)
        let release = CameraPose(center: CGPoint(x: -200, y: 90), zoom: -0.5)

        for spring in [Spring.defaultInteractive, Spring(dampingRatio: 1, response: 0.03),
                       Spring(dampingRatio: 2, response: 0.5)] {
            for velocity in [CameraPose.zero, release] {
                let pose = CameraPose.updateValue(spring: spring, value: start, target: target,
                                                  velocity: velocity, dt: 0.05)
                let center = CGPoint.updateValue(spring: spring, value: start.center, target: target.center,
                                                 velocity: velocity.center, dt: 0.05)
                let zoom = CGFloat.updateValue(spring: spring, value: start.zoom, target: target.zoom,
                                               velocity: velocity.zoom, dt: 0.05)
                XCTAssertEqual(pose.value, CameraPose(center: center.value, zoom: zoom.value))
                XCTAssertEqual(pose.velocity, CameraPose(center: center.velocity, zoom: zoom.velocity))
            }
        }
    }

    func testRetargetingPreservesTheReleaseVelocityAndFinishesAtTheExactTarget() {
        let start = CameraPose(center: CGPoint(x: 5, y: 20), zoom: 1)
        let target = CameraPose(center: CGPoint(x: 12.34, y: -56.78), zoom: 1.25)
        let release = CameraPose(center: CGPoint(x: 50, y: 12), zoom: 0.45)
        let animator = SpringAnimator<CameraPose>(spring: .defaultInteractive, value: start, target: .zero)
        var published: CameraPose?
        animator.valueChanged = { published = $0 }
        animator.velocity = release
        animator.start()
        animator.target = target

        XCTAssertEqual(published, start)
        XCTAssertEqual(animator.velocity, release)

        animator.mode = .nonAnimated
        animator.start()
        XCTAssertEqual(published, target)
        XCTAssertEqual(animator.value, target)
        XCTAssertEqual(animator.velocity, .zero)
    }

    func testGenericClientsCanStillReferToTheValueAndVelocityTypes() {
        func animate<T: SpringInterpolatable>(_ value: T, velocity: T.VelocityType) -> SpringAnimator<T>
            where T.ValueType == T {
            let animator = SpringAnimator<T>(spring: .defaultInteractive, value: value)
            animator.velocity = velocity
            return animator
        }

        let velocity = CGPoint(x: 100, y: 50)
        XCTAssertEqual(animate(CGPoint.zero, velocity: velocity).velocity, velocity)
    }
}
