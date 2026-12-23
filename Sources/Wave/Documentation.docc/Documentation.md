# Wave

Wave is a spring-based animation library for iOS, iPadOS and macOS.

The core feature of Wave is that all animations are _re-directable_, meaning that you can change the animation's target value in-flight, and it will gracefully start animating to the new target.

In this checkout, `WaveSpring` is a public alias for `Spring`. On release 0.3.4 use `Spring`.

#### Example Usage

```swift
// `dampingRatio` determines how "bouncy" the animation will be,
//  while `response` determines its speed.
let bouncySpring = WaveSpring(dampingRatio: 0.60, response: 0.80)

Wave.animate(withSpring: bouncySpring) {
    myView.animator.scale = CGPoint(x: 1.5, y: 1.5)
}
```

Use a standalone animator to receive each intermediate value.

```swift
let scaleAnimation = SpringAnimator<CGFloat>(spring: bouncySpring)
scaleAnimation.value = 1.0
scaleAnimation.target = 1.5

scaleAnimation.valueChanged = { springValue in
    myView.transform = CGAffineTransform(scaleX: springValue, y: springValue)
}

scaleAnimation.start()
```

#### Installation

Choose **File → Add Package Dependencies** in Xcode or add Wave to the dependencies in `Package.swift`.

```swift
.package(url: "https://github.com/jtrivedi/Wave", from: "0.3.4")
```

