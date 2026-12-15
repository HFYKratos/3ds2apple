//
//  DuoDpadTests.swift
//  The Duo D-pad: its size and room in each posture, its extended touch
//  zone, and the angle-based 8-way direction mapping.
//

import CoreGraphics
import Foundation

private let dpadArmKeys: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]

private func dBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

private func dpadBox(_ plan: [String: DuoControlSpot]) -> CGRect? {
    var box: CGRect?
    for key in dpadArmKeys { if let s = plan[key] { box = box.map { $0.union(dBox(s)) } ?? dBox(s) } }
    return box
}

private func boxGap(_ p: CGRect, _ q: CGRect) -> CGFloat {
    let dx = max(q.minX - p.maxX, p.minX - q.maxX, 0)
    let dy = max(q.minY - p.maxY, p.minY - q.maxY, 0)
    if dx == 0 && dy == 0 { return -1 }
    return (dx * dx + dy * dy).squareRoot()
}

private func dClamshell() -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 669, height: 951),
                   safeArea: DuoInsets(top: 82, left: 0, bottom: 34, right: 0), status: .partiallyOpen,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 0, y: 455.5, width: 669, height: 40), isActive: true)],
                   occlusions: [CGRect(x: 525, y: 0, width: 144, height: 82)], isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private func dLandscape() -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 951, height: 669),
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 0), status: .fullyOpen,
                   divisions: [DuoDivisionRegion(frame: CGRect(x: 455.5, y: 0, width: 40, height: 669), isActive: false)],
                   occlusions: [CGRect(x: 884.7, y: 399.7, width: 37, height: 37),
                                CGRect(x: 869, y: 382, width: 82, height: 84),
                                CGRect(x: 867, y: 0, width: 84, height: 119.7)],
                   isInnerDisplay: true, controlsVisible: true, swapScreens: false)
}

private func dClosed() -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: CGSize(width: 466, height: 678),
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: 84), status: .closed, divisions: [],
                   occlusions: [CGRect(x: 399.7, y: 29.3, width: 37, height: 37),
                                CGRect(x: 382, y: 0, width: 84, height: 82)],
                   isInnerDisplay: false, controlsVisible: true, swapScreens: false)
}

private let postures: [(String, DuoLayoutInput, CGFloat)] = [
    ("clamshell", dClamshell(), 124), ("flat landscape", dLandscape(), 128), ("closed", dClosed(), 96),
]

func runDpadTests() {
    tests.test("D-pad: span >= 124 clamshell, >= 128 flat landscape, >= 96 closed; >= 16 pt from the Circle Pad") {
        for (label, input, least) in postures {
            guard let r = DuoLayoutEngine.layout(input) else { tests.fail("\(label): no layout"); continue }
            let plan = DuoControlPlan.spots(for: r)
            guard let box = dpadBox(plan), let pad = plan["circlePad"] else { tests.fail("\(label): no D-pad"); continue }
            tests.expect(abs(box.width - box.height) < 0.01, "\(label): D-pad not square \(box)")
            tests.expect(box.width >= least - 0.01, "\(label): D-pad span \(box.width) < \(least)")
            tests.expect(abs((plan["dpadUp"]?.diameter ?? 0) - box.width / 2) < 0.01, "\(label): arms not span / 2")
            let g = boxGap(box, dBox(pad))
            tests.expect(g >= 16 - 0.01, "\(label): D-pad \(g) pt from the Circle Pad")
            tests.expect(pad.diameter >= 90 - 0.01, "\(label): Circle Pad \(pad.diameter) < 90")
            // Clear of the screens and inside the safe bounds by 10 pt.
            for screen in [r.topRect, r.bottomRect] {
                tests.expect(boxGap(box, screen) >= 10 - 0.01, "\(label): D-pad \(boxGap(box, screen)) pt from a screen")
            }
            let safe = CGRect(x: input.safeArea.left, y: input.safeArea.top,
                              width: input.boundsSize.width - input.safeArea.left - input.safeArea.right,
                              height: input.boundsSize.height - input.safeArea.top - input.safeArea.bottom)
            tests.expect(safe.insetBy(dx: 10, dy: 10).contains(box.insetBy(dx: 0.01, dy: 0.01)),
                         "\(label): D-pad \(box) not 10 pt inside the safe area")
        }
    }

    tests.test("D-pad clamshell: centred in the left column (x 10...143), touch screen unchanged at 363x272") {
        guard let r = DuoLayoutEngine.layout(dClamshell()), let box = dpadBox(DuoControlPlan.spots(for: r)) else {
            tests.fail("no clamshell layout"); return
        }
        tests.expect(abs(box.midX - 76.5) < 0.01, "D-pad centre x \(box.midX)")
        tests.expect(box.minX >= 10 - 0.01 && box.maxX <= 143 + 0.01, "D-pad \(box) outside the column")
        tests.expect(abs(r.bottomRect.width - 363) < 0.5 && abs(r.bottomRect.height - 272.25) < 0.5,
                     "touch screen \(r.bottomRect)")
    }

    tests.test("D-pad closed: C-stick kept (>= 40 pt) and nothing overlaps") {
        guard let r = DuoLayoutEngine.layout(dClosed()) else { tests.fail("no closed layout"); return }
        let plan = DuoControlPlan.spots(for: r)
        tests.expect((plan["cStick"]?.diameter ?? 0) >= 40 - 0.01, "C-stick \(plan["cStick"]?.diameter ?? 0)")
        guard let box = dpadBox(plan) else { tests.fail("no D-pad"); return }
        for (key, spot) in plan where !dpadArmKeys.contains(key) {
            tests.expect(boxGap(box, dBox(spot)) >= 10 - 0.01, "closed: D-pad \(boxGap(box, dBox(spot))) pt from \(key)")
        }
    }

    tests.test("D-pad touch zone: the drawn square plus up to 12 pt, clear of every other target and the screens") {
        for (label, input, _) in postures {
            guard let r = DuoLayoutEngine.layout(input) else { tests.fail("\(label): no layout"); continue }
            let plan = DuoControlPlan.spots(for: r)
            guard let box = dpadBox(plan), let zone = DuoControlPlan.dpadTouchZone(for: r, spots: plan) else {
                tests.fail("\(label): no touch zone"); continue
            }
            let e = zone.reach
            for side in [e.top, e.left, e.bottom, e.right] {
                tests.expect(side >= 0 && side <= 12 + 0.01, "\(label): extension \(side)")
            }
            let rect = zone.rect
            tests.expect(rect.contains(box), "\(label): zone \(rect) does not hold the drawn D-pad \(box)")
            tests.expect(abs(rect.minX - (box.minX - e.left)) < 0.01 && abs(rect.maxY - (box.maxY + e.bottom)) < 0.01,
                         "\(label): zone rect and reach disagree")
            tests.expect(CGRect(origin: .zero, size: input.boundsSize).contains(rect), "\(label): zone leaves the window")
            for (key, spot) in plan where !dpadArmKeys.contains(key) {
                tests.expect(boxGap(rect, dBox(spot)) > 0, "\(label): zone reaches \(key)")
            }
            for screen in [r.topRect, r.bottomRect] { tests.expect(boxGap(rect, screen) > 0, "\(label): zone reaches a screen") }
            // It actually grows somewhere (the room is there in every posture).
            tests.expect(e.top + e.left + e.bottom + e.right >= 24, "\(label): zone barely extended \(e)")
        }
    }

    tests.test("D-pad mapping: dead zone 18 % of the radius, 8-way, cardinal sectors 60 deg, diagonal 30 deg") {
        let radius: CGFloat = 64
        func at(_ degrees: Double, _ distance: CGFloat = 50) -> DuoDpadDirection {
            let a = degrees * .pi / 180
            // Screen coordinates: y grows downwards, so 90 deg is down.
            return DuoDpadMapping.direction(dx: distance * CGFloat(cos(a)), dy: distance * CGFloat(sin(a)), radius: radius)
        }
        tests.expectEqual(DuoDpadMapping.direction(dx: 0, dy: 0, radius: radius), [])
        tests.expectEqual(at(0, radius * 0.17), [])
        tests.expectEqual(at(45, radius * 0.17), [])
        tests.expectEqual(at(0, radius * 0.19), .right)
        tests.expectEqual(at(0), .right)
        tests.expectEqual(at(29.5), .right)
        tests.expectEqual(at(-29.5), .right)
        tests.expectEqual(at(30.5), [.right, .down])
        tests.expectEqual(at(45), [.right, .down])
        tests.expectEqual(at(59.5), [.right, .down])
        tests.expectEqual(at(60.5), .down)
        tests.expectEqual(at(90), .down)
        tests.expectEqual(at(119.5), .down)
        tests.expectEqual(at(120.5), [.left, .down])
        tests.expectEqual(at(150.5), .left)
        tests.expectEqual(at(180), .left)
        tests.expectEqual(at(-150.5), .left)
        tests.expectEqual(at(-135), [.left, .up])
        tests.expectEqual(at(-90), .up)
        tests.expectEqual(at(-60.5), .up)
        tests.expectEqual(at(-59.5), [.right, .up])
        tests.expectEqual(at(-45), [.right, .up])
        // Never two opposite directions.
        for degrees in stride(from: -180.0, through: 180.0, by: 1.0) {
            let d = at(degrees)
            tests.expect(!(d.contains(.up) && d.contains(.down)) && !(d.contains(.left) && d.contains(.right)),
                         "opposites at \(degrees)")
            tests.expect(!d.isEmpty, "nothing at \(degrees)")
        }
    }

    tests.test("D-pad mapping: a slide past the edge keeps tracking by angle") {
        let radius: CGFloat = 64
        // Far outside the pad (a finger that started on it and slid away).
        tests.expectEqual(DuoDpadMapping.direction(dx: 300, dy: 10, radius: radius), .right)
        tests.expectEqual(DuoDpadMapping.direction(dx: -200, dy: -200, radius: radius), [.left, .up])
        tests.expectEqual(DuoDpadMapping.direction(dx: 5, dy: 400, radius: radius), .down)
        // A slide from right through down-right to down changes direction live.
        let path: [(CGFloat, CGFloat)] = [(60, 0), (60, 40), (40, 60), (0, 60)]
        let seen = path.map { DuoDpadMapping.direction(dx: $0.0, dy: $0.1, radius: radius) }
        tests.expectEqual(seen, [.right, [.right, .down], [.right, .down], .down])
    }
}
