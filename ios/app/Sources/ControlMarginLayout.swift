//
//  ControlMarginLayout.swift
//  3ds2apple
//
//  Safe-area margin anchors for the app-only quick save/load buttons (0.6.2-beta2,
//  task-101 user requirement): quick buttons stay visible but sit OUTSIDE the
//  game picture, in the notch / Dynamic Island band (portrait top) or the side
//  safe-area strips (landscape). Pure geometry so the anchors can be unit
//  tested for A (44 pt notch), B (59 pt island), old no-notch phones and iPad.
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
    /// Vertical position of the upper/lower side-strip anchors as a fraction of
    /// the content-box height: the upper third avoids the centre notch/island
    /// and the home indicator at the bottom.
    static let upperFraction: CGFloat = 0.30
    static let lowerFraction: CGFloat = 0.70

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
            if topBand >= diameter + 2 * pad {
                let x = leading ? rect.minX + pad + half : rect.maxX - pad - half
                return ControlMarginFrame(center: clamp(CGPoint(x: x, y: topBand / 2)),
                                          isInMargin: true)
            }
            // No usable top margin (old status-bar-hidden phone, short iPad
            // status bar): fall back to the content box's top corner.
            let x = leading ? rect.minX + pad + half : rect.maxX - pad - half
            return ControlMarginFrame(center: clamp(CGPoint(x: x, y: rect.minY + pad + half)),
                                      isInMargin: false)

        case .leadingUpper, .leadingLower, .trailingUpper, .trailingLower:
            let leading = anchor == .leadingUpper || anchor == .leadingLower
            let upper = anchor == .leadingUpper || anchor == .trailingUpper
            let sideBand = leading ? leadingBand : trailingBand
            if sideBand >= diameter + 2 * pad {
                let x = leading ? sideBand / 2 : full.width - sideBand / 2
                let fraction = upper ? upperFraction : lowerFraction
                let y = rect.minY + rect.height * fraction
                return ControlMarginFrame(center: clamp(CGPoint(x: x, y: y)),
                                          isInMargin: true)
            }
            // No usable side strip (no-notch phone, iPad): fall back to the
            // content box's top centre (40% / 60% width). The top corners are
            // occupied by Azahar's L/R, so the centre is the free fallback.
            let x = rect.minX + rect.width * (leading ? 0.40 : 0.60)
            return ControlMarginFrame(center: clamp(CGPoint(x: x, y: rect.minY + pad + half)),
                                      isInMargin: false)
        }
    }
}
