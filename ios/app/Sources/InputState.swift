//
//  InputState.swift
//  3ds2apple
//
//  I3-T1: thread-safe input aggregation (on-screen controls + GameController)
//  and the button bit mapping for zk_set_input().
//
//  The on-screen controls and the controller handlers write on the main
//  thread; the frame loop reads exactly one snapshot on the runtime serial
//  queue immediately before zk_run_frame(). Every access goes through `lock`.
//

import Foundation

/// 3DS HID button bits, taken straight from ZK_BUTTON_* in ios/ZakuroBridge.h
/// so the Swift side cannot drift from the C ABI.
enum ZKButton {
    static let a = UInt32(ZK_BUTTON_A)
    static let b = UInt32(ZK_BUTTON_B)
    static let select = UInt32(ZK_BUTTON_SELECT)
    static let start = UInt32(ZK_BUTTON_START)
    static let right = UInt32(ZK_BUTTON_RIGHT)
    static let left = UInt32(ZK_BUTTON_LEFT)
    static let up = UInt32(ZK_BUTTON_UP)
    static let down = UInt32(ZK_BUTTON_DOWN)
    static let r = UInt32(ZK_BUTTON_R)
    static let l = UInt32(ZK_BUTTON_L)
    static let x = UInt32(ZK_BUTTON_X)
    static let y = UInt32(ZK_BUTTON_Y)
    static let zl = UInt32(ZK_BUTTON_ZL)
    static let zr = UInt32(ZK_BUTTON_ZR)
}

/// Immutable per-frame input snapshot, passed to zk_set_input().
struct InputSnapshot {
    /// ZK_BUTTON_* bit mask.
    var buttons: UInt32 = 0
    /// Circle Pad, -1.0 ... 1.0, +x right / +y up.
    var circleX: Float = 0
    var circleY: Float = 0
    /// New 3DS C-stick, same convention as the Circle Pad. It is pushed with
    /// zk_set_cstick() (the older zk_set_input() call has no C-stick parameter).
    var cStickX: Float = 0
    var cStickY: Float = 0
    /// 2-axis motion tilt in radians (0.6.5): +x toward the screen right,
    /// +y toward the screen down; (0, 0) is level. Pushed with zk_set_tilt()
    /// before zk_set_input() on the runtime queue; no yaw is produced.
    var tiltX: Float = 0
    var tiltY: Float = 0
    /// True when the frame loop should push the raw 3-axis slot
    /// (zk_set_motion) instead of the 2-axis touch-pad slot (zk_set_tilt):
    /// motion enabled with Device motion as the source. False (the default)
    /// keeps the 0.6.5 flat 2-axis fallback when motion is off or the pad is
    /// selected, so turning motion off changes nothing for existing users.
    var motionThreeAxis: Bool = false
    /// 3-axis Device motion in the screen/player frame S (0.6.6): gravity in g
    /// and rotation rate in deg/s; upright and still is gravity (0, -1, 0) and
    /// rate 0. Pushed with zk_set_motion() before zk_set_input(); raw, so no
    /// tilt shaping applies. The defaults are the upright fail-safe.
    var motionGravityX: Float = 0
    var motionGravityY: Float = -1
    var motionGravityZ: Float = 0
    var motionRateX: Float = 0
    var motionRateY: Float = 0
    var motionRateZ: Float = 0
    /// Touchscreen contact in lower-screen pixels.
    var touch: Bool = false
    var touchX: UInt16 = 0
    var touchY: UInt16 = 0
}

/// Merges every input source into one snapshot.
final class InputState {
    private let lock = NSLock()

    /// Bits pressed on the on-screen controls.
    private var overlayButtons: UInt32 = 0
    /// Bits pressed on a connected hardware controller.
    private var controllerButtons: UInt32 = 0
    /// Left thumbstick, -1.0 ... 1.0.
    private var controllerStickX: Float = 0
    private var controllerStickY: Float = 0
    /// Right thumbstick, forwarded as the C-stick (0 when there is none).
    private var controllerCStickX: Float = 0
    private var controllerCStickY: Float = 0
    /// 2-axis motion tilt in radians (+x right, +y down); zero when no motion
    /// source is active or after any paused/background/stop clear.
    private var motionTiltX: Float = 0
    private var motionTiltY: Float = 0
    /// Whether the frame loop pushes the raw 3-axis slot (motion enabled with
    /// Device motion as the source). Config-like: kept across clears.
    private var motionThreeAxis = false
    /// 3-axis Device motion in the screen/player frame S: gravity (g) and
    /// rotation rate (deg/s). Upright/rest (and the paused/stop clear) is
    /// gravity (0, -1, 0), rate 0, which the frame loop always pushes for the
    /// 3-axis source (an inactive frame gets upright, not a stale sample).
    private var motionGravityX: Float = 0
    private var motionGravityY: Float = -1
    private var motionGravityZ: Float = 0
    private var motionRateX: Float = 0
    private var motionRateY: Float = 0
    private var motionRateZ: Float = 0
    /// On-screen Circle Pad / C-stick vectors, -1.0 ... 1.0.
    private var overlayStickX: Float = 0
    private var overlayStickY: Float = 0
    private var overlayCStickX: Float = 0
    private var overlayCStickY: Float = 0
    /// Touchscreen contact in lower-screen pixels; nil = not touching.
    private var touchX: UInt16?
    private var touchY: UInt16?

    // MARK: - Sources (any thread)

    /// Set/clear one on-screen button bit.
    func setOverlayButton(_ bit: UInt32, pressed: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if pressed {
            overlayButtons |= bit
        } else {
            overlayButtons &= ~bit
        }
    }

    /// Clears the on-screen buttons and the touchscreen contact (used when the
    /// overlay is hidden so nothing stays stuck down).
    func clearOverlay() {
        lock.lock()
        defer { lock.unlock() }
        overlayButtons = 0
        overlayStickX = 0
        overlayStickY = 0
        overlayCStickX = 0
        overlayCStickY = 0
        touchX = nil
        touchY = nil
        // Paused/background/stop paths clear the overlay and must never leave
        // a stale motion tilt or 3-axis sample behind.
        motionTiltX = 0
        motionTiltY = 0
        clearMotionDeviceLocked()
    }

    /// The on-screen Circle Pad vector, -1.0 ... 1.0 (0,0 on release). This is
    /// analog input: it feeds InputState.circleX/circleY, never the D-pad bits.
    func setOverlayStick(x: Float, y: Float) {
        lock.lock()
        defer { lock.unlock() }
        overlayStickX = x
        overlayStickY = y
    }

    /// The on-screen New 3DS C-stick vector, -1.0 ... 1.0.
    func setOverlayCStick(x: Float, y: Float) {
        lock.lock()
        defer { lock.unlock() }
        overlayCStickX = x
        overlayCStickY = y
    }

    /// Replaces the whole hardware-controller button mask.
    func setControllerButtons(_ buttons: UInt32) {
        lock.lock()
        defer { lock.unlock() }
        controllerButtons = buttons
    }

    /// Left thumbstick vector, -1.0 ... 1.0.
    func setControllerStick(x: Float, y: Float) {
        lock.lock()
        defer { lock.unlock() }
        controllerStickX = x
        controllerStickY = y
    }

    /// Right thumbstick vector, -1.0 ... 1.0: the C-stick on a New 3DS title.
    func setControllerCStick(x: Float, y: Float) {
        lock.lock()
        defer { lock.unlock() }
        controllerCStickX = x
        controllerCStickY = y
    }

    /// Clears the controller contribution (disconnect / teardown).
    func clearController() {
        lock.lock()
        defer { lock.unlock() }
        controllerButtons = 0
        controllerStickX = 0
        controllerStickY = 0
        controllerCStickX = 0
        controllerCStickY = 0
    }

    /// Touchscreen contact in lower-screen pixels; nil releases it.
    func setTouch(x: UInt16?, y: UInt16?) {
        lock.lock()
        defer { lock.unlock() }
        touchX = x
        touchY = y
    }

    /// Sets the 2-axis motion tilt in radians (+x screen right, +y screen
    /// down). Non-finite axes become 0; each axis is hard-clamped to +-pi/2.
    func setMotionTilt(x: Double, y: Double) {
        lock.lock()
        defer { lock.unlock() }
        let limit = Float.pi / 2
        motionTiltX = x.isFinite ? min(max(Float(x), -limit), limit) : 0
        motionTiltY = y.isFinite ? min(max(Float(y), -limit), limit) : 0
    }

    /// Clears only the 2-axis motion tilt (touch-pad release, source switch,
    /// leaving the game).
    func clearMotionTilt() {
        lock.lock()
        defer { lock.unlock() }
        motionTiltX = 0
        motionTiltY = 0
    }

    /// Selects which motion slot the frame loop pushes: true = raw 3-axis
    /// Device motion (zk_set_motion), false = 2-axis touch-pad tilt
    /// (zk_set_tilt, also the 0.6.5 fallback when motion is off).
    func setMotionThreeAxis(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        motionThreeAxis = enabled
    }

    /// Sets one mapped 3-axis Device motion sample in the screen frame S
    /// (gravity g, rate deg/s). Non-finite components become 0; MotionThreeAxis
    /// already clamped them to the FFI limits.
    func setMotionDevice(gravityX: Double, gravityY: Double, gravityZ: Double,
                         rateX: Double, rateY: Double, rateZ: Double) {
        lock.lock()
        defer { lock.unlock() }
        motionGravityX = gravityX.isFinite ? Float(gravityX) : 0
        motionGravityY = gravityY.isFinite ? Float(gravityY) : 0
        motionGravityZ = gravityZ.isFinite ? Float(gravityZ) : 0
        motionRateX = rateX.isFinite ? Float(rateX) : 0
        motionRateY = rateY.isFinite ? Float(rateY) : 0
        motionRateZ = rateZ.isFinite ? Float(rateZ) : 0
    }

    /// Resets the 3-axis sample to the upright fail-safe: gravity (0, -1, 0),
    /// rate 0 (the 3DS HID upright, not the 2-axis flat fallback).
    func clearMotionDevice() {
        lock.lock()
        defer { lock.unlock() }
        clearMotionDeviceLocked()
    }

    private func clearMotionDeviceLocked() {
        motionGravityX = 0
        motionGravityY = -1
        motionGravityZ = 0
        motionRateX = 0
        motionRateY = 0
        motionRateZ = 0
    }

    /// Clears every source.
    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        overlayButtons = 0
        controllerButtons = 0
        controllerStickX = 0
        controllerStickY = 0
        controllerCStickX = 0
        controllerCStickY = 0
        overlayStickX = 0
        overlayStickY = 0
        overlayCStickX = 0
        overlayCStickY = 0
        motionTiltX = 0
        motionTiltY = 0
        clearMotionDeviceLocked()
        touchX = nil
        touchY = nil
    }

    // MARK: - Frame snapshot (runtime queue)

    /// Combined input for the frame that is about to run.
    func snapshot() -> InputSnapshot {
        lock.lock()
        defer { lock.unlock() }
        var snapshot = InputSnapshot()
        snapshot.buttons = overlayButtons | controllerButtons
        // Analog sources add up and clamp: an on-screen stick and a hardware
        // stick pushing the same direction still report at most 1.0, and a
        // resting source contributes 0.
        snapshot.circleX = Self.merge(overlayStickX, controllerStickX)
        snapshot.circleY = Self.merge(overlayStickY, controllerStickY)
        snapshot.cStickX = Self.merge(overlayCStickX, controllerCStickX)
        snapshot.cStickY = Self.merge(overlayCStickY, controllerCStickY)
        snapshot.tiltX = motionTiltX
        snapshot.tiltY = motionTiltY
        snapshot.motionThreeAxis = motionThreeAxis
        snapshot.motionGravityX = motionGravityX
        snapshot.motionGravityY = motionGravityY
        snapshot.motionGravityZ = motionGravityZ
        snapshot.motionRateX = motionRateX
        snapshot.motionRateY = motionRateY
        snapshot.motionRateZ = motionRateZ
        if let touchX, let touchY {
            snapshot.touch = true
            snapshot.touchX = touchX
            snapshot.touchY = touchY
        }
        return snapshot
    }

    /// Adds the on-screen and hardware vectors of one axis and clamps to 1.0.
    private static func merge(_ overlay: Float, _ controller: Float) -> Float {
        min(max(overlay + controller, -1.0), 1.0)
    }
}
