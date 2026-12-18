//
//  VirtualControlsView.swift
//  3ds2apple
//
//  The runtime on-screen controls (user requirement 7): every control the layout
//  profile places, including the two analog sticks.
//
//  - Buttons report ZK_BUTTON_* presses through `onButton`, exactly like the old
//    fixed pad did.
//  - The Circle Pad reports an analog vector through `onCirclePad` (it is NOT a
//    second D-pad: the vector goes into InputState.circleX/circleY and on to
//    zk_set_input()).
//  - The New 3DS C-stick reports its vector through `onCStick` (InputState
//    carries it to zk_set_cstick(); see ios/zakuro-ios/README.md).
//
//  Every control has its own gesture, so several fingers can hold a direction,
//  the circle pad and a face button at the same time. Touches are tracked per
//  view, which is what multi-touch on the 3DS needs (D-pad + A + touchscreen, or
//  Circle Pad + C-stick + ZL in a New 3DS title).
//
//  0.2.1-beta6 adds `showsOnlySettings`: while the player has "Show virtual
//  controls" off, the same overlay draws only the Settings button (at its normal
//  placement, size and opacity) so the in-game menu stays reachable.
//

//
//  SPDX-License-Identifier: GPL-3.0-or-later
//  Portions derived from the Azahar Emulator Android touch-overlay behaviour
//  (InputOverlay*.kt, res/values/integers.xml; GPL-3.0-or-later; see NOTICE and
//  THIRD_PARTY_LICENSES.md). Modifications for 3ds2apple (2026-12-18): the
//  component shapes/behaviour were reimplemented as original SwiftUI vector
//  drawing; no Azahar PNG/XML assets are copied.
//
//  0.6.2-beta3 (task-109 ③): the button/D-pad/stick vector proportions and
//  interaction follow Azahar Emulator's Android touch-overlay behaviour
//  (GPL-3.0-or-later; see NOTICE/THIRD_PARTY_LICENSES.md): L/R/ZL/ZR 2.04:1
//  pills, light-grey circles for face/Start/Select/Settings/Swap, a unified
//  32.3%-arm cross with square hit/per-axis 0.5 dead zone/two adjacent
//  directions, and 65%/77% joystick caps. Original SwiftUI vector
//  reimplementation; no Azahar PNG/XML assets are copied.
//

import SwiftUI
import UIKit

/// Draws a `ControlLayoutProfile` as an interactive overlay. The container is
/// the whole frame SwiftUI gives it; positions/sizes in the profile are relative
/// to it, so the same profile works on every screen size.
struct VirtualControlsView: View {
    let profile: ControlLayoutProfile
    /// Multiplies every control's own opacity (the Settings "overlay opacity").
    var opacityScale: Double = 1.0
    /// Analog-stick dead zone (Settings Gamepad page), 0...0.35.
    var deadzone: Double = 0.14
    /// Built-in High contrast control appearance (Settings Gamepad page).
    var highContrast: Bool = false
    /// Light haptic feedback on a button press / stick touch.
    var haptics: Bool = false
    /// A button went down (true) or up (false).
    var onButton: (UInt32, Bool) -> Void
    /// Circle Pad vector, -1...1, +x right / +y up (0,0 on release).
    var onCirclePad: (Float, Float) -> Void
    /// C-stick vector, same convention.
    var onCStick: (Float, Float) -> Void
    /// Per-control visibility (pause menu "Toggle controls"); a hidden control
    /// is neither drawn nor hit-testable.
    var isVisible: (ControlElement) -> Bool = { _ in true }
    /// Per-control size multiplier (pause menu "Adjust size", 1.0 = 100%).
    var sizeScale: (ControlElement) -> Double = { _ in 1.0 }
    /// Round 0.1.6 app buttons: fast-forward held (true) / released (false).
    var onFastForward: (Bool) -> Void = { _ in }
    /// Round 0.1.6 app buttons: quick-save tapped.
    var onQuickSave: () -> Void = {}
    /// Round 0.1.6-beta2 app buttons.
    var onQuickLoad: () -> Void = {}
    var onSwapScreens: () -> Void = {}
    /// 0.2.1 app button (tap on release, like Quick save): `onSettings` is the
    /// SETTINGS element in the skins' HOME slot and opens the app's in-game
    /// menu (0.2.1-beta3: the separate MENU element and its `onMenu` callback
    /// were removed after user feedback, so the HOME slot is the only app menu
    /// button). It reports no 3DS button bit, so it never touches the hold
    /// logic.
    var onSettings: () -> Void = {}
    /// Whether the Fast-forward toggle is currently active (button highlight).
    var fastForwardActive: Bool = false
    /// 0.2.1-beta6: render only the Settings button. Set while "Show virtual
    /// controls" is off so the player can still reach the in-game menu (and
    /// Settings) from a running game: the Settings button keeps its profile
    /// placement, size, opacity, haptics and accessibility, while every other
    /// control - the D-pad cross and the analog sticks included - is skipped.
    /// `isVisible` still comes from the caller (the Settings row can never be
    /// hidden, so `isVisible(.settings)` is true). Default false: the full
    /// overlay, unchanged.
    var showsOnlySettings: Bool = false
    /// 0.3.3 P1-B (M4): elements the skin artwork layer already draws and
    /// hit-tests. They are skipped here so a second vector control is not
    /// painted over the skin art and does not intercept the touch. The skin's
    /// own layer uses the item frame + extendedEdges hit rectangles; controls
    /// the skin does not draw are left here as fill-ins. Default empty: the full
    /// overlay, exactly as before.
    var skippedElements: Set<ControlElement> = []

    var body: some View {
        GeometryReader { geometry in
            let container = geometry.size
            ZStack(alignment: .topLeading) {
                Color.clear
                if showsOnlySettings {
                    // 0.2.1-beta6: with "Show virtual controls" off the overlay
                    // keeps only the Settings button, at its normal placement,
                    // size, opacity and accessibility. It is the only way back to
                    // the in-game menu and Settings, so it must stay reachable;
                    // everything else (including the D-pad cross and the analog
                    // sticks) is skipped.
                    if isVisible(.settings), !skippedElements.contains(.settings) {
                        control(.settings, in: container)
                    }
                } else {
                    // The four D-pad directions are one cross-shaped control on
                    // screen (round 7): they stay four elements in the profile for
                    // input/visibility/size, but only the cross is drawn.
                    ForEach(ControlElement.allCases) { element in
                        if !element.isDpadDirection,
                           !skippedElements.contains(element),
                           isVisible(element),
                           // 0.6.2-beta2 task-101: controls anchored in a
                           // safe-area margin (quick save/load) are drawn and
                           // hit-tested by MarginQuickControlsView in the
                           // full-window layer, never inside the content box.
                           profile.placement(for: element).marginAnchor == nil {
                            control(element, in: container)
                        }
                    }
                    // The D-pad is drawn as one cross: skip it only when the
                    // skin draws and hits all four directions (its own item).
                    let skipsDpad = ControlLayoutProfile.dpadDirections.allSatisfy {
                        skippedElements.contains($0)
                    }
                    if !skipsDpad, profile.isDpadVisible(isVisible) {
                        dpadCross(in: container)
                    }
                }
            }
            .frame(width: container.width, height: container.height)
        }
        .accessibilityIdentifier("virtual-controls")
    }

    /// The single cross-shaped D-pad. Its group centre is the average of the four
    /// directional placements and one arm's thickness is their average size; the
    /// unified cross maps the touch position to up to two adjacent directions
    /// (per-axis 0.5 dead zone; press-and-slide/reverse) and reports the matching
    /// ZK bits. Its hit box is the whole square slot.
    private func dpadCross(in container: CGSize) -> some View {
        let group = profile.dpadGroup(in: container, sizeScale: sizeScale(.dpadUp))
        let opacity = min(max(group.opacity * opacityScale, 0.05), 1.0)
        return DpadCrossControl(center: group.center,
                                diameter: group.diameter,
                                opacity: opacity,
                                haptics: haptics,
                                highContrast: highContrast) { element, pressed in
            if let bit = element.buttonBit {
                onButton(bit, pressed)
            }
        }
    }

    @ViewBuilder
    private func control(_ element: ControlElement,
                         in container: CGSize) -> some View {
        let placement = profile.placement(for: element)
        // Same point frame the controls editor manipulates; see
        // ControlElement.frame(for:in:) in GameViewGeometry.swift. The
        // round-4 size scale multiplies the profile size.
        let frame = element.frame(for: placement,
                                  in: container,
                                  sizeScale: sizeScale(element))
        let opacity = min(max(placement.opacity * opacityScale, 0.05), 1.0)
        // 0.6.2-beta3: Azahar-style vector treatment per control (circles for
        // face/Start/Select/Settings/Swap, 49%-high pills for L/R/ZL/ZR, dark
        // chips kept for the app-only Quick/Fast-forward buttons).
        let buttonStyle = AzaharControlMetrics.style(forRawValue: element.rawValue)
        if element.isAnalog {
            AnalogStickControl(
                label: element.symbol,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                diameter: frame.diameter,
                opacity: opacity,
                haptics: haptics,
                deadzone: CGFloat(deadzone),
                highContrast: highContrast,
                capRatio: AzaharControlMetrics.stickCapRatio(isCStick: element == .cStick),
                onChange: element == .circlePad ? onCirclePad : onCStick
            )
            .position(frame.center)
        } else if element == .fastForward {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                isActive: fastForwardActive,
                onCancel: {}
            ) { pressed in
                // A tap toggles the temporary 2x mode (0.1.6-beta2).
                if !pressed { onFastForward(true) }
            }
            .position(frame.center)
        } else if element == .quickLoad {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: {}
            ) { pressed in
                if !pressed { onQuickLoad() }
            }
            .position(frame.center)
        } else if element == .swapScreens {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: {}
            ) { pressed in
                if !pressed { onSwapScreens() }
            }
            .position(frame.center)
        } else if element == .quickSave {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: {}
            ) { pressed in
                if !pressed { onQuickSave() }
            }
            .position(frame.center)
        } else if element == .settings {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: {}
            ) { pressed in
                if !pressed { onSettings() }
            }
            .position(frame.center)
        } else if let bit = element.buttonBit {
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: frame.width,
                height: frame.height,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                style: buttonStyle,
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: { onButton(bit, false) }
            ) { pressed in
                onButton(bit, pressed)
            }
            .position(frame.center)
        }
    }

}

// MARK: - One button

/// One overlay button with its own press state. A `DragGesture(minimumDistance:
/// 0)` covers the whole button, so the press starts on touch-down (not on a tap
/// that has already ended) and the release is always reported.
/// The visible vector shape of an overlay button. Chips keep the old rounded
/// square; Azahar-style face/Start/Select/Home/Swap buttons are circles; L/R/ZL/ZR
/// are horizontal pills inside their square slot (outer end semicircular, inner
/// end flat). Hit testing is always the whole square slot.
struct OverlayButtonShape: Shape {
    let style: AzaharButtonStyleKind

    func path(in rect: CGRect) -> Path {
        switch style {
        case .chip:
            return RoundedRectangle(cornerRadius: min(rect.width, rect.height) * 0.42,
                                    style: .continuous).path(in: rect)
        case .circle:
            return Path(ellipseIn: rect.insetBy(dx: 0.25, dy: 0.25))
        case .shoulderPill(let outerLeft):
            let pill = AzaharControlMetrics.shoulderPillRect(in: rect)
            let radius = pill.height / 2
            var path = Path()
            if outerLeft {
                path.move(to: CGPoint(x: pill.minX + radius, y: pill.minY))
                path.addLine(to: CGPoint(x: pill.maxX, y: pill.minY))
                path.addLine(to: CGPoint(x: pill.maxX, y: pill.maxY))
                path.addLine(to: CGPoint(x: pill.minX + radius, y: pill.maxY))
                path.addArc(center: CGPoint(x: pill.minX + radius, y: pill.midY),
                            radius: radius,
                            startAngle: .degrees(90), endAngle: .degrees(270),
                            clockwise: false)
                path.closeSubpath()
            } else {
                path.move(to: CGPoint(x: pill.minX, y: pill.minY))
                path.addLine(to: CGPoint(x: pill.maxX - radius, y: pill.minY))
                path.addArc(center: CGPoint(x: pill.maxX - radius, y: pill.midY),
                            radius: radius,
                            startAngle: .degrees(270), endAngle: .degrees(90),
                            clockwise: false)
                path.addLine(to: CGPoint(x: pill.minX, y: pill.maxY))
                path.closeSubpath()
            }
            return path
        }
    }
}

struct OverlayButtonControl: View {
    let symbol: String
    /// SF Symbol for the app-only buttons (nil for console controls).
    let systemImage: String?
    let accessibilityLabel: String
    let identifier: String
    let width: CGFloat
    let height: CGFloat
    /// Corner-radius factor of the chip's rounded square; 0.16 for the D-pad cross.
    let cornerFactor: CGFloat
    /// 0.6.2-beta3 Azahar-style vector treatment (default keeps the app-only
    /// dark chip; face/Start/Select/Home/Swap use circles; L/R/ZL/ZR use pills).
    var style: AzaharButtonStyleKind = .chip
    let opacity: Double
    let haptics: Bool
    let highContrast: Bool
    /// Toggled buttons (Fast-forward) draw their active background.
    var isActive: Bool = false
    /// Called when an active touch is cancelled (view removed, system gesture,
    /// app background) instead of lifted. The 3DS button bits release; app-only
    /// actions (Quick save/Settings/...) only act on a real release.
    var onCancel: (() -> Void)? = nil
    let onButton: (Bool) -> Void

    @State private var isPressed = false

    private var shape: OverlayButtonShape { OverlayButtonShape(style: style) }

    /// Chips keep the original dark glass + white glyph high-contrast scheme;
    /// circles/pills invert between light fill/dark glyph and dark fill/light
    /// glyph, with a white/black outline in High contrast mode.
    private var usesLightTreatment: Bool {
        switch style {
        case .chip: return false
        case .circle, .shoulderPill: return true
        }
    }

    private var glyphColor: Color {
        if usesLightTreatment {
            if highContrast { return isPressed ? .white : .black }
            return isPressed ? Color(white: 0.875) : Color(white: 0.122)
        }
        return .white.opacity(highContrast ? 1.0 : (isPressed ? 1.0 : 0.92))
    }

    private var lightFill: Color {
        if highContrast { return isPressed ? .black : .white }
        return isPressed ? Color(white: 0.082) : Color(white: 0.918)
    }

    private var backgroundFill: LinearGradient {
        LinearGradient(
            colors: isActive
                ? [Color.accentColor.opacity(0.75), Color.accentColor.opacity(0.50)]
                : (isPressed
                    ? [Color.white.opacity(highContrast ? 0.62 : 0.44),
                       Color.white.opacity(highContrast ? 0.40 : 0.26)]
                    : [Color.black.opacity(highContrast ? 0.82 : 0.42),
                       Color.black.opacity(highContrast ? 0.66 : 0.26)]),
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        Group {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: symbolFontSize, weight: .semibold))
            } else {
                Text(symbol)
                    .font(.system(size: fontSize,
                                  weight: usesLightTreatment ? .bold : .semibold,
                                  design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
            .foregroundColor(glyphColor)
            .frame(width: width, height: height)
            .background {
                if usesLightTreatment {
                    shape
                        .fill(lightFill.opacity(highContrast ? 1.0 : 0.93))
                        .shadow(color: .black.opacity(highContrast ? 0 : 0.20),
                                radius: 1, x: 0, y: 1)
                } else {
                    shape.fill(backgroundFill)
                }
            }
            .overlay(
                shape.stroke(strokeColor, lineWidth: strokeWidth)
            )
            .scaleEffect(isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
            .opacity(opacity)
            .contentShape(Rectangle())
            .overlay(
                TouchCapture(
                    shape: .rectangle,
                    onBegan: { _ in press() },
                    onEnded: { release() },
                    onCancelled: { cancel() }
                )
            )
            .accessibilityLabel(accessibilityLabel)
            .accessibilityIdentifier(identifier)
    }

    private var strokeColor: Color {
        if highContrast {
            if usesLightTreatment { return isPressed ? .white : .black }
            return .white.opacity(0.95)
        }
        guard !usesLightTreatment else { return .clear }
        return .white.opacity(isPressed ? 0.55 : 0.25)
    }

    private var strokeWidth: CGFloat {
        if highContrast { return 2 }
        return usesLightTreatment ? 0 : 1
    }

    private func press() {
        guard !isPressed else { return }
        isPressed = true
        if haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        onButton(true)
    }

    private func release() {
        guard isPressed else { return }
        isPressed = false
        onButton(false)
    }

    private func cancel() {
        guard isPressed else { return }
        isPressed = false
        onCancel?()
    }

    /// Face glyphs are ~44% of the slot; Start/Select ~22%; the shoulder pill's
    /// glyph is ~59% of the visible 49%-high pill. Chips keep the old sizes.
    private var fontSize: CGFloat {
        switch style {
        case .chip:
            if symbol.count > 2 { return max(min(height * 0.42, 12), 8) }
            if symbol.count == 2 { return max(min(height * 0.42, 14), 8) }
            return max(min(height * 0.45, 20), 9)
        case .circle:
            if systemImage != nil { return max(min(height * 0.50, 20), 9) }
            if symbol.count > 2 { return max(min(height * 0.31, 14), 8) }
            return max(min(height * 0.62, 30), 10)
        case .shoulderPill:
            let pillHeight = AzaharControlMetrics.shoulderPillHeight(slot: height)
            return max(min(pillHeight * 0.84, 34), 9)
        }
    }

    private var symbolFontSize: CGFloat {
        if usesLightTreatment { return fontSize }
        return max(min(height * 0.42, 20), 8)
    }
}

// MARK: - Analog stick

/// The Circle Pad / C-stick (0.6.2-beta3 Azahar-style): a full-slot dark
/// translucent range with a light-grey cap (65% of the slot for the Circle Pad,
/// 77% for the C-stick). Dragging anywhere in the square slot moves the knob and
/// reports the vector with the existing analog math/travel; releasing recentres.
/// The slot hit is square, like Azahar's bounds.
private struct AnalogStickControl: View {
    let label: String
    let accessibilityLabel: String
    let identifier: String
    let diameter: CGFloat
    let opacity: Double
    let haptics: Bool
    let deadzone: CGFloat
    let highContrast: Bool
    /// Cap diameter as a fraction of the square slot (0.65 Circle Pad / 0.77 C).
    let capRatio: CGFloat
    let onChange: (Float, Float) -> Void

    @State private var knobOffset: CGSize = .zero
    @State private var isActive = false

    var body: some View {
        ZStack {
            // Full-slot dark translucent range (Azahar: centre darker, rim lighter).
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: highContrast ? 0.04 : 0.14)
                                .opacity(highContrast ? 0.88 : 0.58),
                            Color(white: highContrast ? 0.12 : 0.36)
                                .opacity(highContrast ? 0.84 : 0.92)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .strokeBorder(Color.white.opacity(highContrast ? 0.95 : (isActive ? 0.40 : 0.22)),
                              lineWidth: highContrast ? 2 : 1)
            // Light-grey cap, larger than the old 42% and darker while pressed.
            Circle()
                .fill(
                    isActive
                        ? Color(white: highContrast ? 0.86 : 0.64)
                        : Color(white: highContrast ? 0.98 : 0.79)
                )
                .overlay(
                    Circle().strokeBorder(Color.black.opacity(highContrast ? 0.55 : 0.20),
                                          lineWidth: highContrast ? 1.5 : 1)
                )
                .shadow(color: .black.opacity(highContrast ? 0 : 0.28), radius: 2, x: 0, y: 1)
                .frame(width: diameter * capRatio, height: diameter * capRatio)
                .offset(knobOffset)
        }
        .frame(width: diameter, height: diameter)
        .opacity(opacity)
        .contentShape(Rectangle())
        .overlay(
            TouchCapture(
                shape: .rectangle,
                onBegan: { location in begin(location) },
                onMoved: { location in update(location) },
                onEnded: { end() },
                onCancelled: { end() }
            )
        )
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    private func begin(_ location: CGPoint) {
        guard !isActive else { return }
        isActive = true
        if haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        update(location)
    }

    private func update(_ location: CGPoint) {
        let result = VirtualControlTouchMath.analog(at: location,
                                                    diameter: diameter,
                                                    deadzone: deadzone)
        knobOffset = result.knobOffset
        onChange(result.x, result.y)
    }

    private func end() {
        guard isActive || knobOffset != .zero else { return }
        isActive = false
        knobOffset = .zero
        onChange(0, 0)
    }
}

// MARK: - D-pad cross

/// One unified rounded plus (Azahar's cross): the cross fills the square slot
/// (span = side), each arm is 32.3% of the span thick (AzaharControlMetrics),
/// and the outer tips are rounded (~16% of the arm thickness); the inner corners
/// stay sharp. The runtime hit box is the whole square slot; this shape is also
/// used by the editors/previews.
struct DpadCrossShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        guard side > 1 else { return Path() }
        let arm = AzaharControlMetrics.dpadArmThickness(span: side)
        let radius = AzaharControlMetrics.dpadTipRadius(span: side)
        let cx = rect.midX
        let cy = rect.midY
        let half = side / 2
        let a = arm / 2
        let vertices: [CGPoint] = [
            CGPoint(x: cx - a, y: cy - half), CGPoint(x: cx + a, y: cy - half),
            CGPoint(x: cx + a, y: cy - a), CGPoint(x: cx + half, y: cy - a),
            CGPoint(x: cx + half, y: cy + a), CGPoint(x: cx + a, y: cy + a),
            CGPoint(x: cx + a, y: cy + half), CGPoint(x: cx - a, y: cy + half),
            CGPoint(x: cx - a, y: cy + a), CGPoint(x: cx - half, y: cy + a),
            CGPoint(x: cx - half, y: cy - a), CGPoint(x: cx - a, y: cy - a)
        ]
        let convex = [true, true, false, true, true, false,
                      true, true, false, true, true, false]
        func unit(_ from: CGPoint, _ to: CGPoint) -> CGVector {
            let dx = to.x - from.x
            let dy = to.y - from.y
            let length = max(sqrt(dx * dx + dy * dy), 0.0001)
            return CGVector(dx: dx / length, dy: dy / length)
        }
        var path = Path()
        let count = vertices.count
        var started = false
        for index in 0..<count {
            let previous = vertices[(index + count - 1) % count]
            let vertex = vertices[index]
            let next = vertices[(index + 1) % count]
            if convex[index] {
                let incoming = unit(previous, vertex)
                let outgoing = unit(vertex, next)
                let start = CGPoint(x: vertex.x - incoming.dx * radius,
                                    y: vertex.y - incoming.dy * radius)
                let end = CGPoint(x: vertex.x + outgoing.dx * radius,
                                  y: vertex.y + outgoing.dy * radius)
                if started {
                    path.addLine(to: start)
                } else {
                    path.move(to: start)
                    started = true
                }
                path.addQuadCurve(to: end, control: vertex)
            } else if started {
                path.addLine(to: vertex)
            } else {
                path.move(to: vertex)
                started = true
            }
        }
        path.closeSubpath()
        return path
    }
}

/// The unified runtime D-pad (0.6.2-beta3): one cross in a square slot, square
/// hit box (the corners no longer fall through to the touchscreen), Azahar's
/// per-axis 0.5 dead zone and up to two adjacent directions (diagonals) with
/// press-and-slide/reverse. Normal: light cross + dark short arrow bars; pressed:
/// dark cross + light bars for the active direction(s) only. High contrast uses
/// white/black fills + a 2 pt outline. Accessibility keeps the D-pad label/id and
/// reports the active directions as its value.
private struct DpadCrossControl: View {
    let center: CGPoint
    let diameter: CGFloat
    let opacity: Double
    let haptics: Bool
    let highContrast: Bool
    let onPress: (ControlElement, Bool) -> Void

    @State private var pressed: Set<ControlElement> = []

    private static let directions: [ControlElement] = ControlLayoutProfile.dpadDirections
    private var span: CGFloat { diameter * 2 }
    private var isActive: Bool { !pressed.isEmpty }

    var body: some View {
        let localCenter = CGPoint(x: span / 2, y: span / 2)
        let fill: Color = highContrast
            ? (isActive ? .black : .white)
            : (isActive ? Color(white: 0.082) : Color(white: 0.918))
        let bar: Color = highContrast
            ? (isActive ? .white : .black)
            : (isActive ? Color(white: 0.875) : Color(white: 0.122))
        ZStack {
            DpadCrossShape()
                .fill(fill.opacity(highContrast ? 1.0 : 0.93))
                .shadow(color: .black.opacity(highContrast ? 0 : 0.20),
                        radius: 1, x: 0, y: 1)
            DpadCrossShape()
                .stroke(highContrast ? (isActive ? Color.white : Color.black) : Color.clear,
                        lineWidth: highContrast ? 2 : 0)
            ForEach(Self.directions, id: \.self) { element in
                if pressed.isEmpty || pressed.contains(element) {
                    let vertical = element == .dpadUp || element == .dpadDown
                    let length = span * AzaharControlMetrics.dpadBarLengthRatio
                    let thickness = span * AzaharControlMetrics.dpadBarThicknessRatio
                    Capsule(style: .continuous)
                        .fill(bar)
                        .frame(width: vertical ? thickness : length,
                               height: vertical ? length : thickness)
                        .position(barPosition(for: element, localCenter: localCenter))
                }
            }
        }
        .frame(width: span, height: span)
        .opacity(opacity)
        .animation(.easeOut(duration: 0.06), value: pressed)
        .contentShape(Rectangle())
        .overlay(
            TouchCapture(
                shape: .rectangle,
                onBegan: { location in update(location, localCenter: localCenter) },
                onMoved: { location in update(location, localCenter: localCenter) },
                onEnded: { release() },
                onCancelled: { release() }
            )
        )
        .position(center)
        .accessibilityLabel(L10n.tr("D-pad"))
        .accessibilityValue(Text(pressed.isEmpty
            ? ""
            : Self.directions.filter(pressed.contains)
                .map(\.accessibilityTitle).joined(separator: ", ")))
        .accessibilityIdentifier("dpad-cross")
    }

    private func update(_ location: CGPoint, localCenter: CGPoint) {
        let directions = VirtualControlTouchMath.dpadDirections(at: location,
                                                                 center: localCenter,
                                                                 span: span)
        let newPressed = Set(directions.map { element(for: $0) })
        guard newPressed != pressed else { return }
        let oldPressed = pressed
        for element in oldPressed.subtracting(newPressed) {
            if let bit = element.buttonBit { onPress(element, false) }
        }
        var pressedNewDirection = false
        for element in newPressed.subtracting(oldPressed) {
            if let bit = element.buttonBit {
                onPress(element, true)
                pressedNewDirection = true
            }
        }
        pressed = newPressed
        if haptics, pressedNewDirection, !newPressed.isEmpty {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func release() {
        guard !pressed.isEmpty else { return }
        for element in pressed {
            if let bit = element.buttonBit { onPress(element, false) }
        }
        pressed = []
    }

    private func element(for direction: VirtualControlTouchMath.DpadDirection) -> ControlElement {
        switch direction {
        case .up: return .dpadUp
        case .down: return .dpadDown
        case .left: return .dpadLeft
        case .right: return .dpadRight
        }
    }

    private func barPosition(for element: ControlElement, localCenter: CGPoint) -> CGPoint {
        let offset = span * AzaharControlMetrics.dpadBarOffsetRatio
        switch element {
        case .dpadUp: return CGPoint(x: localCenter.x, y: localCenter.y - offset)
        case .dpadDown: return CGPoint(x: localCenter.x, y: localCenter.y + offset)
        case .dpadLeft: return CGPoint(x: localCenter.x - offset, y: localCenter.y)
        case .dpadRight: return CGPoint(x: localCenter.x + offset, y: localCenter.y)
        default: return localCenter
        }
    }
}
