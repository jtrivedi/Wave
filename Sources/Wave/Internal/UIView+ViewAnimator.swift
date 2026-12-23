//
//  UIView+ViewAnimator.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

#if os(iOS)
import UIKit

private var ViewAnimatorAssociatedObjectHandle: UInt8 = 1 << 4
private var ViewAnimationsAssociatedObjectHandle: UInt8 = 1 << 5

extension UIView {

    /**
     Set properties through `animator` inside a `Wave.animate` block to animate the `UIView`.
     Outside a block, a write takes effect immediately. A running spring keeps its
     destination and resumes on the next frame. Use `.nonAnimated` to stop it.
     
     ```
     Wave.animate(withSpring: spring) {
        myView.animator.center = CGPoint(x: 100, y: 100)
        myView.animator.alpha = 0.5
     }
     ```
     
     See ``ViewAnimator`` for a list of supported animatable properties on `UIView`.
     */
    var _animator: ViewAnimator {
        get {
            if let viewAnimator = objc_getAssociatedObject(self, &ViewAnimatorAssociatedObjectHandle) as? ViewAnimator {
                return viewAnimator
            } else {
                self.animator = ViewAnimator(view: self)
                return self.animator
            }
        }
        set {
            objc_setAssociatedObject(self, &ViewAnimatorAssociatedObjectHandle, newValue, objc_AssociationPolicy.OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    var animators: [ViewAnimator.AnimatableProperty: AnimatorProviding] {
        get {
            objc_getAssociatedObject(self, &ViewAnimationsAssociatedObjectHandle) as? [ViewAnimator.AnimatableProperty: AnimatorProviding] ?? [:]
        }
        set {
            objc_setAssociatedObject(self, &ViewAnimationsAssociatedObjectHandle, newValue, objc_AssociationPolicy.OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
}

#endif
