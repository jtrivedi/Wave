//
//  SpringAnimator.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import QuartzCore

public class SpringAnimator<T: SpringInterpolatable>: AnimatorProviding {

    public enum Event {
        /**
         Indicates the animation has fully completed.
         */
        case finished(at: T.ValueType)

        /**
         Indicates that the animation's `target` value was changed in-flight (i.e. while the animation was running).
         
         - parameter from: The previous `target` value of the animation.
         - parameter to: The new `target` value of the animation.
         */
        case retargeted(from: T.ValueType, to: T.ValueType)
    }

    /**
     A unique identifier for the animation.
     */
    public let id = UUID()

    /**
     The execution state of the animation (`inactive`, `running`, or `ended`).
     */
    public internal(set) var state: AnimatorState = .inactive

    /**
     The spring model that determines the animation's motion.
     */
    public var spring: Spring {
        didSet {
            if spring != oldValue { hasPendingEdits = true }
        }
    }

    /**
     The _current_ value of the animation. This value will change as the animation executes.
     
     `value` needs to be set to a non-nil value before the animation can start.
     */
    public var value: T.ValueType? {
        get { currentValue }
        set {
            if newValue != currentValue { hasPendingEdits = true }
            currentValue = newValue
        }
    }

    /**
     The current target value of the animation.
     
     You may modify this value while the animation is in-flight to "retarget" to a new target value.
     */
    public var target: T.ValueType? {
        didSet {
            guard state == .running, let old = oldValue, let new = target, old != new else { return }
            beginRun()
            notify(.retargeted(from: old, to: new))
        }
    }

    /**
     The current velocity of the animation.
     
     If animating a view's `center` or `frame` with a gesture, you may want to set `velocity` to the gesture's final velocity on touch-up.
     */
    public var velocity: T.VelocityType {
        get { currentVelocity }
        set {
            // Supplying a velocity, including zero, is an explicit handoff.
            hasPendingEdits = true
            currentVelocity = newValue
        }
    }

    /**
     The callback block to call when the animation's `value` changes as it executes. Use the `currentValue` to drive your application's animations.
     */
    public var valueChanged: ((_ currentValue: T.ValueType) -> Void)?

    /**
     The completion block to call when the animation either finishes, or "re-targets" to a new target value.

     Wave disables implicit Core Animation actions during both `valueChanged` and `completion`.
     A `.finished` callback observes the animator in `.ended` with zero velocity.
     You can set a new target and velocity, then call `start()` from the callback.
     */
    public var completion: ((_ event: Event) -> Void)?

    /**
     The animation's `mode`. If set to `.nonAnimated`, the animation will snap to the target value when run.
     */
    public var mode: AnimationMode = .animated

    /**
     Whether the values returned in `valueChanged` should be integralized to the screen's pixel boundaries.
     This helps prevent drawing frames between pixels, causing aliasing issues.
     
     Note: Enabling `integralizeValues` effectively quantizes `value`, so don't use this for values that are supposed to be continuous.
     */
    public var integralizeValues: Bool = false

    // Only client edits since the last frame renew the clock on start().
    private var currentValue: T.ValueType?
    private var currentVelocity: T.VelocityType
    private var hasPendingEdits = false

    private var removeFromOwner: (() -> Void)?
    private var group: AnimationController.AnimationGroup?

    // Settlement and motion use the same elapsed time, even if the display skips a refresh.
    var runningTime: TimeInterval?
    private var previousFrameTarget: TimeInterval?
    private(set) var runID: UInt64 = 0
    private(set) var startID: UInt64 = 0

    private func beginRun() {
        runID &+= 1
        // A retarget restarts the clock but keeps its place in the current display tick.
        if state != .running {
            state = .running
            startID = runID
        }
        runningTime = 0
        previousFrameTarget = nil
        hasPendingEdits = false
    }

    /**
     Creates a new animation with a given `Spring`, and optionally, an initial and target value.
     While `value` and `target` are optional in the initializer, they must be set to non-nil values before the animation can start.
     
     If an update arrives while either input is nil, the run is cancelled without a
     completion event. Its elapsed time and velocity are cleared before reuse.

     - parameter spring: The spring model that determines the animation's motion.
     - parameter value: The initial, starting value of the animation.
     - parameter target: The target value of the animation.
     */
    public init(spring: Spring, value: T.ValueType? = nil, target: T.ValueType? = nil) {
        self.currentValue = value
        self.target = target
        self.currentVelocity = .zero

        self.spring = spring
    }

    /**
     Starts the animation. Restarting an ended animator begins a fresh run
     with its current `value`, `target`, and `velocity`.

     On a running animator, calling `start()` after changing the spring or position,
     or supplying a velocity, gives the new motion a full settling window. A repeated
     `start()` without new inputs publishes the current value and keeps the clock.
     */
    public func start() {
        precondition(value != nil, "Animation must have a non-nil `value` before starting.")
        precondition(target != nil, "Animation must have a non-nil `target` before starting.")
        start(displayedValue: nil)
    }

    func start(displayedValue: T.ValueType?) {
        if state != .running || hasPendingEdits { beginRun() }

        // Geometry setters can skip the initial write when the value is already on screen.
        let controller = AnimationController.shared
        if displayedValue != value || integralizeValues || mode == .nonAnimated ||
            spring.response == 0 || (runningTime ?? 0) >= settlingTime {
            controller.withoutImplicitAnimations {
                updateAnimation(dt: .zero)
            }
        }

        // The initial callback can stop this run or start another one.
        controller.updateAnimationList(for: self)
    }

    /**
     Stops the animation at the current value.

     Only a running animation can be stopped. An immediate stop clears the
     velocity and leaves the target unchanged. A deferred stop retargets the
     spring to its current value and lets it settle with its existing velocity.
     */
    public func stop(immediately: Bool = true) {
        guard state == .running else { return }
        if immediately {
            finish(at: value)
        } else {
            self.target = self.value
        }
    }

    private func notify(_ event: Event) {
        guard let completion = completion else { return }
        // Retargets and explicit stops can happen outside a display update.
        AnimationController.shared.withoutImplicitAnimations {
            completion(event)
        }
    }

    private func finish(at value: T.ValueType?) {
        guard state == .running else { return }

        // The completion can start the next run synchronously. Finish this one first.
        runningTime = nil
        currentVelocity = .zero
        self.state = .ended

        let finishedGroup = group
        group = nil
        removeFromOwner?()
        if let value = value {
            notify(.finished(at: value))
        }
        finishedGroup?.finish(id)
    }

    /**
     How long the animation will take to complete, based off its `spring` property.
     
     Note: This is useful for debugging purposes only. Do not use `settlingTime` to determine the animation's progress.
     */
    public var settlingTime: TimeInterval {
        spring.settlingDuration
    }

    // The controller retains the spring while it runs. Its view or layer can go
    // away sooner, even when a client keeps the public animator proxy alive.
    func bind<Owner: AnyObject>(
        to owner: Owner,
        update: @escaping (Owner, T.ValueType) -> Void,
        remove: @escaping (Owner) -> Void
    ) {
        valueChanged = { [weak owner, weak self] value in
            guard let owner = owner else {
                self?.cancelPropertyAnimation()
                return
            }
            update(owner, value)
        }
        // Property cleanup only runs on finish. Installing it as a public
        // completion would open a client transaction on every gesture retarget.
        removeFromOwner = { [weak owner] in
            if let owner = owner { remove(owner) }
        }
    }

    private func cancelPropertyAnimation() {
        let cancelledGroup = group
        group = nil
        reset()
        cancelledGroup?.cancel()
    }

    func animate(
        to target: T.ValueType,
        with settings: AnimationController.AnimationParameters,
        velocity: T.VelocityType? = nil,
        displayedValue: T.ValueType? = nil
    ) {
        // A repeated animated write leaves the original run and its completion alone.
        if state == .running, self.target == target, settings.mode == .animated,
           spring == settings.spring, velocity == nil {
            return
        }

        if group !== settings.group {
            group?.retarget()
            group = settings.group
            group?.add(id)
        }
        self.mode = settings.mode
        self.spring = settings.spring
        if let velocity = velocity {
            self.velocity = velocity
        }
        self.target = target
        start(displayedValue: displayedValue)
    }

    func reset() {
        runningTime = nil
        currentVelocity = .zero
        state = .inactive
    }

    // The first frame uses the display interval. Later frames include any missed refreshes.
    private func frameDuration(dt: TimeInterval, frameTarget: TimeInterval?) -> TimeInterval? {
        guard dt.isFinite, dt >= 0 else { return nil }
        if dt == 0 { return frameTarget == nil ? 0 : nil }

        var elapsed = dt
        if let target = frameTarget {
            guard target.isFinite, target != previousFrameTarget else { return nil }
            if let previous = previousFrameTarget, target > previous {
                elapsed = target - previous
            }
        }
        previousFrameTarget = frameTarget
        return min(elapsed, 0.25) // Bound the work after a long suspension.
    }

    func updateAnimation(dt: TimeInterval, frameTarget: TimeInterval? = nil) {
        guard var position = value, let target = target else {
            reset()
            return
        }

        if state != .running { beginRun() }
        let animated = mode == .animated && spring.response > 0
        if animated {
            guard let elapsed = frameDuration(dt: dt, frameTarget: frameTarget) else { return }
            runningTime? += elapsed

            // Count whole steps plus any remainder, ignoring timestamp rounding.
            let interval = clip(value: dt, lower: 1.0 / 120, upper: 1.0 / 60)
            let steps = max(1, Int(ceil(elapsed / interval - 1e-6)))
            var speed = velocity
            for index in 0..<steps {
                let step = index == steps - 1 ? elapsed - Double(index) * interval : interval
                (position, speed) = T.updateValue(spring: spring, value: position, target: target, velocity: speed, dt: step)
            }
            currentVelocity = speed
        } else {
            currentVelocity = .zero
        }

        let finished = !animated || (runningTime ?? 0) >= settlingTime
        let result = finished ? target : position
        currentValue = result
        hasPendingEdits = false

        // A callback can restart or retarget the spring before this frame returns.
        let frameRunID = runID
        valueChanged?(integralizeValues ? result.scaledIntegral : result)
        if finished, runID == frameRunID, self.target == target {
            finish(at: target)
        }
    }
}

extension SpringAnimator: CustomStringConvertible {
    public var description: String {
"""
SpringAnimator<\(T.self)>(
    uuid: \(id)
    groupUUID: \(String(describing: group?.id))

    state: \(state)

    value: \(String(describing: value))
    target: \(String(describing: target))
    velocity: \(String(describing: velocity))

    mode: \(mode)
    integralizeValues: \(integralizeValues)

    callback: \(String(describing: valueChanged))
    completion: \(String(describing: completion))
)
"""
    }
}
