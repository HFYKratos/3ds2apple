//
//  VirtualControlTouchMath.swift
//  3ds2apple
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
    enum DpadDirection: Equatable {
        case up, down, left, right
    }

    /// How far the analog knob travels, as a fraction of the base radius.
    static let analogKnobTravel: CGFloat = 0.62

    /// Stock D-pad mapping: the middle of the cross is neutral; otherwise the
    /// dominant axis picks one direction. `center` is the cross centre in the
    /// capture view's coordinates; `diameter` is one arm's thickness (the cross
    /// spans 2 x diameter).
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
