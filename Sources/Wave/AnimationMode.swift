//
//  AnimationMode.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

/**
 Controls whether a block animates or applies its changes immediately.

 ```swift
 Wave.animate(withSpring: spring) {
     circle.animator.center = CGPoint(x: 500, y: 100)
 }
 ```

 A write to `circle.animator.center` outside a block takes effect immediately.
 A running spring keeps its destination and resumes on the next frame.
 Use `.nonAnimated` to stop the spring and keep the assigned position.

 ```swift
 Wave.animate(withSpring: spring, mode: .nonAnimated) {
     circle.animator.center = CGPoint(x: 500, y: 100)
 }
 ```
 */
public enum AnimationMode {
    /// Move to the target using the supplied spring.
    case animated

    /// Apply the target synchronously and interrupt any existing motion for this property.
    case nonAnimated
}
