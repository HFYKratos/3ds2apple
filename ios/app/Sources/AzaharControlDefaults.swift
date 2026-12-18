//
//  AzaharControlDefaults.swift
//  3ds2apple
//  SPDX-License-Identifier: GPL-3.0-or-later
//  Portions derived from the Azahar Emulator's Android touch-overlay defaults
//  (InputOverlay.kt, res/values/integers.xml; GPL-3.0-or-later; see NOTICE and
//  THIRD_PARTY_LICENSES.md). Modifications for 3ds2apple (2026-12-18): converted
//  the per-mille top-left entries to normalised centre/size placements, added
//  the app-only mappings (Settings=HOME, Quick margin anchors, FF/Swap slots) and
//  the migration from the previous Delta-skin defaults.
//
//  The on-screen control layout shipped by default since 0.6.2-beta2 (task-101
//  item 2), aligned with Azahar's Android N3DS touch overlay.
//
//  Source: Azahar Emulator (GPL-3.0-or-later; this project is GPL-3.0-or-later
//  from 0.6.1) `src/android/app/src/main/res/values/integers.xml` and
//  `InputOverlay.kt` addOverlayControls/initializeOverlay*:
//    - default enabled: A/B/X/Y, L/R, Start/Select, D-pad, Circle Pad;
//      default disabled: ZL/ZR, C-stick, Home, Swap, Turbo, Combo;
//    - `N3DS_*_X`/`*_Y` are per-mille of the content box (display minus cutout
//      insets) for the bitmap's TOP-LEFT, with X over the content width and Y
//      over the content height;
//    - sizes are square and scaled by the display's short side: A/B/X/Y and
//      Combo 0.11, L/R/ZL/ZR 0.18, Start/Select/Home/Swap 0.08, Turbo 0.10,
//      D-pad 0.22, Circle Pad 0.275, C-stick outer rect 0.28/2 = 0.1375;
//    - PR #2468 (2026-08-27) moved portrait A/B/X/Y up by 20 per-mille:
//      A 870->850, B 925->905, X 815->795, Y 870->850 (landscape unchanged).
//
//  Normalisation for our profile: `ControlPlacement` stores the CENTRE as a
//  fraction of the content box and the size as a fraction of its shorter side.
//  We convert at the Azahar reference content boxes (landscape 932x430,
//  portrait 430x932). Because the content box has the same short side in both
//  orientations, our size matches Azahar's scale directly; the conversion
//  keeps the Azahar centre on other aspect ratios within ~2 pt.
//
//  App-only mapping (Lead decision for 0.6.2-beta2): Settings is our only menu
//  entry and maps to Azahar's HOME slot, staying visible and unhideable;
//  Quick save/load have no Azahar equivalent, so they stay visible and are
//  anchored in the safe-area margin (portrait notch sides / landscape side
//  strips; the content-box editor falls back to their in-content x/y);
//  Fast-forward maps to Turbo, Swap screens
//  to Swap, ZL/ZR and C-stick to Azahar's slots, and those stay hidden by
//  default exactly like Azahar's disabled items. Opacity stays our shipped
//  0.85 (Azahar's 50% is a readability trade-off we do not copy).
//

import Foundation

/// Azahar's default N3DS overlay geometry, converted to our normalised
/// `ControlPlacement` (centre fractions + size fraction of the short side).
enum AzaharControlDefaults {
    /// One Azahar `integers.xml` entry: top-left per-mille of the content box
    /// and the square size as a fraction of the display's short side.
    struct Entry: Equatable {
        let x: Int
        let y: Int
        let scale: Double
    }

    /// Reference content boxes used for the conversion (the same boxes the
    /// gpu task-102 normalisation table uses: 932x430 / 430x932).
    static let landscapeReference = (width: 932.0, height: 430.0)
    static let portraitReference = (width: 430.0, height: 932.0)

    /// Opacity of every shipped default (kept at the pre-Azahar 0.85).
    static let opacity = 0.85

    /// D-pad group: Azahar draws one 0.22-short-side cross bitmap. Our four
    /// arms are 0.11 each so `dpadGroup` recovers the same 0.22 span.
    static let dpadArmScale = 0.11

    /// Landscape defaults (Azahar `N3DS_*_X`/`_Y`, no `_PORTRAIT` suffix).
    static let landscapeEntries: [ControlElement: Entry] = [
        .buttonA: Entry(x: 930, y: 620, scale: 0.11),
        .buttonB: Entry(x: 870, y: 720, scale: 0.11),
        .buttonX: Entry(x: 870, y: 520, scale: 0.11),
        .buttonY: Entry(x: 810, y: 620, scale: 0.11),
        .buttonL: Entry(x: 13, y: 0, scale: 0.18),
        .buttonR: Entry(x: 895, y: 0, scale: 0.18),
        .buttonZL: Entry(x: 13, y: 110, scale: 0.18),
        .buttonZR: Entry(x: 895, y: 110, scale: 0.18),
        .buttonStart: Entry(x: 550, y: 850, scale: 0.08),
        .buttonSelect: Entry(x: 470, y: 850, scale: 0.08),
        .settings: Entry(x: 510, y: 850, scale: 0.08),       // HOME slot
        .swapScreens: Entry(x: 370, y: 850, scale: 0.08),    // Swap slot
        .fastForward: Entry(x: 630, y: 850, scale: 0.10),    // Turbo slot
        .circlePad: Entry(x: 100, y: 670, scale: 0.275),
        .cStick: Entry(x: 740, y: 770, scale: 0.1375)        // outer rect / 2
    ]

    /// Portrait defaults (Azahar `*_PORTRAIT_*`; PR #2468 applied).
    static let portraitEntries: [ControlElement: Entry] = [
        .buttonA: Entry(x: 810, y: 850, scale: 0.11),
        .buttonB: Entry(x: 710, y: 905, scale: 0.11),
        .buttonX: Entry(x: 710, y: 795, scale: 0.11),
        .buttonY: Entry(x: 610, y: 850, scale: 0.11),
        .buttonL: Entry(x: 10, y: 640, scale: 0.18),
        .buttonR: Entry(x: 810, y: 640, scale: 0.18),
        .buttonZL: Entry(x: 210, y: 640, scale: 0.18),
        .buttonZR: Entry(x: 610, y: 640, scale: 0.18),
        .buttonStart: Entry(x: 520, y: 794, scale: 0.08),
        .buttonSelect: Entry(x: 400, y: 794, scale: 0.08),
        .settings: Entry(x: 460, y: 840, scale: 0.08),       // HOME slot
        .swapScreens: Entry(x: 460, y: 675, scale: 0.08),    // Swap slot
        .fastForward: Entry(x: 453, y: 720, scale: 0.10),    // Turbo slot
        .circlePad: Entry(x: 80, y: 850, scale: 0.275),
        .cStick: Entry(x: 800, y: 720, scale: 0.1375)        // outer rect / 2
    ]

    /// D-pad group top-left/scale (Azahar `N3DS_BUTTON_UP*`; D-pad 0.22).
    static let landscapeDpad = Entry(x: 15, y: 470, scale: 0.22)
    static let portraitDpad = Entry(x: 10, y: 730, scale: 0.22)

    /// App-only quick save/load have no Azahar equivalent and stay visible, but
    /// since 0.6.2-beta2 they are anchored in the safe-area MARGIN outside the
    /// content box (user requirement). 0.6.2-beta3 (task-109 ④): portrait sits
    /// in the top notch/island band at 16% / 84% of the width (inward, clear of
    /// the sensor, not the corners); landscape puts BOTH buttons in the leading
    /// side strip, upper/lower (16% / 84% of the height, above and below the
    /// sensor housing, not the corners). The resolver in ControlMarginLayout
    /// places them from the live insets; the x/y here are only the in-content
    /// fallback if the anchor is cleared (editor/custom) or the margin is too
    /// small (no-notch/iPad fallback).
    static let landscapeQuick: [(ControlElement, ControlPlacement)] = [
        (.quickSave, ControlPlacement(x: 0.92, y: 0.08, size: 0.07, opacity: opacity,
                                      marginAnchor: .leadingLower)),
        (.quickLoad, ControlPlacement(x: 0.08, y: 0.08, size: 0.07, opacity: opacity,
                                      marginAnchor: .leadingUpper))
    ]
    static let portraitQuick: [(ControlElement, ControlPlacement)] = [
        (.quickLoad, ControlPlacement(x: 0.08, y: 0.06, size: 0.07, opacity: opacity,
                                      marginAnchor: .topLeading)),
        (.quickSave, ControlPlacement(x: 0.92, y: 0.06, size: 0.07, opacity: opacity,
                                      marginAnchor: .topTrailing))
    ]

    static func entries(for orientation: ControlLayoutOrientation) -> [ControlElement: Entry] {
        orientation == .landscape ? landscapeEntries : portraitEntries
    }

    static func dpadEntry(for orientation: ControlLayoutOrientation) -> Entry {
        orientation == .landscape ? landscapeDpad : portraitDpad
    }

    static func reference(for orientation: ControlLayoutOrientation) -> (width: Double, height: Double) {
        orientation == .landscape ? landscapeReference : portraitReference
    }

    /// Converts one Azahar bitmap entry to our normalised centre/size. The
    /// width and height are both valid inputs; sizes use the shorter side.
    static func placement(for entry: Entry,
                          orientation: ControlLayoutOrientation,
                          opacity: Double = 0.85) -> ControlPlacement {
        let reference = reference(for: orientation)
        let width = reference.width
        let height = reference.height
        let shortSide = min(width, height)
        let sizePx = entry.scale * shortSide
        let centerX = (Double(entry.x) / 1000.0 * width + sizePx / 2.0) / width
        let centerY = (Double(entry.y) / 1000.0 * height + sizePx / 2.0) / height
        return ControlPlacement(x: centerX, y: centerY, size: entry.scale, opacity: opacity)
    }

    /// The full shipped default profile entries for one orientation, in a
    /// stable order. D-pad arms are derived from the Azahar cross group.
    static func placements(for orientation: ControlLayoutOrientation) -> [(ControlElement, ControlPlacement)] {
        let reference = reference(for: orientation)
        let width = reference.width
        let height = reference.height
        let shortSide = min(width, height)
        let dpad = placement(for: dpadEntry(for: orientation), orientation: orientation)
        let armSizePx = dpadArmScale * shortSide
        let dx = armSizePx / 2.0 / width
        let dy = armSizePx / 2.0 / height
        var result: [(ControlElement, ControlPlacement)] = [
            (.circlePad, placement(for: entries(for: orientation)[.circlePad]!, orientation: orientation)),
            (.dpadUp, ControlPlacement(x: dpad.x, y: dpad.y - dy, size: dpadArmScale, opacity: opacity)),
            (.dpadDown, ControlPlacement(x: dpad.x, y: dpad.y + dy, size: dpadArmScale, opacity: opacity)),
            (.dpadLeft, ControlPlacement(x: dpad.x - dx, y: dpad.y, size: dpadArmScale, opacity: opacity)),
            (.dpadRight, ControlPlacement(x: dpad.x + dx, y: dpad.y, size: dpadArmScale, opacity: opacity))
        ]
        let order: [ControlElement] = [
            .buttonA, .buttonB, .buttonX, .buttonY,
            .buttonL, .buttonR, .buttonZL, .buttonZR,
            .buttonStart, .buttonSelect, .settings,
            .swapScreens, .fastForward, .cStick
        ]
        for element in order {
            guard let entry = entries(for: orientation)[element] else { continue }
            result.append((element, placement(for: entry, orientation: orientation)))
        }
        result.append(contentsOf: orientation == .landscape ? landscapeQuick : portraitQuick)
        return result
    }
}
