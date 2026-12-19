//
//  BuiltInScreenPreviewGeometry.swift
//  3ds2apple
//
//  Pure screen viewports for the Built-in gallery preview and the layout
//  editors' screen reference: the same Azahar-aligned geometry the running game's
//  readback path uses for the app's own (no skin) screen arrangements.
//
//  Landscape arrangements are centred in the stage (Azahar's MaxRectangle +
//  TranslateX/TranslateY); portrait arrangements are centred horizontally and
//  top-aligned (Portrait*FrameLayout's shiftY). Large uses the Azahar
//  proportion/place geometry (including its swapped form), Single shows the
//  4:3 lower screen when Swap screens is on, and the swapped forms of Side /
//  Original / Portrait Default / Portrait Original use the same custom-placement
//  geometry as the runtime. Hybrid mirrors normal/sidebar-swap 578x240 and, with
//  Swap screens on, Azahar's 497.78x240 three-slot form (left large lower
//  screen, upper top-screen slot, lower repeated bottom-screen slot).
//

import CoreGraphics
import Foundation

enum BuiltInScreenPreviewGeometry {
    /// Screen rectangles in stage coordinates (top-left origin).
    struct Viewports: Equatable {
        let top: CGRect?
        let bottom: CGRect?
        /// Hybrid's upper sidebar slot (small upper screen, or the small lower
        /// screen with the sidebar swap); nil for every other arrangement.
        let topSmall: CGRect?
    }

    /// The built-in screen arrangement for one direction inside `stage`, with no
    /// skin applied. Mirrors the runtime readback geometry:
    /// - Large / swapped Side / swapped Original / swapped Portrait layouts use
    ///   the Azahar custom-placement viewport path;
    /// - Single uses the upper screen, or the lower 4:3 screen while Swap screens
    ///   is on;
    /// - every other preset is a fitted arrangement, centred both ways in
    ///   landscape and top-aligned in portrait (or stretched to the stage for
    ///   Stretch).
    static func viewports(stage: CGSize,
                          orientation: ControlLayoutOrientation,
                          landscapeLayout: LandscapeScreenLayout,
                          portraitLayout: PortraitScreenLayout,
                          customLayout: CustomScreenLayout,
                          smallScreen: SmallScreenPosition,
                          largeScreenProportion: Double = AzaharScreenLayoutGeometry.defaultLargeProportion,
                          swapped: Bool = false,
                          rotation: ScreenRotation,
                          aspect: ScreenAspect,
                          integerScale: Bool,
                          displayScale: CGFloat,
                          hybridSidebarSwap: Bool) -> Viewports {
        guard stage.width >= 1, stage.height >= 1 else {
            return Viewports(top: nil, bottom: nil, topSmall: nil)
        }
        switch orientation {
        case .landscape:
            switch landscapeLayout {
            case .large:
                let placement = AzaharScreenLayoutGeometry.largePlacement(
                    stage: stage,
                    proportion: largeScreenProportion,
                    smallScreen: smallScreen,
                    swapped: swapped
                )
                return placementViewports(stage: stage, placement: placement,
                                          swapped: swapped, rotation: rotation,
                                          displayScale: displayScale,
                                          integerScale: integerScale)
            case .single:
                return presetViewports(stage: stage,
                                       layout: swapped ? .lowerOnly : .upperOnly,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false,
                                       centerVertically: true)
            case .side:
                if swapped {
                    let placement = AzaharScreenLayoutGeometry.sidePlacement(stage: stage,
                                                                             swapped: true)
                    return placementViewports(stage: stage, placement: placement,
                                              swapped: true, rotation: rotation,
                                              displayScale: displayScale,
                                              integerScale: integerScale)
                }
                return presetViewports(stage: stage, layout: .sideBySide,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false,
                                       centerVertically: true)
            case .hybrid:
                // Normal Hybrid is 578x240 (with the sidebar swap); global Swap
                // uses Azahar's 497.78x240 three-slot form.
                return presetViewports(stage: stage, layout: .hybrid,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: hybridSidebarSwap,
                                       screenSwapped: swapped,
                                       centerVertically: true)
            case .original:
                if swapped {
                    let placement = AzaharScreenLayoutGeometry.originalPlacement(stage: stage,
                                                                                 swapped: true)
                    return placementViewports(stage: stage, placement: placement,
                                              swapped: true, rotation: rotation,
                                              displayScale: displayScale,
                                              integerScale: integerScale)
                }
                return presetViewports(stage: stage, layout: .stacked,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false,
                                       centerVertically: true)
            case .custom:
                let placement = customLayout.placement(for: .landscape)
                return placementViewports(stage: stage, placement: placement,
                                          swapped: swapped, rotation: rotation,
                                          displayScale: displayScale,
                                          integerScale: integerScale)
            }
        case .portrait:
            switch portraitLayout {
            case .topFullWidth:
                if swapped {
                    let placement = AzaharScreenLayoutGeometry.portraitTopFullWidthPlacement(
                        stage: stage, swapped: true)
                    return placementViewports(stage: stage, placement: placement,
                                              swapped: true, rotation: rotation,
                                              displayScale: displayScale,
                                              integerScale: integerScale)
                }
                return presetViewports(stage: stage, layout: .topFullWidth,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false,
                                       centerVertically: false)
            case .original:
                if swapped {
                    let placement = AzaharScreenLayoutGeometry.portraitOriginalPlacement(
                        stage: stage, swapped: true)
                    return placementViewports(stage: stage, placement: placement,
                                              swapped: true, rotation: rotation,
                                              displayScale: displayScale,
                                              integerScale: integerScale)
                }
                return presetViewports(stage: stage, layout: .stacked,
                                       rotation: rotation, aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false,
                                       centerVertically: false)
            case .custom:
                let placement = customLayout.placement(for: .portrait)
                return placementViewports(stage: stage, placement: placement,
                                          swapped: swapped, rotation: rotation,
                                          displayScale: displayScale,
                                          integerScale: integerScale)
            }
        }
    }

    /// Custom ABI 8 placement -> screen viewports. The placement's `top` slot is
    /// the large/first slot and `bottom` the small/second slot; with Swap screens
    /// on, the large slot shows the lower screen and the small slot the upper one.
    private static func placementViewports(stage: CGSize,
                                           placement: CustomScreenPlacement,
                                           swapped: Bool,
                                           rotation: ScreenRotation,
                                           displayScale: CGFloat,
                                           integerScale: Bool) -> Viewports {
        let slots = CustomScreenGeometry.viewports(
            available: stage,
            placement: placement,
            rotation: rotation,
            displayScale: displayScale,
            integerScale: integerScale,
            screenSwapped: swapped
        )
        let screens = AzaharScreenLayoutGeometry.screenViewports(
            fromSlots: (top: slots.top, bottom: slots.bottom),
            swapped: swapped
        )
        return Viewports(top: screens.top, bottom: screens.bottom, topSmall: nil)
    }

    /// Presenter-arrangement mirror (the readback path in GameView): fit, then
    /// centre horizontally and (landscape) vertically or (portrait) top-align.
    private static func presetViewports(stage: CGSize,
                                        layout: ScreenLayout,
                                        rotation: ScreenRotation,
                                        aspect: ScreenAspect,
                                        integerScale: Bool,
                                        displayScale: CGFloat,
                                        hybridSidebarSwap: Bool,
                                        screenSwapped: Bool = false,
                                        centerVertically: Bool) -> Viewports {
        let stretch = aspect == .stretch
        let arrangementAspect = ScreenGeometry.contentAspect(
            layout: layout,
            rotation: rotation,
            screenSwapped: screenSwapped,
            hybridSidebarSwap: hybridSidebarSwap
        )
        let box: CGSize
        if stretch {
            box = ScreenGeometry.fittedSize(aspect: arrangementAspect, in: stage)
        } else {
            box = ScreenGeometry.contentSize(available: stage,
                                             layout: layout,
                                             rotation: rotation,
                                             aspect: aspect,
                                             integerScale: integerScale,
                                             displayScale: displayScale,
                                             screenSwapped: screenSwapped,
                                             hybridSidebarSwap: hybridSidebarSwap)
        }
        guard box.width >= 1, box.height >= 1 else {
            return Viewports(top: nil, bottom: nil, topSmall: nil)
        }
        let viewports = ScreenGeometry.layoutViewports(available: box,
                                                       layout: layout,
                                                       rotation: rotation,
                                                       hybridSidebarSwap: hybridSidebarSwap,
                                                       screenSwapped: screenSwapped)
        if stretch {
            let scaleX = stage.width / box.width
            let scaleY = stage.height / box.height
            func scaled(_ rect: CGRect?) -> CGRect? {
                guard let rect else { return nil }
                return CGRect(x: rect.minX * scaleX,
                              y: rect.minY * scaleY,
                              width: rect.width * scaleX,
                              height: rect.height * scaleY)
            }
            return Viewports(top: scaled(viewports.top),
                             bottom: scaled(viewports.bottom),
                             topSmall: scaled(viewports.topSmall))
        }
        // Azahar centres landscape arrangements in the window and top-aligns
        // portrait ones; the runtime mirrors the same offset.
        let offsetX = (stage.width - box.width) / 2
        let offsetY = centerVertically ? (stage.height - box.height) / 2 : 0
        func placed(_ rect: CGRect?) -> CGRect? {
            rect?.offsetBy(dx: offsetX, dy: offsetY)
        }
        return Viewports(top: placed(viewports.top),
                         bottom: placed(viewports.bottom),
                         topSmall: placed(viewports.topSmall))
    }
}
