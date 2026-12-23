//
//  MotionBridge.swift
//  3ds2apple
//
//  The C ABI side of motion input:
//    void zk_set_tilt(zk_system_t system, float tilt_x, float tilt_y);
//      0.6.5 2-axis touch-pad tilt (radians; +x screen right, +y screen down).
//    void zk_set_motion(zk_system_t system, float gravity_x, float gravity_y,
//                       float gravity_z, float rate_x, float rate_y, float rate_z);
//      0.6.6 raw 3-axis Device motion in the screen/player frame S (+X screen
//      right, +Y screen up, +Z out of the screen; upright gravity (0,-1,0),
//      yaw = rate_y); gravity in g, rotation rate in degrees/second.
//  Both are additive overlay FFI (ios/ZakuroBridge.h; gpu 0014/overlay).
//
//  Semantics (motion contract v2.1): thread-local, consume-once by the next
//  zk_set_input() on the same thread; a missing call / pause fails safe
//  (upright, not a stale sample). zk_set_tilt and zk_set_motion are separate
//  slots and zk_set_input consumes both each frame; when both are set for one
//  frame the raw 3-axis motion wins and tilt is consumed/reset. Call these on
//  the runtime serial queue immediately before zk_set_cstick()/zk_set_input().
//  The runtime clamps (gravity +-4 g, rate +-2000 deg/s, non-finite -> 0) and
//  maps S -> the 3DS HID body axes; NULL system is a no-op. The app calls
//  setTilt for the Touch pad source and setMotion for Device motion, never
//  both in one frame.
//

import Foundation

enum MotionBridge {
    /// Hands this frame's 2-axis touch-pad tilt (radians) to the next
    /// zk_set_input(). The caller passes (system, tiltX, tiltY) positionally.
    static func setTilt(_ system: zk_system_t, _ x: Float, _ y: Float) {
        zk_set_tilt(system, x, y)
    }

    /// Hands this frame's raw 3-axis Device motion (screen frame S: gravity g,
    /// rate deg/s) to the next zk_set_input(). (0, -1, 0) + zero rate is the
    /// explicit upright fail-safe used on paused/inactive frames.
    static func setMotion(_ system: zk_system_t,
                          _ gravityX: Float, _ gravityY: Float, _ gravityZ: Float,
                          _ rateX: Float, _ rateY: Float, _ rateZ: Float) {
        zk_set_motion(system, gravityX, gravityY, gravityZ, rateX, rateY, rateZ)
    }
}
