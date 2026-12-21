//
//  InGameControlEditOverlay.swift
//  3ds2apple
//  SPDX-License-Identifier: GPL-3.0-or-later
//  The edit outlines reuse the Azahar-style vector metrics in
//  AzaharControlVisuals.swift (Azahar Android touch-overlay behaviour reference;
//  GPL-3.0-or-later; see NOTICE and THIRD_PARTY_LICENSES.md). No Azahar PNG/XML
//  assets are copied.
//
//  In-game control editing. The menu closes, the runtime stays paused and the
//  controls are edited over the frozen picture.
//
//  The editor canvas is the whole game window, so a safe-area margin-anchored
//  Quick button can be drawn and dragged where it really sits. Each control is
//  drawn and hit-tested at its real runtime position: ControlEditGeometry maps
//  the runtime control container (the safe-area content box for stock, the whole
//  window while a skin owns the look) and the safe-area Quick anchors into this
//  full-window canvas. Drag preview == committed placement == the position after
//  re-entering the game.
//
//  ONE stationary DragGesture on the full-window canvas, never on a moving
//  control. On start it hit-tests the control (or the single D-pad cross) under
//  the finger, captures its base centre, then renders a local preview from
//  (base + location - start) clamped to the runtime container; the profile is
//  committed once in onEnded. This removes the moving-view / moving-coordinate
//  feedback loop that made the edited item jitter between its start and target
//  positions.
//

import SwiftUI
import UIKit

struct InGameControlEditOverlay: View {
    let profile: ControlLayoutProfile
    /// Runtime container + safe-area anchors for this direction.
    let geometry: ControlEditGeometry
    let isVisible: (ControlElement) -> Bool
    let sizeScale: (ControlElement) -> Double
    let opacityScale: Double
    let haptics: Bool
    /// Committed once per drag; the point is normalised to the runtime container.
    var onMove: (ControlElement, CGPoint) -> Void
    var onDone: () -> Void
    var onReset: () -> Void = {}
    /// Discards the draft and leaves edit mode without saving or resetting.
    var onCancel: () -> Void = {}

    @State private var previewCenters: [ControlElement: CGPoint] = [:]
    @State private var dpadPreviewCenter: CGPoint?
    @State private var target: ControlEditDragTarget?
    @State private var dragStart: CGPoint?
    @State private var didMove = false
    @State private var isResetConfirmationPresented = false

    private let dragThreshold: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            let canvas = CGSize(width: max(proxy.size.width, 1),
                                height: max(proxy.size.height, 1))
            ZStack {
                // The stationary canvas gesture: every touch that is not on the
                // Done pill starts here.
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(canvasGesture())
                controlsLayer
                doneOverlay
            }
            .frame(width: canvas.width, height: canvas.height)
        }
        // Keep the editable controls visible to accessibility/WDA (they are
        // drag targets on the stationary canvas, so the layer disables hit
        // testing but still exposes a labelled element per control).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("control-edit-overlay")
        .alert(L10n.tr("Reset virtual controls?"), isPresented: $isResetConfirmationPresented) {
            Button(L10n.tr("Reset"), role: .destructive) {
                onReset()
            }
            Button(L10n.tr("Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.tr("Restores default positions and toggled-off controls; sizes return to 100% in both orientations."))
        }
    }

    private func canvasGesture() -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if target == nil {
                    dragStart = value.startLocation
                    target = geometry.hitTest(value.startLocation,
                                              profile: profile,
                                              isVisible: isVisible,
                                              sizeScale: sizeScale(.dpadUp))
                    didMove = false
                    if target != nil, haptics {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
                guard let target, let start = dragStart else { return }
                let delta = CGSize(width: value.location.x - start.x,
                                   height: value.location.y - start.y)
                if abs(delta.width) + abs(delta.height) > dragThreshold { didMove = true }
                switch target {
                case .control(let element, _, _, _):
                    previewCenters[element] = geometry.previewCenter(for: target, delta: delta)
                case .dpad:
                    dpadPreviewCenter = geometry.previewCenter(for: target, delta: delta)
                }
            }
            .onEnded { _ in
                guard let target else { return }
                if didMove {
                    switch target {
                    case .control(let element, _, _, _):
                        if let center = previewCenters[element] {
                            onMove(element, geometry.normalizedPoint(forFullWindowCenter: center))
                        }
                    case .dpad:
                        if let center = dpadPreviewCenter {
                            onMove(.dpadUp, geometry.normalizedPoint(forFullWindowCenter: center))
                        }
                    }
                }
                previewCenters = [:]
                dpadPreviewCenter = nil
                self.target = nil
                dragStart = nil
                didMove = false
            }
    }

    @ViewBuilder
    private var controlsLayer: some View {
        ZStack {
            ForEach(ControlElement.allCases) { element in
                if !element.isDpadDirection && isVisible(element) {
                    let placement = profile.placement(for: element)
                    let item = geometry.itemFrame(for: element,
                                                  profile: profile,
                                                  sizeScale: sizeScale(element))
                    let opacity = min(max(placement.opacity * opacityScale, 0.30), 1.0)
                    let displayCenter = previewCenters[element] ?? item.frame.center
                    EditableControlBox(element: element,
                                       frame: item.frame,
                                       displayCenter: displayCenter,
                                       opacity: opacity)
                }
            }
            if profile.isDpadVisible(isVisible) {
                let group = geometry.dpadFrame(profile: profile,
                                               sizeScale: sizeScale(.dpadUp))
                let opacity = min(max(group.opacity * opacityScale, 0.30), 1.0)
                EditableDpadCrossBox(center: dpadPreviewCenter ?? group.center,
                                     diameter: group.diameter,
                                     opacity: opacity)
            }
        }
        .allowsHitTesting(false)
    }

    /// Center row: Cancel + Reset (confirm first) + Done. Cancel discards the
    /// draft and resumes; Reset restores the shipped controls and leaves edit
    /// mode; Done keeps the edited draft as custom.
    private var doneOverlay: some View {
        HStack(spacing: 12) {
            Button(action: onCancel) {
                Text(L10n.tr("Cancel"))
                    .font(.body.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("control-edit-cancel")
            Button {
                isResetConfirmationPresented = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                    Text(L10n.tr("Reset"))
                }
                .font(.body.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 13)
                .background(Capsule().fill(Color.red.opacity(0.88)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("control-edit-reset")
            Button(action: onDone) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                    Text(L10n.tr("Done"))
                }
                .font(.body.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 26)
                .padding(.vertical, 13)
                .background(Capsule().fill(Color.accentColor))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("control-edit-done")
        }
    }
}

/// A control drawn in edit mode (no gesture of its own). The frame is already in
/// the editor's full-window coordinates; `displayCenter` follows the drag preview.
private struct EditableControlBox: View {
    let element: ControlElement
    let frame: ControlFrame
    let displayCenter: CGPoint
    let opacity: Double

    var body: some View {
        let shape = OverlayButtonShape(style: AzaharControlMetrics.style(forRawValue: element.rawValue))
        return ZStack {
            shape
                .fill(Color.accentColor.opacity(0.28))
            shape
                .stroke(Color.white.opacity(0.85), lineWidth: 1.5)
            Group {
                if let systemImage = element.systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: max(min(frame.height * 0.4, 16), 7),
                                      weight: .semibold))
                } else {
                    Text(element.symbol)
                        .font(.system(size: max(min(frame.height * 0.36, 14), 7),
                                      weight: .semibold, design: .rounded))
                }
            }
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 2)
        }
        .frame(width: frame.width, height: frame.height)
        .opacity(opacity)
        .position(displayCenter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(element.accessibilityTitle))
        .accessibilityIdentifier("control-edit-\(element.rawValue)")
    }
}

/// The single D-pad cross in edit mode (no gesture of its own). `center` is in
/// full-window coordinates.
private struct EditableDpadCrossBox: View {
    let center: CGPoint
    let diameter: CGFloat
    let opacity: Double

    private var span: CGFloat { diameter * 2 }

    var body: some View {
        let localCenter = CGPoint(x: span / 2, y: span / 2)
        ZStack {
            DpadCrossShape()
                .fill(Color.accentColor.opacity(0.28))
            DpadCrossShape()
                .stroke(Color.white.opacity(0.85), lineWidth: 1.5)
            ForEach(ControlLayoutProfile.dpadDirections, id: \.self) { element in
                Text(element.symbol)
                    .font(.system(size: max(min(diameter * 0.22, 14), 8),
                                  weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
                    .position(arrowPosition(for: element, localCenter: localCenter))
            }
        }
        .frame(width: span, height: span)
        .opacity(opacity)
        .position(center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.tr("D-pad")))
        .accessibilityIdentifier("control-edit-dpad")
    }

    private func arrowPosition(for element: ControlElement, localCenter: CGPoint) -> CGPoint {
        // Match the runtime arrows: 33% of the cross span (span = 2 x diameter).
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
