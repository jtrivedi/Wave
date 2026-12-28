//
//  Wave.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation
import QuartzCore

/// Animates supported view and layer properties on the main thread.
public class Wave {

    /// The same spring as `WaveSpring`, available as `Wave.Spring` alongside SwiftUI.
    public typealias Spring = WaveSpring

    // MARK: - Block-Based Animation

    /**
     Performs animations based on the `Spring` value provided.
     
     **Note**: For animations to work correctly, you must set values on the view's `animator`, not just the view itself. For example, to animate a view's alpha, use `myView.animator.alpha = 1.0` instead of `myView.alpha = 1.0`.

     For a full list of the various `UIView` and `CALayer` animatable properties that Wave supports, see `ViewAnimator` and `LayerAnimator`.

     Wave disables implicit Core Animation actions in both the animations and completion blocks.

     ```
     let box = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
     view.addSubview(box)
     box.backgroundColor = .systemGreen
     
     Wave.animate(withSpring: Spring(dampingRatio: 0.6, response: 1.2)) {
        // Animate some `UIView` properties
        box.animator.center = view.center
        box.animator.backgroundColor = .systemBlue

        // And one on `CALayer`
        box.layer.animator.cornerRadius = 10.0
     }
     ```
     
     - parameter spring: The `Spring` used to determine the timing curve and duration of the animation. See the initializer `Spring(dampingRatio:response:mass:)` for more information on how to choose relevant spring values.
     
     - parameter mode: _Optional_. Use `.nonAnimated` to apply the changes immediately and stop existing motion on those properties. See `AnimationMode`.

     - parameter gestureVelocity: _Optional_. The gesture's release velocity in points per second, applied to the view's `center` (including changes through `origin` or `frame`).
       Supplying a velocity starts a fresh settling interval even if the center's target is unchanged.

     - parameter animations: A block containing the changes to your views' animatable properties.

     - parameter completion: Called once with `(true, false)` when all properties finish, `(false, true)` on retarget,
       or `(false, false)` if an animated view or layer is deallocated before finishing.
       Empty and immediate blocks complete after the outermost block applies its changes.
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
