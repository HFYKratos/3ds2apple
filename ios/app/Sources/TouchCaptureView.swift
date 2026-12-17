//
//  TouchCaptureView.swift
//  3ds2apple
//
//  Reliable press/drag input for the in-game controls, the skin hit layer and
//  the touchscreen overlays (0.6.2-beta1).
//
//  The old controls relied on SwiftUI DragGesture(minimumDistance: 0) firing
//  onChanged on touch-down. On newer iOS a stationary touch may never deliver
//  that first onChanged (only a move does), so a tap did nothing while a drag
//  or a second held control worked. This UIKit view gets touchesBegan/Moved/
//  Ended/Cancelled directly, so a press is reported with zero movement, the
//  release is always reported, and sliding off the control still keeps the
//  press until lift (the same semantics the SwiftUI gestures had).
//
//  One transparent capture view covers each hit target. SwiftUI keeps drawing
//  the controls and keeps every accessibility label/identifier; the capture
//  view is hidden from accessibility and forwards only local touch points.
//

import SwiftUI
import UIKit

/// The hit shape of one capture view. The controls keep the shapes they had as
/// SwiftUI contentShape values: buttons are rectangles, the analog sticks are
/// circles, and the app D-pad is the rounded cross drawn by DpadCrossShape.
enum TouchCaptureHitShape {
    case rectangle
    case circle
    case dpadCross
}

/// Transparent UIKit view that reports one active touch. A second finger on
/// the same target is ignored until the first lifts (multi-touch across
/// different targets is handled by their own capture views).
final class TouchCaptureUIView: UIView {
    var onBegan: ((CGPoint) -> Void)?
    var onMoved: ((CGPoint) -> Void)?
    var onEnded: (() -> Void)?
    var onCancelled: (() -> Void)?
    var hitShape: TouchCaptureHitShape = .rectangle

    private weak var activeTouch: UITouch?
    private var active = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = true
        isMultipleTouchEnabled = true
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard isUserInteractionEnabled, bounds.contains(point) else { return false }
        switch hitShape {
        case .rectangle:
            return true
        case .circle:
            let radius = min(bounds.width, bounds.height) / 2
            let dx = point.x - bounds.midX
            let dy = point.y - bounds.midY
            return dx * dx + dy * dy <= radius * radius
        case .dpadCross:
            return DpadCrossShape().path(in: bounds).contains(point)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !active, let touch = touches.first else { return }
        active = true
        activeTouch = touch
        onBegan?(touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch,
              touches.contains(where: { $0 === touch }) else { return }
        onMoved?(touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch,
              touches.contains(where: { $0 === touch }) else { return }
        finish(cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch,
              touches.contains(where: { $0 === touch }) else { return }
        finish(cancelled: true)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelActiveTouch() }
    }

    /// Releases an active press when the view is removed (pause, menu, sheet,
    /// rotation rebuild) so no button or stick can stay latched down.
    func cancelActiveTouch() {
        guard active else { return }
        finish(cancelled: true)
    }

    private func finish(cancelled: Bool) {
        guard active else { return }
        active = false
        activeTouch = nil
        if cancelled {
            onCancelled?()
        } else {
            onEnded?()
        }
    }
}

/// SwiftUI wrapper for one touch target. The overlay itself is not accessible;
/// the control underneath keeps its label and identifier for WDA/VoiceOver.
struct TouchCapture: UIViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    var shape: TouchCaptureHitShape = .rectangle
    var onBegan: (CGPoint) -> Void
    var onMoved: ((CGPoint) -> Void)? = nil
    var onEnded: () -> Void
    var onCancelled: (() -> Void)? = nil

    func makeUIView(context: Context) -> TouchCaptureUIView {
        let view = TouchCaptureUIView()
        apply(to: view)
        return view
    }

    func updateUIView(_ uiView: TouchCaptureUIView, context: Context) {
        apply(to: uiView)
    }

    static func dismantleUIView(_ uiView: TouchCaptureUIView, coordinator: ()) {
        uiView.cancelActiveTouch()
    }

    private func apply(to view: TouchCaptureUIView) {
        view.hitShape = shape
        view.onBegan = onBegan
        view.onMoved = onMoved
        view.onEnded = onEnded
        view.onCancelled = onCancelled
        // The GameView disables the game layers while the in-game menu, the
        // keyboard overlay, the privacy cover or the control editor is up; an
        // embedded UIKit view must not keep eating those touches.
        view.isUserInteractionEnabled = isEnabled
        if !isEnabled {
            DispatchQueue.main.async { view.cancelActiveTouch() }
        }
    }
}
