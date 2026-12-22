//
//  CoreMotionTiltSource.swift
//  3ds2apple
//
//  0.6.5 CoreMotion device-motion source for the 2-axis tilt. Only
//  `deviceMotion.gravity` is consumed; attitude, quaternion and rotationRate are
//  never stored, logged or exposed. ROMSession owns one instance and starts it
//  only while motion is enabled, Device motion is the source and a game runs
//  (not paused, not in a menu/editor/keyboard/privacy/background).
//
//  States: idle (stopped) -> waiting (started, no sample yet) -> active (first
//  gravity sample arrived); if no sample arrives within 1.5 s (permission
//  denied, Motion & Fitness off, or no sensor data) the manager stops sampling
//  and reports `noData`, so tilt stays zero instead of waiting forever.
//  `unavailable` is reported when the device has no device-motion sensor
//  (e.g. the simulator).
//

import CoreMotion
import Foundation

final class CoreMotionTiltSource {
    enum State: Equatable {
        case idle
        case waiting
        case active
        case noData
        case unavailable
    }

    /// How long to wait for the first sample before reporting no data.
    static let firstSampleTimeout: TimeInterval = 1.5
    /// 60 Hz, matching the 3DS motion sample rate; only runs while active.
    static let updateInterval: TimeInterval = 1.0 / 60.0

    private let manager = CMMotionManager()
    private var timeoutWorkItem: DispatchWorkItem?
    private var sampleCount = 0
    private(set) var state: State = .idle

    /// Called on the main thread whenever the sensor state changes.
    var onStateChange: ((State) -> Void)?
    /// Called on the main thread with `deviceMotion.gravity` (device x right,
    /// y up, z out of the screen); ROMSession maps it to screen tilt.
    var onGravity: ((Double, Double, Double) -> Void)?

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    /// Starts device-motion updates on the main queue. No-op while already
    /// running; an unavailable sensor reports `unavailable` without starting.
    func start() {
        guard !manager.isDeviceMotionActive else { return }
        guard manager.isDeviceMotionAvailable else {
            setState(.unavailable)
            return
        }
        sampleCount = 0
        setState(.waiting)
        manager.deviceMotionUpdateInterval = Self.updateInterval
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.sampleCount += 1
            if self.state != .active {
                self.cancelTimeout()
                self.setState(.active)
            }
            let gravity = motion.gravity
            self.onGravity?(gravity.x, gravity.y, gravity.z)
        }
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.samplesStillMissing, self.state == .waiting else { return }
            self.manager.stopDeviceMotionUpdates()
            self.setState(.noData)
        }
        timeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.firstSampleTimeout, execute: timeout)
    }

    /// Stops sampling and cancels the timeout. Safe to call repeatedly.
    func stop() {
        cancelTimeout()
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        sampleCount = 0
        if state != .idle { setState(.idle) }
    }

    private var samplesStillMissing: Bool { sampleCount == 0 }

    private func cancelTimeout() {
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
    }

    private func setState(_ newState: State) {
        guard state != newState else { return }
        state = newState
        onStateChange?(newState)
    }

    deinit {
        timeoutWorkItem?.cancel()
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
    }
}
