//
//  AzaharScreenLayoutGeometry.swift
//  3ds2apple
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Pure screen-layout geometry aligned with Azahar's Android defaults
//  (Azahar master 9103e90217ea1ca7252dd03e2cc73d366fe0c91f, 2026-12-17):
//  `framebuffer_layout.cpp` (LargeFrameLayout / PortraitTopFullFrameLayout /
//  PortraitOriginalFrameLayout / HybridScreenLayout) and the Android defaults in
//  `IntSetting.kt` / `FloatSetting.kt` (Large Screen default small-screen place
//  TopRight=0; Large Screen Proportion default 2.25, slider 1...5).
//  Original Swift implementation of those public layout rules; Azahar is
//  GPL-3.0-or-later and attributed in NOTICE / THIRD_PARTY_LICENSES.md.
//
//  The app keeps its existing presenter ABI 8 custom-viewport path for the
//  layouts whose Azahar geometry is not a fixed presenter arrangement: Large
//  (proportion/place, and the different geometry under the global Swap screens
//  setting), and the swapped forms of Side / Original / Portrait Default /
//  Portrait Original. Their rectangles are normalised here and consumed by the
//  presenter, the readback fallback, the touch map and the Built-in preview, so
//  one source of truth drives all four.
//
//  Hybrid + global Swap is tracked separately (gpu task-17 presenter/ABI +
//  ios-ui task-16 Swift wiring): Azahar's swapped Hybrid geometry (497.78x240,
//  left large 320x240 = lower screen, upper sidebar 177.78x106.67 = upper
//  screen, lower sidebar 177.78x133.33 = lower screen again) needs a third
//  viewport/duplicate slot the current presenter ABI does not have. Until that
//  lands, the runtime keeps the existing 578x240 Hybrid + 0.6.2 sidebar-swap
//  feature (see the task-6 comparison matrix).
//

import CoreGraphics
import Foundation

enum AzaharScreenLayoutGeometry {
    static let topScreenSize = CGSize(width: 400, height: 240)
    static let bottomScreenSize = CGSize(width: 320, height: 240)
    static let largeTopRightScale: Double = 2.25
    static let hybridColumnScale: Double = 1.8
    static let hybridSwappedScale: Double = 2.25
    static let portraitTopFullScale: Double = 0.8
    static let portraitTopFullSwappedScale: Double = 1.25

    /// Android's Large Screen Proportion: default 2.25, slider 1...5.
    static let defaultLargeProportion: Double = 2.25
    static let largeProportionRange: ClosedRange<Double> = 1.0...5.0
    static let largeProportionStep: Double = 0.05

    static func clampedLargeProportion(_ value: Double) -> Double {
        guard value.isFinite else { return defaultLargeProportion }
        return min(max(value, largeProportionRange.lowerBound), largeProportionRange.upperBound)
    }

    /// Cycle Layout hotkey order. Landscape follows Azahar's `landscapeValues`
    /// ([2, 1, 3, 4, 0, 5] = Large, Single, Side, Hybrid, Original, Custom).
    /// Portrait follows the picker order (Default, Original, Custom); Azahar's
    /// `portraitValues` cycle array currently lists only [0, 1] (Default, Custom,
    /// skipping Original), which reads as an upstream oversight rather than an
    /// intended preset order, so Original stays in the cycle.
    static let landscapeCycleOrder: [LandscapeScreenLayout] = [
        .large, .single, .side, .hybrid, .original, .custom
    ]
    static let portraitCycleOrder: [PortraitScreenLayout] = [
        .topFullWidth, .original, .custom
    ]

    /// The presenter/readback arrangement for a direction, matching the Azahar
    /// alignment rules (see AppSettings.effectiveScreenLayout). Pure so the test
    /// runners can verify every preset/swap combination without AppSettings.
    static func effectiveLayout(isLandscape: Bool,
                                landscapeLayout: LandscapeScreenLayout,
                                portraitLayout: PortraitScreenLayout,
                                skinActive: Bool,
                                swapped: Bool) -> ScreenLayout {
        if skinActive { return .custom }
        if isLandscape {
            switch landscapeLayout {
            case .large: return .custom
            case .single: return swapped ? .lowerOnly : .upperOnly
            case .side: return swapped ? .custom : .sideBySide
            case .hybrid: return .hybrid
            case .original: return swapped ? .custom : .stacked
            case .custom: return .custom
            }
        }
        switch portraitLayout {
        case .topFullWidth: return swapped ? .custom : .topFullWidth
        case .original: return swapped ? .custom : .stacked
        case .custom: return .custom
        }
    }

    /// A preset's screen rectangles inside its own arrangement (origin top-left).
    /// `top`/`bottom` are the upper/lower console screens; `additionalUpper`/
    /// `additionalLower` are Hybrid's extra sidebar copies (nil elsewhere).
    struct Arrangement: Equatable {
        let size: CGSize
        let top: CGRect
        let bottom: CGRect
        let additionalUpper: CGRect?
        let additionalLower: CGRect?

        init(size: CGSize, top: CGRect, bottom: CGRect,
             additionalUpper: CGRect? = nil, additionalLower: CGRect? = nil) {
            self.size = size
            self.top = top
            self.bottom = bottom
            self.additionalUpper = additionalUpper
            self.additionalLower = additionalLower
        }
    }

    // MARK: - Azahar arrangements

    /// Azahar `LargeFrameLayout`: the large screen plus the small screen at one
    /// of the eight `SmallScreenPosition` places. `proportion` is large:small
    /// (default 2.25); the small screen is a scaled copy of the *other* screen,
    /// and with the global Swap screens setting the large screen is the lower
    /// (4:3) screen and the small one the upper (5:3) screen.
    static func largeArrangement(proportion: Double = defaultLargeProportion,
                                 smallScreen: SmallScreenPosition,
                                 swapped: Bool) -> Arrangement {
        let p = CGFloat(clampedLargeProportion(proportion))
        let largeSize = swapped ? bottomScreenSize : topScreenSize
        let smallSource = swapped ? topScreenSize : bottomScreenSize
        let smallSize = CGSize(width: smallSource.width / p, height: smallSource.height / p)
        let largeRect = CGRect(origin: .zero, size: largeSize)
        let smallOrigin: CGPoint
        switch smallScreen {
        case .topRight:
            smallOrigin = CGPoint(x: largeSize.width, y: 0)
        case .middleRight:
            smallOrigin = CGPoint(x: largeSize.width,
                                  y: (largeSize.height - smallSize.height) / 2)
        case .bottomRight:
            smallOrigin = CGPoint(x: largeSize.width,
                                  y: largeSize.height - smallSize.height)
        case .topLeft:
            smallOrigin = CGPoint(x: -smallSize.width, y: 0)
        case .middleLeft:
            smallOrigin = CGPoint(x: -smallSize.width,
                                  y: (largeSize.height - smallSize.height) / 2)
        case .bottomLeft:
            smallOrigin = CGPoint(x: -smallSize.width,
                                  y: largeSize.height - smallSize.height)
        case .top:
            smallOrigin = CGPoint(x: (largeSize.width - smallSize.width) / 2,
                                  y: -smallSize.height)
        case .bottom:
            smallOrigin = CGPoint(x: (largeSize.width - smallSize.width) / 2,
                                  y: largeSize.height)
        }
        let smallRect = CGRect(origin: smallOrigin, size: smallSize)
        let union = largeRect.union(smallRect)
        let shiftX = -union.minX
        let shiftY = -union.minY
        let shiftedLarge = largeRect.offsetBy(dx: shiftX, dy: shiftY)
        let shiftedSmall = smallRect.offsetBy(dx: shiftX, dy: shiftY)
        return Arrangement(size: union.size,
                           top: swapped ? shiftedSmall : shiftedLarge,
                           bottom: swapped ? shiftedLarge : shiftedSmall)
    }

    /// Azahar `SideScreen` (`LargeFrameLayout`, scale 1, MiddleRight): upper 400x240
    /// and lower 320x240 side by side. With Swap screens the 320x240 lower screen
    /// is on the left and the 400x240 upper screen on the right (720x240 either
    /// way).
    static func sideArrangement(swapped: Bool) -> Arrangement {
        let largeSize = swapped ? bottomScreenSize : topScreenSize
        let smallSize = swapped ? topScreenSize : bottomScreenSize
        let largeRect = CGRect(x: 0, y: 0, width: largeSize.width, height: 240)
        let smallRect = CGRect(x: largeSize.width, y: 0,
                               width: smallSize.width, height: 240)
        return Arrangement(size: CGSize(width: 720, height: 240),
                           top: swapped ? smallRect : largeRect,
                           bottom: swapped ? largeRect : smallRect)
    }

    /// Azahar `DefaultFrameLayout` (landscape Original): the upper 400x240 screen
    /// above the lower 320x240 screen, 400x480. With Swap screens the lower
    /// 320x240 screen moves to the top row (centred) and the upper 400x240 screen
    /// to the bottom row.
    static func originalArrangement(swapped: Bool) -> Arrangement {
        let largeSize = swapped ? bottomScreenSize : topScreenSize
        let smallSize = swapped ? topScreenSize : bottomScreenSize
        let width = max(largeSize.width, smallSize.width)
        let height = largeSize.height + smallSize.height
        let largeRect = CGRect(x: (width - largeSize.width) / 2, y: 0,
                               width: largeSize.width, height: largeSize.height)
        let smallRect = CGRect(x: (width - smallSize.width) / 2, y: largeSize.height,
                               width: smallSize.width, height: smallSize.height)
        return Arrangement(size: CGSize(width: width, height: height),
                           top: swapped ? smallRect : largeRect,
                           bottom: swapped ? largeRect : smallRect)
    }

    /// Azahar `PortraitTopFullFrameLayout`: unswapped 400x540 (upper 400x240 +
    /// lower 400x300, both full width); swapped 320x432 (lower 320x240 on top +
    /// upper 320x192 below, scale factor 1.25).
    static func portraitTopFullWidthArrangement(swapped: Bool) -> Arrangement {
        if swapped {
            let largeRect = CGRect(x: 0, y: 0, width: 320, height: 240)
            let smallRect = CGRect(x: 0, y: 240, width: 320, height: 192)
            return Arrangement(size: CGSize(width: 320, height: 432),
                               top: smallRect, bottom: largeRect)
        }
        let topRect = CGRect(x: 0, y: 0, width: 400, height: 240)
        let bottomRect = CGRect(x: 0, y: 240, width: 400, height: 300)
        return Arrangement(size: CGSize(width: 400, height: 540),
                           top: topRect, bottom: bottomRect)
    }

    /// Azahar `PortraitOriginalFrameLayout`: 400x480; with Swap screens the
    /// lower 320x240 screen is the top row and the upper 400x240 screen the
    /// bottom row.
    static func portraitOriginalArrangement(swapped: Bool) -> Arrangement {
        originalArrangement(swapped: swapped)
    }

    /// Azahar `HybridScreenLayout` reference geometry (analysis/tests only; the
    /// runtime keeps the current 578x240 Hybrid + sidebar-swap feature until the
    /// presenter ABI can draw the swapped 497.78x240 three-slot form).
    static func hybridArrangement(swapped: Bool) -> Arrangement {
        let column = CGFloat(bottomScreenSize.width) / CGFloat(hybridColumnScale)
        if swapped {
            let upperHeight = CGFloat(topScreenSize.height) / CGFloat(hybridSwappedScale)
            let lowerHeight = 240 - upperHeight
            let topScreen = CGRect(x: 320, y: 0, width: column, height: upperHeight)
            let bottomScreen = CGRect(x: 0, y: 0, width: 320, height: 240)
            let extraBottom = CGRect(x: 320, y: upperHeight, width: column, height: lowerHeight)
            return Arrangement(size: CGSize(width: 320 + column, height: 240),
                               top: topScreen, bottom: bottomScreen,
                               additionalLower: extraBottom)
        }
        let upperHeight = CGFloat(topScreenSize.height) / CGFloat(hybridSwappedScale)
        let lowerHeight = 240 - upperHeight
        let topScreen = CGRect(x: 0, y: 0, width: 400, height: 240)
        let bottomScreen = CGRect(x: 400, y: upperHeight, width: column, height: lowerHeight)
        let extraTop = CGRect(x: 400, y: 0, width: column, height: upperHeight)
        return Arrangement(size: CGSize(width: 400 + column, height: 240),
                           top: topScreen, bottom: bottomScreen,
                           additionalUpper: extraTop)
    }

    // MARK: - Custom-viewport placements (ABI 8)

    /// The Landscape Large placement: the large slot in `top`, the small slot in
    /// `bottom`; the global Swap screens flag decides the screen identities (see
    /// `largeArrangement`). The arrangement is fitted and centred both ways,
    /// like Azahar's `MaxRectangle` + `TranslateX/TranslateY`.
    static func largePlacement(stage: CGSize,
                               proportion: Double = defaultLargeProportion,
                               smallScreen: SmallScreenPosition,
                               swapped: Bool) -> CustomScreenPlacement {
        let arrangement = largeArrangement(proportion: proportion,
                                           smallScreen: smallScreen,
                                           swapped: swapped)
        return slotPlacement(stage: stage, arrangement: arrangement, swapped: swapped,
                             centerVertically: true, fallback: .landscape)
    }

    /// Landscape Side under Swap screens: lower 320x240 on the left, upper
    /// 400x240 on the right, normalised to the stage and centred.
    static func sidePlacement(stage: CGSize, swapped: Bool) -> CustomScreenPlacement {
        let arrangement = sideArrangement(swapped: swapped)
        return slotPlacement(stage: stage, arrangement: arrangement, swapped: swapped,
                             centerVertically: true, fallback: .landscape)
    }

    /// Landscape Original under Swap screens: lower 320x240 top row, upper
    /// 400x240 bottom row, normalised and centred.
    static func originalPlacement(stage: CGSize, swapped: Bool) -> CustomScreenPlacement {
        let arrangement = originalArrangement(swapped: swapped)
        return slotPlacement(stage: stage, arrangement: arrangement, swapped: swapped,
                             centerVertically: true, fallback: .landscape)
    }

    /// Portrait Default under Swap screens (320x432, top-aligned).
    static func portraitTopFullWidthPlacement(stage: CGSize,
                                              swapped: Bool) -> CustomScreenPlacement {
        let arrangement = portraitTopFullWidthArrangement(swapped: swapped)
        return slotPlacement(stage: stage, arrangement: arrangement, swapped: swapped,
                             centerVertically: false, fallback: .portrait)
    }

    /// Portrait Original under Swap screens (400x480, top-aligned).
    static func portraitOriginalPlacement(stage: CGSize,
                                          swapped: Bool) -> CustomScreenPlacement {
        let arrangement = portraitOriginalArrangement(swapped: swapped)
        return slotPlacement(stage: stage, arrangement: arrangement, swapped: swapped,
                             centerVertically: false, fallback: .portrait)
    }

    /// Whether the global Swap screens flag flips slot screen identities for a
    /// presenter layout. Single screen encodes the swap in its layout
    /// (`.lowerOnly`), so it must not also flip slots.
    static func slotSwapApplies(layout: ScreenLayout, rawSwap: Bool) -> Bool {
        rawSwap && layout != .upperOnly && layout != .lowerOnly
    }

    /// Converts a placement built here (`top` slot = large/first slot, `bottom`
    /// slot = small/second slot) to actual screen rectangles for a custom
    /// placement: when the global Swap screens flag is on, the large slot shows
    /// the lower screen and the small slot the upper screen.
    static func screenViewports(fromSlots slots: (top: CGRect?, bottom: CGRect?),
                                swapped: Bool) -> (top: CGRect?, bottom: CGRect?) {
        swapped ? (top: slots.bottom, bottom: slots.top) : (top: slots.top, bottom: slots.bottom)
    }

    // MARK: - Placement helper

    /// Normalises an Azahar arrangement into the stage. Landscape arrangements
    /// are centred both ways (Azahar's TranslateX/TranslateY); portrait ones are
    /// centred horizontally and top-aligned (Portrait*FrameLayout's shiftY).
    /// Slots: `top` gets the large screen (the lower screen when swapped),
    /// `bottom` gets the small screen (the upper screen when swapped).
    private static func slotPlacement(stage: CGSize,
                                      arrangement: Arrangement,
                                      swapped: Bool,
                                      centerVertically: Bool,
                                      fallback: ControlLayoutOrientation) -> CustomScreenPlacement {
        guard stage.width >= 1, stage.height >= 1,
              arrangement.size.width >= 1, arrangement.size.height >= 1 else {
            return CustomScreenLayout.defaultPlacement(for: fallback)
        }
        let scale = min(stage.width / arrangement.size.width,
                        stage.height / arrangement.size.height)
        let offsetX = (stage.width - arrangement.size.width * scale) / 2
        let offsetY = centerVertically
            ? (stage.height - arrangement.size.height * scale) / 2
            : 0
        func normalised(_ rect: CGRect) -> ScreenRect {
            let x = Double((offsetX + rect.minX * scale) / stage.width)
            let y = Double((offsetY + rect.minY * scale) / stage.height)
            let width = Double(rect.width * scale / stage.width)
            let height = Double(rect.height * scale / stage.height)
            let clampedWidth = min(max(width, 0), 1)
            let clampedHeight = min(max(height, 0), 1)
            return ScreenRect(x: min(max(x, 0), max(0, 1 - clampedWidth)),
                              y: min(max(y, 0), max(0, 1 - clampedHeight)),
                              width: clampedWidth,
                              height: clampedHeight)
        }
        let largeSlot = swapped ? arrangement.bottom : arrangement.top
        let smallSlot = swapped ? arrangement.top : arrangement.bottom
        return CustomScreenPlacement(top: normalised(largeSlot),
                                     bottom: normalised(smallSlot),
                                     showsTop: true,
                                     showsBottom: true,
                                     keepsNativeAspect: false)
    }
}

// MARK: - Large screen with the small screen at a chosen place

extension CustomScreenPlacement {
    /// The landscape "Large screen" arrangement drawn through the custom
    /// viewport path: the Azahar `LargeFrameLayout` geometry (Large Screen
    /// Proportion default 2.25, eight SmallScreenPosition places, centred in the
    /// stage). The `swapped` form follows Azahar's global Swap screens geometry
    /// (lower 320x240 screen large, upper 400x240/proportion screen small); the
    /// returned placement's `top` is the large slot and `bottom` the small slot,
    /// and the caller's screen-swap flag decides the screen identities.
    static func largeLandscape(stage: CGSize,
                               smallScreen: SmallScreenPosition,
                               proportion: Double = AzaharScreenLayoutGeometry.defaultLargeProportion,
                               swapped: Bool = false) -> CustomScreenPlacement {
        AzaharScreenLayoutGeometry.largePlacement(stage: stage,
                                                  proportion: proportion,
                                                  smallScreen: smallScreen,
                                                  swapped: swapped)
    }
}
