//
//  MotionBridge.swift
//  3ds2apple
//
//  The C ABI side of the 0.6.5 2-axis tilt: zk_set_tilt(system, tiltX, tiltY).
//  Additive overlay FFI (gpu task-32); no Zakuro HID or patch change.
//
//  Contract (ios/ZakuroBridge.h / motion contract v1.3 section 2):
//    void zk_set_tilt(zk_system_t system, float tilt_x, float tilt_y);
//  - thread-local, consumed by the next zk_set_input() on the same thread
//    (consume-once: zk_set_input reads it into InputState.tilt and resets it
//    to (0, 0)); a missing call or a pause therefore fails safe to level.
//  - +x = tilt toward the screen right; +y = tilt toward the screen down;
//    radians, hard-clamped to +-pi/2; non-finite axes become 0; NULL no-op.
//  - call it on the runtime serial queue immediately before zk_set_cstick()/
//    zk_set_input() so both run on the thread the next frame consumes.
//

import Foundation

enum MotionBridge {
    /// Hands this frame's 2-axis tilt (radians) to the next zk_set_input().
    /// The caller passes (system, tiltX, tiltY) positionally.
    static func setTilt(_ system: zk_system_t, _ x: Float, _ y: Float) {
        zk_set_tilt(system, x, y)
    }
}
