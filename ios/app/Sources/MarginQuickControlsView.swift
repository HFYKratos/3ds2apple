//
//  MarginQuickControlsView.swift
//  3ds2apple
//
//  Full-window layer for the app-only Quick save / Quick load buttons when the
//  shipped profile anchors them in the safe-area margin (0.6.2-beta2, task-101).
//  They sit outside the game picture: portrait in the top notch / Dynamic Island
//  band left/right, landscape in the leading/trailing side safe-area strips.
//  VirtualControlsView skips anchored placements; this view draws/hit-tests them
//  with the same OverlayButtonControl style, haptics and accessibility IDs
//  (`control-quickSave` / `control-quickLoad`). A custom profile without anchors
//  keeps the quick buttons in the content box via VirtualControlsView.
//

import SwiftUI
import UIKit

struct MarginQuickControlsView: View {
    let profile: ControlLayoutProfile
    let content: GameViewContentStage
    /// Stock: shown only while the app controls are on and the game is unpaused.
    /// Skin: always active (the skin owns the look; quick buttons stay outside
    /// the content box and the skin's own quick items are suppressed).
    var isActive: Bool = true
    var opacityScale: Double = 1.0
    var highContrast: Bool = false
    var haptics: Bool = false
    var isVisible: (ControlElement) -> Bool = { _ in true }
    var sizeScale: (ControlElement) -> Double = { _ in 1.0 }
    var onQuickSave: () -> Void = {}
    var onQuickLoad: () -> Void = {}

    private let elements: [ControlElement] = [.quickSave, .quickLoad]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear.allowsHitTesting(false)
                if isActive {
                    ForEach(elements, id: \.self) { element in
                        quickButton(element)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        // No container accessibility identifier: it can override the child
        // control-quickSave/control-quickLoad IDs (O-1 lesson).
    }

    @ViewBuilder
    private func quickButton(_ element: ControlElement) -> some View {
        let placement = profile.placement(for: element)
        if let anchor = placement.marginAnchor, isVisible(element) {
            let shortSide = ControlLayoutMetrics.sizeReferenceShortSide(for: content.size)
            let scale = max(CGFloat(sizeScale(element)), 0.1)
            let diameter = max(shortSide * CGFloat(placement.size) * scale,
                               ControlElement.minimumDiameter)
            let frame = ControlMarginLayout.frame(for: anchor,
                                                  diameter: diameter,
                                                  content: content)
            let opacity = min(max(placement.opacity * opacityScale, 0.05), 1.0)
            OverlayButtonControl(
                symbol: element.symbol,
                systemImage: element.systemImage,
                accessibilityLabel: element.accessibilityTitle,
                identifier: "control-\(element.rawValue)",
                width: diameter,
                height: diameter,
                cornerFactor: CGFloat(element.shapeCornerFactor),
                opacity: opacity,
                haptics: haptics,
                highContrast: highContrast,
                onCancel: {}
            ) { pressed in
                guard !pressed else { return }
                if element == .quickSave { onQuickSave() } else { onQuickLoad() }
            }
            .position(frame.center)
        }
    }
}
