//
//  AnimationProviding.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation

internal protocol AnimatorProviding: AnyObject {
    var id: UUID { get }
    var startID: UInt64 { get }

    var state: AnimatorState { get }

    func updateAnimation(dt: TimeInterval, frameTarget: TimeInterval?)

    func start()
    func stop(immediately: Bool)

    func reset(preservingVelocity: Bool)

    var mode: AnimationMode { get set }
}
