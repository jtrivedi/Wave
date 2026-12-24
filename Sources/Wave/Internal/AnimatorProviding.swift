//
//  AnimationProviding.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation

internal protocol AnimatorProviding: AnyObject {
    var id: UUID { get }
    var groupUUID: UUID? { get }
    var startID: UInt64 { get }

    var state: AnimatorState { get set }

    func start()
    func updateAnimation(dt: TimeInterval)
}
