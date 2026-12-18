//
//  VirtualControlTouchMath.swift
//  3ds2apple
//  SPDX-License-Identifier: GPL-3.0-or-later
//  The 0.6.2-beta3 D-pad mapping follows Azahar Android touch-overlay behaviour
//  (per-axis 0.5 dead zone, up to two adjacent directions; GPL-3.0-or-later; see
//  NOTICE and THIRD_PARTY_LICENSES.md). Original Swift vector math; no Azahar
//  PNG/XML assets or Kotlin code are copied.
//
//  Pure geometry for the app's on-screen controls, extracted from
//  VirtualControlsView so the D-pad direction and analog-stick math can be
//  unit tested without UIKit (the UIKit touch capture only supplies points).
//

import CoreGraphics
import Foundation

enum VirtualControlTouchMath {
    /// The app D-pad has four directions (the skin D-pad keeps its own Delta
    /// 3x3 mapping in SkinHitTesting).
    enum DpadDirection: Hashable {
        case up, down, left, right
    }

    /// How far the analog knob travels, as a fraction of the base radius.
    static let analogKnobTravel: CGFloat = 0.62

    /// 0.6.2-beta3 Azahar-style D-pad mapping: `span` is the square slot /
    /// cross span (2 x arm size); each axis has a 0.5 dead zone (the central
    /// ±25% of the slot), and up to two adjacent directions can be active at
    /// once (a diagonal). `x`/`y` outside the slot keep reporting a direction,
    /// so a press-and-slide can leave the bounds and turn/reverse.
    static func dpadDirections(at location: CGPoint,
                               center: CGPoint,
                               span: CGFloat) -> Set<DpadDirection> {
        let half = max(span / 2, 1)
        let xAxis = (location.x - center.x) / half
        let yAxis = (location.y - center.y) / half
        var result: Set<DpadDirection> = []
        if xAxis < -0.5 { result.insert(.left) }
        if xAxis > 0.5 { result.insert(.right) }
        if yAxis < -0.5 { result.insert(.up) }
        if yAxis > 0.5 { result.insert(.down) }
        return result
    }

    /// Legacy 18%-arm D-pad mapping (round 7): the middle of the cross is
    /// neutral; otherwise the dominant axis picks one direction. Kept for old
    /// callers/tests; the unified runtime D-pad uses `dpadDirections` above.
    /// `diameter` is one arm's thickness (the cross spans 2 x diameter).
    static func dpadDirection(at location: CGPoint,
                              center: CGPoint,
                              diameter: CGFloat) -> DpadDirection? {
        let dx = location.x - center.x
        let dy = location.y - center.y
        if abs(dx) < diameter * 0.18 && abs(dy) < diameter * 0.18 {
            return nil
        }
        if abs(dx) >= abs(dy) {
            return dx >= 0 ? .right : .left
        }
        return dy >= 0 ? .down : .up
    }

    /// The analog-stick result for one touch location: the visual knob offset
    /// and the reported 3DS vector (+x right, +y up, dead zone removed).
    struct AnalogResult: Equatable {
        let knobOffset: CGSize
        let x: Float
        let y: Float
    }

    /// Mirrors the old DragGesture math exactly: the knob travel is clamped to
    /// the base, the reported magnitude has the dead zone removed so full
    /// deflection reaches 1.0, and SwiftUI's downward y is inverted for the 3DS.
    static func analog(at location: CGPoint,
                       diameter: CGFloat,
                       deadzone: CGFloat) -> AnalogResult {
        let radius = max(diameter / 2, 1)
        let dx = location.x - diameter / 2
        let dy = location.y - diameter / 2
        let magnitude = sqrt(dx * dx + dy * dy)
        guard magnitude > 0.001 else {
            return AnalogResult(knobOffset: .zero, x: 0, y: 0)
        }
        let clamped = min(magnitude / radius, 1.0)
        let travel = radius * analogKnobTravel
        let knob = CGSize(width: dx / magnitude * clamped * travel,
                          height: dy / magnitude * clamped * travel)
        let dz = min(max(deadzone, 0), 0.9)
        let normalised = (clamped - dz) / (1 - dz)
        guard normalised > 0 else {
            return AnalogResult(knobOffset: knob, x: 0, y: 0)
        }
        return AnalogResult(knobOffset: knob,
                            x: Float(dx / magnitude * normalised),
                            y: Float(-dy / magnitude * normalised))
    }
}
