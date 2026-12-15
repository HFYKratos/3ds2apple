//
//  DuoErgonomicsTests.swift
//  Control placement for a hand-held iPhone Duo, with the values the device
//  reports (see DuoRealSimTests.swift):
//  - clamshell: window 669x951, safe t82 b34, band (0,455.5 669x40),
//    occlusion (525,0 144x82); touch screen 127.4,495.5 414.3x310.7.
//  - flat landscape column: window 951x669, safe b34, no active band,
//    occlusions (884.7,399.7 37x37), (869,382 82x84), (867,0 84x119.7).
//  - closed (outer display): window 466x678, occlusions (399.7,29.3 37x37),
//    (382,0 84x82).
//

import CoreGraphics
import Foundation

private func eBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

/// Frames grown by `gap` do not overlap.
private func eClear(_ a: CGRect, _ b: CGRect, by gap: CGFloat) -> Bool {
    let grown = a.insetBy(dx: -(gap - 0.01), dy: -(gap - 0.01))
    let hit = grown.intersection(b)
    return hit.isNull || hit.width < 0.001 || hit.height < 0.001
}

/// Circles for round controls (centre distance), boxes for the pills and
/// the D-pad arms.
private func eGap(_ a: DuoControlSpot, _ b: DuoControlSpot) -> CGFloat {
    if a.width == a.diameter, b.width == b.diameter {
        let dx = a.center.x - b.center.x, dy = a.center.y - b.center.y
        return (dx * dx + dy * dy).squareRoot() - (a.diameter + b.diameter) / 2
    }
    let ba = eBox(a), bb = eBox(b)
    let dx = max(bb.minX - ba.maxX, ba.minX - bb.maxX, 0)
    let dy = max(bb.minY - ba.maxY, ba.minY - bb.maxY, 0)
    if dx == 0 && dy == 0 { return -1 }
    return (dx * dx + dy * dy).squareRoot()
}

private let dpadKeys: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]

/// Every pair of controls apart by at least `gap` (the D-pad arms are one
/// control). Returns the failing pairs.
private func eOverlaps(_ plan: [String: DuoControlSpot], gap: CGFloat) -> [String] {
    let keys = plan.keys.sorted()
    var bad: [String] = []
    for (i, a) in keys.enumerated() {
        for b in keys[(i + 1)...] {
            if dpadKeys.contains(a) && dpadKeys.contains(b) { continue }
            let g = eGap(plan[a]!, plan[b]!)
            if g < gap - 0.01 { bad.append("\(a)/\(b) \(String(format: "%.1f", g))") }
        }
    }
    return bad
}

private func eClamshell(_ status: DuoHingeStatus) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 669, height: 951),
                   safeArea: DuoInsets(top: 82, left: 0, bottom: 34, right: 0),
                   status: status,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 0, y: 455.5, width: 669, height: 40),
                                                 isActive: status == .partiallyOpen)],
                   occlusions: [CGRect(x: 525, y: 0, width: 144, height: 82)], isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private let eFlatOcclusions = [CGRect(x: 884.7, y: 399.7, width: 37, height: 37),
                               CGRect(x: 869, y: 382, width: 82, height: 84),
                               CGRect(x: 867, y: 0, width: 84, height: 119.7)]

private func eFlatLandscape() -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 951, height: 669),
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 0),
                   status: .fullyOpen,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 455.5, y: 0, width: 40, height: 669), isActive: false)],
                   occlusions: eFlatOcclusions, isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private let eClosedOcclusions = [CGRect(x: 399.7, y: 29.3, width: 37, height: 37),
                                 CGRect(x: 382, y: 0, width: 84, height: 82)]

private func eClosed(status: DuoHingeStatus = .closed, size: CGSize = CGSize(width: 466, height: 678),
                     safe: DuoInsets = DuoInsets(top: 59, left: 0, bottom: 34, right: 0),
                     occlusions: [CGRect] = eClosedOcclusions, controls: Bool = true) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: size, safeArea: safe, status: status, divisions: [],
                   occlusions: occlusions, isInnerDisplay: false,
                   controlsVisible: controls, swapScreens: false)
}

private let faceKeys = ["buttonA", "buttonB", "buttonX", "buttonY"]

private func faceCentre(_ plan: [String: DuoControlSpot]) -> CGPoint {
    let xs = faceKeys.compactMap { plan[$0]?.center }
    return CGPoint(x: xs.map(\.x).reduce(0, +) / 4, y: xs.map(\.y).reduce(0, +) / 4)
}

private func dpadCentre(_ plan: [String: DuoControlSpot]) -> CGPoint {
    let up = plan["dpadUp"]!.center, down = plan["dpadDown"]!.center
    return CGPoint(x: up.x, y: (up.y + down.y) / 2)
}

func runErgonomicsTests() {
    // MARK: Clamshell: lower, bigger controls

    tests.test("clamshell: ABXY >= 48 pt, >= 6 pt apart; controls clear of each other by 10 pt") {
        for status in [DuoHingeStatus.partiallyOpen, .fullyOpen] {
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(eClamshell(status))) else { return }
            let plan = DuoControlPlan.spots(for: r)
            for key in faceKeys {
                tests.expect((plan[key]?.diameter ?? 0) >= 48 - 0.01, "\(status): \(key) \(plan[key]?.diameter ?? 0) pt (< 48)")
            }
            let face = plan.filter { faceKeys.contains($0.key) }
            tests.expect(eOverlaps(face, gap: 6).isEmpty, "\(status): face buttons closer than 6 pt: \(eOverlaps(face, gap: 6))")
            let groups = plan.filter { !faceKeys.contains($0.key) }
            // Separate groups keep the control clearance from each other and from ABXY.
            var bad = eOverlaps(groups, gap: 10)
            for (key, spot) in groups { for f in faceKeys where eGap(spot, plan[f]!) < 10 - 0.01 { bad.append("\(key)/\(f)") } }
            tests.expect(bad.isEmpty, "\(status): controls closer than 10 pt: \(bad)")
            // Screens unchanged.
            tests.expect(abs(r.bottomRect.width - 363) < 0.05 && abs(r.bottomRect.minY - 549.5) < 0.01, "touch \(r.bottomRect)")
            tests.expect(abs(r.topRect.width - 622.5) < 0.1, "top \(r.topRect)")
        }
    }

    // MARK: Flat landscape column: bottom-anchored clusters

    tests.test("flat landscape: skin arrangement beside the touch screen (shoulder row under the top screen, Circle Pad over D-pad, ABXY with Start/Select beside, C-stick under ABXY)") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(eFlatLandscape())) else { return }
        tests.expectEqual(r.arrangement, .column)
        let plan = DuoControlPlan.spots(for: r)
        guard let l = plan["buttonL"].map(eBox), let zl = plan["buttonZL"].map(eBox),
              let rr = plan["buttonR"].map(eBox), let zr = plan["buttonZR"].map(eBox),
              let p = plan["circlePad"].map(eBox), let up = plan["dpadUp"].map(eBox),
              let x = plan["buttonX"].map(eBox), let b = plan["buttonB"].map(eBox),
              let start = plan["buttonStart"].map(eBox), let select = plan["buttonSelect"].map(eBox),
              let stick = plan["cStick"].map(eBox) else { tests.fail("missing"); return }
        for row in [l, zl, rr, zr] {
            tests.expect(row.minY >= r.topRect.maxY + 10 - 0.01 && row.maxY <= p.minY - 10 + 0.01, "row \(row) not under the top screen")
        }
        tests.expect(l.minX <= 10.01 && zl.minX > l.maxX && zr.maxX < rr.minX && rr.maxX >= 857 - 0.01, "row order")
        // The D-pad sits below and inward of the Circle Pad, 16 pt clear of it.
        tests.expect(p.maxX <= r.bottomRect.minX - 10 + 0.01 && p.minY < up.minY
                     && (p.maxY <= up.minY - 16 + 0.01 || p.maxX <= up.minX - 16 + 0.01), "Circle Pad / D-pad")
        tests.expect(x.minX >= r.bottomRect.maxX + 10 - 0.01 && x.minY >= l.maxY + 10 - 0.01, "ABXY")
        tests.expect(start.maxY <= select.minY - 10 + 0.01 && start.maxX <= b.minX, "Start over Select, inside ABXY")
        tests.expect(stick.minY >= b.maxY + 10 - 0.01, "C-stick not under ABXY")
    }

    // MARK: Closed: the outer display

    tests.test("closed portrait outer display (466x678): a Duo layout with no control overlaps, inside the safe area, off the camera") {
        for safe in [DuoInsets(top: 59, left: 0, bottom: 34, right: 0), DuoInsets(top: 0, left: 0, bottom: 0, right: 0),
                     DuoInsets(top: 62, left: 0, bottom: 34, right: 0)] {
            let label = "safe \(safe)"
            guard let r = tests.expectNotNil(DuoLayoutEngine.closedLayout(eClosed(safe: safe)), label) else { continue }
            tests.expectEqual(r.posture, .closedPortrait)
            tests.expectEqual(r.arrangement, .closed)
            let safeRect = CGRect(x: safe.left, y: safe.top, width: 466 - safe.left - safe.right,
                                  height: 678 - safe.top - safe.bottom)
            // Screens: inside the safe area, off the camera, the top screen above the touch screen.
            for screen in [r.topRect, r.bottomRect] {
                tests.expect(safeRect.insetBy(dx: -0.01, dy: -0.01).contains(screen), "\(label): screen \(screen) outside \(safeRect)")
                for o in eClosedOcclusions { tests.expect(eClear(screen, o, by: 0.01), "\(label): screen \(screen) on the camera") }
            }
            tests.expect(r.topRect.maxY <= r.bottomRect.minY + 0.01, "\(label): screens \(r.topRect) \(r.bottomRect)")
            tests.expect(r.bottomRect.width >= 200, "\(label): touch screen \(r.bottomRect) too small")
            let plan = DuoControlPlan.spots(for: r)
            tests.expect(plan.count > 15, "\(label): plan has \(plan.count) spots")
            // Zero overlaps; the shoulder/Start/Select row >= 8 pt apart and clear of ABXY.
            tests.expect(eOverlaps(plan, gap: 6).isEmpty, "\(label): overlaps \(eOverlaps(plan, gap: 6))")
            let row = ["buttonL", "buttonR", "buttonSelect", "buttonStart", "settings"]
            let rowPlan = plan.filter { row.contains($0.key) }
            tests.expect(eOverlaps(rowPlan, gap: 8).isEmpty, "\(label): row gaps \(eOverlaps(rowPlan, gap: 8))")
            for key in row { for f in faceKeys {
                tests.expect(eGap(plan[key]!, plan[f]!) >= 8 - 0.01, "\(label): \(key) near \(f)")
            } }
            let inner = safeRect.insetBy(dx: 9.99, dy: 9.99)
            for (key, spot) in plan {
                let box = eBox(spot)
                tests.expect(inner.contains(box), "\(label): \(key) \(box) outside the safe area less 10 pt")
                for o in eClosedOcclusions { tests.expect(eClear(box, o, by: 10), "\(label): \(key) \(box) on the camera") }
            }
            // The outer display is small: ABXY >= 40 pt, Circle Pad >= 70 pt,
            // D-pad arms >= 38 pt, C-stick >= 40 pt.
            for key in faceKeys { tests.expect((plan[key]?.diameter ?? 0) >= 40 - 0.01, "\(label): \(key) < 40 pt") }
            tests.expect((plan["circlePad"]?.diameter ?? 0) >= 70 - 0.01, "\(label): circle pad < 70 pt")
            tests.expect((plan["dpadUp"]?.diameter ?? 0) >= 38 - 0.01, "\(label): D-pad arm < 38 pt")
            tests.expect((plan["cStick"]?.diameter ?? 0) >= 40 - 0.01, "\(label): C-stick < 40 pt")
            tests.expect(r.logLine(path: "presenter").contains("duo layout closed-portrait top="), "log \(r.logLine(path: "presenter"))")
        }
    }

    tests.test("closed: taller reports of the camera region (display animating) do not move the screens") {
        let tall = [CGRect(x: 399.7, y: 29.3, width: 37, height: 37), CGRect(x: 382, y: 0, width: 84, height: 82),
                    CGRect(x: 382, y: 0, width: 84, height: 264.3), CGRect(x: 382, y: 0, width: 84, height: 172.3),
                    CGRect(x: 382, y: 0, width: 84, height: 126.3)]
        guard let a = DuoLayoutEngine.closedLayout(eClosed()), let b = DuoLayoutEngine.closedLayout(eClosed(occlusions: tall)) else {
            tests.fail("no closed layout"); return
        }
        tests.expectEqual(a.topRect, b.topRect)
        tests.expectEqual(a.bottomRect, b.bottomRect)
    }

    tests.test("closed: controls hidden plans only Settings; the app uses the closed layout; landscape outer, unknown hinge and inner-sized windows get none") {
        if let r = DuoLayoutEngine.closedLayout(eClosed(controls: false)) {
            tests.expectEqual(Array(DuoControlPlan.spots(for: r).keys), ["settings"])
        } else { tests.fail("no closed layout with controls hidden") }
        // The app path uses the same closed layout.
        tests.expectEqual(DuoLayoutEngine.layout(eClosed()), DuoLayoutEngine.closedLayout(eClosed()))
        // Outer display in landscape: stock.
        tests.expectNil(DuoLayoutEngine.closedLayout(eClosed(size: CGSize(width: 678, height: 466),
                                                       safe: DuoInsets(top: 0, left: 59, bottom: 21, right: 59))))
        // Not a Duo (no hinge status): stock, same window size.
        tests.expectNil(DuoLayoutEngine.layout(eClosed(status: .unknown)))
        // Closed on an inner-sized window (mid-transition): stock.
        tests.expectNil(DuoLayoutEngine.closedLayout(eClosed(size: CGSize(width: 669, height: 951))))
    }
}
