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

Choose **File → Add Package Dependencies** in Xcode or add Wave to the dependencies in `Package.swift`.

```swift
.package(url: "https://github.com/jtrivedi/Wave", from: "0.3.4")
```

If you clone the repo, you can run the sample app, which contains a few interactive demos to understand what Wave provides.

On supported iPhones, set the Boolean `CADisableMinimumFrameDurationOnPhone` to `true` in your app’s `Info.plist` to request refresh rates above 60 Hz. The system chooses the actual rate. See Apple’s [ProMotion guide](https://developer.apple.com/documentation/quartzcore/optimizing-iphone-and-ipad-apps-to-support-promotion-displays).

### Documentation

There’s a full Wave [documentation site](https://jtrivedi.github.io/Wave/) available for full API and usage documentation.

### Getting Started

Use a block to animate view or layer properties, or use `SpringAnimator` to receive the intermediate values yourself. Start animations on the main thread.

The examples use `WaveSpring`, an alias for `Spring` in this checkout that avoids a name collision with SwiftUI. With the published 0.3.4 package, use `Spring` instead.

#### Block-Based Animation

In a `Wave.animate` block, set properties through the view’s or layer’s `animator`. Wave manages one spring per moving property. This example carries a pan gesture’s velocity into a picture-in-picture view’s release.

```swift
if panGestureRecognizer.state == .ended {

    // Create a spring with some bounciness. `response` affects the animation's duration.
    let animatedSpring = WaveSpring(dampingRatio: 0.68, response: 0.80)

    let gestureVelocity = panGestureRecognizer.velocity(in: view)

    Wave.animate(withSpring: animatedSpring, gestureVelocity: gestureVelocity) {
        pipView.animator.center = pipViewDestination
        pipView.animator.scale = CGPoint(x: 1.1, y: 1.1)
    }
}
```

You can change a moving view’s `center` at any time. Wave carries the current velocity into the new motion.

Pass `gestureVelocity` in points per second to give the center a release velocity. This also applies to `origin` and the position of `frame`, which use `center`. Bounds, scale, translation and layer properties keep their own velocities. A moving center can take a new velocity even when the destination is unchanged.

##### Immediate writes

Outside a block, `pipView.animator.center = point` takes effect immediately, just like `pipView.center = point`. If a spring is already moving the view, it continues along its original path on the next frame. During that interval, `pipView.center` is the temporary position and `pipView.animator.center` still reports the spring’s destination.

To stop the spring and keep the new position, write through `animator` inside a `.nonAnimated` block. This also works when the new position equals the spring’s destination. Neither kind of immediate write starts a display link.

```swift
Wave.animate(withSpring: .defaultAnimated, mode: .nonAnimated) {
    pipView.animator.center = pipViewDestination
    pipView.animator.scale = CGPoint(x: 1, y: 1)
    pipView.layer.animator.cornerRadius = 12
}
```

Wave disables implicit Core Animation actions while running animation blocks, property updates and callbacks, then restores the surrounding transaction.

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
* `translation`
* `shadowColor/radius/offset/opacity`
* `borderColor/borderWidth`

#### Property-Based Animation

Use `SpringAnimator` to drive a custom effect. Here the view controller draws the path of a moving point as it settles.

```swift
let positionAnimator = SpringAnimator<CGPoint>(
    spring: .defaultAnimated,
    value: pipView.center,
    target: pipViewDestination
)
positionAnimator.velocity = panGestureRecognizer.velocity(in: view)
positionAnimator.valueChanged = { [weak self] location in
    self?.drawPathPoint(at: location)
}
positionAnimator.start()
```

`start()` publishes the current value synchronously. A running spring then publishes once per delivered frame. If you change its spring or position, or supply a release velocity, call `start()` to give that motion a full settling window even at the same target. Repeating `start()` with no changes keeps the original timing. Setting a different `target` redirects the spring and preserves velocity. An immediate `stop()` freezes a running spring and clears its velocity. Use `stop(immediately: false)` to let it settle around its current position with its existing momentum.

##### Completion Blocks

`Wave.animate` reports one result for the entire block. A successful block waits for all its moving properties. Empty, unchanged and immediate blocks complete after the outermost block has applied its writes, before that call returns.

```swift
Wave.animate(withSpring: WaveSpring.defaultAnimated) {
    myView.animator.backgroundColor = .systemBlue
} completion: { finished, retargeted in
    print(finished, retargeted)
}
```

| `finished` | `retargeted` | Result |
|---|---|---|
| `true` | `false` | All requested work finished. |
| `false` | `true` | Another Wave block interrupted at least one participating property. Other properties can continue. |
| `false` | `false` | A participating view or layer was released before completion. |

A standalone `SpringAnimator` reports `.retargeted(from:to:)` and `.finished(at:)` events. Its finish callback sees `.ended` and zero velocity. You can set a new target and velocity and call `start()` inside the callback.

### Example Code

Exploring the provided sample app is a great way to get started with Wave.

Simply open the `Wave-Sample` Xcode project and hit “Run”. The full source code for the Picture-in-Picture demo is available there, too!

### Acknowledgements

Special thanks to [Ben Oztalay](https://github.com/boztalay) for helping architect the underlying physics of Wave!
