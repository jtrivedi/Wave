<p align="center">
    <img width="400" src="./Assets/Logo.png">
</p>

## Wave

Wave is a spring-based animation engine for iOS, iPadOS, and macOS. It makes it easy to create fluid, interactive, and interruptible animations that feel great.

Wave has no external dependencies, and can be easily dropped into existing UIKit, SwiftUI, or AppKit based projects and apps.

The core feature of Wave is that all animations are _re-targetable_, meaning that you can change an animation’s destination value in-flight, and the animation will gracefully _redirect_ to that new value.

- [Understanding Retargeting](#understanding-retargeting)
- [Installation](#installation)
- [Documentation](#documentation)
- [Getting Started](#getting-started)
    - [Block-Based Animation](#block-based-animation)
    - [Property-Based Animation](#property-based-animation)
- [Example Code](#example-code)

#### Understanding Retargeting

Consider these demos of the iOS Picture-in-Picture feature. The screen on the left is created with standard UIKit animations, and the one on the right is created with Wave.

Though both are “interruptible”, the Wave-based implementation handles the interruption much better, and fluidly _arcs_ to its new destination. The UIKit animation feels stiff and jerky in comparison.

At its core, [retargeting](https://developer.apple.com/videos/play/wwdc2018/803/) is the process of preserving an animation’s velocity even as its target changes, which Wave does automatically.

![Demo](./Assets/Retargeting.gif)


### Installation

In Xcode, choose **File → Add Package Dependencies** and paste the URL below.

```text
https://github.com/jtrivedi/Wave
```

In `Package.swift`, add Wave to your package’s `dependencies` array.

```swift
.package(url: "https://github.com/jtrivedi/Wave", from: "0.4.0")
```

If you clone the repo, you can run the sample app, which contains a few interactive demos to understand what Wave provides.

To enable ProMotion animations at up to 120 Hz on supported iPhones, set `CADisableMinimumFrameDurationOnPhone` to `true` in your app’s `Info.plist`.

### Documentation

There’s a full Wave [documentation site](https://jtrivedi.github.io/Wave/) available for full API and usage documentation.

### Getting Started

There are two ways you can interact with Wave, depending on your needs: the block-based and property-based animations:

#### Block-Based Animation

The easiest way to get started is by using Wave’s block-based APIs that resemble the `UIView.animateWithDuration()` APIs.

This API lets you animate several common UIView and CALayer properties, like `frame`, `center`, `scale`, `backgroundColor`, and more.

For these supported properties, Wave will create, manage, and execute the required spring animations under-the-hood.

For example, animating the above PiP view to its final destination is extremely simple:

```swift
if panGestureRecognizer.state == .ended {

    // Create a spring with some bounciness. `response` affects the animation's duration.
    let animatedSpring = Spring(dampingRatio: 0.68, response: 0.80)

    // Get the gesture's lift-off velocity, and pass it into the Wave animation.
    let gestureVelocity = panGestureRecognizer.velocity(in: view)

    Wave.animate(withSpring: animatedSpring, gestureVelocity: gestureVelocity) {
        // Update animatable properties on the view's `animator` property, _not_ the view itself.
        pipView.animator.center = pipViewDestination     // Some target CGPoint that you calculate.
        pipView.animator.scale = CGPoint(x: 1.1, y: 1.1)
    }
}
```

Note that at _any_ time, you can _retarget_ the view’s `center` property to somewhere else, and it’ll gracefully animate.

Outside a block, writing to `view.animator.center` updates the view immediately. A running spring continues on the next frame. To stop it at the new position, make the same assignment inside a `.nonAnimated` block.

##### Supported Animatable Properties

The block-based API currently supports animating the following properties. For other properties, you can use the property-based animation API below.

* `frame`
* `bounds`
* `center`
* `origin`
* `alpha`
* `backgroundColor`
* `cornerRadius`
* `scale`
* `rotation` (radians)
* `translation`
* `shadowColor/radius/offset/opacity`
* `borderColor/borderWidth`

##### Combining transforms

Wave scales a view along its local axes, rotates it around its anchor point, then translates it in the superview’s coordinates. You can write the properties in any order.

```swift
Wave.animate(withSpring: .defaultAnimated) {
    card.animator.rotation = .pi / 2
    card.animator.scale = CGPoint(x: 2, y: 1)
    card.animator.translation = CGPoint(x: 30, y: 0)
}
```

This doubles the card’s width, turns it 90° clockwise, and moves it 30 points to the right. Rotation uses absolute angles in radians. Use `card.animator.rotation += 2 * .pi` for another full turn.

#### Property-Based Animation

Use a `SpringAnimator` directly to animate a custom property or to read the spring’s value on every frame.

For example, to draw the orange path of the PiP demo, we need to know the value of every `CGPoint` from the view’s initial center, to its destination center:

```swift
// When the gesture ends, create a `CGPoint` animator from the PiP view's initial center, to its target.
// The `valueChanged` callback provides the intermediate locations of the callback, allowing us to draw the path.

let positionAnimator = SpringAnimator<CGPoint>(spring: animatedSpring)
positionAnimator.value = pipView.center       // The presentation value
positionAnimator.target = pipViewDestination  // The target value
positionAnimator.velocity = gestureVelocity

positionAnimator.valueChanged = { [weak self] location in
    self?.drawPathPoint(at: location)
}

positionAnimator.start()
```



##### Completion Blocks

A `Wave.animate` completion runs once for the whole block. `finished` is true when all its properties finish. A retarget sets `retargeted` to true instead. If an animated view or layer is deallocated before its animation finishes, both flags are false. The remaining animations continue.

A standalone `SpringAnimator` reports `.finished(at:)` and `.retargeted(from:to:)` events.

```swift
Wave.animate(withSpring: Spring.defaultAnimated) {
    myView.animator.backgroundColor = .systemBlue
} completion: { finished, retargeted in
    print(finished, retargeted)
}
```

### Example Code

Exploring the provided sample app is a great way to get started with Wave.

Simply open the `Wave-Sample` Xcode project and hit “Run”. The full source code for the Picture-in-Picture demo is available there, too!

### Acknowledgements

Special thanks to [Ben Oztalay](https://github.com/boztalay) for helping architect the underlying physics of Wave!
