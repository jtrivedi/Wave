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
    #if os(macOS)
    var waitingForFirstFrameSince: DispatchTime? { get set }
    var runStartedAt: DispatchTime { get }
    #endif

    var state: AnimatorState { get set }

    func updateAnimation(dt: TimeInterval, frameTarget: TimeInterval?)
}
