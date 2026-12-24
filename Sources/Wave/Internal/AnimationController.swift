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

    lazy var displayLinkProvider: DisplayLinkProviding = DisplayLinkProvider { [weak self] dt in
        self?.updateAnimations(dt: dt)
    }

    func updateAnimations(dt: TimeInterval) {
        // Skip a peer that stopped and restarted during this tick. A retargeted
        // peer still needs its step, even if another spring drives it every frame.
        let frameAnimations = animations.values.map { ($0, $0.startID) }
        withoutImplicitAnimations {
            for (animation, startID) in frameAnimations where animation.state == .running && animation.startID == startID {
                animation.updateAnimation(dt: dt)
            }
        }

        // A later callback can restart an earlier animator or stop one that already ticked.
        for (animation, _) in frameAnimations where animation.state != .running {
            removeAnimation(animation)
        }
        if animations.isEmpty { displayLinkProvider.stop() }
    }

    private var animations: [UUID: AnimatorProviding] = [:]

    private var animationSettingsStack = SettingsStack()

    typealias CompletionBlock = ((_ finished: Bool, _ retargeted: Bool) -> Void)
    private var groupAnimationCompletionBlocks: [UUID: CompletionBlock] = [:]

    var currentAnimationParameters: AnimationParameters? {
        animationSettingsStack.currentSettings
    }

    func runAnimationBlock(
        settings: AnimationParameters,
        animations: (() -> Void),
        completion: ((_ finished: Bool, _ retargeted: Bool) -> Void)? = nil) {
            // Register the handler
            groupAnimationCompletionBlocks[settings.groupUUID] = completion

            animationSettingsStack.push(settings: settings)
            animations()
            animationSettingsStack.pop()
    }

    func runPropertyAnimation(_ animation: AnimatorProviding) {
        if animations.isEmpty {
            displayLinkProvider.start()
        }

        animations[animation.id] = animation

        animation.updateAnimation(dt: .zero)
    }

    private func removeAnimation(_ animation: AnimatorProviding) {
        animations.removeValue(forKey: animation.id)
        // A completion may already have set the next run's velocity.
        animation.state = .inactive
    }

    func withoutImplicitAnimations(_ updates: () -> Void) {
        // A caller may already have disabled actions. Keep its other transaction settings isolated.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        updates()
    }

    internal func executeHandler(uuid: UUID?, finished: Bool, retargeted: Bool) {
        guard let uuid = uuid, let block = groupAnimationCompletionBlocks[uuid] else {
            return
        }

        block(finished, retargeted)

        groupAnimationCompletionBlocks.removeValue(forKey: uuid)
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
