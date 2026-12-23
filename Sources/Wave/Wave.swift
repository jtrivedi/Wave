//
//  Wave.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation
import QuartzCore

public class Wave {

    // MARK: - Block-Based Animation

    /**
     Performs animations based on the `Spring` value provided.
     
     Wave disables implicit Core Animation actions while running the animations and completion closures.
     This includes direct layer writes inside either closure. The caller's transaction settings are restored afterward.

     **Note**: For animations to work correctly, you must set values on the view's `animator`, not just the view itself. For example, to animate a view's alpha, use `myView.animator.alpha = 1.0` instead of `myView.alpha = 1.0`.
     
     For a full list of the various `UIView` and `CALayer` animatable properties that Wave supports, see `ViewAnimator` and `LayerAnimator`.
     
     **Example Usage:**
     ```
     let box = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
     view.addSubview(box)
     box.backgroundColor = .systemMint
     
     Wave.animateWith(spring: Spring(dampingRatio: 0.6, response: 1.2)) {
        // Animate some `UIView` properties
        box.animator.center = view.center
        box.animator.backgroundColor = .systemBlue

        // And one on `CALayer`
        box.layer.animator.cornerRadius = 10.0
     }
     ```
     
     - parameter spring: The `Spring` used to determine the timing curve and duration of the animation. See the initializer `Spring(dampingRatio:response:mass)` for more information on how to choose relevant spring values.
     
     - parameter mode: _Optional_. Determines if the `animations` block will be run with animation (default), or non-animatedly. See `AnimationMode` for information on when to use a non-animated mode.
     
     - parameter gestureVelocity: Optional release velocity in points per second for the view's center.
       Setting `origin` or the position of `frame` also updates `center`. Supplying a velocity
       to a moving center starts a fresh settling interval even when its target is unchanged.
       Bounds, scale, translation and layer properties keep their own velocities.
     
     - parameter animations: A block containing the changes to your views' animatable properties. Note that for animations to work correctly, you must set values on the view's `animator`, not just the view itself. For example, to animate a view's alpha, use `myView.animator.alpha = 1.0` instead of `myView.alpha = 1.0`.
     
     - parameter completion: Called once after every property finishes, or with (false, true) if another block retargets a participating property. If a view or layer is deallocated during the animation, the block reports (false, false) on the next update. Multiple writes to one property in this block share a single completion. Empty and immediate blocks complete after the enclosing animation blocks finish their writes, before the outermost call returns.
     */
    public static func animate(
        withSpring spring: Spring,
        mode: AnimationMode = .animated,
        gestureVelocity: CGPoint? = nil,
        animations: (() -> Void),
        completion: ((_ finished: Bool, _ retargeted: Bool) -> Void)? = nil) {
            precondition(Thread.isMainThread)

            let settings = AnimationController.AnimationParameters(
                group: completion.map(AnimationController.AnimationGroup.init),
                spring: (mode == .nonAnimated) ? .defaultNonAnimated : spring,
                mode: (spring.response == 0) ? .nonAnimated : mode,
                gestureVelocity: gestureVelocity
            )

            AnimationController.shared.runAnimationBlock(settings: settings, animations: animations)
    }
}
