//
//  ViewAnimator+Implementation.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation
import CoreGraphics
import QuartzCore

#if os(iOS)
import UIKit

extension ViewAnimator {

    internal enum AnimatableProperty: Int {
        case frameCenter
        case frameOrigin

        case boundsSize
        case boundsOrigin

        case backgroundColor
        case alpha

        case scale
        case translation
    }

    var _bounds: CGRect {
        get {
            CGRect(origin: view.animator.boundsOrigin, size: view.animator.boundsSize)
        }
        set {
            boundsSize = newValue.size
            boundsOrigin = newValue.origin
        }
    }

    var _frame: CGRect {
        get {
            CGRect(aroundPoint: view.animator.center, size: view.animator.boundsSize)
        }
        set {
            boundsSize = newValue.size
            center = newValue.center
        }
    }

    var _origin: CGPoint {
        get {
            view.animator.frame.origin
        }
        set {
            // Only an animated destination should depend on a pending resize.
            let animated = AnimationController.shared.currentAnimationParameters?.mode == .animated
            let size = animated ? boundsSize : view.bounds.size
            center = CGPoint(x: newValue.x + size.width / 2, y: newValue.y + size.height / 2)
        }
    }

    var _center: CGPoint {
        get {
            runningCenterAnimator?.target ?? view.center
        }
        set {
            let initialValue = view.center
            let current = runningCenterAnimator
            let velocity = AnimationController.shared.currentAnimationParameters?.gestureVelocity
            guard (current?.target ?? initialValue) != newValue || current?.needsCurrentTargetUpdate == true
                    || (current != nil && velocity != nil) else {
                return
            }

            animate(.frameCenter, from: initialValue, to: newValue, velocity: velocity,
                    currentValue: initialValue) { view, value in
                view.center = value
            }
        }
    }

    var boundsOrigin: CGPoint {
        get {
            runningBoundsOriginAnimator?.target ?? view.bounds.origin
        }
        set {
            guard boundsOrigin != newValue || runningBoundsOriginAnimator?.needsCurrentTargetUpdate == true else {
                return
            }

            let initialValue = view.bounds.origin
            animate(.boundsOrigin, from: initialValue, to: newValue) { view, boundsOrigin in
                view.bounds.origin = boundsOrigin
            }
        }
    }

    var boundsSize: CGSize {
        get {
            runningBoundsSizeAnimator?.target ?? view.bounds.size
        }
        set {
            guard boundsSize != newValue || runningBoundsSizeAnimator?.needsCurrentTargetUpdate == true else {
                return
            }

            let initialValue = view.bounds.size
            animate(.boundsSize, from: initialValue, to: newValue) { view, size in
                view.bounds = CGRect(origin: view.bounds.origin, size: size)
            }
        }
    }

    var _backgroundColor: UIColor {
        get {
            if let targetComponents = runningBackgroundColorAnimator?.target {
                return targetComponents.uiColor
            } else {
                return view.backgroundColor ?? .clear
            }
        }
        set {
            guard backgroundColor != newValue || runningBackgroundColorAnimator?.needsCurrentTargetUpdate == true else {
                return
            }

            // `nil` and `.clear` are the same -- they both are represented by `.white` with an alpha of zero.
            let initialValue = view.backgroundColor ?? .clear

            // Animating to `clear` or `nil` really just animates the alpha component down to zero. Retain the other color components.
            let targetValue = (newValue == UIColor.clear) ? backgroundColor.withAlphaComponent(0) : newValue

            animate(.backgroundColor, from: RGBAComponents(color: initialValue),
                    to: RGBAComponents(color: targetValue)) { view, components in
                view.backgroundColor = components.uiColor
            }
        }
    }

    var _alpha: CGFloat {
        get {
            view.layer.animator.opacity
        }
        set {
            view.layer.animator.opacity = newValue
        }
    }

    var _cornerRadius: CGFloat {
        get {
            view.layer.animator.cornerRadius
        }
        set {
            view.layer.animator.cornerRadius = newValue
        }
    }

    var _borderColor: UIColor {
        get {
            UIColor(cgColor: view.layer.animator.borderColor)
        }
        set {
            view.layer.animator.borderColor = newValue.cgColor
        }
    }

    var _borderWidth: CGFloat {
        get {
            view.layer.animator.borderWidth
        }
        set {
            view.layer.animator.borderWidth = newValue
        }
    }

    var _shadowColor: UIColor {
        get {
            UIColor(cgColor: view.layer.animator.shadowColor)
        }
        set {
            view.layer.animator.shadowColor = newValue.cgColor
        }
    }

    var _shadowOpacity: CGFloat {
        get {
            view.layer.animator.shadowOpacity
        }
        set {
            view.layer.animator.shadowOpacity = newValue
        }
    }

    var _shadowOffset: CGSize {
        get {
            view.layer.animator.shadowOffset
        }
        set {
            view.layer.animator.shadowOffset = newValue
        }
    }

    var _shadowRadius: CGFloat {
        get {
            view.layer.animator.shadowRadius
        }
        set {
            view.layer.animator.shadowRadius = newValue
        }
    }

    var _scale: CGPoint {
        get {
            let currentScale = CGPoint(x: view.transform.a, y: view.transform.d)
            return runningScaleAnimator?.target ?? currentScale
        }
        set {
            let initialValue = CGPoint(x: view.transform.a, y: view.transform.d)
            let current = runningScaleAnimator
            guard (current?.target ?? initialValue) != newValue || current?.needsCurrentTargetUpdate == true else {
                return
            }

            // Negative components are clamped by the setter, so they still require a write.
            let currentScale = initialValue.x >= 0 && initialValue.y >= 0 ? initialValue : nil
            animate(.scale, from: initialValue, to: newValue, currentValue: currentScale) { view, value in
                var transform = view.transform
                transform.a = max(value.x, 0.0) // [1, 1]
                transform.d = max(value.y, 0.0) // [2, 2]
                view.transform = transform
            }
        }
    }

    var _translation: CGPoint {
        get {
            let currentTranslation = CGPoint(x: view.transform.tx, y: view.transform.ty)
            return runningTranslationAnimator?.target ?? currentTranslation
        }
        set {
            guard translation != newValue || runningTranslationAnimator?.needsCurrentTargetUpdate == true else {
                return
            }

            let initialValue = CGPoint(x: view.transform.tx, y: view.transform.ty)
            animate(.translation, from: initialValue, to: newValue) { view, value in
                var transform = view.transform
                transform.tx = value.x
                transform.ty = value.y
                view.transform = transform
            }
        }
    }

}

extension ViewAnimator {

    // MARK: - Internal

    private func animate<T: SpringInterpolatable>(
        _ type: AnimatableProperty,
        from initialValue: T,
        to target: T,
        velocity: T.VelocityType? = nil,
        currentValue: T? = nil,
        update: @escaping (UIView, T) -> Void
    ) where T.ValueType == T {
        let controller = AnimationController.shared
        let current = view.animators[type] as? SpringAnimator<T>
        // A direct write changes only the displayed value. An explicit block
        // can take ownership of a running spring, including an immediate stop.
        guard let settings = controller.currentAnimationParameters,
              settings.mode == .animated || current != nil else {
            controller.applyChanges { update(view, target) }
            return
        }

        let animation = current ?? SpringAnimator<T>(spring: settings.spring, value: initialValue, target: target)
        animation.configure(withSettings: settings, target: target, velocity: velocity)
        // Owner and setter are fixed for this property. Retargets only change motion settings.
        if current == nil {
            animation.bind(to: view, update: update) { owner in
                owner.animators.removeValue(forKey: type)
            }
            view.animators[type] = animation
        }
        if let currentValue = currentValue {
            animation.startProperty(at: currentValue)
        } else {
            animation.start()
        }
    }

    private var runningCenterAnimator: SpringAnimator<CGPoint>? {
        view.animators[AnimatableProperty.frameCenter] as? SpringAnimator<CGPoint>
    }

    private var runningBoundsOriginAnimator: SpringAnimator<CGPoint>? {
        view.animators[AnimatableProperty.boundsOrigin] as? SpringAnimator<CGPoint>
    }

    private var runningBoundsSizeAnimator: SpringAnimator<CGSize>? {
        view.animators[AnimatableProperty.boundsSize] as? SpringAnimator<CGSize>
    }

    private var runningScaleAnimator: SpringAnimator<CGPoint>? {
        view.animators[AnimatableProperty.scale] as? SpringAnimator<CGPoint>
    }

    private var runningTranslationAnimator: SpringAnimator<CGPoint>? {
        view.animators[AnimatableProperty.translation] as? SpringAnimator<CGPoint>
    }

    private var runningBackgroundColorAnimator: SpringAnimator<RGBAComponents>? {
        view.animators[AnimatableProperty.backgroundColor] as? SpringAnimator<RGBAComponents>
    }

    private var runningAlphaAnimator: SpringAnimator<CGFloat>? {
        view.animators[AnimatableProperty.alpha] as? SpringAnimator<CGFloat>
    }

}

#endif
