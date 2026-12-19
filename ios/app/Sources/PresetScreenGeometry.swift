//
//  PresetScreenGeometry.swift
//  3ds2apple
//
//  The readback viewports of the app's custom (and Large-screen) presets.
//  Split out of ScreenGeometry.swift so the pure geometry file has no AppSettings
//  dependency and can run in the host-pure test runners (0.6.3).
//

import CoreGraphics
import Foundation

// MARK: - Custom readback placement

/// The custom screen layouts (one per direction) are the only presets still
/// drawn by the app's own readback placement: every other choice is a presenter
/// arrangement (ABI 1-7), including landscape large / hybrid and portrait top
/// full width as of round 3. The no-presenter emergency fallback still mirrors
/// every arrangement through `ScreenGeometry.layoutViewports`.
enum PresetScreenGeometry {
    /// The readback viewports of a custom layout, or nil when the direction's
    /// choice is a presenter arrangement.
    static func readbackViewports(
        settings: AppSettings,
        orientation: ControlLayoutOrientation,
        stage: CGSize,
        rotation: ScreenRotation,
        displayScale: CGFloat,
        integerScale: Bool
    ) -> (top: CGRect?, bottom: CGRect?, topSmall: CGRect?)? {
        let placement: CustomScreenPlacement
        switch orientation {
        case .landscape:
            if settings.landscapeScreenLayout == .custom {
                placement = settings.customScreenLayout.placement(for: .landscape)
            } else if settings.landscapeScreenLayout == .large {
                // 0.5.0-beta1: the Large screen preset is placed through the
                // custom viewport path (small-screen position), so the readback
                // fallback has to use the same effective placement.
                placement = settings.effectiveCustomScreenPlacement(for: .landscape,
                                                                    stage: stage)
            } else {
                return nil
            }
        case .portrait:
            guard settings.portraitScreenLayout == .custom else { return nil }
            placement = settings.customScreenLayout.placement(for: .portrait)
        }
        let viewports = CustomScreenGeometry.viewports(
            available: stage,
            placement: placement,
            rotation: rotation,
            displayScale: displayScale,
            integerScale: integerScale
        )
        return (top: viewports.top, bottom: viewports.bottom, topSmall: nil)
    }
}
