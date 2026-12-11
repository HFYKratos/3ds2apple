//
//  DuoRealSimTests.swift
//  iPhone Duo layout tests with the real simulator values (occlusions, side
//  zones, book, settle checks) and the session guards. swiftc on macOS; no
//  simulator, no app.
//
//  Source of the numbers: the iPhone Duo simulator (iOS 27.2, iPhone19,4)
//  probed with UIHingeInteraction + reservedRegions:
//  - clamshell (device landscape-left, half open ~130 deg): window 669x951,
//    safe t82 b34, division (0,455.5 669x40) active, occlusion (525,0 144x82);
//    flat: same division inactive.
//  - book (device portrait, half open): window 951x669, safe b34 r84,
//    division (455.5,0 40x669) active, occlusion (867,0 84x124).
//  The game view hides the status bar, so the safe top/right it passes to
//  the engine can be 0: the occlusion alone must keep the screens clear.
//

import CoreGraphics
import Foundation

private let clamshellSize = CGSize(width: 669, height: 951)
private let bookSize = CGSize(width: 951, height: 669)
private let clamBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
private let clamOcclusion = CGRect(x: 525, y: 0, width: 144, height: 82)
private let bookDivision = CGRect(x: 455.5, y: 0, width: 40, height: 669)
private let bookOccl = CGRect(x: 867, y: 0, width: 84, height: 124)

private func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.5) -> Bool { abs(a - b) <= tolerance }

private func clamshellInput(status: DuoHingeStatus = .partiallyOpen, safeTop: CGFloat = 82,
                            controls: Bool = true) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: clamshellSize,
                   safeArea: DuoInsets(top: safeTop, left: 0, bottom: 34, right: 0),
                   status: status,
                   divisions: [DuoDivisionRegion(frame: clamBand, isActive: status == .partiallyOpen)],
                   occlusions: [clamOcclusion],
                   isInnerDisplay: true,
                   controlsVisible: controls,
                   swapScreens: false)
}

private func bookInput(status: DuoHingeStatus = .partiallyOpen, safeRight: CGFloat = 84,
                       controls: Bool = true, occlusions: [CGRect] = [bookOccl]) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: bookSize,
                   safeArea: DuoInsets(top: 0, left: 0, bottom: 34, right: safeRight),
                   status: status,
                   divisions: [DuoDivisionRegion(frame: bookDivision, isActive: status == .partiallyOpen)],
                   occlusions: occlusions,
                   isInnerDisplay: true,
                   controlsVisible: controls,
                   swapScreens: false)
}

private func clear(_ rect: CGRect, of occlusion: CGRect) -> Bool {
    let hit = rect.intersection(occlusion)
    return hit.isNull || hit.width < 0.01 || hit.height < 0.01
}

private func spotBox(_ spot: DuoControlSpot) -> CGRect {
    CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
           width: spot.width, height: spot.diameter)
}

func runRealSimulatorTests() {
    tests.test("inner-display occlusion fallback matches the simulator's reported rects") {
        tests.expect(DuoLayoutEngine.fallbackOcclusions(forInnerWindow: clamshellSize) == [clamOcclusion], "clamshell")
        tests.expect(DuoLayoutEngine.fallbackOcclusions(forInnerWindow: bookSize) == [bookOccl], "book")
        tests.expect(DuoLayoutEngine.fallbackOcclusions(forInnerWindow: CGSize(width: 393, height: 852)).isEmpty,
                     "ordinary iPhone gets no fallback")
        tests.expect(DuoLayoutEngine.fallbackOcclusions(forInnerWindow: CGSize(width: 466, height: 678)).isEmpty,
                     "outer display gets no fallback")
        // Live rotation (status bar hidden, nothing reported): the book layout with
        // the fallback keeps both screens off the camera.
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(bookInput(safeRight: 0,
            occlusions: DuoLayoutEngine.fallbackOcclusions(forInnerWindow: bookSize)))) else { return }
        tests.expect(clear(r.topRect, of: bookOccl) && clear(r.bottomRect, of: bookOccl),
                     "book screens \(r.topRect) \(r.bottomRect) under the camera")
    }

    tests.test("real sim clamshell half: top re-fitted under the camera occlusion") {
        for safeTop in [CGFloat(82), 0] {
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(clamshellInput(safeTop: safeTop))) else { return }
            tests.expectEqual(r.arrangement, .clamshell)
            tests.expect(clear(r.topRect, of: clamOcclusion), "safe top \(safeTop): top \(r.topRect) under the camera")
            // 622.5x373.5 at y 82: the upper pane below the camera, 5:3.
            tests.expect(near(r.topRect.minY, 82) && near(r.topRect.width, 622.5) && near(r.topRect.height, 373.5),
                         "safe top \(safeTop): top \(r.topRect)")
            tests.expect(r.topRect.maxY <= clamBand.minY + 0.01, "top crosses the band")
        }
    }

    tests.test("real sim clamshell half: touch screen 363 pt wide under the shoulder row, 153 pt control columns") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(clamshellInput())) else { return }
        tests.expect(near(r.bottomRect.width, 363, 0.05) && near(r.bottomRect.height, 272.25, 0.05),
                     "bottom \(r.bottomRect) is not 363x272.25")
        tests.expect(near(r.bottomRect.minX, 153, 0.05) && near(r.bottomRect.minY, 549.5), "bottom origin \(r.bottomRect)")
        tests.expect(near(r.controlZones.left.width, 153, 0.05) && near(r.controlZones.right.width, 153, 0.05),
                     "side zones \(r.controlZones.left.width)/\(r.controlZones.right.width)")
        // The utility row in the strip below the touch screen.
        let strip = r.controlZones.centreStrip
        let plan = DuoControlPlan.spots(for: r)
        for key in ["quickLoad", "fastForward", "swapScreens", "quickSave"] {
            guard let spot = plan[key] else { tests.fail("no \(key)"); continue }
            tests.expect(strip.contains(spot.center), "\(key) \(spot.center) not in the strip \(strip)")
        }
        for key in ["circlePad", "buttonA", "buttonB", "buttonX", "buttonY",
                    "dpadUp", "dpadDown", "dpadLeft", "dpadRight"] {
            guard let spot = plan[key] else { tests.fail("no \(key)"); continue }
            tests.expect(spot.diameter >= 44 - 0.01, "\(key) is \(spot.diameter) pt (< 44)")
        }
        let faces = ["buttonA", "buttonB", "buttonX", "buttonY"].compactMap { plan[$0] }.map(spotBox)
        for box in faces { tests.expect(box.minX >= r.bottomRect.maxX + 10 - 0.01, "face \(box) not right of the touch screen") }
    }

    tests.test("real sim clamshell flat (inactive band) = half; controls hidden fills the lower pane") {
        let half = DuoLayoutEngine.layout(clamshellInput())
        let flat = DuoLayoutEngine.layout(clamshellInput(status: .fullyOpen))
        tests.expectEqual(flat?.posture, .flatPortrait)
        tests.expectEqual(flat?.topRect, half?.topRect)
        tests.expectEqual(flat?.bottomRect, half?.bottomRect)
        guard let hidden = tests.expectNotNil(DuoLayoutEngine.layout(clamshellInput(safeTop: 0, controls: false))) else { return }
        tests.expect(near(hidden.bottomRect.width, 562) && near(hidden.bottomRect.height, 421.5)
                        && near(hidden.bottomRect.minX, 53.5), "hidden bottom \(hidden.bottomRect)")
        tests.expect(clear(hidden.topRect, of: clamOcclusion), "hidden: top under the camera")
    }

    tests.test("real sim book half: panes, 12 pt band inset, one row, occlusion clear") {
        for safeRight in [CGFloat(84), 0] {
            guard let r = tests.expectNotNil(DuoLayoutEngine.layout(bookInput(safeRight: safeRight))) else { return }
            let label = "safe right \(safeRight)"
            tests.expectEqual(r.arrangement, .book)
            tests.expectEqual(r.posture, .halfOpenLandscape)
            tests.expectEqual(r.band, bookDivision)
            tests.expect(r.topRect.maxX <= bookDivision.minX - 12 + 0.01, "\(label): top \(r.topRect) within 12 pt of the band")
            tests.expect(r.bottomRect.minX >= bookDivision.maxX + 12 - 0.01, "\(label): bottom \(r.bottomRect) within 12 pt of the band")
            tests.expect(clear(r.topRect, of: bookOccl) && clear(r.bottomRect, of: bookOccl),
                         "\(label): a screen overlaps the sensor \(bookOccl)")
            // Balanced: same height, same row.
            tests.expect(near(r.topRect.height, r.bottomRect.height, 0.01) && near(r.topRect.minY, r.bottomRect.minY, 0.01),
                         "\(label): screens not on one row \(r.topRect) \(r.bottomRect)")
            tests.expect(r.topRect.width >= 400, "\(label): top only \(r.topRect.width) wide")
            // Controls below each screen in its pane; L and R on the same y.
            let z = r.controlZones
            tests.expect(z.shoulderLeft.minY >= r.topRect.maxY - 0.01 && z.shoulderRight.minY >= r.bottomRect.maxY - 0.01,
                         "\(label): shoulders not below the screens")
            tests.expect(z.left.maxX <= bookDivision.minX && z.right.minX >= bookDivision.maxX,
                         "\(label): zones cross the band")
            let plan = DuoControlPlan.spots(for: r)
            guard let l = plan["buttonL"], let rr = plan["buttonR"] else { tests.fail("no L/R"); continue }
            tests.expect(near(l.center.y, rr.center.y, 0.01), "\(label): L y \(l.center.y) != R y \(rr.center.y)")
            tests.expect(l.center.x < bookDivision.minX && rr.center.x > bookDivision.maxX, "\(label): L/R panes")
            // Start/Select/Settings in the right pane's bottom strip.
            for key in ["buttonSelect", "buttonStart", "settings"] {
                guard let spot = plan[key] else { tests.fail("no \(key)"); continue }
                tests.expect(z.centreStrip.contains(spot.center) && spot.center.x > bookDivision.maxX,
                             "\(label): \(key) \(spot.center) not in the right strip \(z.centreStrip)")
            }
            for (key, spot) in plan {
                let box = spotBox(spot)
                tests.expect(clear(box, of: r.topRect) && clear(box, of: r.bottomRect),
                             "\(label): control \(key) \(box) on a screen")
                tests.expect(!DuoLayoutEngine.crosses(box, band: bookDivision), "\(label): \(key) crosses the band")
                tests.expect(box.maxY <= 669 - 34 + 0.5 && box.minX >= -0.5 && box.maxX <= 951.5,
                             "\(label): \(key) \(box) leaves the safe area")
            }
        }
    }

    tests.test("real sim book half, controls hidden: bigger row, Settings only") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(bookInput(controls: false))) else { return }
        tests.expectEqual(r.arrangement, .book)
        let plan = DuoControlPlan.spots(for: r)
        tests.expectEqual(Array(plan.keys), ["settings"])
        tests.expect(clear(r.bottomRect, of: bookOccl), "bottom overlaps the sensor")
    }

    tests.test("real sim book flat (inactive band) keeps the centre column") {
        guard let r = tests.expectNotNil(DuoLayoutEngine.layout(bookInput(status: .fullyOpen))) else { return }
        tests.expectEqual(r.arrangement, .column)
        // The flat column puts the top screen first: 600 wide, centred left of the sensor.
        tests.expect(near(r.topRect.width, 600, 0.1) && near(r.topRect.minX, 133.5, 0.1), "column \(r.topRect)")
        tests.expect(clear(r.topRect, of: bookOccl) && clear(r.bottomRect, of: bookOccl), "column under the sensor")
        // With the status bar hidden (no safe right) the column still avoids the sensor.
        guard let hidden = tests.expectNotNil(DuoLayoutEngine.layout(bookInput(status: .fullyOpen, safeRight: 0))) else { return }
        tests.expect(clear(hidden.topRect, of: bookOccl) && clear(hidden.bottomRect, of: bookOccl), "column under the sensor (r0)")
    }

    tests.test("real sim invariants for every posture, safe area and controls state") {
        for status in [DuoHingeStatus.partiallyOpen, .fullyOpen, .unknown] {
            for controls in [true, false] {
                for safe in [CGFloat(0), 82] {
                    if let r = DuoLayoutEngine.layout(clamshellInput(status: status, safeTop: safe, controls: controls)) {
                        tests.expect(clear(r.topRect, of: clamOcclusion) && clear(r.bottomRect, of: clamOcclusion),
                                     "clamshell \(status) \(controls) \(safe)")
                    } else { tests.fail("clamshell \(status) nil") }
                    if let r = DuoLayoutEngine.layout(bookInput(status: status, safeRight: safe, controls: controls)) {
                        tests.expect(clear(r.topRect, of: bookOccl) && clear(r.bottomRect, of: bookOccl),
                                     "book \(status) \(controls) \(safe)")
                        // Only an ACTIVE band is kept clear (flat ignores it).
                        tests.expect(status != .partiallyOpen
                                        || (!DuoLayoutEngine.crosses(r.topRect, band: bookDivision)
                                            && !DuoLayoutEngine.crosses(r.bottomRect, band: bookDivision)),
                                     "book \(status): crosses the active band")
                    } else { tests.fail("book \(status) nil") }
                }
            }
        }
    }

    tests.test("controls hidden plans only the Settings button") {
        guard let r = DuoLayoutEngine.layout(clamshellInput(controls: false)) else { return tests.fail("nil") }
        tests.expectEqual(Array(DuoControlPlan.spots(for: r).keys), ["settings"])
    }

    tests.test("log line carries the occlusion rects and the hinge angle in degrees") {
        guard let r = DuoLayoutEngine.layout(clamshellInput()) else { return tests.fail("nil") }
        let line = r.logLine(path: "presenter", hingeDegrees: 128.6)
        tests.expect(line.contains(" occlusion=525,0,144,82 ") && line.contains(" hinge=128.6 ")
                        && line.hasSuffix(" path=presenter"), line)
        tests.expect(r.logLine(path: "readback").contains(" hinge=unknown "), "no-angle form")
    }

    tests.test("unknown status, no division, inner-sized window: stock") {
        let state = DuoFoldState(status: .unknown, divisions: [], occlusions: [],
                                 regionBoundsSize: clamshellSize, isInnerDisplay: false)
        let input = state.layoutInput(boundsSize: clamshellSize, safeArea: .zero,
                                      controlsVisible: true, swapScreens: false)
        tests.expect(!input.isInnerDisplay, "an unknown hinge on a 669x951 window counted as the inner display")
        tests.expectNil(DuoLayoutEngine.layout(input))
        var known = state
        known.status = .fullyOpen
        tests.expect(known.layoutInput(boundsSize: clamshellSize, safeArea: .zero,
                                       controlsVisible: true, swapScreens: false).isInnerDisplay,
                     "a known hinge on the inner-sized window")
    }

    tests.test("regions read in the old bounds mark the layout mid-change") {
        let state = DuoFoldState(status: .partiallyOpen,
                                 divisions: [DuoDivisionRegion(frame: clamBand, isActive: true)],
                                 occlusions: [clamOcclusion], regionBoundsSize: clamshellSize,
                                 isInnerDisplay: true)
        tests.expect(state.regionsMatch(clamshellSize), "same bounds")
        tests.expect(state.regionsMatch(CGSize(width: 669.5, height: 950.5)), "sub-point difference")
        tests.expect(!state.regionsMatch(bookSize), "rotated bounds must be mid-change")
        tests.expect(!DuoFoldState.none.regionsMatch(clamshellSize), "no regions yet")
    }
}

private final class FakeProbeView {}

func runSessionGuardTests() {
    tests.test("the hinge interaction follows each new probe view") {
        let attachment = DuoInteractionAttachment<FakeProbeView>()
        let first = FakeProbeView(), second = FakeProbeView()
        tests.expect(attachment.attach(to: first), "first view gets the interaction")
        tests.expect(!attachment.attach(to: first), "same view: no second add")
        tests.expect(attachment.attach(to: second), "second game's probe view must get the interaction")
        tests.expect(attachment.host === second, "host not moved")
        tests.expect(!attachment.detach(from: first), "old view no longer holds it")
        tests.expect(attachment.detach(from: second), "leaving view releases it")
        tests.expect(attachment.host == nil, "host kept after detach")
        let third = FakeProbeView()
        tests.expect(attachment.attach(to: third), "third session re-attaches")
    }

    tests.test("Duo pins the screen layout and keeps the picture upright, like a skin") {
        tests.expect(DuoSessionGuard.screenLayoutPinned(duoActive: true, skinArtworkActive: false), "duo")
        tests.expect(DuoSessionGuard.screenLayoutPinned(duoActive: false, skinArtworkActive: true), "skin")
        tests.expect(!DuoSessionGuard.screenLayoutPinned(duoActive: false, skinArtworkActive: false), "stock")
        tests.expectEqual(DuoSessionGuard.rotation(duoActive: true, upright: "upright", skin: nil, user: "clockwise"),
                          "upright")
        tests.expectEqual(DuoSessionGuard.rotation(duoActive: true, upright: "upright", skin: "left", user: "clockwise"),
                          "upright")
        tests.expectEqual(DuoSessionGuard.rotation(duoActive: false, upright: "upright", skin: "left", user: "clockwise"),
                          "left")
        tests.expectEqual(DuoSessionGuard.rotation(duoActive: false, upright: "upright", skin: nil, user: "clockwise"),
                          "clockwise")
    }

    tests.test("a selected skin does not leave only the Settings button under Duo") {
        // Skin selected (controls auto-hidden for it), Duo active: the Duo controls show.
        tests.expect(DuoSessionGuard.controlsVisible(showTouchControls: false, duoActive: true,
                                                     skinSelected: true, hiddenByUserUnderDuo: false), "skin + duo")
        // The user hid them while Duo was active: respected.
        tests.expect(!DuoSessionGuard.controlsVisible(showTouchControls: false, duoActive: true,
                                                      skinSelected: true, hiddenByUserUnderDuo: true), "user hid")
        // No skin, controls off: the user's choice.
        tests.expect(!DuoSessionGuard.controlsVisible(showTouchControls: false, duoActive: true,
                                                      skinSelected: false, hiddenByUserUnderDuo: false), "no skin")
        // Not Duo: stock rule (the skin draws its own controls).
        tests.expect(!DuoSessionGuard.controlsVisible(showTouchControls: false, duoActive: false,
                                                      skinSelected: true, hiddenByUserUnderDuo: false), "stock skin")
        tests.expect(DuoSessionGuard.controlsVisible(showTouchControls: true, duoActive: false,
                                                     skinSelected: false, hiddenByUserUnderDuo: false), "shown")
    }
}
