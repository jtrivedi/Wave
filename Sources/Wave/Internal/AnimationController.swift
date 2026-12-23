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
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for animation in animations.values {
            if animation.state == .ended {
                // The previous run already stopped. The caller may have set a new velocity.
                animation.reset(preservingVelocity: true)
                animations.removeValue(forKey: animation.id)
            } else {
                animation.updateAnimation(dt: dt)
            }
        }

        CATransaction.commit()

        if animations.isEmpty {
            displayLinkProvider.stop()
        }
    }

    private var animations: [UUID: AnimatorProviding] = [:]

    private var animationSettingsStack = SettingsStack()

    typealias CompletionBlock = ((_ finished: Bool, _ retargeted: Bool) -> Void)
    private var groupAnimationCompletionBlocks: [UUID: CompletionBlock] = [:]

    private var deferredCompletions: [() -> Void] = []

    var currentAnimationParameters: AnimationParameters? {
        animationSettingsStack.currentSettings
    }

    func runAnimationBlock(
        settings: AnimationParameters,
        animations: (() -> Void),
        completion: ((_ finished: Bool, _ retargeted: Bool) -> Void)? = nil) {
        groupAnimationCompletionBlocks[settings.groupUUID] = completion

        animationSettingsStack.push(settings: settings)
        animations()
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

        animation.updateAnimation(dt: .zero)
    }

    internal func executeHandler(uuid: UUID?, finished: Bool, retargeted: Bool) {
        // The callback may synchronously write another property in this group.
        guard let uuid = uuid, let block = groupAnimationCompletionBlocks.removeValue(forKey: uuid) else {
            return
        }

        if currentAnimationParameters != nil {
            // Do not inherit a partially applied block or any enclosing block's settings.
            deferredCompletions.append { block(finished, retargeted) }
        } else {
            block(finished, retargeted)
        }
    }

}

extension AnimationController {

    struct AnimationParameters {
        let groupUUID: UUID
        let spring: Spring
        let mode: AnimationMode
        let gestureVelocity: CGPoint?

        let completion: ((_ finished: Bool, _ retargeted: Bool) -> Void)?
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
