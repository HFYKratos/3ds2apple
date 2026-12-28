//
//  CoreMotionTiltSource.swift
//  3ds2apple
//
//  0.6.6 CoreMotion device-motion source for the raw 3-axis Device motion
//  path (0.6.5's 2-axis CoreMotion tilt is retired). Each sample hands ROMSession
//  `deviceMotion.gravity` (device frame, g) and `deviceMotion.rotationRate`
//  (device frame, rad/s); ROMSession rotates both into the screen/player frame
//  S, converts rad/s -> deg/s, and maps the current interface orientation.
//  Attitude and quaternion are never read, stored, logged or exposed; the raw
//  sensor stream is never logged (logs/diagnostics carry only the mapped S
//  summary at most once a second). ROMSession owns one instance and starts it
//  only while motion is enabled, Device motion is the source and a game runs
//  (not paused, not in a menu/editor/keyboard/privacy/background).
//
//  States: idle (stopped) -> waiting (started, no sample yet) -> active (first
//  sample arrived); if no sample arrives within 1.5 s (permission denied,
//  Motion & Fitness off, or no sensor data) the manager stops sampling and
//  reports `noData`, so the 3-axis slot stays upright/fail-safe instead of
//  waiting forever. `unavailable` is reported when the device has no
//  device-motion sensor (e.g. the simulator).
//  Only `waiting`/`active` accept samples: a callback already queued on the
//  main queue when `stop()` runs must not revive the source or emit a sample
//  (0.6.7 stale-callback guard; see ROMSession's matching gating).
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
    /// Called on the main thread with one device-motion sample: `gravity`
    /// (device frame: x right, y up, z out of the screen; g) and
    /// `rotationRate` (device frame; rad/s). ROMSession maps both to the
    /// screen/player frame S and converts rad/s -> deg/s.
    var onSample: ((_ gravityX: Double, _ gravityY: Double, _ gravityZ: Double,
                    _ rateX: Double, _ rateY: Double, _ rateZ: Double) -> Void)?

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
            // 0.6.7: stop() sets .idle before a sample already queued on the
            // main queue can run; ignore it instead of flipping to .active and
            // forwarding a stale sample. `.noData`/`.unavailable` are likewise
            // terminal until the next start().
            guard let self,
                  self.state == .waiting || self.state == .active,
                  let motion else { return }
            self.sampleCount += 1
            if self.state != .active {
                self.cancelTimeout()
                self.setState(.active)
            }
            let gravity = motion.gravity
            let rate = motion.rotationRate
            self.onSample?(gravity.x, gravity.y, gravity.z, rate.x, rate.y, rate.z)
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
