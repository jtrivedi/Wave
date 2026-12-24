//
//  AnimationMode.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

/**
 The mode that determines whether a block should be animated or not.

 The default mode is `animated`, but the `nonAnimated` mode should be used
 when you want to interrupt an existing animation and "snap" to some new values instead.

 The example below animates a circle from left to right.

 ```
 Wave.animate(withSpring: spring, mode: .animated) {
    circle.animator.center = CGPoint(x: 500, y: 100)
 }
 ```

 Suppose while the animation is running, you decide that the circle should snap to its final position.
 ```
 circle.center = CGPoint(x: 500, y: 100)
 ```

 This sets `center` immediately. The running animation overrides it on the next frame.
 The same applies to `circle.animator.center` outside a Wave animation block.

 For this to snap to its final `center` value correctly, use `.nonAnimated`.

 ```
 Wave.animate(withSpring: spring, mode: .nonAnimated) {
    circle.animator.center = CGPoint(x: 500, y: 100)
 }
 ```
 */
public enum AnimationMode {
    /**
     The default mode.
     */
    case animated

    /**
     The `nonAnimated` mode stops the animation and sets the value immediately.

     See the `AnimationMode` overview comment for more information.
     */
    case nonAnimated
}
