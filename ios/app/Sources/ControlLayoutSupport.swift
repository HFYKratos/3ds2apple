//
//  ControlLayoutSupport.swift
//  3ds2apple
//
//  Pure position helper shared by the control layout and the skin artwork layer.
//  Kept in its own Foundation-only file so ControlLayout can be unit tested
//  without dragging in the ControllerSkin geometry (0.6.2-beta2).
//

import Foundation

/// Position maths for the app's default controls when a skin owns the look and
/// the user manually turns the app's controls back on (0.5.1 beta6). The skin's
/// own artwork already occupies the skin-declared control positions, so the
/// app's defaults are shown as one cluster centred on the screen; the user can
/// then move/resize them with the normal layout editor.
enum SkinDefaultControlCluster {
    /// The normalised translation that moves the centre of the placements'
    /// bounding box to (0.5, 0.5). The caller clamps the results.
    static func centeringTranslation(xs: [Double], ys: [Double]) -> (dx: Double, dy: Double) {
        guard let minX = xs.min(), let maxX = xs.max(),
              let minY = ys.min(), let maxY = ys.max() else {
            return (0, 0)
        }
        return (0.5 - (minX + maxX) / 2, 0.5 - (minY + maxY) / 2)
    }
}
