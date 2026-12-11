//
//  DuoClamshellTests.swift
//  The clamshell (inner display, portrait 669x951) with the controls shown,
//  laid out like a hand-held 3DS skin: the shoulder row between the fold
//  band and the touch screen, a smaller touch screen centred below it, the
//  Circle Pad above the D-pad on its left, ABXY above Start/Select (stacked)
//  and Settings on its right, the utility buttons centred under it.
//  Device values: safe t82 b34, band (0,455.5 669x40), occlusion
//  (525,0 144x82).
//

import CoreGraphics
import Foundation

private let cBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
private let cOcclusion = CGRect(x: 525, y: 0, width: 144, height: 82)

private func cInput(_ status: DuoHingeStatus, controls: Bool = true) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 669, height: 951),
                   safeArea: DuoInsets(top: 82, left: 0, bottom: 34, right: 0), status: status,
                   divisions: [DuoDivisionRegion(frame: cBand, isActive: status == .partiallyOpen)],
                   occlusions: [cOcclusion], isInnerDisplay: true,
                   controlsVisible: controls, swapScreens: false)
}

private func cBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

private func cApart(_ a: CGRect, _ b: CGRect, _ gap: CGFloat) -> Bool {
    let grown = a.insetBy(dx: -(gap - 0.01), dy: -(gap - 0.01))
    let hit = grown.intersection(b)
    return hit.isNull || hit.width < 0.001 || hit.height < 0.001
}

func runClamshellTests() {
    tests.test("clamshell: top screen unchanged, smaller touch screen centred under the shoulder row") {
        for status in [DuoHingeStatus.partiallyOpen, .fullyOpen] {
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(cInput(status))) else { continue }
            tests.expectEqual(r.arrangement, .clamshell)
            tests.expect(abs(r.topRect.width - 622.5) < 0.1 && abs(r.topRect.minY - 82) < 0.01, "top \(r.topRect)")
            let b = r.bottomRect
            tests.expect(b.width >= 340 - 0.01 && b.width <= 370 + 0.01, "touch width \(b.width)")
            tests.expect(abs(b.width / b.height - 4.0 / 3.0) < 0.001, "touch not 4:3")
            tests.expect(abs(b.midX - 334.5) < 0.01, "touch not centred \(b)")
            let plan = DuoControlPlan.spots(for: r)
            for key in ["buttonL", "buttonZL", "buttonZR", "buttonR"] {
                guard let box = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
                tests.expect(box.minY >= cBand.maxY + 10 - 0.01 && box.maxY <= b.minY - 10 + 0.01,
                             "\(status): \(key) \(box) not between the band and the touch screen \(b)")
            }
            if let l = plan["buttonL"].map(cBox), let zl = plan["buttonZL"].map(cBox),
               let zr = plan["buttonZR"].map(cBox), let rr = plan["buttonR"].map(cBox) {
                tests.expect(l.minX <= 10 + 0.01 && rr.maxX >= 659 - 0.01, "L/R not at the edges \(l) \(rr)")
                tests.expect(zl.minX > l.maxX && zr.maxX < rr.minX, "ZL/ZR not inside L/R")
            }
        }
    }

    tests.test("clamshell: Circle Pad above the D-pad left of the touch screen; ABXY above Start/Select, Settings beside them, right of it") {
        guard let r = DuoLayoutEngine.layout(cInput(.partiallyOpen)) else { tests.fail("no layout"); return }
        let b = r.bottomRect
        let plan = DuoControlPlan.spots(for: r)
        guard let pad = plan["circlePad"], let up = plan["dpadUp"], let down = plan["dpadDown"],
              let x = plan["buttonX"], let bb = plan["buttonB"], let start = plan["buttonStart"],
              let select = plan["buttonSelect"], let settings = plan["settings"] else { tests.fail("missing"); return }
        tests.expect(pad.diameter >= 100 - 0.01, "circle pad \(pad.diameter)")
        tests.expect(cBox(pad).maxX <= b.minX - 10 + 0.01 && cBox(up).union(cBox(down)).maxX <= b.minX - 10 + 0.01,
                     "left cluster not beside the touch screen")
        tests.expect(cBox(pad).maxY <= cBox(up).minY - 10 + 0.01, "D-pad not below the Circle Pad")
        for key in ["buttonA", "buttonB", "buttonX", "buttonY"] {
            guard let s = plan[key] else { continue }
            tests.expect(s.diameter >= 48 - 0.01, "\(key) \(s.diameter) < 48")
            tests.expect(cBox(s).minX >= b.maxX + 10 - 0.01, "\(key) not right of the touch screen")
        }
        tests.expect(x.center.y < bb.center.y, "diamond upside down")
        tests.expect(cBox(start).minY >= cBox(bb).maxY + 10 - 0.01, "Start not below B")
        tests.expect(cBox(select).minY >= cBox(start).maxY + 10 - 0.01, "Select not below Start")
        tests.expect(settings.center.x > select.center.x, "Settings not right of Start/Select")
        tests.expect(cBox(start).minX >= b.maxX + 10 - 0.01 && cBox(select).minX >= b.maxX + 10 - 0.01,
                     "Start/Select not right of the touch screen")
        for key in ["quickLoad", "fastForward", "swapScreens", "quickSave"] {
            guard let s = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
            tests.expect(s.minY >= b.maxY + 10 - 0.01 && s.minX >= b.minX - 0.01 && s.maxX <= b.maxX + 0.01,
                         "\(key) \(s) not centred under the touch screen \(b)")
        }
    }

    tests.test("clamshell: every control 10 pt from the screens, the band, the safe edges, the camera and each other") {
        for status in [DuoHingeStatus.partiallyOpen, .fullyOpen] {
            guard let r = DuoLayoutEngine.layout(cInput(status)) else { tests.fail("no layout"); continue }
            let plan = DuoControlPlan.spots(for: r)
            let inner = CGRect(x: 0, y: 82, width: 669, height: 951 - 82 - 34).insetBy(dx: 9.99, dy: 9.99)
            let faces: Set<String> = ["buttonA", "buttonB", "buttonX", "buttonY"]
            let dpad: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]
            for (key, spot) in plan {
                let box = cBox(spot)
                tests.expect(inner.contains(box), "\(key) \(box) outside the safe area less 10 pt")
                tests.expect(cApart(box, r.topRect, 10) && cApart(box, r.bottomRect, 10) && cApart(box, cBand, 10),
                             "\(key) \(box) near a screen or the band")
                tests.expect(cApart(box, cOcclusion, 10), "\(key) on the camera")
            }
            let keys = plan.keys.sorted()
            for (i, a) in keys.enumerated() {
                for k in keys[(i + 1)...] {
                    if dpad.contains(a) && dpad.contains(k) { continue }
                    if faces.contains(a) && faces.contains(k) { continue }
                    tests.expect(cApart(cBox(plan[a]!), cBox(plan[k]!), 10), "\(status): \(a)/\(k) closer than 10 pt")
                }
            }
        }
    }

    tests.test("closed (real outer-display values): the same skin, shoulder row between the screens, columns beside the touch screen, utility row under it") {
        let input = DuoLayoutInput(boundsSize: CGSize(width: 466, height: 678),
                                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 84), status: .closed,
                                   divisions: [], occlusions: [CGRect(x: 399.7, y: 29.3, width: 37, height: 37),
                                                               CGRect(x: 382, y: 0, width: 84, height: 82)],
                                   isInnerDisplay: false, controlsVisible: true, swapScreens: false)
        guard let r = DuoLayoutEngine.layout(input) else { tests.fail("no closed layout"); return }
        let b = r.bottomRect
        tests.expect(abs(r.topRect.width - 466) < 0.01 && abs(r.topRect.minY - 82) < 0.01, "top \(r.topRect)")
        tests.expect(abs(b.midX - 233) < 0.01 && b.width >= 200, "touch \(b)")
        let plan = DuoControlPlan.spots(for: r)
        for key in ["buttonL", "buttonZL", "buttonZR", "buttonR"] {
            guard let box = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
            tests.expect(box.minY >= r.topRect.maxY + 10 - 0.01 && box.maxY <= b.minY - 10 + 0.01, "\(key) \(box) not between the screens")
        }
        for key in ["circlePad", "dpadUp", "dpadDown"] {
            guard let box = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
            tests.expect(box.maxX <= b.minX - 10 + 0.01, "\(key) \(box) not left of the touch screen")
        }
        // The C-stick moves to the right column, beside Start/Select, so the
        // D-pad keeps its full size.
        if let box = plan["cStick"].map(cBox) {
            tests.expect(box.minX >= b.maxX + 10 - 0.01, "cStick \(box) not right of the touch screen")
        } else { tests.fail("no cStick") }
        for key in ["buttonA", "buttonB", "buttonX", "buttonY", "buttonStart", "buttonSelect", "settings"] {
            guard let box = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
            tests.expect(box.minX >= b.maxX + 10 - 0.01, "\(key) \(box) not right of the touch screen")
        }
        for key in ["quickLoad", "fastForward", "swapScreens", "quickSave"] {
            guard let box = plan[key].map(cBox) else { tests.fail("no \(key)"); continue }
            tests.expect(box.minY >= b.maxY + 10 - 0.01 && box.maxY <= 634 + 0.01, "\(key) \(box) not under the touch screen")
        }
        let keys = plan.keys.sorted()
        let dpad: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]
        let faces: Set<String> = ["buttonA", "buttonB", "buttonX", "buttonY"]
        for (i, a) in keys.enumerated() {
            for k in keys[(i + 1)...] where !(dpad.contains(a) && dpad.contains(k)) && !(faces.contains(a) && faces.contains(k)) {
                tests.expect(cApart(cBox(plan[a]!), cBox(plan[k]!), 10), "\(a)/\(k) closer than 10 pt")
            }
        }
    }

    tests.test("clamshell with the controls hidden keeps the full-width touch screen") {
        guard let r = DuoLayoutEngine.layout(cInput(.partiallyOpen, controls: false)) else { tests.fail("no layout"); return }
        tests.expect(r.bottomRect.width > 500, "touch \(r.bottomRect)")
    }
}
