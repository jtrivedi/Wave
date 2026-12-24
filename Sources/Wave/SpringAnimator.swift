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
    public private(set) var state: AnimatorState = .inactive {
        didSet {
            switch (oldValue, state) {
            case (.inactive, .running), (.ended, .running):
                beginRun()
                startID = runID

            default:
                break
            }
        }
    }

    /**
     The spring model that determines the animation's motion.
     */
    public var spring: Spring {
        didSet {
            if state == .running, spring != oldValue {
                hasNewInputs = true
            }
        }
    }

    /**
     The _current_ value of the animation. This value will change as the animation executes.
     
     `value` needs to be set to a non-nil value before the animation can start.
     */
    public var value: T.ValueType? {
        get { currentValue }
        set {
            if state == .running, newValue != currentValue { hasNewInputs = true }
            currentValue = newValue
        }
    }

    /**
     The current target value of the animation.
     
     You may modify this value while the animation is in-flight to "retarget" to a new target value.
     */
    public var target: T.ValueType? {
        didSet {
            guard let oldValue = oldValue, let newValue = target else {
                return
            }

            if oldValue == newValue {
                return
            }

            if state == .running {
                beginRun()

                notify(.retargeted(from: oldValue, to: newValue))
            }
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
            if state == .running { hasNewInputs = true }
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

    // Integration advances these directly. Only client edits before start()
    // should renew the settling window at an unchanged destination.
    private var currentValue: T.ValueType?
    private var currentVelocity: T.VelocityType
    private var hasNewInputs = false

    private var removeFromOwner: (() -> Void)?
    private var group: AnimationController.AnimationGroup?

    // Settlement and motion use the same elapsed time, even if the display skips a refresh.
    var runningTime: TimeInterval?
    private var previousFrameTarget: TimeInterval?
    // Retargets renew settlement. Only a transition into running replaces a scheduled start.
    private(set) var runID: UInt64 = 0
    private(set) var startID: UInt64 = 0

    private func beginRun() {
        hasNewInputs = false
        runID &+= 1
        runningTime = 0
        previousFrameTarget = nil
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

        if state == .running, hasNewInputs { beginRun() }
        AnimationController.shared.runPropertyAnimation(self)
    }

    // Only Wave's geometry setters can prove the zero-time value is already on screen.
    // Public start() must still publish, including on a running spring.
    func startProperty(at currentValue: T.ValueType) {
        guard mode == .animated, spring.response > 0, !integralizeValues,
              value == currentValue, (runningTime ?? 0) < settlingTime else {
            start()
            return
        }
        state = .running
        AnimationController.shared.updateScheduling(for: self)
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
        previousFrameTarget = nil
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

    // Property getters expose the destination. An equal destination still needs
    // a write for a temporary value, an explicit stop or new motion settings.
    var needsCurrentTargetUpdate: Bool {
        guard state == .running else { return false }
        guard let settings = AnimationController.shared.currentAnimationParameters,
              settings.mode == .animated else { return true }
        return spring != settings.spring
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

    func configure(
        withSettings settings: AnimationController.AnimationParameters,
        target: T.ValueType,
        velocity: T.VelocityType? = nil
    ) {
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
        // Equal targets reach this point for a new spring or gesture velocity.
        // A change of destination starts its own settling window in target.didSet.
        if state == .running, mode == .animated, self.target == target {
            beginRun()
        }
        self.target = target
    }

    func reset(preservingVelocity: Bool = false) {
        runningTime = nil
        previousFrameTarget = nil
        if !preservingVelocity {
            currentVelocity = .zero
        }
        self.state = .inactive
    }

    // Use the nominal interval for a new run. Subsequent presentation targets include
    // missed refreshes. A long suspension must not trigger unbounded work on resume.
    private func frameAdvance(
        dt: TimeInterval,
        frameTarget: TimeInterval?
    ) -> (duration: TimeInterval, steps: Int, stepSize: TimeInterval)? {
        guard dt.isFinite, dt >= 0 else { return nil }
        guard dt > 0 else { return frameTarget == nil ? (0, 1, 0) : nil }

        var duration = dt
        if let target = frameTarget {
            guard target.isFinite else { return nil }
            if let previous = previousFrameTarget {
                guard target != previous else { return nil }
                // A reset display clock starts a new timeline.
                if target > previous { duration = target - previous }
            }
        }
        previousFrameTarget = frameTarget

        // Keep the regular cadence at 60–120 Hz, with at most 30 steps per callback.
        duration = min(duration, 0.25)
        let stepLimit = min(1.0 / 60, max(dt, 1.0 / 120))
        // Rounding noise in the timestamps must not split ordinary frames in two.
        let steps = max(1, Int(ceil(duration / stepLimit - 1e-6)))
        return (duration, steps, stepLimit)
    }

    func updateAnimation(dt: TimeInterval, frameTarget: TimeInterval? = nil) {
        guard let value = value, let target = target else {
            reset()
            return
        }

        self.state = .running
        let isAnimated = spring.response > .zero && mode != .nonAnimated
        if isAnimated {
            guard let advance = frameAdvance(dt: dt, frameTarget: frameTarget) else { return }
            runningTime? += advance.duration
            var position = value
            var speed = velocity
            // Preserve regular steps and apply any fractional remainder last.
            for index in 0..<advance.steps {
                let step = index == advance.steps - 1
                    ? advance.duration - Double(index) * advance.stepSize
                    : advance.stepSize
                (position, speed) = T.updateValue(spring: spring, value: position, target: target, velocity: speed, dt: step)
            }
            currentValue = position
            currentVelocity = speed
        } else {
            currentValue = target
            currentVelocity = .zero
        }

        // A caller can edit a running animator without calling start(). Once a
        // frame consumes those inputs, a later start() should keep the elapsed time.
        hasNewInputs = false

        // Publish only the final result, however many simulation steps the frame needed.
        let animationFinished = !isAnimated || (runningTime ?? 0) >= settlingTime
        let frameRunID = runID

        if animationFinished {
            currentValue = target
        }

        if let value = self.value {
            let callbackValue = integralizeValues ? value.scaledIntegral : value
            valueChanged?(callbackValue)
        }

        // valueChanged can retarget or restart this animator, even at the same target.
        if animationFinished, runID == frameRunID, self.target == target {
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
