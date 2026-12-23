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

    private lazy var displayLinkProvider = DisplayLinkProvider { [weak self] dt in
        self?.updateAnimations(dt: dt)
    }

    func updateAnimations(dt: TimeInterval) {
        withoutImplicitAnimations {
            for animation in animations.values {
                if animation.state == .ended {
                    // The previous run already stopped. The caller may have set a new velocity.
                    animation.reset(preservingVelocity: true)
                    animations.removeValue(forKey: animation.id)
                } else {
                    animation.updateAnimation(dt: dt)
                }
            }
        }

        if animations.isEmpty {
            displayLinkProvider.stop()
        }
    }

    private var animations: [UUID: AnimatorProviding] = [:]

    private var animationSettingsStack = SettingsStack()

    typealias CompletionBlock = ((_ finished: Bool, _ retargeted: Bool) -> Void)

    private var deferredCompletions: [() -> Void] = []

    var currentAnimationParameters: AnimationParameters? {
        animationSettingsStack.currentSettings
    }

    func runAnimationBlock(settings: AnimationParameters, animations: () -> Void) {
        animationSettingsStack.push(settings: settings)
        animations()
        settings.group?.close()
        animationSettingsStack.pop()

        // A completion may start its own block. Detach this batch before running client code.
        if currentAnimationParameters == nil, !deferredCompletions.isEmpty {
            let callbacks = deferredCompletions
            deferredCompletions = []
            for callback in callbacks {
                callback()
            }
        }
    }

    func runPropertyAnimation(_ animation: AnimatorProviding) {
        if animations.isEmpty {
            displayLinkProvider.start()
        }

        animations[animation.id] = animation

        withoutImplicitAnimations {
            animation.updateAnimation(dt: .zero)
        }
    }

    private func withoutImplicitAnimations(_ updates: () -> Void) {
        // A caller may already have disabled actions. Keep its other transaction settings isolated.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        updates()
    }

    private func deliver(_ block: @escaping CompletionBlock, retargeted: Bool) {
        if currentAnimationParameters != nil {
            // Do not inherit a partially applied block or any enclosing block's settings.
            deferredCompletions.append { block(!retargeted, retargeted) }
        } else {
            block(!retargeted, retargeted)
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
                resolve(retargeted: false)
            }
        }

        func retarget() {
            resolve(retargeted: true)
        }

        private func resolve(retargeted: Bool) {
            guard let block = completion else { return }
            // Consume the handler before calling client code, which may start another group.
            completion = nil
            AnimationController.shared.deliver(block, retargeted: retargeted)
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
