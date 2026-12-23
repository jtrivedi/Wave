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
            AnimationController.shared.withPropertySettings { _ in
                self.boundsSize = newValue.size
                self.boundsOrigin = newValue.origin
            }
        }
    }

    var _frame: CGRect {
        get {
            CGRect(aroundPoint: view.animator.center, size: view.animator.boundsSize)
        }
        set {
            AnimationController.shared.withPropertySettings { _ in
                self.boundsSize = newValue.size
                self.center = newValue.center
            }
        }
    }

    var _origin: CGPoint {
        get {
            view.animator.frame.origin
        }
        set {
            // `frame.center`
            self.center = CGPoint(x: newValue.x + bounds.width / 2.0, y: newValue.y + bounds.height / 2.0)
        }
    }

    var _center: CGPoint {
        get {
            runningCenterAnimator?.target ?? view.center
        }
        set {
            guard center != newValue || runningCenterAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = view.center
            let velocity = AnimationController.shared.currentAnimationParameters?.gestureVelocity
            animate(.frameCenter, from: initialValue, to: newValue, velocity: velocity,
                    currentValue: initialValue) { [weak self] value in
                self?.view.center = value
            }
        }
    }

    var boundsOrigin: CGPoint {
        get {
            runningBoundsOriginAnimator?.target ?? view.bounds.origin
        }
        set {
            guard boundsOrigin != newValue || runningBoundsOriginAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = view.bounds.origin
            animate(.boundsOrigin, from: initialValue, to: newValue) { [weak self] boundsOrigin in
                self?.view.bounds.origin = boundsOrigin
            }
        }
    }

    var boundsSize: CGSize {
        get {
            runningBoundsSizeAnimator?.target ?? view.bounds.size
        }
        set {
            guard boundsSize != newValue || runningBoundsSizeAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = view.bounds.size
            animate(.boundsSize, from: initialValue, to: newValue) { [weak self] size in
                guard let strongSelf = self else { return }
                strongSelf.view.bounds = CGRect(origin: strongSelf.view.bounds.origin, size: size)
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
            guard backgroundColor != newValue || runningBackgroundColorAnimator?.needsImmediateOverride == true else {
                return
            }

            // `nil` and `.clear` are the same -- they both are represented by `.white` with an alpha of zero.
            let initialValue = view.backgroundColor ?? .clear

            // Animating to `clear` or `nil` really just animates the alpha component down to zero. Retain the other color components.
            let targetValue = (newValue == UIColor.clear) ? backgroundColor.withAlphaComponent(0) : newValue

            animate(.backgroundColor, from: RGBAComponents(color: initialValue),
                    to: RGBAComponents(color: targetValue)) { [weak self] components in
                self?.view.backgroundColor = components.uiColor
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
            // A live spring may still need to be stopped or given new settings.
            guard runningScaleAnimator != nil || initialValue != newValue else { return }

            // Negative components are clamped by the setter, so they still require a write.
            let currentScale = initialValue.x >= 0 && initialValue.y >= 0 ? initialValue : nil
            animate(.scale, from: initialValue, to: newValue, currentValue: currentScale) { [weak self] value in
                guard let strongSelf = self else { return }

                var transform = strongSelf.view.transform
                transform.a = max(value.x, 0.0) // [1, 1]
                transform.d = max(value.y, 0.0) // [2, 2]
                strongSelf.view.transform = transform
            }
        }
    }

    var _translation: CGPoint {
        get {
            let currentTranslation = CGPoint(x: view.transform.tx, y: view.transform.ty)
            return runningTranslationAnimator?.target ?? currentTranslation
        }
        set {
            guard translation != newValue || runningTranslationAnimator?.needsImmediateOverride == true else {
                return
            }

            let initialValue = CGPoint(x: view.transform.tx, y: view.transform.ty)
            animate(.translation, from: initialValue, to: newValue) { [weak self] value in
                guard let strongSelf = self else { return }

                var transform = strongSelf.view.transform
                transform.tx = value.x
                transform.ty = value.y
                strongSelf.view.transform = transform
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
        update: @escaping (T) -> Void
    ) where T.ValueType == T {
        AnimationController.shared.withPropertySettings { settings in
            let current = view.animators[type] as? SpringAnimator<T>
            if settings.mode == .nonAnimated, current == nil {
                // Use the same value conversion as a spring. The block owns completion.
                AnimationController.shared.withoutImplicitAnimations { update(target) }
                return
            }

            let animation = current ?? SpringAnimator<T>(spring: settings.spring, value: initialValue, target: target)
            animation.configure(withSettings: settings)
            if let velocity = velocity {
                animation.velocity = velocity
            }
            animation.target = target
            animation.valueChanged = update
            animation.completion = { [weak self] event in
                if case .finished = event {
                    self?.view.animators.removeValue(forKey: type)
                }
            }
            view.animators[type] = animation
            if let currentValue = currentValue {
                animation.startProperty(at: currentValue)
            } else {
                animation.start()
            }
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
