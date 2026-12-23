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

 To stop a moving property at its destination, use `.nonAnimated` or set
 `circle.animator.center` outside a block. Writing directly to `circle.center`
 leaves the spring running and it can overwrite the value on the next frame.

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
