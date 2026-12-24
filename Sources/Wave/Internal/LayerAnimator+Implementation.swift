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
            animate(.cornerRadius, from: layer.cornerRadius, to: newValue) { layer, value in
                layer.cornerRadius = value
            }
        }
    }

    var _opacity: CGFloat {
        get {
            runningOpacityAnimator?.target ?? CGFloat(layer.opacity)
        }
        set {
            animateOpacity(.opacity, from: layer.opacity, to: newValue) { layer, value in
                layer.opacity = Float(clipUnit(value: value))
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
            let initial = layer.backgroundColor ?? WaveColor.clear.cgColor
            animateColor(.backgroundColor, from: initial, to: newValue) { layer, components in
                layer.backgroundColor = components.uiColor.cgColor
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
            let initial = layer.borderColor ?? WaveColor.black.cgColor
            animateColor(.borderColor, from: initial, to: newValue) { layer, components in
                layer.borderColor = components.uiColor.cgColor
            }
        }
    }

    var _borderWidth: CGFloat {
        get {
            runningBorderWidthAnimator?.target ?? layer.borderWidth
        }
        set {
            animate(.borderWidth, from: layer.borderWidth, to: newValue) { layer, value in
                layer.borderWidth = value
            }
        }
    }

    var _shadowOpacity: CGFloat {
        get {
            runningShadowOpacityAnimator?.target ?? CGFloat(layer.shadowOpacity)
        }
        set {
            animateOpacity(.shadowOpacity, from: layer.shadowOpacity, to: newValue) { layer, value in
                layer.shadowOpacity = Float(clipUnit(value: value))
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
            let initial = layer.shadowColor ?? WaveColor.clear.cgColor
            animateColor(.shadowColor, from: initial, to: newValue) { layer, components in
                layer.shadowColor = components.uiColor.cgColor
            }
        }
    }

    /// The shadow offset of the attached layer.
    var _shadowOffset: CGSize {
        get {
            runningShadowOffsetAnimator?.target ?? layer.shadowOffset
        }
        set {
            animate(.shadowOffset, from: layer.shadowOffset, to: newValue) { layer, value in
                layer.shadowOffset = value
            }
        }
    }

    var _shadowRadius: CGFloat {
        get {
            runningShadowRadiusAnimator?.target ?? CGFloat(layer.shadowRadius)
        }
        set {
            animate(.shadowRadius, from: CGFloat(layer.shadowRadius), to: newValue) { layer, value in
                layer.shadowRadius = max(0, value)
            }
        }
    }

}

extension LayerAnimator {

    // MARK: - Internal

    private func animateOpacity(
        _ type: AnimatableProperty,
        from initialValue: Float,
        to target: CGFloat,
        update: @escaping (CALayer, CGFloat) -> Void
    ) {
        // An idle layer stores only a Float. Running springs compare their full-precision targets.
        if initialValue == Float(target), layer.animators[type] == nil { return }
        animate(type, from: CGFloat(initialValue), to: target, update: update)
    }

    private func animateColor(
        _ type: AnimatableProperty,
        from initialValue: CGColor,
        to newValue: CGColor,
        update: @escaping (CALayer, RGBAComponents) -> Void
    ) {
        let current = layer.animators[type] as? SpringAnimator<RGBAComponents>
        let initial = WaveColor(_cgColor: initialValue).rgbaComponents
        let previous = current?.target ?? initial
        let target = previous.target(for: WaveColor(_cgColor: newValue))

        animate(type, from: initial, to: target, update: update)
    }

    private func animate<T: SpringInterpolatable>(
        _ type: AnimatableProperty,
        from initialValue: T,
        to target: T,
        update: @escaping (CALayer, T) -> Void
    ) where T.ValueType == T {
        let controller = AnimationController.shared
        let current = layer.animators[type] as? SpringAnimator<T>
        guard current != nil || initialValue != target else { return }

        // A direct write changes only the displayed value. An explicit block
        // can take ownership of a running spring, including an immediate stop.
        guard let settings = controller.currentAnimationParameters,
              settings.mode == .animated || current != nil else {
            controller.applyChanges { update(layer, target) }
            return
        }

        let animation: SpringAnimator<T>
        if let current = current {
            animation = current
        } else {
            animation = SpringAnimator(spring: settings.spring, value: initialValue, target: target)
            animation.valueChanged = { [weak layer, weak animation] value in
                guard let layer = layer else {
                    animation?.cancelPropertyAnimation()
                    return
                }
                update(layer, value)
            }
            animation.removeFromOwner = { [weak layer] in
                layer?.animators.removeValue(forKey: type)
            }
            layer.animators[type] = animation
        }
        animation.animate(to: target, with: settings)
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
