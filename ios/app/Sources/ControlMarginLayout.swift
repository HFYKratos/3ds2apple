//
//  ControlMarginLayout.swift
//  3ds2apple
//
//  Safe-area margin anchors for the app-only quick save/load buttons.
//  0.6.2-beta2 (task-101): quick buttons stay visible but sit OUTSIDE the game
//  picture, in the notch / Dynamic Island band (portrait top) or the side
//  safe-area strips (landscape). 0.6.2-beta3 (task-109 ④, user rule): portrait
//  moves inward to 16% / 84% of the width (not the top corners, clear of the
//  sensor with a gap); landscape puts BOTH buttons in the leading strip, one
//  above and one below the sensor housing (16% / 84% of the full height, not
//  the corners; the leading strip is safe in either landscape orientation).
//  Pure geometry so the anchors can be unit tested for A (44 pt notch), B
//  (59 pt island), old no-notch phones and iPad.
//

import CoreGraphics
import Foundation

/// The resolved centre of one margin-anchored control, in full-window points.
struct ControlMarginFrame: Equatable {
    let center: CGPoint
    /// True when the button sits in the safe-area margin; false when the margin
    /// was too small (no-notch / iPad) and the resolver fell back to the
    /// content box's top corner.
    let isInMargin: Bool
}

enum ControlMarginLayout {
    /// Gap between the screen edge and the button in the margin, and between the
    /// content box and the button in the in-content fallback.
    static let padding: CGFloat = 4
    /// 0.6.2-beta3 (user rule): portrait Quick buttons no longer hug the top
    /// corners; they move inward to 16% / 84% of the width so they sit beside
    /// the notch / Dynamic Island with a safe gap. The same 16% / 84% fractions
    /// place the landscape buttons in the upper / lower quarter of the window:
    /// above and below the sensor housing (A notch side span ~83..292 pt,
    /// B island ~152..278 pt at 375/430 pt high), not at the corners.
    static let leadingFraction: CGFloat = 0.16
    static let trailingFraction: CGFloat = 0.84
    /// No-side-strip fallback (no-notch phone, iPad): the two buttons sit at
    /// the content box's top centre 40% / 60%, clear of Azahar's L/R corners.
    static let sideFallbackUpperFraction: CGFloat = 0.40
    static let sideFallbackLowerFraction: CGFloat = 0.60

    /// Resolves one anchor. `diameter` is the control's point size (the profile
    /// size times the content box's shorter side, already size-scaled).
    static func frame(for anchor: ControlMarginAnchor,
                      diameter: CGFloat,
                      content: GameViewContentStage) -> ControlMarginFrame {
        let full = content.fullSize
        let rect = content.rect
        let half = max(diameter, 1) / 2
        let pad = padding
        let topBand = max(rect.minY, 0)
        let bottomBand = max(full.height - rect.maxY, 0)
        let leadingBand = max(rect.minX, 0)
        let trailingBand = max(full.width - rect.maxX, 0)

        func clamp(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(max(point.x, half), max(full.width - half, half)),
                    y: min(max(point.y, half), max(full.height - half, half)))
        }

        switch anchor {
        case .topLeading, .topTrailing:
            let leading = anchor == .topLeading
            let fraction = leading ? leadingFraction : trailingFraction
            if topBand >= diameter + 2 * pad {
                let x = full.width * fraction
                return ControlMarginFrame(center: clamp(CGPoint(x: x, y: topBand / 2)),
                                          isInMargin: true)
            }
            // No usable top margin (old status-bar-hidden phone, short iPad
            // status bar): fall back inside the content box, still inward at
            // 16% / 84% rather than in the corners.
            let x = rect.minX + rect.width * fraction
            return ControlMarginFrame(center: clamp(CGPoint(x: x, y: rect.minY + pad + half)),
                                      isInMargin: false)

        case .leadingUpper, .leadingLower, .trailingUpper, .trailingLower:
            let leading = anchor == .leadingUpper || anchor == .leadingLower
            let upper = anchor == .leadingUpper || anchor == .trailingUpper
            let sideBand = leading ? leadingBand : trailingBand
            if sideBand >= diameter + 2 * pad {
                // Both landscape Quick buttons live in the leading strip; the
                // upper one sits above the sensor housing and the lower one
                // below it (16% / 84% of the full window height, not the top /
                // bottom corners and clear of the notch / island). The leading
                // strip exists in both landscape orientations, so the pair
                // stays reachable whether the sensor is on the left or right.
                let x = leading ? sideBand / 2 : full.width - sideBand / 2
                let fraction = upper ? leadingFraction : trailingFraction
                let y = full.height * fraction
                return ControlMarginFrame(center: clamp(CGPoint(x: x, y: y)),
                                          isInMargin: true)
            }
            // No usable side strip (no-notch phone, iPad): fall back inside the
            // content box's top centre. Upper/lower get separate 40% / 60%
            // columns so the pair never overlaps and avoids Azahar's L/R.
            let fraction = upper ? sideFallbackUpperFraction : sideFallbackLowerFraction
            let x = rect.minX + rect.width * fraction
            return ControlMarginFrame(center: clamp(CGPoint(x: x, y: rect.minY + pad + half)),
                                      isInMargin: false)
        }
    }
}
