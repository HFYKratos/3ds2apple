//
//  MotionTilt.swift
//  3ds2apple
//
//  Motion (0.6.5 2-axis tilt + 0.6.6 3-axis CoreMotion + 0.7.0 always-on):
//  the pure settings/math shared by the CoreMotion source, the frame loop and
//  the diagnostics report. Foundation-only so MotionTiltTests can compile it
//  with swiftc on the VM. 0.7.0 removes the Settings -> Motion page and fixes
//  motion on with the 0.6.7 default configuration (CoreMotion raw three-axis;
//  the touch pad and its shaping are retired from the UI and kept dormant here
//  for the old pure-test vectors).
//
//  Contracts: .internal/0.6.5-motion-contract.md (v1.5) and
//  .internal/0.6.6-motion-contract.md (v2.1).
//  - Touch pad (2-axis): tilt = (x, y) radians; +x screen right, +y screen
//    down; (0, 0) = centred. Raw degrees -> radial deadzone -> sensitivity
//    scale with radial clamp -> invert X/Y -> radians -> hard clamp +-pi/2.
//    96 pt circle, 36 pt drag radius; u = d/36 clamped radially to 1;
//    raw = u * 90 degrees; release -> (0, 0). No yaw.
//  - Device motion (3-axis, 0.6.6): CoreMotion gravity (g) + rotationRate
//    (rad/s) mapped from the device frame to the screen/player frame S
//    (+X screen right, +Y screen up, +Z out of the screen; upright holds
//    gravity (0,-1,0), yaw is rate_y); rad/s -> deg/s. Raw: no sensitivity/
//    deadzone/clamp/invert/recenter shaping (the FFI clamps to +-4 g /
//    +-2000 deg/s and turns non-finite components into 0; MotionThreeAxis
//    mirrors those limits so logs/diagnostics show what the runtime gets).
//  - 0.6.5's 2-axis CoreMotion tilt pipeline, auto recenter and manual
//    Recenter are kept in MotionTiltMath only for the old pure-test vectors;
//    the 0.6.6 Device motion path does not use them.
//
//  Logs/diagnostics keep derived values only (mapped S gravity g and rate
//  deg/s at most once a second; tilt degrees only for the dormant pad): the
//  raw sensor stream (attitude/quaternions/per-frame samples) is never logged
//  or stored.
//

import Foundation

/// Where motion comes from. 0.7.0 fixes the source to CoreMotion three-axis
/// Device motion; the 0.6.5 touch-pad case is retired from the UI and kept
/// dormant for the old pure-test vectors and snapshot helpers.
enum MotionSource: String, CaseIterable, Identifiable, Hashable {
    /// Device orientation from CoreMotion device motion (needs a running game).
    case coreMotion = "coreMotion"
    /// The retired app-only touch tilt pad (dormant in 0.7.0).
    case touchPad = "touchPad"

    var id: String { rawValue }
}

/// Defaults and documented ranges (contract section 5.1). 0.7.0 fixes motion
/// on (CoreMotion raw three-axis) with the 0.6.7 default shaping values; the
/// ranges remain for `sanitized()` and the dormant pad math/tests.
enum MotionTiltDefaults {
    static let enabled = true
    static let source: MotionSource = .coreMotion
    static let sensitivity = 1.0
    static let sensitivityRange = 0.5...2.0
    static let sensitivityStep = 0.1
    static let tiltClampDegrees = 45.0
    static let tiltClampRange = 15.0...90.0
    static let tiltClampStep = 5.0
    static let deadzoneDegrees = 3.0
    static let deadzoneRange = 0.0...10.0
    static let deadzoneStep = 1.0
    static let invertX = false
    static let invertY = false
}

/// The motion configuration value. 0.7.0 has no persisted UI.motion* settings
/// and no Motion settings page; `default` is the fixed always-on CoreMotion
/// three-axis configuration (the 0.6.7 defaults), and `sanitized()` remains for
/// the dormant pad math and restore/migration helpers.
struct MotionTiltSettings: Equatable {
    var enabled: Bool = MotionTiltDefaults.enabled
    var source: MotionSource = MotionTiltDefaults.source
    var sensitivity: Double = MotionTiltDefaults.sensitivity
    var tiltClampDegrees: Double = MotionTiltDefaults.tiltClampDegrees
    var deadzoneDegrees: Double = MotionTiltDefaults.deadzoneDegrees
    var invertX: Bool = MotionTiltDefaults.invertX
    var invertY: Bool = MotionTiltDefaults.invertY

    /// The defaults every fresh install / Reset All Settings starts from.
    static let `default` = MotionTiltSettings()

    /// Numeric settings clamped into their documented ranges; non-finite
    /// values fall back to the defaults instead of poisoning the pipeline.
    func sanitized() -> MotionTiltSettings {
        var next = self
        next.sensitivity = Self.finite(sensitivity, fallback: MotionTiltDefaults.sensitivity,
                                       range: MotionTiltDefaults.sensitivityRange)
        next.tiltClampDegrees = Self.finite(tiltClampDegrees, fallback: MotionTiltDefaults.tiltClampDegrees,
                                            range: MotionTiltDefaults.tiltClampRange)
        next.deadzoneDegrees = Self.finite(deadzoneDegrees, fallback: MotionTiltDefaults.deadzoneDegrees,
                                           range: MotionTiltDefaults.deadzoneRange)
        return next
    }

    private static func finite(_ value: Double, fallback: Double,
                               range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A 2-axis vector. The unit is named by the function that returns it:
/// `raw` values are degrees, `tilt` values are radians.
struct MotionTiltVector: Equatable {
    var x: Double = 0
    var y: Double = 0

    static let zero = MotionTiltVector()

    var isFinite: Bool { x.isFinite && y.isFinite }
    var magnitude: Double { hypot(x, y) }
}

/// A 3-axis vector: gravity in g or rotation rate in degrees/second.
struct MotionVector3: Equatable {
    var x: Double = 0
    var y: Double = 0
    var z: Double = 0

    static let zero = MotionVector3()
    /// A console held upright and still: +Y is screen up, gravity points down.
    static let uprightGravity = MotionVector3(x: 0, y: -1, z: 0)

    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
}

/// 0.6.6 three-axis motion: CoreMotion device frame -> screen/player frame S.
/// S: +X screen right, +Y screen up (the device's top), +Z out of the screen
/// toward the player. A still, upright device reads gravity (0, -1, 0) and
/// rotation rate (0, 0, 0); yaw is rotation about S +Y (rate_y, right-hand).
/// The FFI (zk_set_motion) takes S values and the runtime maps S to the 3DS
/// HID body axes itself, so the app only rotates the device sample into S and
/// converts rad/s to deg/s.
enum MotionThreeAxis {
    /// Mirrors the FFI clamp: gravity components are clamped to +-4 g.
    static let maxGravityG: Double = 4.0
    /// Mirrors the FFI clamp: rate components are clamped to +-2000 deg/s.
    static let maxRateDegreesPerSecond: Double = 2000.0
    static let gravityDecimals = 3
    static let rateDecimals = 1

    /// Maps device-frame gravity (g; device x right, y up, z out) to screen S
    /// gravity (g). The interface orientation picks the rotation: portrait is
    /// identity; home button on the right is the device rotated 90 deg
    /// counter-clockwise (S = (-gy, gx, gz)); home button on the left is 90 deg
    /// clockwise (S = (gy, -gx, gz)).
    static func screenGravity(deviceX: Double, deviceY: Double, deviceZ: Double,
                              orientation: MotionDeviceOrientation) -> MotionVector3 {
        switch orientation {
        case .portrait:
            return MotionVector3(x: deviceX, y: deviceY, z: deviceZ)
        case .landscapeHomeRight:
            return MotionVector3(x: -deviceY, y: deviceX, z: deviceZ)
        case .landscapeHomeLeft:
            return MotionVector3(x: deviceY, y: -deviceX, z: deviceZ)
        }
    }

    /// Maps device-frame rotation rate (rad/s) to screen S rotation rate
    /// (degrees/second): the same rotation as gravity, then rad/s -> deg/s.
    static func screenRateDegreesPerSecond(deviceX: Double, deviceY: Double, deviceZ: Double,
                                           orientation: MotionDeviceOrientation) -> MotionVector3 {
        let rotated: MotionVector3
        switch orientation {
        case .portrait:
            rotated = MotionVector3(x: deviceX, y: deviceY, z: deviceZ)
        case .landscapeHomeRight:
            rotated = MotionVector3(x: -deviceY, y: deviceX, z: deviceZ)
        case .landscapeHomeLeft:
            rotated = MotionVector3(x: deviceY, y: -deviceX, z: deviceZ)
        }
        let scale = 180.0 / .pi
        return MotionVector3(x: rotated.x * scale, y: rotated.y * scale, z: rotated.z * scale)
    }

    /// One device gravity sample -> the S gravity (g) sent to zk_set_motion:
    /// per-component non-finite -> 0, clamped to +-4 g.
    static func gravityForFFI(device: MotionVector3,
                              orientation: MotionDeviceOrientation) -> MotionVector3 {
        sanitizedGravity(screenGravity(deviceX: device.x, deviceY: device.y, deviceZ: device.z,
                                       orientation: orientation))
    }

    /// One device rotation-rate sample (rad/s) -> the S rate (deg/s) sent to
    /// zk_set_motion: rotated, rad/s -> deg/s, non-finite -> 0, clamped to
    /// +-2000 deg/s.
    static func rateForFFI(deviceRadiansPerSecond device: MotionVector3,
                           orientation: MotionDeviceOrientation) -> MotionVector3 {
        sanitizedRate(screenRateDegreesPerSecond(deviceX: device.x, deviceY: device.y, deviceZ: device.z,
                                                 orientation: orientation))
    }

    /// Per-component non-finite -> 0 and clamp to +-maxGravityG (the FFI does
    /// the same; mirroring it keeps logs/diagnostics on the runtime's values).
    static func sanitizedGravity(_ vector: MotionVector3) -> MotionVector3 {
        MotionVector3(x: sanitized(vector.x, limit: maxGravityG),
                      y: sanitized(vector.y, limit: maxGravityG),
                      z: sanitized(vector.z, limit: maxGravityG))
    }

    /// Per-component non-finite -> 0 and clamp to +-maxRateDegreesPerSecond.
    static func sanitizedRate(_ vector: MotionVector3) -> MotionVector3 {
        MotionVector3(x: sanitized(vector.x, limit: maxRateDegreesPerSecond),
                      y: sanitized(vector.y, limit: maxRateDegreesPerSecond),
                      z: sanitized(vector.z, limit: maxRateDegreesPerSecond))
    }

    private static func sanitized(_ value: Double, limit: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, -limit), limit)
    }
}

/// Which way the device is held, in the contract's screen-space terms.
enum MotionDeviceOrientation: String, CaseIterable {
    case portrait
    /// Landscape with the home button / sensor bar on the right.
    case landscapeHomeRight
    /// Landscape with the home button / sensor bar on the left.
    case landscapeHomeLeft
}

/// The runtime's current motion state (diagnostics status raw values). 0.7.0
/// has no disabled path, so `off` is gone; motion is always enabled and
/// reports `waiting` while it cannot sample.
enum MotionRuntimeStatus: String {
    /// Always enabled in 0.7.0 but not sampling: no game loaded, paused/menu/
    /// keyboard/editor,
    /// privacy cover/background, or waiting for the first CoreMotion sample.
    case waiting
    case active
    /// CoreMotion started but no sample arrived within 1.5 s. CoreMotion has no
    /// readable authorization API for device motion, so a denied permission and
    /// missing sensor data both end here (log state=no-data, UI "Permission
    /// denied or no data"); tilt stays zero until the source is switched.
    case noData = "no-data"
    case unavailable
}

/// Snapshot the diagnostics report (and pure tests) reads. 0.7.0 fixes
/// `enabled=true`/`source=.coreMotion`; `tilt` is the dormant 2-axis touch-pad
/// tilt in radians (+x right, +y down; always zero for Device motion);
/// `gravity`/`rate` are the mapped screen-frame S values of the raw 3-axis
/// Device motion source (g and deg/s; zero while no sample is active).
struct MotionStatusSnapshot: Equatable {
    var enabled: Bool = true
    var source: MotionSource = .coreMotion
    var status: MotionRuntimeStatus = .waiting
    var tilt: MotionTiltVector = .zero
    var gravity: MotionVector3 = .zero
    var rate: MotionVector3 = .zero

    var active: Bool { status == .active }
    /// `3axis` for Device motion (always in 0.7.0); `2axis` only for the
    /// dormant touch-pad snapshot helper.
    var modeName: String { source == .coreMotion ? "3axis" : "2axis" }
}

/// Pure tilt math: the shared pipeline, the touch pad geometry and the
/// CoreMotion screen mapping. All thresholds are degrees; `tilt` outputs are
/// radians already hard-clamped to +-pi/2 per axis.
enum MotionTiltMath {
    /// Outer visual/hit circle of the touch pad, in points.
    static let padDiameter: Double = 96
    /// Effective drag radius: moving the finger this far reaches raw +-90 deg.
    static let padDragRadius: Double = 36
    /// Pad knob radius drawn inside the pad while dragging.
    static let padKnobDiameter: Double = 24
    /// A full-deflection pad drag maps to +-90 degrees of raw tilt.
    static let padRawDegrees: Double = 90
    /// Hard per-axis limit at the FFI boundary.
    static let hardLimitRadians: Double = .pi / 2

    // MARK: Shared pipeline (contract 3.1 / 10.2)

    /// Degrees -> radians, non-finite -> 0, per-axis hard clamp +-pi/2.
    static func hardClamp(degrees: Double) -> Double {
        guard degrees.isFinite else { return 0 }
        let clamped = min(max(degrees, -90), 90)
        return clamped * .pi / 180
    }

    /// Hard-clamps an already-radian vector: non-finite -> 0, +-pi/2 per axis.
    static func hardClamp(_ vector: MotionTiltVector) -> MotionTiltVector {
        guard vector.isFinite else {
            return MotionTiltVector(x: vector.x.isFinite ? min(max(vector.x, -hardLimitRadians), hardLimitRadians) : 0,
                                    y: vector.y.isFinite ? min(max(vector.y, -hardLimitRadians), hardLimitRadians) : 0)
        }
        return MotionTiltVector(x: min(max(vector.x, -hardLimitRadians), hardLimitRadians),
                                y: min(max(vector.y, -hardLimitRadians), hardLimitRadians))
    }

    /// The shared raw-degrees -> tilt-radians pipeline:
    /// 1. non-finite axes -> 0; r = hypot(x, y); r <= deadzone -> (0, 0)
    /// 2. scale = min((r - deadzone) * sensitivity, clampDegrees) / r
    /// 3. tx = rawX * scale, ty = rawY * scale; invert X/Y flips the sign
    /// 4. radians + per-axis hard clamp +-pi/2
    static func process(rawX: Double, rawY: Double,
                        settings: MotionTiltSettings = .default) -> MotionTiltVector {
        let config = settings.sanitized()
        let x = rawX.isFinite ? rawX : 0
        let y = rawY.isFinite ? rawY : 0
        let radius = hypot(x, y)
        guard radius > 0, radius > config.deadzoneDegrees else { return .zero }
        let allowed = min((radius - config.deadzoneDegrees) * config.sensitivity,
                          config.tiltClampDegrees)
        let scale = allowed / radius
        var tx = x * scale
        var ty = y * scale
        if config.invertX { tx = -tx }
        if config.invertY { ty = -ty }
        return hardClamp(MotionTiltVector(x: tx * .pi / 180, y: ty * .pi / 180))
    }

    // MARK: Touch pad (contract 3.2 / 10.3)

    /// Normalises a finger offset from the pad centre into u in the unit disc:
    /// u = (dx, dy) / dragRadius, radially clamped to magnitude <= 1.
    static func padNormalized(dx: Double, dy: Double,
                              dragRadius: Double = padDragRadius) -> MotionTiltVector {
        let radius = dragRadius.isFinite && dragRadius > 0 ? dragRadius : padDragRadius
        let x = dx.isFinite ? dx : 0
        let y = dy.isFinite ? dy : 0
        var ux = x / radius
        var uy = y / radius
        let length = hypot(ux, uy)
        if length > 1 {
            ux /= length
            uy /= length
        }
        return MotionTiltVector(x: ux, y: uy)
    }

    /// A full u deflection maps to +-90 degrees of raw tilt: raw = u * 90.
    static func padRawDegrees(normalized u: MotionTiltVector) -> MotionTiltVector {
        let x = u.x.isFinite ? u.x : 0
        let y = u.y.isFinite ? u.y : 0
        let length = hypot(x, y)
        let clampedX = length > 1 ? x / length : x
        let clampedY = length > 1 ? y / length : y
        return MotionTiltVector(x: clampedX * padRawDegrees, y: clampedY * padRawDegrees)
    }

    /// Pad centre offset in points -> raw degrees (u * 90, radially clamped).
    static func padRawDegrees(dx: Double, dy: Double,
                              dragRadius: Double = padDragRadius) -> MotionTiltVector {
        padRawDegrees(normalized: padNormalized(dx: dx, dy: dy, dragRadius: dragRadius))
    }

    /// Full pad path: finger offset -> raw degrees -> shared pipeline -> tilt.
    static func padTilt(dx: Double, dy: Double,
                        dragRadius: Double = padDragRadius,
                        settings: MotionTiltSettings = .default) -> MotionTiltVector {
        let raw = padRawDegrees(dx: dx, dy: dy, dragRadius: dragRadius)
        return process(rawX: raw.x, rawY: raw.y, settings: settings)
    }

    // MARK: CoreMotion device tilt (contract 3.3 / 10.4)

    /// Maps device-frame gravity (x right, y up, z out of the screen) into the
    /// screen frame (sx right, sy down, sz out of the screen).
    static func screenGravity(gravityX gx: Double, gravityY gy: Double, gravityZ gz: Double,
                              orientation: MotionDeviceOrientation) -> (sx: Double, sy: Double, sz: Double) {
        switch orientation {
        case .portrait:
            return (gx, -gy, gz)
        case .landscapeHomeRight:
            return (-gy, -gx, gz)
        case .landscapeHomeLeft:
            return (gy, gx, gz)
        }
    }

    /// Device gravity -> raw screen tilt in degrees:
    /// rawX = atan2(sx, sy), rawY = atan2(-sz, sy).
    /// Level portrait (0, -1, 0) -> (0, 0); right edge down -> +X; top tilted
    /// back (screen facing up) -> +Y (tilt toward screen down).
    static func deviceRawTiltDegrees(gravityX gx: Double, gravityY gy: Double, gravityZ gz: Double,
                                     orientation: MotionDeviceOrientation) -> MotionTiltVector {
        guard gx.isFinite, gy.isFinite, gz.isFinite else { return .zero }
        let screen = screenGravity(gravityX: gx, gravityY: gy, gravityZ: gz, orientation: orientation)
        guard screen.sy != 0 || screen.sx != 0 || screen.sz != 0 else { return .zero }
        let rawX = atan2(screen.sx, screen.sy) * 180 / .pi
        let rawY = atan2(-screen.sz, screen.sy) * 180 / .pi
        return MotionTiltVector(x: rawX, y: rawY)
    }

    /// Subtracts a recenter zero from raw degrees: the difference is treated
    /// as an angle difference in [-180, 180], then limited to the usable
    /// +-90 degree tilt range.
    static func recenteredRawDegrees(rawX: Double, rawY: Double,
                                     zeroX: Double, zeroY: Double) -> MotionTiltVector {
        func difference(_ value: Double, _ zero: Double) -> Double {
            let raw = value.isFinite ? value : 0
            let base = zero.isFinite ? zero : 0
            var delta = raw - base
            while delta > 180 { delta -= 360 }
            while delta < -180 { delta += 360 }
            return min(max(delta, -90), 90)
        }
        return MotionTiltVector(x: difference(rawX, zeroX), y: difference(rawY, zeroY))
    }

    /// Device gravity + recenter zero -> raw degrees (before the pipeline).
    static func deviceRecenteredRawDegrees(gravityX gx: Double, gravityY gy: Double, gravityZ gz: Double,
                                           orientation: MotionDeviceOrientation,
                                           zeroX: Double, zeroY: Double) -> MotionTiltVector {
        let raw = deviceRawTiltDegrees(gravityX: gx, gravityY: gy, gravityZ: gz, orientation: orientation)
        return recenteredRawDegrees(rawX: raw.x, rawY: raw.y, zeroX: zeroX, zeroY: zeroY)
    }
}
