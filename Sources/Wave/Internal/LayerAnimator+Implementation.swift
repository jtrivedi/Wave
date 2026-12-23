//
//  LayerAnimator+Implementation.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi
//

import Foundation
import CoreGraphics
import QuartzCore

extension LayerAnimator {

    internal enum AnimatableProperty: Int {
        case cornerRadius
        case opacity
        case backgroundColor

        case borderColor
        case borderWidth

        case shadowColor
        case shadowOpacity
        case shadowOffset
        case shadowRadius
    }

    var _cornerRadius: CGFloat {
        get {
            runningCornerRadiusAnimator?.target ?? layer.cornerRadius
        }
        set {
            guard cornerRadius != newValue || runningCornerRadiusAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = layer.cornerRadius
            animate(.cornerRadius, from: initialValue, to: newValue) { [weak self] value in
                self?.layer.cornerRadius = value
            }
        }
    }

    var _opacity: CGFloat {
        get {
            runningOpacityAnimator?.target ?? CGFloat(layer.opacity)
        }
        set {
            guard opacity != newValue || runningOpacityAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = CGFloat(layer.opacity)
            animate(.opacity, from: initialValue, to: newValue) { [weak self] value in
                self?.layer.opacity = Float(clipUnit(value: value))
            }
        }
    }

    var _backgroundColor: CGColor {
        get {
            if let targetComponents = runningBackgroundColorAnimator?.target {
                return targetComponents.uiColor.cgColor
            } else {
                return layer.backgroundColor ?? WaveColor.clear.cgColor
            }
        }

        set {
            guard backgroundColor != newValue || runningBackgroundColorAnimator?.needsImmediateOverride == true else {
                return
            }

            // `nil` and `.clear` are the same -- they both are represented by `.white` with an alpha of zero
            let initialValue: WaveColor
            if let backgroundColor = layer.backgroundColor {
                initialValue = WaveColor(_cgColor: backgroundColor)
            } else {
                initialValue = WaveColor.clear
            }

            // Animating to `clear` or `nil` really just animates the alpha component down to zero. Retain the other color components.
            let targetValue: WaveColor
            if WaveColor(cgColor: newValue) == .clear {
                targetValue = WaveColor(_cgColor: backgroundColor).withAlphaComponent(0)
            } else {
                targetValue = WaveColor(_cgColor: newValue)
            }

            animate(.backgroundColor, from: RGBAComponents(color: initialValue),
                    to: RGBAComponents(color: targetValue)) { [weak self] components in
                self?.layer.backgroundColor = components.uiColor.cgColor
            }
        }
    }

    var _borderColor: CGColor {
        get {
            if let targetComponents = runningBorderColorAnimator?.target {
                return targetComponents.uiColor.cgColor
            } else {
                return layer.borderColor ?? WaveColor.black.cgColor
            }
        }

        set {
            guard borderColor != newValue || runningBorderColorAnimator?.needsImmediateOverride == true else {
                return
            }

            // `nil` and `.clear` are the same -- they both are represented by `.white` with an alpha of zero
            let initialValue: WaveColor
            if let borderColor = layer.borderColor {
                initialValue = WaveColor(_cgColor: borderColor)
            } else {
                initialValue = WaveColor.black
            }

            // Animating to `clear` or `nil` really just animates the alpha component down to zero. Retain the other color components.
            let targetValue: WaveColor
            if WaveColor(cgColor: newValue) == .clear {
                targetValue = WaveColor(_cgColor: borderColor).withAlphaComponent(0)
            } else {
                targetValue = WaveColor(_cgColor: newValue)
            }

            animate(.borderColor, from: RGBAComponents(color: initialValue),
                    to: RGBAComponents(color: targetValue)) { [weak self] components in
                self?.layer.borderColor = components.uiColor.cgColor
            }
        }
    }

    var _borderWidth: CGFloat {
        get {
            runningBorderWidthAnimator?.target ?? layer.borderWidth
        }
        set {
            guard borderWidth != newValue || runningBorderWidthAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = layer.borderWidth
            animate(.borderWidth, from: initialValue, to: newValue) { [weak self] value in
                self?.layer.borderWidth = value
            }
        }
    }

    var _shadowOpacity: CGFloat {
        get {
            runningShadowOpacityAnimator?.target ?? CGFloat(layer.shadowOpacity)
        }
        set {
            guard shadowOpacity != newValue || runningShadowOpacityAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = CGFloat(layer.shadowOpacity)
            animate(.shadowOpacity, from: initialValue, to: newValue) { [weak self] value in
                let clippedValue = Float(clipUnit(value: value))
                self?.layer.shadowOpacity = clippedValue
            }
        }
    }

    var _shadowColor: CGColor {
        get {
            if let targetComponents = runningShadowColorAnimator?.target {
                return targetComponents.uiColor.cgColor
            } else {
                return layer.shadowColor ?? WaveColor.clear.cgColor
            }
        }

        set {
            guard shadowColor != newValue || runningShadowColorAnimator?.needsImmediateOverride == true else {
                return
            }

            // `nil` and `.clear` are the same -- they both are represented by `.white` with an alpha of zero
            let initialValue: WaveColor
            if let shadowColor = layer.shadowColor {
                initialValue = WaveColor(_cgColor: shadowColor)
            } else {
                initialValue = WaveColor.clear
            }

            // Animating to `clear` or `nil` really just animates the alpha component down to zero. Retain the other color components.
            let targetValue: WaveColor
            if WaveColor(cgColor: newValue) == .clear {
                targetValue = WaveColor(_cgColor: shadowColor).withAlphaComponent(0)
            } else {
                targetValue = WaveColor(_cgColor: newValue)
            }

            animate(.shadowColor, from: RGBAComponents(color: initialValue),
                    to: RGBAComponents(color: targetValue)) { [weak self] components in
                self?.layer.shadowColor = components.uiColor.cgColor
            }
        }
    }

    /// The shadow offset of the attached layer.
    var _shadowOffset: CGSize {
        get {
            runningShadowOffsetAnimator?.target ?? layer.shadowOffset
        }
        set {
            guard shadowOffset != newValue || runningShadowOffsetAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = layer.shadowOffset
            animate(.shadowOffset, from: initialValue, to: newValue) { [weak self] value in
                self?.layer.shadowOffset = value
            }
        }
    }

    var _shadowRadius: CGFloat {
        get {
            runningShadowRadiusAnimator?.target ?? CGFloat(layer.shadowRadius)
        }
        set {
            guard shadowRadius != newValue || runningShadowRadiusAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = CGFloat(layer.shadowRadius)
            animate(.shadowRadius, from: initialValue, to: newValue) { [weak self] value in
                self?.layer.shadowRadius = max(0, value)
            }
        }
    }

}

extension LayerAnimator {

    // MARK: - Internal

    private func animate<T: SpringInterpolatable>(
        _ type: AnimatableProperty,
        from initialValue: T,
        to target: T,
        update: @escaping (T) -> Void
    ) where T.ValueType == T {
        AnimationController.shared.withPropertySettings { settings in
            let current = layer.animators[type] as? SpringAnimator<T>
            if settings.mode == .nonAnimated, current == nil {
                // Share the clamping and color conversion used for animated values.
                AnimationController.shared.withoutImplicitAnimations { update(target) }
                return
            }

            let animation = current ?? SpringAnimator<T>(spring: settings.spring, value: initialValue, target: target)
            animation.configure(withSettings: settings)
            animation.target = target
            animation.valueChanged = update
            animation.completion = { [weak self] event in
                if case .finished = event {
                    self?.layer.animators.removeValue(forKey: type)
                }
            }
            layer.animators[type] = animation
            animation.start()
        }
    }

    private var runningCornerRadiusAnimator: SpringAnimator<CGFloat>? {
        layer.animators[AnimatableProperty.cornerRadius] as? SpringAnimator<CGFloat>
    }

    private var runningOpacityAnimator: SpringAnimator<CGFloat>? {
        layer.animators[AnimatableProperty.opacity] as? SpringAnimator<CGFloat>
    }

    private var runningBackgroundColorAnimator: SpringAnimator<RGBAComponents>? {
        layer.animators[AnimatableProperty.backgroundColor] as? SpringAnimator<RGBAComponents>
    }

    private var runningBorderColorAnimator: SpringAnimator<RGBAComponents>? {
        layer.animators[AnimatableProperty.borderColor] as? SpringAnimator<RGBAComponents>
    }

    private var runningBorderWidthAnimator: SpringAnimator<CGFloat>? {
        layer.animators[AnimatableProperty.borderWidth] as? SpringAnimator<CGFloat>
    }

    private var runningShadowColorAnimator: SpringAnimator<RGBAComponents>? {
        layer.animators[AnimatableProperty.shadowColor] as? SpringAnimator<RGBAComponents>
    }

    private var runningShadowOpacityAnimator: SpringAnimator<CGFloat>? {
        layer.animators[AnimatableProperty.shadowOpacity] as? SpringAnimator<CGFloat>
    }

    private var runningShadowOffsetAnimator: SpringAnimator<CGSize>? {
        layer.animators[AnimatableProperty.shadowOffset] as? SpringAnimator<CGSize>
    }

    private var runningShadowRadiusAnimator: SpringAnimator<CGFloat>? {
        layer.animators[AnimatableProperty.shadowRadius] as? SpringAnimator<CGFloat>
    }
}
