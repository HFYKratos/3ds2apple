//
//  DuoSpacingTests.swift
//  Book centring/spacing and clamshell control clearances, with the iPhone
//  Duo simulator values (see DuoRealSimTests.swift for where they come from).
//  - clamshell: window 669x951, safe t82 b34, band (0,455.5 669x40),
//    occlusion (525,0 144x82).
//  - book: window 951x669, safe b34 r84 (r0 once the status bar is hidden),
//    band (455.5,0 40x669) active, occlusion (867,0 84x124).
//

import CoreGraphics
import Foundation

private let pClamSize = CGSize(width: 669, height: 951)
private let pBookSize = CGSize(width: 951, height: 669)
private let pClamBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
private let pClamOccl = CGRect(x: 525, y: 0, width: 144, height: 82)
private let pBookBand = CGRect(x: 455.5, y: 0, width: 40, height: 669)
private let pBookOccl = CGRect(x: 867, y: 0, width: 84, height: 124)

private func pNear(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.5) -> Bool { abs(a - b) <= tolerance }

private func pBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

/// True when `a` stays at least `gap` away from `b` on some axis (the frames,
/// grown by `gap`, do not overlap).
private func pClear(_ a: CGRect, _ b: CGRect, by gap: CGFloat) -> Bool {
    let grown = a.insetBy(dx: -(gap - 0.01), dy: -(gap - 0.01))
    let hit = grown.intersection(b)
    return hit.isNull || hit.width < 0.001 || hit.height < 0.001
}

private func pClamshell(status: DuoHingeStatus = .partiallyOpen, safeTop: CGFloat = 82) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: pClamSize,
                   safeArea: DuoInsets(top: safeTop, left: 0, bottom: 34, right: 0),
                   status: status,
                   divisions: [DuoDivisionRegion(frame: pClamBand, isActive: status == .partiallyOpen)],
                   occlusions: [pClamOccl], isInnerDisplay: true,
                   controlsVisible: true, swapScreens: false)
}

private func pBook(safeRight: CGFloat = 84, controls: Bool = true) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: pBookSize,
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: safeRight),
                   status: .partiallyOpen,
                   divisions: [DuoDivisionRegion(frame: pBookBand, isActive: true)],
                   occlusions: [pBookOccl], isInnerDisplay: true,
                   controlsVisible: controls, swapScreens: false)
}

func runSpacingTests() {
    // MARK: Clamshell clearances

    tests.test("clamshell: every control >= 10 pt from the touch screen, band and safe edges; 44 pt targets") {
        for (status, safeTop) in [(DuoHingeStatus.partiallyOpen, CGFloat(82)), (.partiallyOpen, 0), (.fullyOpen, 82)] {
            let label = "\(status) safe top \(safeTop)"
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(pClamshell(status: status, safeTop: safeTop))) else { return }
            tests.expectEqual(r.arrangement, .clamshell)
            let safe = CGRect(x: 0, y: safeTop, width: 669, height: 951 - safeTop - 34)
            let inner = safe.insetBy(dx: 10 - 0.01, dy: 10 - 0.01)
            let plan = DuoControlPlan.spots(for: r)
            tests.expect(plan.count > 10, "\(label): plan has \(plan.count) spots")
            for (key, spot) in plan {
                let box = pBox(spot)
                tests.expect(pClear(box, r.bottomRect, by: 10), "\(label): \(key) \(box) < 10 pt from the touch screen \(r.bottomRect)")
                tests.expect(pClear(box, r.topRect, by: 10), "\(label): \(key) \(box) < 10 pt from the top screen")
                tests.expect(pClear(box, pClamBand, by: 10), "\(label): \(key) \(box) < 10 pt from the band")
                tests.expect(inner.contains(box), "\(label): \(key) \(box) < 10 pt from the window/safe edge \(safe)")
            }
            for key in ["circlePad", "buttonA", "buttonB", "buttonX", "buttonY",
                        "dpadUp", "dpadDown", "dpadLeft", "dpadRight"] {
                guard let spot = plan[key] else { tests.fail("\(label): no \(key)"); continue }
                tests.expect(spot.diameter >= 44 - 0.01, "\(label): \(key) is \(spot.diameter) pt (< 44)")
            }
        }
    }

    tests.test("clamshell: the touch screen is 363 pt wide, centred, under the shoulder row") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(pClamshell())) else { return }
        tests.expect(pNear(r.bottomRect.width, 363, 0.05), "touch width \(r.bottomRect.width)")
        tests.expect(pNear(r.bottomRect.midX, 334.5, 0.01), "touch screen not centred: \(r.bottomRect)")
        tests.expect(pNear(r.bottomRect.minY, 549.5, 0.01), "touch screen not under the shoulder row: \(r.bottomRect)")
        // The top screen is unchanged (re-fitted under the camera).
        tests.expect(pNear(r.topRect.minY, 82) && pNear(r.topRect.width, 622.5), "top \(r.topRect)")
    }

    // MARK: Book centring and spacing

    tests.test("book: each screen centred in its pane, one height, top-aligned; 12 pt from the outer edges; right pane stops at the sensor") {
        for safeRight in [CGFloat(84), 0] {
            let label = "safe right \(safeRight)"
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(pBook(safeRight: safeRight))) else { return }
            tests.expectEqual(r.arrangement, .book)
            let leftPane = (minX: CGFloat(12), maxX: pBookBand.minX - 12)         // 12 ... 443.5
            let rightPane = (minX: pBookBand.maxX + 12, maxX: CGFloat(867))       // 507.5 ... 867
            tests.expect(pNear(r.topRect.midX, (leftPane.minX + leftPane.maxX) / 2, 0.01),
                         "\(label): top \(r.topRect) not centred in \(leftPane)")
            tests.expect(pNear(r.bottomRect.midX, (rightPane.minX + rightPane.maxX) / 2, 0.01),
                         "\(label): bottom \(r.bottomRect) not centred in \(rightPane)")
            tests.expect(r.topRect.minX >= leftPane.minX - 0.01 && r.topRect.maxX <= leftPane.maxX + 0.01, "\(label): top pane")
            tests.expect(r.bottomRect.minX >= rightPane.minX - 0.01 && r.bottomRect.maxX <= rightPane.maxX + 0.01,
                         "\(label): bottom \(r.bottomRect) leaves the right pane")
            tests.expect(pNear(r.topRect.height, r.bottomRect.height, 0.01) && pNear(r.topRect.minY, r.bottomRect.minY, 0.01),
                         "\(label): not one height/top \(r.topRect) \(r.bottomRect)")
            // Left-pane limited: 431.5 pt wide, 258.9 pt high.
            tests.expect(pNear(r.topRect.height, 258.9, 0.1) && pNear(r.topRect.width, 431.5, 0.1),
                         "\(label): top \(r.topRect)")
            // Both screens at least 12 pt from the window's left and right edges.
            tests.expect(r.topRect.minX >= 12 - 0.01 && r.bottomRect.minX >= 12 - 0.01,
                         "\(label): a screen within 12 pt of the left edge \(r.topRect) \(r.bottomRect)")
            tests.expect(r.topRect.maxX <= 951 - 12 + 0.01 && r.bottomRect.maxX <= 951 - 12 + 0.01,
                         "\(label): a screen within 12 pt of the right edge \(r.topRect) \(r.bottomRect)")
        }
    }

    tests.test("book: screens + control rows vertically centred, >= 12 pt from screen to the first control row") {
        for safeRight in [CGFloat(84), 0] {
            let label = "safe right \(safeRight)"
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(pBook(safeRight: safeRight))) else { return }
            let z = r.controlZones
            let plan = DuoControlPlan.spots(for: r)
            let boxes = plan.mapValues(pBox)
            let screensBottom = max(r.topRect.maxY, r.bottomRect.maxY)
            // First control row 12 pt below the screens, and every control below that line.
            tests.expect(z.shoulderLeft.minY - screensBottom >= 12 - 0.01 && pNear(z.shoulderLeft.minY, z.shoulderRight.minY, 0.01),
                         "\(label): shoulder rows \(z.shoulderLeft) \(z.shoulderRight) vs screens \(screensBottom)")
            for (key, box) in boxes {
                tests.expect(box.minY >= screensBottom + 12 - 0.01, "\(label): \(key) \(box) within 12 pt of the screens")
                tests.expect(pClear(box, pBookOccl, by: 0.01), "\(label): \(key) on the sensor")
                tests.expect(!DuoLayoutEngine.crosses(box, band: pBookBand), "\(label): \(key) crosses the band")
            }
            // The block (screens top .. lowest control row) is centred in the usable height 0 ... 635.
            let blockTop = r.topRect.minY
            let blockBottom = max(z.centreStrip.maxY, z.left.maxY, z.right.maxY)
            tests.expect(pNear(blockTop - 0, 635 - blockBottom, 0.5),
                         "\(label): block \(blockTop) ... \(blockBottom) not centred in 0 ... 635")
            tests.expect(blockTop > 20 && blockTop < 146.5, "\(label): screens at y \(blockTop)")
            let controlBottom = boxes.values.map(\.maxY).max() ?? 0
            tests.expect(controlBottom <= blockBottom + 0.01, "\(label): a control \(controlBottom) below the block \(blockBottom)")
            // L above the left controls, R above the right controls, same y.
            guard let l = boxes["buttonL"], let rr = boxes["buttonR"] else { tests.fail("no L/R"); continue }
            tests.expect(pNear(l.midY, rr.midY, 0.01), "\(label): L/R y differ")
            let leftControls = ["circlePad", "dpadUp", "dpadLeft", "dpadRight", "dpadDown"].compactMap { boxes[$0] }
            let rightControls = ["buttonA", "buttonB", "buttonX", "buttonY", "cStick"].compactMap { boxes[$0] }
            tests.expect(leftControls.count == 5 && rightControls.count == 5, "\(label): missing controls")
            tests.expect(leftControls.allSatisfy { $0.minY >= l.maxY && $0.maxX <= pBookBand.minX }, "\(label): L not above the left controls")
            tests.expect(rightControls.allSatisfy { $0.minY >= rr.maxY && $0.minX >= pBookBand.maxX }, "\(label): R not above the right controls")
            tests.expect(l.maxX <= pBookBand.minX && rr.minX >= pBookBand.maxX, "\(label): L/R panes")
            for key in ["buttonA", "buttonB", "buttonX", "buttonY", "circlePad", "dpadUp"] {
                tests.expect((plan[key]?.diameter ?? 0) >= 44 - 0.01, "\(label): \(key) < 44 pt")
            }
            for key in ["buttonSelect", "buttonStart", "settings"] {
                guard let b = boxes[key] else { tests.fail("no \(key)"); continue }
                tests.expect(b.minX >= pBookBand.maxX + 12 - 0.01 && b.maxX <= 867, "\(label): \(key) \(b) not in the right pane")
                tests.expect(rightControls.allSatisfy { b.minY >= $0.maxY }, "\(label): \(key) not below the right controls")
            }
        }
    }

    tests.test("book, controls hidden: screens centred vertically and in their panes, 12 pt from the left edge") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(pBook(safeRight: 0, controls: false))) else { return }
        tests.expect(pNear(r.topRect.minY, 635 - r.topRect.maxY, 0.01), "top \(r.topRect) not centred in 0 ... 635")
        tests.expect(pNear(r.bottomRect.midX, (507.5 + 867) / 2, 0.01), "bottom \(r.bottomRect) not centred in the right pane")
        tests.expect(pNear(r.topRect.midX, (12 + 443.5) / 2, 0.01) && r.topRect.minX >= 12 - 0.01,
                     "top \(r.topRect) not centred in 12 ... 443.5")
        tests.expectEqual(Array(DuoControlPlan.spots(for: r).keys), ["settings"])
    }
}
