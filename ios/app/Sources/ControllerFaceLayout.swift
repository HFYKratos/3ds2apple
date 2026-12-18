//
//  ControllerFaceLayout.swift
//  3ds2apple
//
//  0.6.2-beta2 (task-101 item 3): face-button layout normalisation for Auto-Map.
//
//  Apple's GCController names the four face buttons by POSITION (A = bottom,
//  B = right, X = left, Y = top) regardless of the physical labels. The 3DS
//  layout is Nintendo's position layout (A right, B bottom, X top, Y left).
//  A Nintendo-layout pad (Switch Pro / Joy-Con / MFi) therefore maps
//  identity, while an Xbox/DualSense pad needs A<->B and X<->Y swapped by
//  position. The reference behaviour is Azahar's GamepadHelper (Xbox face
//  swap; GPL-3.0-or-later) and S2Arm's pad_profile (productCategory detection;
//  Apache-2.0); this file is an independent implementation using public
//  GCController productCategory/vendorName/input-profile types.
//
//  Only Auto-Map is affected: a manual binding still stores and uses the
//  physical input label (buttonA/B/X/Y as reported by GCController). Unknown
//  controllers keep the identity layout so the pre-beta2 Auto-Map behaviour is
//  preserved; the user can force Xbox layout manually.
//

import Foundation

enum ControllerFaceLayout: String, CaseIterable, Codable, Identifiable, Hashable {
    /// Detect from the connected controller; falls back to Nintendo/identity
    /// when the controller is unknown or no controller is connected.
    case auto
    case nintendo
    case xbox

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return L10n.tr("Auto")
        case .nintendo: return L10n.tr("Nintendo")
        case .xbox: return L10n.tr("Xbox")
        }
    }

    /// The explicit layout Auto resolves to; `.auto` itself is never returned.
    var concrete: ControllerFaceLayout { self == .auto ? .nintendo : self }
}

enum ControllerFaceLayoutResolver {
    /// Target row raw value -> physical GCController input raw value for the
    /// Xbox/PlayStation positional layout. Only the four face buttons swap.
    /// 3DS A (right) <- physical B (right), 3DS B (bottom) <- physical A
    /// (bottom), 3DS X (top) <- physical Y (top), 3DS Y (left) <- physical X
    /// (left).
    static let positionalFaceSwap: [String: String] = [
        "a": "buttonB",
        "b": "buttonA",
        "x": "buttonY",
        "y": "buttonX"
    ]

    /// The physical input to use for a target row under the Xbox positional
    /// layout; nil for targets that do not swap (sticks, D-pad, shoulders,
    /// Start/Select/Home).
    static func swappedInputRaw(forTargetRaw raw: String) -> String? {
        positionalFaceSwap[raw]
    }

    /// Auto detection. Nintendo/Switch/Joy-Con/Pro Controller -> Nintendo;
    /// Xbox/Microsoft (or an Xbox input profile) and DualSense/DualShock/
    /// PlayStation (or a PlayStation profile) -> Xbox positional swap; unknown
    /// / generic MFi -> Nintendo identity (keeps 5.0 Auto-Map behaviour).
    static func detected(productCategory: String?,
                         vendorName: String?,
                         isXboxProfile: Bool = false,
                         isPlayStationProfile: Bool = false) -> ControllerFaceLayout {
        let text = [productCategory, vendorName]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
        if text.contains("nintendo") || text.contains("switch")
            || text.contains("joy-con") || text.contains("joycon")
            || text.contains("pro controller") {
            return .nintendo
        }
        if isXboxProfile || text.contains("xbox") || text.contains("microsoft") {
            return .xbox
        }
        if isPlayStationProfile || text.contains("dualsense")
            || text.contains("dualshock") || text.contains("playstation")
            || text.contains("sony") {
            return .xbox
        }
        return .nintendo
    }

    /// The layout Auto-Map actually applies: a manual choice wins, otherwise
    /// the detected layout (never `.auto`).
    static func effective(selection: ControllerFaceLayout,
                          detected: ControllerFaceLayout) -> ControllerFaceLayout {
        selection == .auto ? detected.concrete : selection.concrete
    }
}
