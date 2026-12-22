//
//  TestSuite.swift
//  MotionTiltTests: the 2-axis tilt math vectors from the 0.6.5 motion contract
//  (v1.3, sections 10.2-10.5) plus the InputState tilt/clear paths.
//

import Foundation

private func process(_ x: Double, _ y: Double,
                     _ configure: (inout MotionTiltSettings) -> Void = { _ in }) -> MotionTiltVector {
    var settings = MotionTiltSettings.default
    configure(&settings)
    return MotionTiltMath.process(rawX: x, rawY: y, settings: settings)
}


private func gravity(_ x: Double, _ y: Double, _ z: Double,
                     _ orientation: MotionDeviceOrientation) -> MotionTiltVector {
    MotionTiltMath.deviceRawTiltDegrees(gravityX: x, gravityY: y, gravityZ: z, orientation: orientation)
}

func runMotionTiltTests() {

    // MARK: Shared pipeline (contract 10.2)

    tests.test("pipeline defaults: deadzone, radial scale, clamp and negatives") {
        tests.expectVector(process(0, 0), 0, 0)
        tests.expectVector(process(2, 2), 0, 0, "r=2.83 is inside the 3 degree deadzone")
        tests.expectVector(process(3, 0), 0, 0, "r == deadzone is still zero")
        tests.expectVector(process(4, 0), 0.017453, 0, "4-3 = 1 degree")
        tests.expectVector(process(30, 0), 0.471239, 0, "30-3 = 27 degrees")
        tests.expectVector(process(60, 0), 0.785398, 0, "clamped to 45 degrees")
        tests.expectVector(process(100, 0), 0.785398, 0, "clamped to 45 degrees")
        tests.expectVector(process(3, 4), 0.020944, 0.027925, "r=5 -> scale 0.4")
        tests.expectVector(process(30, 40), 0.471239, 0.628319, "r=50, radial clamp 45 at 3:4")
        tests.expectVector(process(-30, 0), -0.471239, 0)
        tests.expectVector(process(90, 0), 0.785398, 0)
        tests.expectVector(process(0, -60), 0, -0.785398)
    }

    tests.test("pipeline sensitivity, clamp and deadzone settings") {
        tests.expectVector(process(30, 0) { $0.sensitivity = 2.0 }, 0.785398, 0,
                           "27 * 2 = 54 -> clamped to 45")
        tests.expectVector(process(30, 0) { $0.sensitivity = 0.5 }, 0.235619, 0,
                           "27 * 0.5 = 13.5")
        tests.expectVector(process(60, 0) { $0.tiltClampDegrees = 90 }, 0.994838, 0,
                           "60-3 = 57 with a 90 degree limit")
        tests.expectVector(process(30, 0) { $0.deadzoneDegrees = 0 }, 0.523599, 0,
                           "30 degrees with no deadzone")
        tests.expectVector(process(30, 45) { $0.sensitivity = 2.0 },
                           rad(45 * 30 / hypot(30, 45)), rad(45 * 45 / hypot(30, 45)),
                           "radial clamp keeps the 2:3 direction")
    }

    tests.test("pipeline invert X and Y after the clamp") {
        tests.expectVector(process(30, 0) { $0.invertX = true }, -0.471239, 0)
        tests.expectVector(process(0, 40) { $0.invertY = true }, 0, -0.645772)
        tests.expectVector(process(60, 0) { $0.invertX = true }, -0.785398, 0,
                           "clamp happens before the sign flip")
        tests.expectVector(process(30, 40) { $0.invertX = true; $0.invertY = true },
                           -0.471239, -0.628319)
    }

    tests.test("pipeline non-finite raw axes become zero without poisoning the other axis") {
        tests.expectVector(process(.nan, 5), 0, 0.034907, "NaN axis -> 0, y=5 -> 2 degrees")
        tests.expectVector(process(5, .nan), 0.034907, 0)
        tests.expectVector(process(.infinity, -.infinity), 0, 0)
        tests.expectVector(process(.nan, .nan), 0, 0)
        tests.expectVector(process(1000, 1000), rad(45 / 2.0.squareRoot()), rad(45 / 2.0.squareRoot()),
                           "huge raw is radially clamped to the 45 degree limit, not per axis")
    }

    // MARK: Touch pad (contract 10.3)

    tests.test("pad geometry constants and normalisation") {
        tests.expectEqual(MotionTiltMath.padDiameter, 96)
        tests.expectEqual(MotionTiltMath.padDragRadius, 36)
        tests.expectEqual(MotionTiltMath.padRawDegrees, 90)
        let centre = MotionTiltMath.padNormalized(dx: 0, dy: 0)
        tests.expectVector(centre, 0, 0)
        let edge = MotionTiltMath.padNormalized(dx: 36, dy: 0)
        tests.expectVector(edge, 1, 0, "36 pt reaches the unit edge")
        let outside = MotionTiltMath.padNormalized(dx: 100, dy: 0)
        tests.expectVector(outside, 1, 0, "beyond 36 pt is radially clamped")
        let diagonal = MotionTiltMath.padNormalized(dx: 36 * 0.5, dy: 36 * 0.5)
        tests.expectVector(diagonal, 0.5, 0.5, "inside the circle keeps the raw ratio")
        let farDiagonal = MotionTiltMath.padNormalized(dx: 36, dy: 36)
        tests.expectClose(farDiagonal.magnitude, 1, tolerance: 0.0001, "radial unit clamp")
        tests.expectClose(farDiagonal.x, farDiagonal.y, tolerance: 0.0001)
        let raw = MotionTiltMath.padRawDegrees(normalized: MotionTiltVector(x: 0.5, y: 0.5))
        tests.expectVector(raw, 45, 45, "raw = u * 90 degrees")
    }

    tests.test("pad vectors: u -> raw -> tilt (deadzone/sensitivity/clamp)") {
        // Each point is u * 36 pt, so the runner exercises the finger-offset path.
        let cases: [(Double, Double, Double, Double)] = [
            (0, 0, 0, 0),
            (0.02, 0, 0, 0),
            (0.1, 0, 0.104720, 0),
            (0.25, 0, 0.340339, 0),
            (0.5, 0, 0.733038, 0),
            (1, 0, 0.785398, 0),
            (-1, 0, -0.785398, 0),
            (0, 1, 0, 0.785398),
            (0, -1, 0, -0.785398),
            (0.5, 0.5, 0.555360, 0.555360),
            (0.6, 0.8, 0.471239, 0.628319),
            (0.8, 0.6, 0.628319, 0.471239),
        ]
        for (ux, uy, tx, ty) in cases {
            let dx = ux * 36
            let dy = uy * 36
            let raw = MotionTiltMath.padRawDegrees(dx: dx, dy: dy)
            let tilt = MotionTiltMath.padTilt(dx: dx, dy: dy)
            tests.expectVector(tilt, tx, ty, 0.0001, "u=(\(ux), \(uy)) raw=\(degrees(raw))" )
            let normalized = MotionTiltMath.padNormalized(dx: dx, dy: dy)
            tests.expectVector(normalized, ux, uy, 0.0001, "u=(\(ux), \(uy))")
        }
        // Far outside the pad: radial clamp to u=(1,0) -> 45 degrees.
        let far = MotionTiltMath.padTilt(dx: 500, dy: 0)
        tests.expectVector(far, 0.785398, 0)
        // Pad uses the same invert switches as every source.
        let inverted = MotionTiltMath.padTilt(dx: 18, dy: 0,
                                              settings: { var s = MotionTiltSettings.default; s.invertX = true; return s }())
        tests.expectVector(inverted, -0.733038, 0, "42 degrees inverted")
        // Releasing the pad is raw (0, 0) -> tilt (0, 0).
        tests.expectVector(MotionTiltMath.padTilt(dx: 0, dy: 0), 0, 0, "release recentres")
    }

    // MARK: CoreMotion mapping (contract 10.4, v1.2/v1.3 formula)

    tests.test("CoreMotion mapping: portrait, both landscape directions (9 vectors)") {
        tests.expectVector(gravity(0, -1, 0, .portrait), 0, 0, 0.05, "portrait level")
        tests.expectVector(gravity(0.5, -0.866, 0, .portrait), 30, 0, 0.05, "right edge down")
        tests.expectVector(gravity(-0.5, -0.866, 0, .portrait), -30, 0, 0.05, "left edge down")
        tests.expectVector(gravity(0, -0.9397, -0.342, .portrait), 0, 20, 0.05, "top back / screen up")
        tests.expectVector(gravity(0, -0.9397, 0.342, .portrait), 0, -20, 0.05, "top forward / screen down")
        tests.expectVector(gravity(-1, 0, 0, .landscapeHomeRight), 0, 0, 0.05, "home right level")
        tests.expectVector(gravity(-0.866, -0.5, 0, .landscapeHomeRight), 30, 0, 0.05,
                           "home right, right edge down")
        tests.expectVector(gravity(1, 0, 0, .landscapeHomeLeft), 0, 0, 0.05, "home left level")
        tests.expectVector(gravity(0.866, 0.5, 0, .landscapeHomeLeft), 30, 0, 0.05,
                           "home left, right edge down")
        // The old -sy denominator would report 180 degrees at rest; guard it.
        tests.expect(!(gravity(0, -1, 0, .portrait).magnitude > 1), "level is not 180 degrees")
    }

    tests.test("CoreMotion screen gravity mapping per orientation") {
        let portrait = MotionTiltMath.screenGravity(gravityX: 0.1, gravityY: -0.2, gravityZ: 0.3, orientation: .portrait)
        tests.expectClose(portrait.sx, 0.1)
        tests.expectClose(portrait.sy, 0.2)
        tests.expectClose(portrait.sz, 0.3)
        let right = MotionTiltMath.screenGravity(gravityX: 0.1, gravityY: -0.2, gravityZ: 0.3,
                                                 orientation: .landscapeHomeRight)
        tests.expectClose(right.sx, 0.2)
        tests.expectClose(right.sy, -0.1)
        tests.expectClose(right.sz, 0.3)
        let left = MotionTiltMath.screenGravity(gravityX: 0.1, gravityY: -0.2, gravityZ: 0.3,
                                                orientation: .landscapeHomeLeft)
        tests.expectClose(left.sx, -0.2)
        tests.expectClose(left.sy, 0.1)
        tests.expectClose(left.sz, 0.3)
        // Any non-finite gravity sample is dropped, never propagated.
        tests.expectVector(gravity(.nan, -1, 0, .portrait), 0, 0, 0.0001)
    }

    tests.test("CoreMotion recenter: zero subtraction, level after recenter, wrap and limit") {
        // Contract 10.4 #10: raw (30, 0) with zero (10, 5) -> (20, -5) -> pipeline.
        let raw = MotionTiltMath.recenteredRawDegrees(rawX: 30, rawY: 0, zeroX: 10, zeroY: 5)
        tests.expectVector(raw, 20, -5, 0.0001)
        let tilt = MotionTiltMath.process(rawX: raw.x, rawY: raw.y, settings: .default)
        tests.expectVector(tilt, 0.298269, -0.074567)
        // A recenter right now means the next sample at the same pose is level.
        tests.expectVector(MotionTiltMath.recenteredRawDegrees(rawX: 30, rawY: 0, zeroX: 30, zeroY: 0), 0, 0)
        // Angle difference wraps across +-180, then the usable tilt range +-90.
        let wrapped = MotionTiltMath.recenteredRawDegrees(rawX: -170, rawY: 0, zeroX: 175, zeroY: 0)
        tests.expectVector(wrapped, 15, 0, 0.0001)
        let limited = MotionTiltMath.recenteredRawDegrees(rawX: 85, rawY: 0, zeroX: -20, zeroY: 0)
        tests.expectVector(limited, 90, 0, 0.0001, "difference clamped to +-90")
        // Device recenter path: portrait right tilt 30, zero (10, 5) -> same result.
        let device = MotionTiltMath.deviceRecenteredRawDegrees(gravityX: 0.5, gravityY: -0.866,
                                                               gravityZ: 0, orientation: .portrait,
                                                               zeroX: 10, zeroY: 5)
        tests.expectVector(device, 20, -5, 0.05)
        // Non-finite recenter/zero values are treated as zero, not NaN.
        let safe = MotionTiltMath.recenteredRawDegrees(rawX: .nan, rawY: 10, zeroX: .nan, zeroY: 0)
        tests.expectVector(safe, 0, 10, 0.0001)
    }

    // MARK: Hard clamps and settings

    tests.test("hard clamp: degrees and vectors stay inside +-pi/2 with finite values") {
        tests.expectClose(MotionTiltMath.hardClamp(degrees: 200), .pi / 2)
        tests.expectClose(MotionTiltMath.hardClamp(degrees: -200), -.pi / 2)
        tests.expectClose(MotionTiltMath.hardClamp(degrees: 90), .pi / 2)
        tests.expectClose(MotionTiltMath.hardClamp(degrees: .nan), 0)
        tests.expectClose(MotionTiltMath.hardClamp(degrees: .infinity), 0)
        tests.expectVector(MotionTiltMath.hardClamp(MotionTiltVector(x: 2, y: -2)), .pi / 2, -.pi / 2)
        tests.expectVector(MotionTiltMath.hardClamp(MotionTiltVector(x: .nan, y: 0.5)), 0, 0.5)
        tests.expectVector(MotionTiltMath.hardClamp(MotionTiltVector(x: .infinity, y: .nan)), 0, 0)
        // The pipeline can never exceed the FFI hard limit even with extreme settings.
        let huge = process(1e9, 1e9) { $0.tiltClampDegrees = 90; $0.sensitivity = 2.0 }
        tests.expect(huge.magnitude <= 1.5708 + 0.0001, "pipeline result \(huge)")
        tests.expect(abs(huge.x) <= .pi / 2 + 0.0001 && abs(huge.y) <= .pi / 2 + 0.0001)
    }

    tests.test("settings defaults, ranges and non-finite sanitising") {
        let d = MotionTiltSettings.default
        tests.expectEqual(d.enabled, false)
        tests.expectEqual(d.source, .coreMotion)
        tests.expectEqual(d.sensitivity, 1.0)
        tests.expectEqual(d.tiltClampDegrees, 45.0)
        tests.expectEqual(d.deadzoneDegrees, 3.0)
        tests.expectEqual(d.invertX, false)
        tests.expectEqual(d.invertY, false)
        var high = d
        high.sensitivity = 9
        high.tiltClampDegrees = 200
        high.deadzoneDegrees = 50
        let clamped = high.sanitized()
        tests.expectEqual(clamped.sensitivity, 2.0)
        tests.expectEqual(clamped.tiltClampDegrees, 90.0)
        tests.expectEqual(clamped.deadzoneDegrees, 10.0)
        var low = d
        low.sensitivity = -1
        low.tiltClampDegrees = 0
        low.deadzoneDegrees = -5
        let clampedLow = low.sanitized()
        tests.expectEqual(clampedLow.sensitivity, 0.5)
        tests.expectEqual(clampedLow.tiltClampDegrees, 15.0)
        tests.expectEqual(clampedLow.deadzoneDegrees, 0.0)
        var broken = d
        broken.sensitivity = .nan
        broken.tiltClampDegrees = .infinity
        broken.deadzoneDegrees = -.infinity
        let fallback = broken.sanitized()
        tests.expectEqual(fallback.sensitivity, 1.0)
        tests.expectEqual(fallback.tiltClampDegrees, 45.0)
        tests.expectEqual(fallback.deadzoneDegrees, 3.0)
        // process() applies the same sanitising: an out-of-range sensitivity/clamp
        // behaves like the clamped settings, never NaN or above 90 degrees.
        // Sanitised to sensitivity 2.0 and clamp 90: (30-3)*2 = 54 degrees.
        tests.expectVector(process(30, 0) { $0.sensitivity = 9; $0.tiltClampDegrees = 200 },
                           rad(54), 0)
    }

    // MARK: InputState tilt and clear paths (contract 4 / 10.5)

    tests.test("InputState: tilt defaults, snapshot merge, clamp and clear paths") {
        let state = InputState()
        let initial = state.snapshot()
        tests.expectEqual(initial.tiltX, 0)
        tests.expectEqual(initial.tiltY, 0)
        tests.expectEqual(initial.buttons, 0)

        state.setMotionTilt(x: 0.5, y: -0.25)
        state.setOverlayButton(ZKButton.a, pressed: true)
        state.setOverlayStick(x: 0.2, y: 0.3)
        state.setTouch(x: 10, y: 20)
        let merged = state.snapshot()
        tests.expectEqual(merged.tiltX, 0.5)
        tests.expectEqual(merged.tiltY, -0.25)
        tests.expectEqual(merged.buttons, ZKButton.a)
        tests.expectClose(Double(merged.circleX), 0.2)
        tests.expectClose(Double(merged.circleY), 0.3)
        tests.expect(merged.touch)

        state.setMotionTilt(x: .infinity, y: .nan)
        let nonFinite = state.snapshot()
        tests.expectEqual(nonFinite.tiltX, 0)
        tests.expectEqual(nonFinite.tiltY, 0)

        state.setMotionTilt(x: 10, y: -10)
        let hard = state.snapshot()
        tests.expectClose(Double(hard.tiltX), .pi / 2, tolerance: 0.0001)
        tests.expectClose(Double(hard.tiltY), -.pi / 2, tolerance: 0.0001)

        state.clearMotionTilt()
        tests.expectEqual(state.snapshot().tiltX, 0)
        tests.expectEqual(state.snapshot().tiltY, 0)

        // Paused / background / stop paths clear the whole snapshot.
        state.setMotionTilt(x: 0.3, y: 0.2)
        state.clearAll()
        let cleared = state.snapshot()
        tests.expectEqual(cleared.tiltX, 0)
        tests.expectEqual(cleared.tiltY, 0)
        tests.expectEqual(cleared.buttons, 0)
        tests.expect(!cleared.touch)

        // clearOverlay (hiding the overlay / pausing) clears the tilt too.
        state.setMotionTilt(x: 0.3, y: 0.2)
        state.setOverlayButton(ZKButton.b, pressed: true)
        state.clearOverlay()
        let overlayCleared = state.snapshot()
        tests.expectEqual(overlayCleared.tiltX, 0)
        tests.expectEqual(overlayCleared.tiltY, 0)
        tests.expectEqual(overlayCleared.buttons, 0)

        // A source switch clears only the motion tilt; other inputs stay.
        state.setOverlayButton(ZKButton.b, pressed: true)
        state.setMotionTilt(x: 0.4, y: 0.1)
        state.clearMotionTilt()
        let switched = state.snapshot()
        tests.expectEqual(switched.tiltX, 0)
        tests.expectEqual(switched.tiltY, 0)
        tests.expectEqual(switched.buttons, ZKButton.b)
    }

    tests.test("source switch and enable-off semantics: tilt is zero unless set") {
        // Every fresh snapshot starts at zero tilt (default off), and clearing
        // the source before the next frame leaves no stale value.
        let state = InputState()
        for _ in 0..<3 {
            tests.expectEqual(state.snapshot().tiltX, 0)
            tests.expectEqual(state.snapshot().tiltY, 0)
        }
        state.setMotionTilt(x: 0.7, y: -0.6)
        state.clearAll()
        state.setMotionTilt(x: 0, y: 0)
        tests.expectEqual(state.snapshot().tiltX, 0)
        tests.expectEqual(state.snapshot().tiltY, 0)
    }
}