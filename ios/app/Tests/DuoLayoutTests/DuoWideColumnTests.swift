//
//  DuoWideColumnTests.swift
//  Flat landscape (inner display, no active band): the top screen gets the
//  upper region at full priority, the touch screen sits centred below it and
//  the controls go beside the touch screen. Values from the device:
//  window 951x669, safe b34, inactive band (455.5,0 40x669), occlusions
//  (884.7,399.7 37x37), (869,382 82x84), (867,0 84x119.7).
//

import CoreGraphics
import Foundation

private let wOcclusions = [CGRect(x: 884.7, y: 399.7, width: 37, height: 37),
                           CGRect(x: 869, y: 382, width: 82, height: 84),
                           CGRect(x: 867, y: 0, width: 84, height: 119.7)]

private func wInput(status: DuoHingeStatus = .fullyOpen, occlusions: [CGRect] = wOcclusions,
                    controls: Bool = true, bandActive: Bool = false) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 951, height: 669),
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 0), status: status,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 455.5, y: 0, width: 40, height: 669), isActive: bandActive)],
                   occlusions: occlusions, isInnerDisplay: true,
                   controlsVisible: controls, swapScreens: false)
}

private func wBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

private func wApart(_ a: CGRect, _ b: CGRect, _ gap: CGFloat) -> Bool {
    let grown = a.insetBy(dx: -(gap - 0.01), dy: -(gap - 0.01))
    let hit = grown.intersection(b)
    return hit.isNull || hit.width < 0.001 || hit.height < 0.001
}

func runWideColumnTests() {
    tests.test("flat landscape: the top screen is the big one (>= 580 pt wide, area >= 1.5x the touch screen)") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(wInput())) else { return }
        tests.expectEqual(r.posture, .flatLandscape)
        tests.expect(r.topRect.width >= 580 - 0.01, "top \(r.topRect)")
        tests.expect(r.topRect.width > r.bottomRect.width, "top \(r.topRect) not wider than bottom \(r.bottomRect)")
        tests.expect(r.topRect.width * r.topRect.height >= 1.5 * r.bottomRect.width * r.bottomRect.height,
                     "top area \(r.topRect) < 1.5x bottom \(r.bottomRect)")
        tests.expect(abs(r.topRect.width / r.topRect.height - 5.0 / 3.0) < 0.001, "top not 5:3")
        tests.expect(abs(r.bottomRect.width / r.bottomRect.height - 4.0 / 3.0) < 0.001, "bottom not 4:3")
        tests.expect(abs(r.topRect.minY) < 0.01, "top not at the safe top: \(r.topRect)")
        tests.expect(r.bottomRect.minY >= r.topRect.maxY - 0.01, "bottom \(r.bottomRect) not below top")
        tests.expect(r.bottomRect.maxY <= 635 + 0.01, "bottom below the safe edge")
        tests.expect(r.bottomRect.width >= 340 - 0.01, "touch screen \(r.bottomRect) too small")
        // Centred in the width left of the camera (867).
        tests.expect(abs(r.topRect.midX - 433.5) < 0.5 && abs(r.bottomRect.midX - 433.5) < 0.5,
                     "not centred: \(r.topRect) \(r.bottomRect)")
        for o in wOcclusions {
            tests.expect(wApart(r.topRect, o, 0.01) && wApart(r.bottomRect, o, 0.01), "screen on \(o)")
        }
    }

    tests.test("flat landscape: controls full size beside the touch screen, 10 pt from screens, edges, sensors and each other") {
        guard let r = DuoLayoutEngine.layout(wInput()) else { tests.fail("no layout"); return }
        let plan = DuoControlPlan.spots(for: r)
        tests.expect(plan.count >= 20, "plan has \(plan.count)")
        for key in ["buttonA", "buttonB", "buttonX", "buttonY"] {
            tests.expect((plan[key]?.diameter ?? 0) >= 54 - 0.01, "\(key) < 54")
        }
        tests.expect((plan["circlePad"]?.diameter ?? 0) >= 90 - 0.01, "circle pad < 90")
        let inner = CGRect(x: 0, y: 0, width: 951, height: 635).insetBy(dx: 9.99, dy: 9.99)
        let dpadKeys: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]
        for (key, spot) in plan {
            let box = wBox(spot)
            tests.expect(inner.contains(box), "\(key) \(box) outside the safe area less 10 pt")
            tests.expect(wApart(box, r.topRect, 10) && wApart(box, r.bottomRect, 10), "\(key) \(box) near a screen")
            for o in wOcclusions { tests.expect(wApart(box, o, 10), "\(key) \(box) near the sensor \(o)") }
            // Beside the touch screen, below the top screen.
            tests.expect(box.minY >= r.topRect.maxY + 10 - 0.01, "\(key) \(box) not below the top screen")
        }
        let keys = plan.keys.sorted()
        for (i, a) in keys.enumerated() {
            for b in keys[(i + 1)...] where !(dpadKeys.contains(a) && dpadKeys.contains(b)) {
                let faces: Set<String> = ["buttonA", "buttonB", "buttonX", "buttonY"]
                if faces.contains(a) && faces.contains(b) { continue }
                tests.expect(wApart(wBox(plan[a]!), wBox(plan[b]!), 10), "\(a)/\(b) closer than 10 pt")
            }
        }
    }

    tests.test("flat landscape: the wide top applies only to the flat landscape column; book and clamshell unchanged") {
        // Book (active band): unchanged numbers.
        if let book = DuoLayoutEngine.layout(wInput(status: .partiallyOpen, bandActive: true)) {
            tests.expectEqual(book.arrangement, .book)
            tests.expect(abs(book.topRect.width - 431.5) < 0.1, "book top \(book.topRect)")
        } else { tests.fail("no book") }
        // Unknown hinge in landscape keeps the old column.
        if let unknown = DuoLayoutEngine.layout(wInput(status: .unknown)) {
            tests.expect(abs(unknown.topRect.width - unknown.bottomRect.width) < 0.01, "unknown column changed \(unknown.topRect)")
        } else { tests.fail("no unknown layout") }
    }
}
