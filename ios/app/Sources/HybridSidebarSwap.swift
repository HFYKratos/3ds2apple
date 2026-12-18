//
//  HybridSidebarSwap.swift
//  3ds2apple
//
//  0.6.2-beta3 (task-109 ②): landscape Hybrid sidebar top/bottom screen swap.
//
//  User setting `UI.hybridSidebarSwap` (default false, only effective for the
//  landscape Hybrid preset while no skin artwork owns the screen placement):
//  - normal: sidebar upper slot = small upper screen (5:3, h=106.67), lower
//    slot = small lower screen (4:3, h=133.33); left large screen = upper.
//  - swapped: sidebar upper slot = small lower screen (4:3, h=133.33), lower
//    slot = small upper screen (5:3, h=106.67); left large screen stays the
//    upper screen. The column keeps its 240 total height.
//  - orthogonal to the global Swap screens setting: first assign screen
//    identity to the slots (normal/swapped), then apply the global swap; the
//    global swap still makes the left large screen show the lower screen.
//  - the touchscreen follows the lower screen's content (its screen identity),
//    not a fixed slot; the GPU presenter 0013 path and this pure Swift
//    readback/preview path share these rules.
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
    static let columnWidth: CGFloat = 320 / 1.8
    static let arrangementSize = CGSize(width: 578, height: 240)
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

    /// Whether a sidebar slot shows the upper screen. Normal: upper slot =
    /// upper, lower slot = lower. Swapped: upper slot = lower, lower slot =
    /// upper. The global swap then flips the screen identity in every slot.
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
