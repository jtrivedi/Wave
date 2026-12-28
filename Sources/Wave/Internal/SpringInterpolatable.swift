//
//  SpringInterpolatable.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import CoreGraphics
import Foundation

public protocol SpringInterpolatable: Equatable {
    associatedtype ValueType: SpringInterpolatable
    associatedtype VelocityType: VelocityProviding

    var scaledIntegral: Self { get }

    /// Advance the value and velocity by one simulation step. A delayed display frame
    /// includes missed refreshes in a single step of up to 0.25 seconds.
    static func updateValue(spring: Spring, value: ValueType, target: ValueType, velocity: VelocityType, dt: TimeInterval) -> (value: ValueType, velocity: VelocityType)
}

public protocol VelocityProviding {
    static var zero: Self { get }
}

extension CGFloat: SpringInterpolatable, VelocityProviding {
    public static func updateValue(spring: Spring, value: CGFloat, target: CGFloat, velocity: CGFloat, dt: TimeInterval) -> (value: CGFloat, velocity: CGFloat) {
        SpringStep(spring, dt: dt).advance(value, toward: target, velocity: velocity)
    }
}

extension CGSize: SpringInterpolatable, VelocityProviding {
    public static func updateValue(spring: Spring, value: CGSize, target: CGSize, velocity: CGSize, dt: TimeInterval) -> (value: CGSize, velocity: CGSize) {
        SpringStep(spring, dt: dt).advance(value, toward: target, velocity: velocity)
    }
}

extension CGPoint: SpringInterpolatable, VelocityProviding {
    public static func updateValue(spring: Spring, value: CGPoint, target: CGPoint, velocity: CGPoint, dt: TimeInterval) -> (value: CGPoint, velocity: CGPoint) {
        SpringStep(spring, dt: dt).advance(value, toward: target, velocity: velocity)
    }
}

extension CGRect: SpringInterpolatable, VelocityProviding {
    public static func updateValue(spring: Spring, value: CGRect, target: CGRect, velocity: CGRect, dt: TimeInterval) -> (value: CGRect, velocity: CGRect) {
        let step = SpringStep(spring, dt: dt)
        let (origin, originVelocity) = step.advance(value.origin, toward: target.origin, velocity: velocity.origin)
        let (size, sizeVelocity) = step.advance(value.size, toward: target.size, velocity: velocity.size)
        return (CGRect(origin: origin, size: size), CGRect(origin: originVelocity, size: sizeVelocity))
    }
}

extension RGBAComponents: SpringInterpolatable, VelocityProviding {
    static func updateValue(spring: Spring, value: RGBAComponents, target: RGBAComponents, velocity: RGBAComponents, dt: TimeInterval) -> (value: RGBAComponents, velocity: RGBAComponents) {
        let step = SpringStep(spring, dt: dt)
        let (r, vr) = step.advance(value.r, toward: target.r, velocity: velocity.r)
        let (g, vg) = step.advance(value.g, toward: target.g, velocity: velocity.g)
        let (b, vb) = step.advance(value.b, toward: target.b, velocity: velocity.b)
        let (a, va) = step.advance(value.a, toward: target.a, velocity: velocity.a)
        return (RGBAComponents(r: r, g: g, b: b, a: a), RGBAComponents(r: vr, g: vg, b: vb, a: va))
    }

    var scaledIntegral: RGBAComponents {
        self
    }

    static var zero: RGBAComponents {
        RGBAComponents(r: 0, g: 0, b: 0, a: 0)
    }
}

private extension SpringStep {
    func advance(_ value: CGPoint, toward target: CGPoint, velocity: CGPoint) -> (value: CGPoint, velocity: CGPoint) {
        let (x, vx) = advance(value.x, toward: target.x, velocity: velocity.x)
        let (y, vy) = advance(value.y, toward: target.y, velocity: velocity.y)
        return (CGPoint(x: x, y: y), CGPoint(x: vx, y: vy))
    }

    func advance(_ value: CGSize, toward target: CGSize, velocity: CGSize) -> (value: CGSize, velocity: CGSize) {
        let (width, widthVelocity) = advance(value.width, toward: target.width, velocity: velocity.width)
        let (height, heightVelocity) = advance(value.height, toward: target.height, velocity: velocity.height)
        return (CGSize(width: width, height: height), CGSize(width: widthVelocity, height: heightVelocity))
    }
}
