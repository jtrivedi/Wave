//
//  SpringInterpolatable.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import CoreGraphics
import Foundation

/// A value that `SpringAnimator` can animate. List the independent `CGFloat`
/// properties of your struct and provide a `zero` value for the velocity at rest.
///
/// ```swift
/// struct CameraPose: SpringInterpolatable {
///     var center: CGPoint
///     var zoom: CGFloat
///
///     static var zero: Self { Self(center: .zero, zoom: 0) }
///     static var springComponents: Components { [\.center.x, \.center.y, \.zoom] }
/// }
/// ```
public protocol SpringInterpolatable: Equatable {
    typealias Components = SpringComponents<Self>

    // Preserve these names for existing generic clients.
    typealias ValueType = Self
    typealias VelocityType = Self

    /// The velocity at rest.
    static var zero: Self { get }

    /// Wave animates these properties and copies the rest from the target at completion.
    static var springComponents: Components { get }
}

/// A list of writable properties that Wave animates together.
public struct SpringComponents<Value: SpringInterpolatable>: ExpressibleByArrayLiteral {
    typealias Advance = (SpringStep, _ value: Value, _ target: Value, _ velocity: Value) -> (Value, Value)
    let advance: Advance

    public init(arrayLiteral paths: WritableKeyPath<Value, CGFloat>...) {
        advance = { step, value, target, velocity in
            var nextValue = value
            var nextVelocity = Value.zero
            for path in paths {
                (nextValue[keyPath: path], nextVelocity[keyPath: path]) = step.advance(
                    value[keyPath: path], toward: target[keyPath: path], velocity: velocity[keyPath: path]
                )
            }
            return (nextValue, nextVelocity)
        }
    }

    // Built-in types read their fields directly to avoid key path lookups on every frame.
    fileprivate init(_ advance: @escaping Advance) {
        self.advance = advance
    }
}

public extension SpringInterpolatable {
    /// Advance the value and velocity by one simulation step. A delayed display frame
    /// includes missed refreshes in a single step of up to 0.25 seconds.
    static func updateValue(spring: Spring, value: Self, target: Self, velocity: Self,
                            dt: TimeInterval) -> (value: Self, velocity: Self) {
        springComponents.advance(SpringStep(spring, dt: dt), value, target, velocity)
    }
}

extension CGFloat: SpringInterpolatable {
    public static var springComponents: Components {
        Components { step, value, target, velocity in
            step.advance(value, toward: target, velocity: velocity)
        }
    }
}

extension CGPoint: SpringInterpolatable {
    public static var springComponents: Components {
        Components { step, value, target, velocity in
            let (x, vx) = step.advance(value.x, toward: target.x, velocity: velocity.x)
            let (y, vy) = step.advance(value.y, toward: target.y, velocity: velocity.y)
            return (CGPoint(x: x, y: y), CGPoint(x: vx, y: vy))
        }
    }
}

extension CGSize: SpringInterpolatable {
    public static var springComponents: Components {
        Components { step, value, target, velocity in
            let (width, widthVelocity) = step.advance(value.width, toward: target.width, velocity: velocity.width)
            let (height, heightVelocity) = step.advance(value.height, toward: target.height, velocity: velocity.height)
            return (CGSize(width: width, height: height), CGSize(width: widthVelocity, height: heightVelocity))
        }
    }
}

extension CGRect: SpringInterpolatable {
    public static var springComponents: Components {
        Components { step, value, target, velocity in
            let (origin, originVelocity) = CGPoint.springComponents.advance(step, value.origin, target.origin, velocity.origin)
            let (size, sizeVelocity) = CGSize.springComponents.advance(step, value.size, target.size, velocity.size)
            return (CGRect(origin: origin, size: size), CGRect(origin: originVelocity, size: sizeVelocity))
        }
    }
}

extension RGBAComponents: SpringInterpolatable {
    static var springComponents: Components {
        Components { step, value, target, velocity in
            let (r, vr) = step.advance(value.r, toward: target.r, velocity: velocity.r)
            let (g, vg) = step.advance(value.g, toward: target.g, velocity: velocity.g)
            let (b, vb) = step.advance(value.b, toward: target.b, velocity: velocity.b)
            let (a, va) = step.advance(value.a, toward: target.a, velocity: velocity.a)
            return (RGBAComponents(r: r, g: g, b: b, a: a), RGBAComponents(r: vr, g: vg, b: vb, a: va))
        }
    }

    static var zero: Self { Self(r: 0, g: 0, b: 0, a: 0) }
}
