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

    // MARK: - Block-Based Animation

    /**
     Performs animations based on the `Spring` value provided.
     
     Wave disables implicit Core Animation actions while running the animations and completion closures.
     This includes direct layer writes inside either closure. The caller's transaction settings are restored afterward.

     Use `ViewAnimator` or `LayerAnimator` to select properties for spring animation.

     ```swift
     let box = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
     view.addSubview(box)
     box.backgroundColor = .systemGreen
     
     Wave.animate(withSpring: WaveSpring(dampingRatio: 0.6, response: 1.2)) {
        // Animate some `UIView` properties
        box.animator.center = view.center
        box.animator.backgroundColor = .systemBlue

        // And one on `CALayer`
        box.layer.animator.cornerRadius = 10.0
     }
     ```
     
     - parameter spring: The spring used to move each property toward its target.
     - parameter mode: Use `.nonAnimated` to apply the changes immediately and stop
       any spring on the properties you write. Outside a block, an immediate write
       leaves a running spring and its completion intact.
     - parameter gestureVelocity: Optional release velocity in points per second for the view's center.
       Setting `origin` or the position of `frame` also updates `center`. Supplying a velocity
       to a moving center starts a fresh settling interval even when its target is unchanged.
       Bounds, scale, translation and layer properties keep their own velocities.
     
     - parameter animations: Changes to apply through each view or layer's `animator`.
     - parameter completion: Called once with `(true, false)` when all participating properties finish.
       An interruption reports `(false, true)`. Loss of a participating view or layer reports
       `(false, false)` on the next update. Empty and immediate blocks complete after the
       outermost block has applied its writes and before that call returns.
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
