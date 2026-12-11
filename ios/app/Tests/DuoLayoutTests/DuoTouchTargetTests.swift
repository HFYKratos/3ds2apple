//
//  DuoTouchTargetTests.swift
//  Touch targets of the Duo default controls, as the app draws and
//  hit-tests them: the face buttons and the sticks are circles, everything
//  else (pills, small buttons, the D-pad cross) is its box. No two targets
//  may overlap in any posture, and the face buttons keep a visible gap.
//
//  Values from the device and the simulator:
//  - clamshell: window 669x951, safe t82 b34, band (0,455.5 669x40),
//    occlusion (525,0 144x82).
//  - flat landscape: window 951x669, safe b34, inactive band (455.5,0 40x669),
//    occlusions (884.7,399.7 37x37), (869,382 82x84), (867,0 84x119.7).
//  - book: the same landscape window with the band active.
//  - closed (outer display): window 466x678, safe t0 l0 b34 r84 (the camera
//    column is reported as a right inset at full height), occlusions
//    (399.7,29.3 37x37) and (382,0 84x82).
//

import CoreGraphics
import Foundation

private let faceKeys: Set<String> = ["buttonA", "buttonB", "buttonX", "buttonY"]
private let dpadKeys: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]

private func tBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

/// One touch target: a circle (centre, radius) or a box.
private enum Target {
    case circle(CGPoint, CGFloat)
    case box(CGRect)
}

/// The targets of a plan; the four D-pad arms are one cross (their union box).
private func targets(_ plan: [String: DuoControlSpot]) -> [String: Target] {
    var out: [String: Target] = [:]
    var dpad: CGRect?
    for (key, spot) in plan {
        if dpadKeys.contains(key) {
            dpad = dpad.map { $0.union(tBox(spot)) } ?? tBox(spot)
        } else if DuoControlPlan.isCircularTouchTarget(key) {
            out[key] = .circle(spot.center, spot.diameter / 2)
        } else {
            out[key] = .box(tBox(spot))
        }
    }
    if let dpad { out["dpad"] = .box(dpad) }
    return out
}

/// Distance between two targets' edges (negative when they overlap).
private func gap(_ a: Target, _ b: Target) -> CGFloat {
    func boxGap(_ p: CGRect, _ q: CGRect) -> CGFloat {
        let dx = max(q.minX - p.maxX, p.minX - q.maxX, 0)
        let dy = max(q.minY - p.maxY, p.minY - q.maxY, 0)
        if dx == 0 && dy == 0 { return -1 }
        return (dx * dx + dy * dy).squareRoot()
    }
    func circleBox(_ c: CGPoint, _ r: CGFloat, _ q: CGRect) -> CGFloat {
        let dx = max(q.minX - c.x, c.x - q.maxX, 0)
        let dy = max(q.minY - c.y, c.y - q.maxY, 0)
        return (dx * dx + dy * dy).squareRoot() - r
    }
    switch (a, b) {
    case let (.circle(c1, r1), .circle(c2, r2)):
        let dx = c1.x - c2.x, dy = c1.y - c2.y
        return (dx * dx + dy * dy).squareRoot() - r1 - r2
    case let (.circle(c, r), .box(q)), let (.box(q), .circle(c, r)):
        return circleBox(c, r, q)
    case let (.box(p), .box(q)):
        return boxGap(p, q)
    }
}

/// Pairs of targets closer than `minimum` (and face pairs closer than the
/// face gap).
private func tooClose(_ plan: [String: DuoControlSpot], minimum: CGFloat) -> [String] {
    let t = targets(plan)
    let keys = t.keys.sorted()
    var bad: [String] = []
    for (i, a) in keys.enumerated() {
        for b in keys[(i + 1)...] {
            let need = faceKeys.contains(a) && faceKeys.contains(b) ? DuoControlPlan.faceGap : minimum
            let g = gap(t[a]!, t[b]!)
            if g < need - 0.01 { bad.append("\(a)/\(b) \(String(format: "%.1f", g))") }
        }
    }
    return bad
}

private let flatOcclusions = [CGRect(x: 884.7, y: 399.7, width: 37, height: 37),
                              CGRect(x: 869, y: 382, width: 82, height: 84),
                              CGRect(x: 867, y: 0, width: 84, height: 119.7)]
private let closedOcclusions = [CGRect(x: 399.7, y: 29.3, width: 37, height: 37),
                                CGRect(x: 382, y: 0, width: 84, height: 82)]
private let closedSafe = DuoInsets(top: 0, left: 0, bottom: 34, right: 84)

private func clamshell(_ status: DuoHingeStatus) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 669, height: 951),
                   safeArea: DuoInsets(top: 82, left: 0, bottom: 34, right: 0), status: status,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 0, y: 455.5, width: 669, height: 40),
                                                 isActive: status == .partiallyOpen)],
                   occlusions: [CGRect(x: 525, y: 0, width: 144, height: 82)], isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private func landscape(_ status: DuoHingeStatus) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 951, height: 669),
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 0), status: status,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 455.5, y: 0, width: 40, height: 669),
                                                 isActive: status == .partiallyOpen)],
                   occlusions: flatOcclusions, isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private func closed(safe: DuoInsets = closedSafe, occlusions: [CGRect] = closedOcclusions,
                    size: CGSize = CGSize(width: 466, height: 678),
                    status: DuoHingeStatus = .closed) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: size, safeArea: safe, status: status, divisions: [],
                   occlusions: occlusions, isInnerDisplay: false, controlsVisible: true, swapScreens: false)
}

private func clearOf(_ a: CGRect, _ b: CGRect) -> Bool {
    let hit = a.intersection(b)
    return hit.isNull || hit.width < 0.01 || hit.height < 0.01
}

func runTouchTargetTests() {
    tests.test("touch targets: no two overlap in any posture; face buttons are circles one face + 6 pt apart") {
        let cases: [(String, DuoLayoutInput)] = [
            ("clamshell half", clamshell(.partiallyOpen)), ("clamshell flat", clamshell(.fullyOpen)),
            ("flat landscape", landscape(.fullyOpen)), ("book", landscape(.partiallyOpen)),
            ("closed", closed()),
        ]
        for (label, input) in cases {
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(input), label) else { continue }
            let plan = DuoControlPlan.spots(for: r)
            for key in faceKeys {
                tests.expect(DuoControlPlan.isCircularTouchTarget(key), "\(key) is not a circle")
            }
            tests.expect(tooClose(plan, minimum: 0.5).isEmpty, "\(label): overlapping targets \(tooClose(plan, minimum: 0.5))")
            // Diagonal neighbours of the diamond: centre distance >= face + 6.
            if let a = plan["buttonA"], let x = plan["buttonX"], let b = plan["buttonB"], let y = plan["buttonY"] {
                for (p, q) in [(a, x), (x, y), (y, b), (b, a)] {
                    let d = ((p.center.x - q.center.x) * (p.center.x - q.center.x)
                             + (p.center.y - q.center.y) * (p.center.y - q.center.y)).squareRoot()
                    tests.expect(d >= p.diameter + 6 - 0.01, "\(label): face centres \(d) apart for \(p.diameter) pt")
                }
            } else { tests.fail("\(label): missing face buttons") }
        }
    }

    tests.test("face buttons: >= 48 pt in the clamshell, 54 pt in flat landscape, a square diamond in flat landscape") {
        for (label, input) in [("clamshell", clamshell(.partiallyOpen)), ("flat landscape", landscape(.fullyOpen))] {
            guard let r = DuoLayoutEngine.layout(input) else { tests.fail("\(label): no layout"); continue }
            let plan = DuoControlPlan.spots(for: r)
            let least: CGFloat = label == "clamshell" ? 48 : 54
            for key in faceKeys { tests.expect((plan[key]?.diameter ?? 0) >= least - 0.01, "\(label): \(key) < \(least)") }
            if label == "flat landscape", let a = plan["buttonA"], let x = plan["buttonX"], let y = plan["buttonY"] {
                let dx = a.center.x - (a.center.x + y.center.x) / 2
                let dy = (a.center.y) - x.center.y
                tests.expect(abs(dx - dy) < 0.01, "flat landscape diamond not square: dx \(dx) dy \(dy)")
            }
        }
    }

    tests.test("plan widths match the drawn widths: Select/Start capsules 1.55x, shoulder pills 1.65x") {
        for input in [clamshell(.partiallyOpen), landscape(.fullyOpen), landscape(.partiallyOpen), closed()] {
            guard let r = DuoLayoutEngine.layout(input) else { tests.fail("no layout \(input.boundsSize)"); continue }
            let plan = DuoControlPlan.spots(for: r)
            for key in ["buttonSelect", "buttonStart"] {
                guard let s = plan[key] else { tests.fail("\(r.posture): no \(key)"); continue }
                tests.expect(abs(s.width - s.diameter * 1.55) < 0.01, "\(r.posture): \(key) width \(s.width) for \(s.diameter)")
            }
            for key in ["buttonL", "buttonR"] {
                guard let s = plan[key] else { tests.fail("\(r.posture): no \(key)"); continue }
                tests.expect(abs(s.width - s.diameter * 1.65) < 0.01, "\(r.posture): \(key) width \(s.width)")
            }
        }
    }

    tests.test("small buttons: Select, Settings and Start at least 10 pt apart in every posture") {
        for input in [clamshell(.partiallyOpen), landscape(.fullyOpen), landscape(.partiallyOpen), closed()] {
            guard let r = DuoLayoutEngine.layout(input) else { tests.fail("no layout \(input.boundsSize)"); continue }
            let plan = DuoControlPlan.spots(for: r)
            let keys = ["quickLoad", "fastForward", "buttonSelect", "settings", "buttonStart", "swapScreens", "quickSave"]
            let row = plan.filter { keys.contains($0.key) }
            tests.expect(tooClose(row, minimum: 10).isEmpty, "\(r.posture): \(tooClose(row, minimum: 10))")
        }
    }

    tests.test("closed (real outer-display values, right inset 84): one layout, full-width top screen below the camera") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(closed())) else { return }
        tests.expectEqual(r.posture, .closedPortrait)
        tests.expectEqual(r.arrangement, .closed)
        tests.expectEqual(r, DuoLayoutEngine.closedLayout(closed()) ?? r)
        // The right inset is the camera column: the top screen spans the
        // width below the camera instead of a 382 pt column.
        tests.expect(abs(r.topRect.width - 466) < 0.01 && abs(r.topRect.minY - 82) < 0.01, "top \(r.topRect)")
        tests.expect(r.bottomRect.minY >= r.topRect.maxY - 0.01, "touch \(r.bottomRect) not under \(r.topRect)")
        tests.expect(r.bottomRect.maxY <= 678 - 34 + 0.01, "touch \(r.bottomRect) below the safe edge")
        for screen in [r.topRect, r.bottomRect] {
            for o in closedOcclusions { tests.expect(clearOf(screen, o), "screen \(screen) on the camera \(o)") }
        }
        let plan = DuoControlPlan.spots(for: r)
        let inner = CGRect(x: 0, y: 0, width: 466, height: 644).insetBy(dx: 9.99, dy: 9.99)
        for (key, spot) in plan {
            let box = tBox(spot)
            tests.expect(inner.contains(box), "\(key) \(box) outside the safe area less 10 pt")
            for o in closedOcclusions {
                tests.expect(clearOf(box.insetBy(dx: -10, dy: -10), o), "\(key) \(box) on the camera")
            }
        }
        tests.expect(tooClose(plan, minimum: 6).isEmpty, "overlaps \(tooClose(plan, minimum: 6))")
        let row = plan.filter { ["buttonL", "buttonR", "buttonSelect", "buttonStart", "settings"].contains($0.key) }
        tests.expect(tooClose(row, minimum: 8).isEmpty, "row gaps \(tooClose(row, minimum: 8))")
        if let rr = plan["buttonR"].map(tBox), let x = plan["buttonX"] {
            tests.expect(gap(.box(rr), .circle(x.center, x.diameter / 2)) >= 8, "R \(rr) near X \(x.center)")
        }
    }

    tests.test("closed: without a reported camera region the right inset still keeps the screens off the camera corner") {
        guard let a = DuoLayoutEngine.layout(closed()),
              let b = DuoLayoutEngine.layout(closed(occlusions: [])) else { tests.fail("no closed layout"); return }
        tests.expectEqual(a.topRect, b.topRect)
        tests.expectEqual(a.bottomRect, b.bottomRect)
        // Taller reports while the display animates do not move the screens.
        let tall = closedOcclusions + [CGRect(x: 382, y: 0, width: 84, height: 172.3),
                                       CGRect(x: 382, y: 0, width: 84, height: 126.3)]
        if let c = DuoLayoutEngine.layout(closed(occlusions: tall)) {
            tests.expectEqual(a.topRect, c.topRect)
            tests.expectEqual(a.bottomRect, c.bottomRect)
        } else { tests.fail("no layout with the taller reports") }
    }

    tests.test("closed: stock for the outer display in landscape, without a hinge, and on an inner-sized window") {
        tests.expectNil(DuoLayoutEngine.layout(closed(safe: DuoInsets(top: 0, left: 84, bottom: 21, right: 0),
                                                      occlusions: [CGRect(x: 0, y: 0, width: 84, height: 82)],
                                                      size: CGSize(width: 678, height: 466))))
        tests.expectNil(DuoLayoutEngine.layout(closed(status: .unknown)))
        tests.expectNil(DuoLayoutEngine.layout(closed(size: CGSize(width: 669, height: 951))))
    }
}
