//
//  PreviewScreenViewports.swift
//  3ds2apple
//
//  AppSettings -> BuiltInScreenPreviewGeometry wrapper for the Built-in gallery
//  preview and the layout editors' screen reference. Kept out of
//  GameViewGeometry.swift so that file stays Foundation/CoreGraphics only and
//  compiles in the host-pure test runners.
//

import CoreGraphics
import Foundation

// MARK: - Screen contents of the preview

extension GameViewPreviewGeometry {
    /// Where the app's built-in screens go inside a stage, from the shared
    /// `BuiltInScreenPreviewGeometry` (the exact Azahar-aligned fit / centring /
    /// top-align / rotation / stretch / integer-scale / sidebar-swap rules
    /// GameView's readback path uses). Used by the Built-in gallery card (with
    /// the current built-in layout settings, ignoring any selected skin) and by
    /// the layout editors' screen reference. The global Swap screens setting is
    /// the preview's swap state (per-game overrides only exist in a running
    /// game).
    static func screenViewports(in stage: CGSize,
                                settings: AppSettings,
                                orientation: ControlLayoutOrientation,
                                displayScale: CGFloat) -> BuiltInScreenPreviewGeometry.Viewports {
        BuiltInScreenPreviewGeometry.viewports(
            stage: stage,
            orientation: orientation,
            landscapeLayout: settings.landscapeScreenLayout,
            portraitLayout: settings.portraitScreenLayout,
            customLayout: settings.customScreenLayout,
            smallScreen: settings.smallScreenPosition,
            largeScreenProportion: settings.largeScreenProportion,
            swapped: settings.swapScreens,
            rotation: settings.screenRotation,
            aspect: settings.screenAspect,
            integerScale: settings.integerScale,
            displayScale: displayScale,
            // The Built-in preview/edit reference ignores any selected skin: the
            // sidebar swap applies to the built-in Hybrid preset itself.
            hybridSidebarSwap: orientation == .landscape
                && settings.landscapeScreenLayout == .hybrid
                && settings.hybridSidebarSwap
        )
    }
}
