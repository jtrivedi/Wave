//
//  DisplayLinkProviding.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation

typealias DisplayLinkCallback = (_ dt: TimeInterval, _ frameTarget: TimeInterval, _ capturedAt: DispatchTime?) -> Void

protocol DisplayLinkProviding {
    var isRunning: Bool { get }

    func start()
    func stop()

    init(frameCallback: @escaping DisplayLinkCallback)
}

#if os(iOS)
import UIKit

class CADisplayLinkProvider: DisplayLinkProviding {

    let frameCallback: DisplayLinkCallback
    private(set) var displayLinkProvider: CADisplayLink?
    var isRunning: Bool { displayLinkProvider != nil }

    required init(frameCallback: @escaping DisplayLinkCallback) {
        self.frameCallback = frameCallback
    }

    func start() {
        guard !isRunning else { return }

        displayLinkProvider = CADisplayLink(target: self, selector: #selector(displayLinkFired(_:)))
        displayLinkProvider?.add(to: .current, forMode: .common)

        if #available(iOS 15.0, *) {
            let maximumFramesPerSecond = Float(UIScreen.main.maximumFramesPerSecond)
            let highFPSEnabled = maximumFramesPerSecond > 60
            let minimumFPS: Float = min(highFPSEnabled ? 80 : 60, maximumFramesPerSecond)
            displayLinkProvider?.preferredFrameRateRange = .init(minimum: minimumFPS, maximum: maximumFramesPerSecond, preferred: maximumFramesPerSecond)
        }
    }

    func stop() {
        displayLinkProvider?.invalidate()
        displayLinkProvider = nil
    }

    @objc
    func displayLinkFired(_ sender: CADisplayLink) {
        // A callback from an invalidated link must not advance its replacement.
        guard sender === displayLinkProvider else { return }

        let dt = sender.targetTimestamp - sender.timestamp
        self.frameCallback(dt, sender.targetTimestamp, nil)
    }
}

#elseif os(macOS)
import CoreVideo

final class PendingDisplayFrame {
    typealias Frame = (dt: TimeInterval, target: TimeInterval, capturedAt: DispatchTime)
    private let lock = NSLock()
    private var latest: Frame?

    // Return true only when a main queue delivery needs to be scheduled.
    func offer(_ frame: Frame) -> Bool {
        // Core Video should never wait for the main thread.
        guard lock.try() else { return false }
        defer { lock.unlock() }
        let needsDelivery = latest == nil
        latest = frame
        return needsDelivery
    }

    func take() -> Frame? {
        lock.lock()
        defer { lock.unlock() }
        let frame = latest
        latest = nil
        return frame
    }
}

class CVDisplayLinkProvider: DisplayLinkProviding {

    let frameCallback: DisplayLinkCallback
    private(set) var displayLinkProvider: CVDisplayLink?
    var isRunning: Bool {
        guard let displayLinkProvider = displayLinkProvider else { return false }
        return CVDisplayLinkIsRunning(displayLinkProvider)
    }

    required init(frameCallback: @escaping DisplayLinkCallback) {
        self.frameCallback = frameCallback
    }

    func start() {
        guard !isRunning else { return }

        var candidate: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&candidate) == kCVReturnSuccess,
              let link = candidate else { return }

        // Each link gets its own pending frame so an invalidated link cannot
        // overwrite a frame from its replacement.
        let pending = PendingDisplayFrame()
        let status = CVDisplayLinkSetOutputHandler(link) { [weak self] sender, now, output, _, _ in
            let capturedAt = DispatchTime.now()
            let frameTarget = output.pointee.timeInterval
            let period = TimeInterval(output.pointee.videoRefreshPeriod) / TimeInterval(output.pointee.videoTimeScale)
            let dt = period > 0 ? period : frameTarget - now.pointee.timeInterval
            guard dt.isFinite, dt > 0, frameTarget.isFinite, pending.offer((dt, frameTarget, capturedAt)) else {
                return kCVReturnSuccess
            }

            DispatchQueue.main.async {
                guard let frame = pending.take(), let self = self, self.displayLinkProvider === sender else { return }
                self.frameCallback(frame.dt, frame.target, frame.capturedAt)
            }
            return kCVReturnSuccess
        }
        guard status == kCVReturnSuccess, CVDisplayLinkStart(link) == kCVReturnSuccess else { return }
        displayLinkProvider = link
    }

    func stop() {
        guard let link = displayLinkProvider else { return }
        displayLinkProvider = nil
        CVDisplayLinkStop(link)
    }
}

extension CVTimeStamp {
    var timeInterval: TimeInterval {
        TimeInterval(videoTime) / TimeInterval(videoTimeScale)
    }
}

#endif
