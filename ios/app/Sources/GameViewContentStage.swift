//
//  GameViewContentStage.swift
//  3ds2apple
//
//  The safe-area content box inside the full game window (0.6.2-beta1).
//
//  The picture, the on-screen controls, the whole skin (background art, item
//  art, holes and hit frames) and the touchscreen mapping all live in this box,
//  so a notch or Dynamic Island never covers the top screen and landscape
//  screens/controls/skins stay clear of the sensor housing. Only the black
//  window background stays edge-to-edge; the whole skin is content-inset since
//  task-99 (a full-window skin background drifted from the content-box items).
//
//  Pure Foundation/CoreGraphics so the box maths can be unit tested on the host
//  (SettingsModelTests); GameViewDeviceMetrics supplies the live insets.
//

import CoreGraphics
import Foundation

/// The safe-area content rectangle inside the full game window, in points.
struct GameViewContentStage: Equatable {
    /// The full window size the content box was derived from.
    let fullSize: CGSize
    /// The content rectangle in full-window coordinates (origin = safe-area
    /// leading/top). Equal to the full rectangle when no usable inset exists.
    let rect: CGRect

    /// Insets are clamped to non-negative values. If they would leave a box
    /// smaller than the minimum (bad/transient metrics during rotation), the
    /// full window is used instead so the picture never collapses.
    init(fullSize: CGSize,
         top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat,
         minimumSide: CGFloat = 80) {
        let full = CGSize(width: max(fullSize.width, 1), height: max(fullSize.height, 1))
        let safeTop = max(top, 0)
        let safeLeading = max(leading, 0)
        let safeBottom = max(bottom, 0)
        let safeTrailing = max(trailing, 0)
        let width = full.width - safeLeading - safeTrailing
        let height = full.height - safeTop - safeBottom
        self.fullSize = full
        if width >= minimumSide, height >= minimumSide {
            self.rect = CGRect(x: safeLeading, y: safeTop, width: width, height: height)
        } else {
            self.rect = CGRect(origin: .zero, size: full)
        }
    }

    var size: CGSize { rect.size }
    var origin: CGPoint { rect.origin }

    /// A content-coordinate rectangle expressed in full-window coordinates.
    /// Kept as a general helper and unit-tested; since task-99 the skin
    /// background layer and its holes stay in content coordinates.
    func rectInFull(_ contentRect: CGRect) -> CGRect {
        contentRect.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// A content-coordinate point expressed in full-window coordinates.
    func pointInFull(_ point: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + point.x, y: rect.minY + point.y)
    }
}
