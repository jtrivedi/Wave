//
//  AnimatableUIViewProperties.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

#if os(iOS)

import UIKit

public extension UIView {

    /**
     Use the `animator` property to set any animatable properties on a `UIView` in a `Wave.animate` block.

     Example usage:
     ```
     Wave.animate(withSpring: spring) {
        myView.animator.center = CGPoint(x: 100, y: 100)
        myView.animator.alpha = 0.5
     }
     ```

     See ``ViewAnimator`` for a list of supported animatable properties on `UIView`.
     */
    var animator: ViewAnimator {
        get { _animator }
        set { _animator = newValue }
    }
}

/**
 The `ViewAnimator` class contains the supported UIView animatable properties, like `frame`, `center`, `backgroundColor`, and more.

 In a Wave animation block, change these values to create an animation.

 Example usage:
 ```
 Wave.animate(withSpring: .defaultAnimated) {
    myView.animator.center = CGPoint(x: 100, y: 100)
    myView.animator.alpha = 0.5
 }
 ```
 */
public class ViewAnimator {

    // MARK: - Public

    /// The bounds of the attached `UIView`. Reads include the targets of running animations.
    /// Outside a Wave block, editing `bounds.size` leaves the visible origin in place,
    /// and editing `bounds.origin` leaves the visible size in place. Both springs keep running.
    public var bounds: CGRect {
        get { _bounds }
        set { _bounds = newValue }
        _modify {
            // Swift normally writes the entire CGRect back after a component edit.
            // Keep the target-based behavior in blocks, where assignments can stop springs.
            if AnimationController.shared.currentAnimationParameters != nil {
                yield &_bounds
                return
            }
            let before = view.bounds
            var edited = before
            defer {
                if edited.size != before.size { boundsSize = edited.size }
                if edited.origin != before.origin { boundsOrigin = edited.origin }
            }
            yield &edited
        }
    }

    /// The frame of the attached `UIView`.
    public var frame: CGRect {
        get { _frame }
        set { _frame = newValue }
        _modify {
            if AnimationController.shared.currentAnimationParameters != nil {
                yield &_frame
                return
            }
            // Match the frame getter's coordinate space, even when the view is transformed.
            let before = CGRect(aroundPoint: view.center, size: view.bounds.size)
            var edited = before
            defer {
                if edited.size != before.size { boundsSize = edited.size }
                if edited.center != before.center { center = edited.center }
            }
            yield &edited
        }
    }

    /// The origin of the attached `UIView`.
    public var origin: CGPoint {
        get { _origin }
        set { _origin = newValue }
    }

    /// The center of the attached `UIView`.
    public var center: CGPoint {
        get { _center }
        set { _center = newValue }
    }

    /// The background color of the attached `UIView`.
    public var backgroundColor: UIColor {
        get { _backgroundColor }
        set { _backgroundColor = newValue }
    }

    /// The alpha of the attached `UIView`.
    public var alpha: CGFloat {
        get { _alpha }
        set { _alpha = newValue }
    }

    /// The corner radius of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var cornerRadius: CGFloat {
        get { _cornerRadius }
        set { _cornerRadius = newValue }
    }

    /// The border color of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var borderColor: UIColor {
        get { _borderColor }
        set { _borderColor = newValue }
    }

    /// The border width of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var borderWidth: CGFloat {
        get { _borderWidth }
        set { _borderWidth = newValue }
    }

    /// The shadow color of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var shadowColor: UIColor {
        get { _shadowColor }
        set { _shadowColor = newValue }
    }

    /// The shadow opacity of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var shadowOpacity: CGFloat {
        get { _shadowOpacity }
        set { _shadowOpacity = newValue }
    }

    /// The shadow offset of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var shadowOffset: CGSize {
        get { _shadowOffset }
        set { _shadowOffset = newValue }
    }

    /// The shadow radius of the attached `UIView`'s `layer`.
    /// This is a convenience API that forwards to the `CALayer`'s `animator`.
    public var shadowRadius: CGFloat {
        get { _shadowRadius }
        set { _shadowRadius = newValue }
    }

    /// Scale along the view's local axes, applied before rotation. Negative values clamp to zero.
    public var scale: CGPoint {
        get { _scale }
        set { _scale = newValue }
    }

    /// Rotation in radians about the view's anchor point. Positive angles turn clockwise in UIKit.
    /// Angles are absolute and can span multiple turns. Add `2 * .pi` for one more full turn.
    public var rotation: CGFloat {
        get { _rotation }
        set { _rotation = newValue }
    }

    /// Translation in the superview's coordinates, independent of scale and rotation.
    public var translation: CGPoint {
        get { _translation }
        set { _translation = newValue }
    }

    // MARK: - Internal

    weak var view: UIView!
    var lastTransform: (matrix: CGAffineTransform, components: AffineComponents)?

    init(view: UIView) {
        self.view = view
    }

}

#endif
