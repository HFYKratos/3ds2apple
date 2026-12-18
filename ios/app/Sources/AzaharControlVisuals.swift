//
//  AzaharControlVisuals.swift
//  3ds2apple
//  SPDX-License-Identifier: GPL-3.0-or-later
//  Portions derived from the Azahar Emulator Android touch-overlay behaviour
//  (InputOverlay*.kt, res/values/integers.xml; GPL-3.0-or-later; see NOTICE and
//  THIRD_PARTY_LICENSES.md). Modifications for 3ds2apple (2026-12-18): the
//  measured proportions and interaction rules were reimplemented as original
//  SwiftUI vector drawing; no Azahar PNG/XML assets are copied.
//
//  0.6.2-beta3 (task-109 ③): vector geometry/style metrics for the Azahar-style
//  touch controls. Azahar's Android overlay PNGs are GPL-3.0-or-later and are
//  NOT copied into the product; these are independent vector proportions and
//  interaction constants derived from the measured spec in
//  .internal/beta3-azahar-components.md (L/R pill 2.04:1 at 49% slot height,
//  face 44% glyph / Start 22% glyph, D-pad arm 32.3% span with 16% tip radius
//  and 0.5 per-axis dead zone, joystick caps 65% / 77% of their slots).
//

import CoreGraphics
import Foundation

/// Which vector treatment a control gets. Kept pure so the mapping and the
/// proportions can be unit tested without UIKit/SwiftUI.
enum AzaharButtonStyleKind: Equatable {
    /// App-only dark chip (Quick save/load, Fast-forward) — no Azahar PNG
    /// equivalent, so the existing style is kept.
    case chip
    /// Light grey circle with dark glyph; pressed inverts (A/B/X/Y, Start,
    /// Select, Settings/HOME, Swap).
    case circle
    /// Light grey horizontal pill, 49% of the square slot height, vertical
    /// centred; the outer end is a semicircle and the inner end is flat
    /// (L/ZL outer left; R/ZR outer right). The slot and hit box stay square.
    case shoulderPill(outerLeft: Bool)
}

enum AzaharControlMetrics {
    // L/R/ZL/ZR: visible pill is 2.04:1 at 49% of the slot height; text glyph
    // height ~59% of the visible pill (≈29% of the slot).
    static let shoulderPillAspect: CGFloat = 2.04
    static let shoulderPillHeightRatio: CGFloat = 0.49
    static let shoulderGlyphHeightRatio: CGFloat = 0.59
    static let shoulderPillInnerCornerRatio: CGFloat = 0.04
    // Face buttons: glyph height ~44% of the slot; Start/Select ~22%.
    static let faceGlyphHeightRatio: CGFloat = 0.44
    static let startGlyphHeightRatio: CGFloat = 0.22
    // D-pad: one plus inside the square slot; arm thickness 32.3% of the span,
    // rounded tips ~16% of the arm thickness; square hit; per-axis dead zone
    // 0.5 (the central ±25% of the slot), at most two adjacent directions.
    static let dpadArmThicknessRatio: CGFloat = 0.323
    static let dpadTipCornerRatio: CGFloat = 0.16
    static let dpadAxisDeadZone: CGFloat = 0.5
    static let dpadBarLengthRatio: CGFloat = 0.14
    static let dpadBarThicknessRatio: CGFloat = 0.05
    static let dpadBarOffsetRatio: CGFloat = 0.33
    // Joystick cap diameters as a fraction of their square slots. The touch
    // math/travel is unchanged (existing analog curve).
    static let circlePadCapRatio: CGFloat = 0.65
    static let cStickCapRatio: CGFloat = 0.77
    static let analogKnobTravel: CGFloat = 0.62

    /// Style mapping by `ControlElement.rawValue`. D-pad/analog slots are not
    /// buttons (they use their own views); unknown values keep the chip style.
    static func style(forRawValue raw: String) -> AzaharButtonStyleKind {
        switch raw {
        case "buttonL", "buttonZL": return .shoulderPill(outerLeft: true)
        case "buttonR", "buttonZR": return .shoulderPill(outerLeft: false)
        case "buttonA", "buttonB", "buttonX", "buttonY",
             "buttonStart", "buttonSelect", "settings", "swapScreens":
            return .circle
        default:
            return .chip
        }
    }

    static func shoulderPillHeight(slot: CGFloat) -> CGFloat {
        slot * shoulderPillHeightRatio
    }

    /// The visible pill inside a square slot: full slot width, 49% height,
    /// vertically centred. The hit box remains the whole square slot.
    static func shoulderPillRect(in slot: CGRect) -> CGRect {
        let height = min(slot.width, slot.height) * shoulderPillHeightRatio
        return CGRect(x: slot.minX, y: slot.midY - height / 2,
                      width: slot.width, height: height)
    }

    static func dpadArmThickness(span: CGFloat) -> CGFloat {
        span * dpadArmThicknessRatio
    }

    static func dpadTipRadius(span: CGFloat) -> CGFloat {
        dpadArmThickness(span: span) * dpadTipCornerRatio
    }

    static func dpadBarLength(span: CGFloat) -> CGFloat { span * dpadBarLengthRatio }
    static func dpadBarThickness(span: CGFloat) -> CGFloat { span * dpadBarThicknessRatio }
    static func dpadBarOffset(span: CGFloat) -> CGFloat { span * dpadBarOffsetRatio }

    static func stickCapRatio(isCStick: Bool) -> CGFloat {
        isCStick ? cStickCapRatio : circlePadCapRatio
    }

    static func stickCapDiameter(slot: CGFloat, isCStick: Bool) -> CGFloat {
        slot * stickCapRatio(isCStick: isCStick)
    }
}
