//
//  DisplayLinkProviding.swift
//  Wave
//
//  Copyright (c) 2022 Janum Trivedi.
//

import Foundation

typealias DisplayLinkCallback = (_ dt: TimeInterval, _ frameTarget: TimeInterval) -> Void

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
        self.frameCallback(dt, sender.targetTimestamp)
    }
}

#elseif os(macOS)
import CoreVideo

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

        // Core Video calls us on its own thread. Coalesce pending frames without
        // waiting for the main thread, where Wave's settings and animations live.
        let pending = DispatchSemaphore(value: 1)
        let status = CVDisplayLinkSetOutputHandler(link) { [weak self] sender, now, output, _, _ in
            let frameTarget = output.pointee.timeInterval
            let period = TimeInterval(output.pointee.videoRefreshPeriod) / TimeInterval(output.pointee.videoTimeScale)
            let dt = period > 0 ? period : frameTarget - now.pointee.timeInterval
            guard dt.isFinite, dt > 0, pending.wait(timeout: .now()) == .success else {
                return kCVReturnSuccess
            }

            DispatchQueue.main.async {
                pending.signal()
                guard let self = self, self.displayLinkProvider === sender else { return }
                self.frameCallback(dt, frameTarget)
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
