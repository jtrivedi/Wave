//
//  UIColor+Extensions.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation
import QuartzCore

#if os(iOS)
import UIKit
public typealias WaveColor = UIColor

extension UIColor {
    convenience init(_cgColor: CGColor) {
        self.init(cgColor: _cgColor)
    }
}

#elseif os(macOS)
import AppKit
public typealias WaveColor = NSColor
extension NSColor {
    convenience init(_cgColor: CGColor) {
        // To revisit: shouldn't force unwrap this.
        self.init(cgColor: _cgColor)!
    }
}
#endif

struct RGBAComponents: Equatable {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
    let a: CGFloat

    init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(color: WaveColor) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        #if os(macOS)
        // NSColor raises an exception for getRed on grayscale colors, including clear.
        // Match the RGB space used to reconstruct colors and leave unsupported colors transparent.
        color.usingColorSpace(.extendedSRGB)?.getRed(&r, green: &g, blue: &b, alpha: &a)
        #else
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        #endif
        self.init(r: r, g: g, b: b, a: a)
    }

    // A fade to clear keeps the destination's RGB. Resolve this before comparing targets.
    func target(for color: WaveColor) -> RGBAComponents {
        color == .clear ? RGBAComponents(r: r, g: g, b: b, a: 0) : color.rgbaComponents
    }

    var uiColor: WaveColor {
        WaveColor(red: r, green: g, blue: b, alpha: a)
    }
}

extension WaveColor {

    /**
     Returns a `UIColor` by interpolating between two other `UIColor`s.
     - Parameter fromColor: The `UIColor` to interpolate from
     - Parameter toColor:   The `UIColor` to interpolate to (e.g. when fully interpolated)
     - Parameter progress:  The interpolation progess; must be a `CGFloat` from 0 to 1
     - Returns: The interpolated `UIColor` for the given progress point
     */
    public static func interpolate(from fromColor: WaveColor, to toColor: WaveColor, with progress: CGFloat) -> WaveColor {
        let progress = clipUnit(value: progress)
        let fromComponents = fromColor.rgbaComponents
        let toComponents = toColor.rgbaComponents

        let r = (1 - progress) * fromComponents.r + progress * toComponents.r
        let g = (1 - progress) * fromComponents.g + progress * toComponents.g
        let b = (1 - progress) * fromComponents.b + progress * toComponents.b
        let a = (1 - progress) * fromComponents.a + progress * toComponents.a

        return WaveColor(red: r, green: g, blue: b, alpha: a)
    }

    var rgbaComponents: RGBAComponents {
        RGBAComponents(color: self)
    }
}
