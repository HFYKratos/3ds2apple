//
//  MotionTiltPadView.swift
//  3ds2apple
//
//  0.6.5 app-only touch tilt pad: a 96 pt circle at the top centre of the game
//  view (portrait centre y = safeTop + 64, landscape = safeTop + 56; full-window
//  coordinates). Shown only when motion is enabled, the source is Touch pad and
//  a game is running (not paused, not in the in-game menu/editor, no keyboard,
//  not behind the privacy cover or in the background).
//
//  Geometry/hit: 96 pt outer circle with an effective 36 pt drag radius; a
//  finger offset is sent raw to ROMSession, which normalises it radially and
//  runs the shared deadzone/sensitivity/clamp/invert pipeline. The knob is
//  24 pt and follows the finger up to 36 pt from the centre. Touches outside
//  the circle pass through (Circle content shape). Releasing, cancelling or
//  removing the pad recentres it immediately.
//
//  The pad is NOT part of ControlLayout / ControlEditGeometry / the editor's
//  16 accessibility elements / Toggle controls / control-* identifiers; it is
//  hidden while editing controls and is never counted as a virtual control.
//

import SwiftUI

struct MotionTiltPadView: View {
    /// Finger offset from the pad centre in points (right/down positive).
    let onChanged: (Double, Double) -> Void
    /// Drag ended or cancelled: ROMSession clears the pad tilt to zero.
    let onReleased: () -> Void

    @State private var knobOffset: CGSize = .zero
    @State private var isDragging = false

    private let diameter: CGFloat = 96
    private let dragRadius: CGFloat = 36
    private let knobDiameter: CGFloat = 24

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(isDragging ? 0.42 : 0.30))
            Circle()
                .strokeBorder(Color.white.opacity(isDragging ? 0.56 : 0.35), lineWidth: 1.5)
            Circle()
                .fill(Color.white.opacity(isDragging ? 0.85 : 0.55))
                .frame(width: 6, height: 6)
            if isDragging {
                Circle()
                    .fill(Color.white.opacity(0.90))
                    .frame(width: knobDiameter, height: knobDiameter)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.20), lineWidth: 1))
                    .offset(x: knobOffset.width, y: knobOffset.height)
            }
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    let dx = Double(value.location.x - diameter / 2)
                    let dy = Double(value.location.y - diameter / 2)
                    let length = hypot(dx, dy)
                    let radius = Double(dragRadius)
                    let scale = length > radius ? radius / length : 1
                    knobOffset = CGSize(width: CGFloat(dx * scale), height: CGFloat(dy * scale))
                    if !isDragging { isDragging = true }
                    onChanged(dx, dy)
                }
                .onEnded { _ in
                    endDrag()
                }
        )
        .onDisappear {
            if isDragging { endDrag() }
        }
        // 0.6.6: the pad is its own accessibility element (children ignored,
        // label/hint/traits set first, identifier LAST, matching the
        // control-edit-* pattern). 0.6.5 applied the identifier before the other
        // modifiers, which rebuilt the element and let it fall back to the game
        // view's `screens` identifier. The first 0.6.6 build fixed the order but
        // still reported name="screens": GameView applied the `screens`
        // identifier to its whole root ZStack, overriding every descendant. The
        // fix now also moves the `screens` identifier onto the game-content
        // subtree only, so this pad is a sibling of that container rather than a
        // descendant; together the node reports name="motion-pad" (label
        // "倾斜摇杆"/"Motion pad"). The A-device XML is the QA release gate.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.tr("Motion pad")))
        .accessibilityHint(Text(L10n.tr("Drag to tilt; release to recenter.")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("motion-pad")
    }

    private func endDrag() {
        isDragging = false
        knobOffset = .zero
        onReleased()
    }
}
