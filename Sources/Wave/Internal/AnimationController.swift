//
//  AnimationController.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation
import QuartzCore

#if os(iOS)
import UIKit
typealias DisplayLinkProvider = CADisplayLinkProvider
#elseif os(macOS)
import AppKit
import CoreVideo
typealias DisplayLinkProvider = CVDisplayLinkProvider
#endif

internal class AnimationController {

    static let shared = AnimationController()

    lazy var displayLinkProvider: DisplayLinkProviding = DisplayLinkProvider { [weak self] dt, frameTarget in
        self?.updateAnimations(dt: dt, frameTarget: frameTarget)
    }

    func updateAnimations(dt: TimeInterval, frameTarget: TimeInterval? = nil) {
        // A peer can restart or retarget an animator before its turn. Only the runs
        // present at the start of this frame may consume its elapsed time.
        let scheduled = animations.values.map { ($0, $0.runID) }
        // The outer transaction batches all the layer changes into one commit.
        // A nested transaction keeps a callback's settings local to its animator.
        withoutImplicitAnimations {
            for (animation, runID) in scheduled where animation.state == .running && animation.runID == runID {
                withoutImplicitAnimations {
                    animation.updateAnimation(dt: dt, frameTarget: frameTarget)
                }
            }
        }

        // A later callback can restart an earlier animator or stop one that already ticked.
        for (animation, _) in scheduled where animation.state != .running {
            unschedule(animation)
        }
        updateDisplayLink()
    }

    private var animations: [UUID: AnimatorProviding] = [:]

    var scheduledAnimationCount: Int { animations.count }

    private var animationSettingsStack = SettingsStack()

    typealias CompletionBlock = ((_ finished: Bool, _ retargeted: Bool) -> Void)

    private var deferredCompletions: [() -> Void] = []

    var currentAnimationParameters: AnimationParameters? {
        animationSettingsStack.currentSettings
    }

    func withPropertySettings(_ changes: (AnimationParameters) -> Void) {
        if let settings = currentAnimationParameters {
            changes(settings)
            return
        }

        // Direct writes are immediate. Delay interruption handlers until the entire
        // property has been applied, including both parts of a frame or bounds.
        precondition(Thread.isMainThread)
        let settings = AnimationParameters(group: nil, spring: .defaultNonAnimated,
                                           mode: .nonAnimated, gestureVelocity: nil)
        runAnimationBlock(settings: settings) { changes(settings) }
    }

    func runAnimationBlock(settings: AnimationParameters, animations: () -> Void) {
        // Preserve the current action policy while ensuring there is a parent
        // transaction. Otherwise a loop of top-level blocks can commit the layer
        // tree once per block. Each block still gets its own isolated scope.
        CATransaction.setDisableActions(CATransaction.disableActions())
        animationSettingsStack.push(settings: settings)
        withoutImplicitAnimations(animations)
        settings.group?.close()
        animationSettingsStack.pop()

        // A completion may start its own block. Detach this batch before running client code.
        if currentAnimationParameters == nil, !deferredCompletions.isEmpty {
            let callbacks = deferredCompletions
            deferredCompletions = []
            for callback in callbacks {
                withoutImplicitAnimations(callback)
            }
        }
    }

    func runPropertyAnimation(_ animation: AnimatorProviding) {
        withoutImplicitAnimations {
            animation.updateAnimation(dt: .zero, frameTarget: nil)
        }

        // Decide after callbacks. Even an immediate finish can start another run.
        updateScheduling(for: animation)
    }

    func updateScheduling(for animation: AnimatorProviding) {
        if animation.state == .running {
            animations[animation.id] = animation
        } else {
            unschedule(animation)
        }
        updateDisplayLink()
    }

    private func unschedule(_ animation: AnimatorProviding) {
        animations.removeValue(forKey: animation.id)
        if animation.state == .ended {
            // The caller may have assigned the next run's velocity in the completion.
            animation.reset(preservingVelocity: true)
        }
    }

    private func updateDisplayLink() {
        if animations.isEmpty {
            if displayLinkProvider.isRunning { displayLinkProvider.stop() }
        } else if !displayLinkProvider.isRunning {
            displayLinkProvider.start()
        }
    }

    func withoutImplicitAnimations(_ updates: () -> Void) {
        // A caller may already have disabled actions. Keep its other transaction settings isolated.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        updates()
    }

    private func deliver(_ block: @escaping CompletionBlock, result: AnimationGroup.Result) {
        if currentAnimationParameters != nil {
            // Do not inherit a partially applied block or any enclosing block's settings.
            deferredCompletions.append { block(result == .finished, result == .retargeted) }
        } else {
            withoutImplicitAnimations {
                block(result == .finished, result == .retargeted)
            }
        }
    }
}

extension AnimationController {
    struct AnimationParameters {
        let group: AnimationGroup?
        let spring: Spring
        let mode: AnimationMode
        let gestureVelocity: CGPoint?
    }

    // Only blocks with a completion need to track their participating animators.
    final class AnimationGroup {
        enum Result {
            case finished, retargeted, cancelled
        }

        let id = UUID()
        private var completion: CompletionBlock?
        private var pending = Set<UUID>()
        private var isClosed = false

        init(completion: @escaping CompletionBlock) {
            self.completion = completion
        }

        func add(_ id: UUID) {
            pending.insert(id)
        }

        func finish(_ id: UUID) {
            pending.remove(id)
            finishIfReady()
        }

        func close() {
            isClosed = true
            finishIfReady()
        }

        private func finishIfReady() {
            // Immediate writes and empty blocks both leave no outstanding work.
            if isClosed && pending.isEmpty {
                resolve(.finished)
            }
        }

        func retarget() {
            resolve(.retargeted)
        }

        func cancel() {
            resolve(.cancelled)
        }

        private func resolve(_ result: Result) {
            guard let block = completion else { return }
            // Consume the handler before calling client code, which may start another group.
            completion = nil
            AnimationController.shared.deliver(block, result: result)
        }
    }

    private class SettingsStack {
        private var stack: [AnimationParameters] = []

        var currentSettings: AnimationParameters? {
            stack.last
        }

        func push(settings: AnimationParameters) {
            stack.append(settings)
        }

        func pop() {
            stack.removeLast()
        }
    }
}
