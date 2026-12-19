//
//  PresetScreenGeometry.swift
//  3ds2apple
//
//  The readback viewports of the custom-placement presentations (the user's
//  Custom layout, the Azahar Large screen geometry, the swapped Side / Original /
//  Portrait forms while Swap screens is on, and a skin's own rectangles).
//  Split out of ScreenGeometry.swift so the pure geometry file has no AppSettings
//  dependency and can run in the host-pure test runners.
//

import CoreGraphics
import Foundation

// MARK: - Custom readback placement

/// The custom-placement presentations: the app's own readback placement mirrors
/// exactly what the ABI 8 custom presenter path draws (the effective placement
/// normalised to the stage). Presenter arrangements (Single, Side unswapped,
/// Hybrid, Original unswapped, Portrait Default/Original unswapped) return nil
/// and are mirrored by `ScreenGeometry.layoutViewports`.
enum PresetScreenGeometry {
    /// The readback viewports of a custom-placement presentation, or nil when
    /// the direction's effective arrangement is a fixed presenter layout.
    /// `swappedOverride` lets a running game pass its per-game Swap screens
    /// override; nil uses the global setting.
    static func readbackViewports(
        settings: AppSettings,
        orientation: ControlLayoutOrientation,
        stage: CGSize,
        rotation: ScreenRotation,
        displayScale: CGFloat,
        integerScale: Bool,
        swappedOverride: Bool? = nil
    ) -> (top: CGRect?, bottom: CGRect?, topSmall: CGRect?)? {
        let isLandscape = orientation == .landscape
        let layout = settings.effectiveScreenLayout(isLandscape: isLandscape,
                                                    swappedOverride: swappedOverride)
        guard layout == .custom else { return nil }
        let placement = settings.effectiveCustomScreenPlacement(
            for: orientation,
            stage: stage,
            swappedOverride: swappedOverride
        )
        let swapped = settings.effectiveSlotSwap(isLandscape: isLandscape,
                                                 swappedOverride: swappedOverride)
        let viewports = CustomScreenGeometry.viewports(
            available: stage,
            placement: placement,
            rotation: rotation,
            displayScale: displayScale,
            integerScale: integerScale,
            screenSwapped: swapped
        )
        return (top: viewports.top, bottom: viewports.bottom, topSmall: nil)
    }
}
