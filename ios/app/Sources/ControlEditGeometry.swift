//
//  ControlEditGeometry.swift
//  3ds2apple
//
//  Pure geometry for the in-game control editor (Edit layout), shared by the
//  overlay and the pure test runners.
//
//  The editor canvas is the whole game window, so a safe-area margin-anchored
//  Quick button can be drawn and dragged where it really sits. Everything else
//  is laid out in the runtime control container:
//    - stock: the live safe-area content box (what VirtualControlsView gets);
//    - skin:  the whole game window (0.6.3 whole-skin full-screen stage).
//  A control's runtime frame is therefore container.origin + normalized x/y *
//  container.size; the editor draws the same full-window centre, so drag
//  preview == Done == the position after re-entering the game.
//
//  Anchored Quick save/load resolve through ControlMarginLayout against the
//  safe-area content box in both modes. Until a Quick button is dragged it keeps
//  its marginAnchor and stays at that runtime anchor; dragging it detaches the
//  anchor and clamps the preview to the runtime container, so the drop is stored
//  as a normal container-relative placement.
//

import CoreGraphics
import Foundation

/// One control's edit-mode frame in the full-window editor canvas.
struct ControlEditItemFrame: Equatable {
    /// Frame in full-window points (centre in the shared editor coordinate space).
    let frame: ControlFrame
    /// True while the control is drawn at its safe-area margin anchor.
    let isAnchored: Bool
}

/// The D-pad cross in the editor's full-window coordinate space.
struct ControlEditDpadFrame: Equatable {
    let center: CGPoint
    let diameter: CGFloat
    let opacity: Double

    var span: CGFloat { diameter * 2 }

    var bounds: CGRect {
        CGRect(x: center.x - span / 2, y: center.y - span / 2,
               width: span, height: span)
    }
}

/// What a drag start picked up: one control (its base centre/frame in full-window
/// points and whether it was anchored) or the single D-pad cross.
enum ControlEditDragTarget: Equatable {
    case control(ControlElement, base: CGPoint, frame: ControlFrame, isAnchored: Bool)
    case dpad(base: CGPoint, span: CGFloat)
}

/// The edit canvas: where controls are drawn/hit-tested and how a drag becomes
/// a normalized placement.
struct ControlEditGeometry: Equatable {
    /// The runtime control container in full-window points: the safe-area content
    /// box for stock, the whole game window while a skin owns the look.
    let container: CGRect
    /// The safe-area content box: the margin Quick anchors resolve against it.
    let content: GameViewContentStage

    static func make(content: GameViewContentStage,
                     skinArtworkActive: Bool) -> ControlEditGeometry {
        return ControlEditGeometry(
            container: content.stageRect(skinArtworkActive: skinArtworkActive),
            content: content
        )
    }

    /// One control's full-window frame. Margin-anchored Quick save/load resolve
    /// exactly like MarginQuickControlsView draws them; every other control uses
    /// the runtime container + normalized placement.
    func itemFrame(for element: ControlElement,
                   profile: ControlLayoutProfile,
                   sizeScale: Double) -> ControlEditItemFrame {
        let placement = profile.placement(for: element)
        if let anchor = placement.marginAnchor {
            let shortSide = ControlLayoutMetrics.sizeReferenceShortSide(for: content.size)
            let scale = max(CGFloat(sizeScale), 0.1)
            let diameter = max(shortSide * CGFloat(placement.size) * scale,
                               ControlElement.minimumDiameter)
            let resolved = ControlMarginLayout.frame(for: anchor,
                                                    diameter: diameter,
                                                    content: content)
            let frame = ControlFrame(center: resolved.center,
                                     diameter: diameter,
                                     width: diameter * element.widthRatio)
            return ControlEditItemFrame(frame: frame, isAnchored: true)
        }
        let local = element.frame(for: placement,
                                  in: container.size,
                                  sizeScale: sizeScale)
        let frame = ControlFrame(
            center: CGPoint(x: container.minX + local.center.x,
                            y: container.minY + local.center.y),
            diameter: local.diameter,
            width: local.width
        )
        return ControlEditItemFrame(frame: frame, isAnchored: false)
    }

    /// The single D-pad cross in full-window points.
    func dpadFrame(profile: ControlLayoutProfile, sizeScale: Double) -> ControlEditDpadFrame {
        let group = profile.dpadGroup(in: container.size, sizeScale: sizeScale)
        return ControlEditDpadFrame(
            center: CGPoint(x: container.minX + group.center.x,
                            y: container.minY + group.center.y),
            diameter: group.diameter,
            opacity: group.opacity
        )
    }

    /// Hit-tests a full-window point the same way the original editor did: the
    /// D-pad cross first, then the other controls in reverse declaration order
    /// (later items win, matching the old `allCases.reversed()` order).
    func hitTest(_ point: CGPoint,
                 profile: ControlLayoutProfile,
                 isVisible: (ControlElement) -> Bool,
                 sizeScale: Double) -> ControlEditDragTarget? {
        if profile.isDpadVisible(isVisible) {
            let group = dpadFrame(profile: profile, sizeScale: sizeScale)
            if group.bounds.contains(point) {
                return .dpad(base: group.center, span: group.span)
            }
        }
        for element in ControlElement.allCases.reversed()
            where !element.isDpadDirection && isVisible(element) {
            let item = itemFrame(for: element, profile: profile, sizeScale: sizeScale)
            if item.frame.bounds.contains(point) {
                return .control(element,
                                base: item.frame.center,
                                frame: item.frame,
                                isAnchored: item.isAnchored)
            }
        }
        return nil
    }

    /// The full-window preview centre for a drag from the captured base by
    /// `delta`, clamped inside the runtime container. An anchored Quick button
    /// is detached by the drag: the preview clamps to the container edge, and
    /// that clamped point is what the drop stores.
    func previewCenter(for target: ControlEditDragTarget, delta: CGSize) -> CGPoint {
        switch target {
        case .control(_, let base, let frame, _):
            let proposed = CGPoint(x: base.x + delta.width, y: base.y + delta.height)
            return frame.clampedCenter(proposed, in: container)
        case .dpad(let base, let span):
            let proposed = CGPoint(x: base.x + delta.width, y: base.y + delta.height)
            let half = span / 2
            return CGPoint(
                x: min(max(proposed.x, container.minX + half),
                       max(container.maxX - half, container.minX + half)),
                y: min(max(proposed.y, container.minY + half),
                       max(container.maxY - half, container.minY + half))
            )
        }
    }

    /// A full-window centre as a 0...1 placement relative to the runtime
    /// container (the coordinate space the runtime overlay and profiles use).
    func normalizedPoint(forFullWindowCenter center: CGPoint) -> CGPoint {
        let width = max(container.width, 1)
        let height = max(container.height, 1)
        return CGPoint(
            x: min(max((center.x - container.minX) / width, 0), 1),
            y: min(max((center.y - container.minY) / height, 0), 1)
        )
    }

    /// The runtime container centre for a normalized placement (what the
    /// runtime overlay draws for a non-anchored control).
    func runtimeCenter(for placement: ControlPlacement) -> CGPoint {
        CGPoint(x: container.minX + container.width * CGFloat(placement.x),
                y: container.minY + container.height * CGFloat(placement.y))
    }
}

extension ControlLayoutProfile {
    /// Applies one editor drop: sets the normalized centre (relative to the
    /// runtime container) and clears a safe-area margin anchor, so the runtime
    /// draws the control exactly where the drag preview showed it. The D-pad is
    /// one cross: all four directions move together.
    func moving(_ element: ControlElement, toNormalized point: CGPoint) -> ControlLayoutProfile {
        if element.isDpadDirection {
            return movingDpadGroupNormalized(to: point)
        }
        var next = self
        var placement = next.placement(for: element)
        placement.x = Double(min(max(point.x, 0), 1))
        placement.y = Double(min(max(point.y, 0), 1))
        placement.marginAnchor = nil
        next.setPlacement(placement, for: element)
        return next
    }
}
