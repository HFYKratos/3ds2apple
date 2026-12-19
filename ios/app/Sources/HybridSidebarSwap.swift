//
//  HybridSidebarSwap.swift
//  3ds2apple
//
//  Landscape Hybrid sidebar top/bottom screen swap.
//
//  User setting `UI.hybridSidebarSwap` (default false, only effective for the
//  landscape Hybrid preset while no skin artwork owns the screen placement):
//  - normal: sidebar upper slot = small upper screen (5:3, h=106.67), lower
//    slot = small lower screen (4:3, h=133.33); left large screen = upper.
//  - swapped: sidebar upper slot = small lower screen (4:3, h=133.33), lower
//    slot = small upper screen (5:3, h=106.67); left large screen stays the
//    upper screen. The column keeps its 240 total height.
//  - orthogonal to the global Swap screens setting. With global swap off the
//    left large screen stays the upper screen (400x240, 578x240 box). With
//    global swap on the Hybrid preset uses Azahar's swapped geometry (497.78x240,
//    drawable 498x240): the left large 320x240 place shows the lower screen, the
//    right column keeps its 106.667/133.333 heights and shows the top screen in
//    one slot and repeats the lower screen in the other; the sidebar swap still
//    exchanges the two right-column slots, and the left large screen stays the
//    lower screen either way.
//  - the touchscreen follows the lower screen's content: normal -> lower sidebar
//    slot; sidebar-swap only -> upper sidebar slot; Hybrid + global swap -> only
//    the left large 320x240 place (the repeated lower-screen slot is display-
//    only, like Azahar's IsWithinTouchscreen). The GPU presenter 0013 path and
//    this pure Swift readback/preview path share these rules.
//

import CoreGraphics
import Foundation

enum HybridSidebarSlot: String, CaseIterable {
    case upper
    case lower
}

enum HybridSidebarGeometry {
    /// Left large screen 400x240 and the right sidebar 320/1.8 wide; the
    /// arrangement stays 578x240 for both normal and swapped.
    static let largeWidth: CGFloat = 400
    /// The swapped Hybrid's large place is the lower screen (320x240).
    static let swappedLargeWidth: CGFloat = 320
    static let columnWidth: CGFloat = 320 / 1.8
    static let arrangementSize = CGSize(width: 578, height: 240)
    /// Azahar's swapped Hybrid box: 320 + 177.78 = 497.78 wide, 240 high.
    static let swappedArrangementSize = CGSize(width: swappedLargeWidth + columnWidth, height: 240)
    /// Natural heights: upper screen 5:3 = 240/2.25; lower screen 4:3 fills
    /// the remaining 133.33. Swapping exchanges these heights, not the total.
    static let upperScreenHeight: CGFloat = 240 / 2.25
    static let lowerScreenHeight: CGFloat = 240 - upperScreenHeight

    /// The swap applies only when the setting is on, the direction is
    /// landscape, the selected preset is Hybrid, and no skin's own screen
    /// rectangles override the preset.
    static func applies(setting: Bool,
                        isLandscape: Bool,
                        layoutIsHybrid: Bool,
                        skinArtworkActive: Bool) -> Bool {
        setting && isLandscape && layoutIsHybrid && !skinArtworkActive
    }

    /// Heights of the sidebar's upper and lower slots in arrangement units.
    static func slotHeights(sidebarSwapped: Bool) -> (upper: CGFloat, lower: CGFloat) {
        sidebarSwapped
            ? (upper: lowerScreenHeight, lower: upperScreenHeight)
            : (upper: upperScreenHeight, lower: lowerScreenHeight)
    }

    /// The two sidebar slots in arrangement coordinates, scaled. The upper
    /// slot corresponds to `topSmall` in `ScreenGeometry.layoutViewports` and
    /// the lower slot to `bottom`.
    static func slotRects(scale: CGFloat,
                          sidebarSwapped: Bool) -> (upper: CGRect, lower: CGRect) {
        let heights = slotHeights(sidebarSwapped: sidebarSwapped)
        let upper = CGRect(x: largeWidth * scale, y: 0,
                           width: columnWidth * scale, height: heights.upper * scale)
        let lower = CGRect(x: largeWidth * scale, y: heights.upper * scale,
                           width: columnWidth * scale, height: heights.lower * scale)
        return (upper, lower)
    }

    /// The two sidebar slots of the swapped (497.78-wide) Hybrid arrangement:
    /// the right column starts after the 320-wide lower-screen place. Heights
    /// follow the same natural 5:3 / 4:3 exchange as the normal arrangement.
    static func swappedSlotRects(scale: CGFloat,
                                 sidebarSwapped: Bool) -> (upper: CGRect, lower: CGRect) {
        let heights = slotHeights(sidebarSwapped: sidebarSwapped)
        let upper = CGRect(x: swappedLargeWidth * scale, y: 0,
                           width: columnWidth * scale, height: heights.upper * scale)
        let lower = CGRect(x: swappedLargeWidth * scale, y: heights.upper * scale,
                           width: columnWidth * scale, height: heights.lower * scale)
        return (upper, lower)
    }

    // MARK: Swapped Hybrid identities (global swap on)

    /// With global swap on, the sidebar's upper slot shows the upper screen
    /// normally and the lower screen when the sidebar swap is on.
    static func swappedUpperSlotIsUpper(sidebarSwapped: Bool) -> Bool { !sidebarSwapped }
    static func swappedLowerSlotIsUpper(sidebarSwapped: Bool) -> Bool { sidebarSwapped }
    /// The left large place always shows the lower screen in swapped Hybrid.
    static func swappedLargeIsUpper() -> Bool { false }
    /// Only the left large place is a touch surface; the repeated lower-screen
    /// sidebar slot is display-only.
    static func swappedLargeIsTouchscreen() -> Bool { true }

    /// Whether a sidebar slot shows the upper screen in normal (non-swapped-
    /// geometry) Hybrid. Normal: upper slot = upper, lower slot = lower.
    /// Sidebar-swapped: upper slot = lower, lower slot = upper. The global swap
    /// then flips the screen identity in every slot; the Azahar swapped Hybrid
    /// uses `swappedUpperSlotIsUpper` / `swappedLowerSlotIsUpper` instead.
    static func screenIsUpper(slot: HybridSidebarSlot,
                              sidebarSwapped: Bool,
                              globalSwapped: Bool) -> Bool {
        let baseIsUpper: Bool
        switch slot {
        case .upper: baseIsUpper = !sidebarSwapped
        case .lower: baseIsUpper = sidebarSwapped
        }
        return baseIsUpper != globalSwapped
    }

    /// The left large screen always shows the upper screen normally; the
    /// global swap flips it, the sidebar swap does not.
    static func largeScreenIsUpper(globalSwapped: Bool) -> Bool {
        !globalSwapped
    }

    /// The touch target follows the lower screen's content: whichever slot or
    /// large screen currently shows the lower screen is the touch surface.
    static func slotIsTouchscreen(slot: HybridSidebarSlot,
                                  sidebarSwapped: Bool,
                                  globalSwapped: Bool) -> Bool {
        !screenIsUpper(slot: slot, sidebarSwapped: sidebarSwapped, globalSwapped: globalSwapped)
    }

    static func largeIsTouchscreen(globalSwapped: Bool) -> Bool {
        !largeScreenIsUpper(globalSwapped: globalSwapped)
    }
}
