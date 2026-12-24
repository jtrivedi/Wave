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
            completion?(.retargeted(from: old, to: new))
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

     During `.finished`, the animator is `.ended` with zero velocity and can be restarted.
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

    private var group: AnimationController.AnimationGroup?

    var runningTime: TimeInterval?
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
        hasPendingEdits = false
    }

    /**
     Creates a new animation with a given `Spring`, and optionally, an initial and target value.
     While `value` and `target` are optional in the initializer, they must be set to non-nil values before the animation can start.
     
     If either value is nil on an update, the animation is cancelled without a completion event.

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
     Starts the animation with its current `value`, `target`, and `velocity`.
     While running, `start()` publishes the current value. It restarts the clock if you
     changed the spring or position or supplied a velocity since the last update.
     */
    public func start() {
        precondition(value != nil, "Animation must have a non-nil `value` before starting.")
        precondition(target != nil, "Animation must have a non-nil `target` before starting.")
        if state != .running || hasPendingEdits { beginRun() }
        AnimationController.shared.runPropertyAnimation(self)
    }

    /**
     Stops the animation at the current value.

     An immediate stop clears the velocity and keeps the target. Passing `false`
     retargets a running spring to its current value and lets it settle.
     */
    public func stop(immediately: Bool = true) {
        guard state == .running else { return }
        if immediately {
            finish(at: value)
        } else {
            self.target = self.value
        }
    }

    private func finish(at value: T.ValueType?) {
        guard state == .running else { return }

        // The completion can start the next run synchronously. Finish this one first.
        runningTime = nil
        currentVelocity = .zero
        state = .ended

        let finishedGroup = group
        group = nil
        if let value = value {
            completion?(.finished(at: value))
        }
        finishedGroup?.finish(id)
    }

    // A missing input cancels the run without a .finished event.
    func cancel() {
        runningTime = nil
        currentVelocity = .zero
        state = .inactive

        let cancelledGroup = group
        group = nil
        cancelledGroup?.cancel()
    }

    /**
     How long the animation will take to complete, based off its `spring` property.
     
     Note: This is useful for debugging purposes only. Do not use `settlingTime` to determine the animation's progress.
     */
    public var settlingTime: TimeInterval {
        spring.settlingDuration
    }

    func configure(withSettings settings: AnimationController.AnimationParameters) {
        if group !== settings.group {
            group?.retarget()
            group = settings.group
            group?.add(id)
        }
        self.mode = settings.mode
        self.spring = settings.spring
    }

    func updateAnimation(dt: TimeInterval) {
        guard var position = value, let target = target else {
            cancel()
            return
        }

        if state != .running { beginRun() }
        let animated = mode == .animated && spring.response > 0
        if animated {
            runningTime? += dt
            (position, currentVelocity) = T.updateValue(spring: spring, value: position, target: target, velocity: velocity, dt: dt)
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
