//
//  BuiltInScreenPreviewGeometry.swift
//  3ds2apple
//
//  Pure screen viewports for the Built-in gallery preview and the layout
//  editors' screen reference: the same fit / top-align / rotation / stretch /
//  integer-scale / sidebar-swap rules the running game's readback path uses for
//  the app's own (no skin) screen arrangements.
//
//  Split out of GameViewGeometry.swift so the pure test runners can verify that
//  the Settings -> Skin Built-in card shows the real built-in layout (portrait
//  Default = 400x240 + 400x300 top-aligned; landscape Default = Large: upper
//  screen left + small lower screen at the upper right) without hard-coded
//  fractions or overflow.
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
    /// skin applied. Mirrors the runtime's readback geometry:
    /// - landscape Large / Custom use the custom-placement viewport path;
    /// - portrait Custom uses the user's stored rectangles;
    /// - every other preset is a fitted arrangement, top-aligned and centred
    ///   horizontally in the stage (or stretched to the stage for Stretch).
    static func viewports(stage: CGSize,
                          orientation: ControlLayoutOrientation,
                          landscapeLayout: LandscapeScreenLayout,
                          portraitLayout: PortraitScreenLayout,
                          customLayout: CustomScreenLayout,
                          smallScreen: SmallScreenPosition,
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
                let placement = CustomScreenPlacement.largeLandscape(stage: stage,
                                                                     smallScreen: smallScreen)
                let viewports = CustomScreenGeometry.viewports(
                    available: stage,
                    placement: placement,
                    rotation: rotation,
                    displayScale: displayScale,
                    integerScale: integerScale
                )
                return Viewports(top: viewports.top, bottom: viewports.bottom, topSmall: nil)
            case .custom:
                let placement = customLayout.placement(for: .landscape)
                let viewports = CustomScreenGeometry.viewports(
                    available: stage,
                    placement: placement,
                    rotation: rotation,
                    displayScale: displayScale,
                    integerScale: integerScale
                )
                return Viewports(top: viewports.top, bottom: viewports.bottom, topSmall: nil)
            case .single, .side, .hybrid, .original:
                let layout = landscapeLayout.presenterLayout ?? .largeTop
                return presetViewports(stage: stage,
                                       layout: layout,
                                       rotation: rotation,
                                       aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: hybridSidebarSwap)
            }
        case .portrait:
            switch portraitLayout {
            case .custom:
                let placement = customLayout.placement(for: .portrait)
                let viewports = CustomScreenGeometry.viewports(
                    available: stage,
                    placement: placement,
                    rotation: rotation,
                    displayScale: displayScale,
                    integerScale: integerScale
                )
                return Viewports(top: viewports.top, bottom: viewports.bottom, topSmall: nil)
            case .topFullWidth, .original:
                let layout = portraitLayout.presenterLayout ?? .stacked
                return presetViewports(stage: stage,
                                       layout: layout,
                                       rotation: rotation,
                                       aspect: aspect,
                                       integerScale: integerScale,
                                       displayScale: displayScale,
                                       hybridSidebarSwap: false)
            }
        }
    }

    /// Presenter-arrangement mirror (the readback path in GameView).
    private static func presetViewports(stage: CGSize,
                                        layout: ScreenLayout,
                                        rotation: ScreenRotation,
                                        aspect: ScreenAspect,
                                        integerScale: Bool,
                                        displayScale: CGFloat,
                                        hybridSidebarSwap: Bool) -> Viewports {
        let stretch = aspect == .stretch
        let arrangementAspect = ScreenGeometry.contentAspect(layout: layout,
                                                              rotation: rotation)
        let box: CGSize
        if stretch {
            box = ScreenGeometry.fittedSize(aspect: arrangementAspect, in: stage)
        } else {
            box = ScreenGeometry.contentSize(available: stage,
                                             layout: layout,
                                             rotation: rotation,
                                             aspect: aspect,
                                             integerScale: integerScale,
                                             displayScale: displayScale)
        }
        guard box.width >= 1, box.height >= 1 else {
            return Viewports(top: nil, bottom: nil, topSmall: nil)
        }
        let viewports = ScreenGeometry.layoutViewports(available: box,
                                                       layout: layout,
                                                       rotation: rotation,
                                                       hybridSidebarSwap: hybridSidebarSwap)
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
        // The runtime frames the fitted box top-aligned and horizontally centred
        // in the stage; apply the same offset so the preview matches the game.
        let offsetX = (stage.width - box.width) / 2
        func placed(_ rect: CGRect?) -> CGRect? {
            rect?.offsetBy(dx: offsetX, dy: 0)
        }
        return Viewports(top: placed(viewports.top),
                         bottom: placed(viewports.bottom),
                         topSmall: placed(viewports.topSmall))
    }
}
