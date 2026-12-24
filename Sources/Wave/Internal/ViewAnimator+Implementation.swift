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

        case boundsSize
        case boundsOrigin

        case backgroundColor

        case scale
        case rotation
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
            let velocity = AnimationController.shared.currentAnimationParameters?.gestureVelocity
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
            animate(.boundsOrigin, from: view.bounds.origin, to: newValue) { view, boundsOrigin in
                view.bounds.origin = boundsOrigin
            }
        }
    }

    var boundsSize: CGSize {
        get {
            runningBoundsSizeAnimator?.target ?? view.bounds.size
        }
        set {
            animate(.boundsSize, from: view.bounds.size, to: newValue) { view, size in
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
            let existing = view.backgroundColor ?? .clear
            let initial = existing.rgbaComponents
            let running = runningBackgroundColorAnimator
            let previous = running?.target ?? initial
            let target = previous.target(for: newValue)

            // Equal components need no interpolation. A dynamic color can still
            // change on the next appearance switch unless we replace it now.
            if running == nil, initial == target {
                guard existing != newValue else { return }
                let resolved = target.uiColor
                if existing != resolved {
                    AnimationController.shared.applyChanges { view.backgroundColor = resolved }
                }
                return
            }

            animate(.backgroundColor, from: initial, to: target) { view, components in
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
            runningScaleAnimator?.target ?? components(of: view.transform).scale
        }
        set {
            let current = components(of: view.transform)
            if current.matchesScale(newValue), runningScaleAnimator == nil { return }
            let initialValue = current.scale
            // Negative components are clamped by the setter, so they still require a write.
            let currentScale = initialValue.x >= 0 && initialValue.y >= 0 ? initialValue : nil
            animate(.scale, from: initialValue, to: newValue, currentValue: currentScale) { view, value in
                view.animator.updateTransform { $0.scale = CGPoint(x: max(value.x, 0), y: max(value.y, 0)) }
            }
        }
    }

    var _rotation: CGFloat {
        get {
            runningRotationAnimator?.target ?? components(of: view.transform).rotation
        }
        set {
            let current = components(of: view.transform)
            if current.matchesRotation(newValue), runningRotationAnimator == nil { return }
            let angle = current.rotation
            animate(.rotation, from: angle, to: newValue, currentValue: angle) { view, value in
                view.animator.updateTransform { $0.rotation = value }
            }
        }
    }

    var _translation: CGPoint {
        get {
            let currentTranslation = CGPoint(x: view.transform.tx, y: view.transform.ty)
            return runningTranslationAnimator?.target ?? currentTranslation
        }
        set {
            let initialValue = CGPoint(x: view.transform.tx, y: view.transform.ty)
            animate(.translation, from: initialValue, to: newValue, currentValue: initialValue) { view, value in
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
        let parameters = controller.currentAnimationParameters
        // A release at the destination still has momentum, even on an idle view.
        let hasRelease = type == .frameCenter && parameters?.mode == .animated &&
            (parameters?.gestureVelocity ?? .zero) != .zero
        guard current != nil || initialValue != target || hasRelease else { return }

        // A direct write changes only the displayed value. An explicit block
        // can take ownership of a running spring, including an immediate stop.
        guard let settings = parameters,
              settings.mode == .animated || current != nil else {
            controller.applyChanges { update(view, target) }
            return
        }

        let animation = current ?? SpringAnimator<T>(spring: settings.spring, value: initialValue, target: target)
        if current == nil {
            animation.setPropertyCallbacks(for: view, update: update, onFinish: { view in
                view.animators.removeValue(forKey: type)
            })
            view.animators[type] = animation
        }
        animation.animate(to: target, with: settings, velocity: velocity, displayedValue: currentValue)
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

    private var runningRotationAnimator: SpringAnimator<CGFloat>? {
        view.animators[.rotation] as? SpringAnimator<CGFloat>
    }

    private var runningTranslationAnimator: SpringAnimator<CGPoint>? {
        view.animators[AnimatableProperty.translation] as? SpringAnimator<CGPoint>
    }

    private var runningBackgroundColorAnimator: SpringAnimator<RGBAComponents>? {
        view.animators[AnimatableProperty.backgroundColor] as? SpringAnimator<RGBAComponents>
    }

}

#endif
