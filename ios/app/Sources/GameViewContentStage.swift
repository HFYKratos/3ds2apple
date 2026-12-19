//
//  GameViewContentStage.swift
//  3ds2apple
//
//  The safe-area content box inside the full game window.
//
//  Without a skin (stock), the picture, the app's on-screen controls, the
//  touchscreen mapping and the layout editors all live in this box, so a notch
//  or Dynamic Island never covers the top screen and landscape
//  screens/controls stay clear of the sensor housing. Only the black window
//  background stays edge-to-edge.
//
//  With a skin active (0.6.3) the whole skin is full-window: the skin's
//  background art, item art, hit frames, outputFrames/holes, screens and touch
//  mapping use the whole window (`stageRect(skinArtworkActive: true)`), so the
//  skin is not cut off at the notch / Dynamic Island / home indicator. The
//  safe-area content box is still used for the app-only Quick save/load margin
//  anchors in both modes: they stay clear of the sensor and the picture.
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

    /// The stage the running game content is laid out in: the whole game window
    /// while a skin owns the look (0.6.3: background art, item art, hit frames,
    /// outputFrames/holes, screens, touch mapping, app controls, Settings gear,
    /// HUD and the control editor all share one full-window coordinate space),
    /// or the safe-area content box for the app's own (stock) layout.
    func stageRect(skinArtworkActive: Bool) -> CGRect {
        skinArtworkActive ? CGRect(origin: .zero, size: fullSize) : rect
    }

    /// `stageRect(skinArtworkActive:).size`.
    func stageSize(skinArtworkActive: Bool) -> CGSize {
        stageRect(skinArtworkActive: skinArtworkActive).size
    }

    /// A content-coordinate rectangle expressed in full-window coordinates.
    /// Kept as a general helper and unit-tested (mapping helpers for the
    /// stock stage and the safe-area margin math).
    func rectInFull(_ contentRect: CGRect) -> CGRect {
        contentRect.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// A content-coordinate point expressed in full-window coordinates.
    func pointInFull(_ point: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + point.x, y: rect.minY + point.y)
    }
}
