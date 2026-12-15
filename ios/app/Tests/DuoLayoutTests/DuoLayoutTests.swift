//
//  DuoLayoutTests.swift
//  iPhone Duo layout engine tests (swiftc on macOS; no simulator, no app)
//
//  The 669x951 / 951x669 inner-display values (40 pt division band at the
//  mid-line, safe areas, occlusion rects) are the iPhone Duo SIMULATOR values
//  measured with UIHingeInteraction and reservedRegions (iOS 27.2 sim,
//  iPhone19,4 profile). They are not device measurements; the engine reads the
//  reported regions and must never depend on these numbers.
//

import CoreGraphics
import Foundation

// MARK: - Helpers

private let inner = CGSize(width: 669, height: 951)
private let innerLandscape = CGSize(width: 951, height: 669)
private let outer = CGSize(width: 466, height: 678)
private let portraitBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
private let portraitSafe = DuoInsets(top: 82, left: 0, bottom: 34, right: 0)
// Real simulator values (inner display, half open / flat).
private let clamshellOcclusion = CGRect(x: 525, y: 0, width: 144, height: 82)
private let bookBand = CGRect(x: 455.5, y: 0, width: 40, height: 669)
private let bookSafe = DuoInsets(top: 0, left: 0, bottom: 34, right: 84)
private let bookOcclusion = CGRect(x: 867, y: 0, width: 84, height: 124)

private func portraitInput(status: DuoHingeStatus = .partiallyOpen,
                           divisions: [DuoDivisionRegion] = [DuoDivisionRegion(frame: portraitBand, isActive: true)],
                           controls: Bool = true,
                           swap: Bool = false) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: inner,
                   safeArea: portraitSafe,
                   status: status,
                   divisions: divisions,
                   occlusions: [],
                   isInnerDisplay: true,
                   controlsVisible: controls,
                   swapScreens: swap)
}

private func landscapeInput(status: DuoHingeStatus = .fullyOpen,
                            divisions: [DuoDivisionRegion] = [],
                            occlusions: [CGRect] = [],
                            safe: DuoInsets = .zero,
                            controls: Bool = true) -> DuoLayoutInput {
    DuoLayoutInput(boundsSize: innerLandscape,
                   safeArea: safe,
                   status: status,
                   divisions: divisions,
                   occlusions: occlusions,
                   isInnerDisplay: true,
                   controlsVisible: controls,
                   swapScreens: false)
}

private func close(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.5) -> Bool {
    abs(a - b) <= tolerance
}

/// The shared invariants every active layout must hold.
private func checkInvariants(_ result: DuoLayoutResult, _ label: String) {
    let bounds = CGRect(origin: .zero, size: result.boundsSize).insetBy(dx: -0.01, dy: -0.01)
    for (name, rect) in [("top", result.topRect), ("bottom", result.bottomRect)] {
        tests.expect(rect.width > 1 && rect.height > 1, "\(label): \(name) is empty \(rect)")
        tests.expect(bounds.contains(rect), "\(label): \(name) \(rect) leaves bounds \(result.boundsSize)")
        if let band = result.band {
            tests.expect(!DuoLayoutEngine.crosses(rect, band: band),
                         "\(label): \(name) \(rect) crosses band \(band)")
        }
    }
    tests.expect(close(result.topRect.width * 3 / 5, result.topRect.height),
                 "\(label): top not 5:3 \(result.topRect)")
    tests.expect(close(result.bottomRect.width * 3 / 4, result.bottomRect.height),
                 "\(label): bottom not 4:3 \(result.bottomRect)")
    let overlap = result.topRect.intersection(result.bottomRect)
    tests.expect(overlap.isNull || overlap.width < 0.01 || overlap.height < 0.01,
                 "\(label): screens overlap \(overlap)")
    // No screen ever overlaps an occlusion rect.
    for occlusion in result.occlusions {
        for (name, rect) in [("top", result.topRect), ("bottom", result.bottomRect)] {
            let hit = rect.intersection(occlusion)
            tests.expect(hit.isNull || hit.width < 0.01 || hit.height < 0.01,
                         "\(label): \(name) \(rect) overlaps occlusion \(occlusion)")
        }
    }
    if result.controlsVisible, result.arrangement != .book {
        let minimum = result.arrangement == .clamshell ? DuoLayoutEngine.minimumSideZone
            : DuoLayoutEngine.columnSideZone
        tests.expect(result.controlZones.left.width >= minimum - 0.01,
                     "\(label): left zone \(result.controlZones.left.width) < \(minimum)")
        tests.expect(result.controlZones.right.width >= minimum - 0.01,
                     "\(label): right zone \(result.controlZones.right.width) < \(minimum)")
    }
    // Control spots: inside bounds, never on a screen or the band.
    let plan = DuoControlPlan.spots(for: result)
    tests.expect(!plan.isEmpty, "\(label): empty control plan")
    for (key, spot) in plan where result.controlsVisible || key == "settings" {
        let box = CGRect(x: spot.center.x - spot.width / 2, y: spot.center.y - spot.diameter / 2,
                         width: spot.width, height: spot.diameter)
        tests.expect(bounds.contains(box), "\(label): control \(key) \(box) leaves bounds")
        tests.expect(box.intersection(result.bottomRect).width < 0.5
                        || box.intersection(result.bottomRect).height < 0.5
                        || box.intersection(result.bottomRect).isNull,
                     "\(label): control \(key) \(box) covers the touch screen \(result.bottomRect)")
        if let band = result.band {
            tests.expect(!DuoLayoutEngine.crosses(box, band: band),
                         "\(label): control \(key) \(box) crosses band \(band)")
        }
    }
}

// MARK: - Tests

func runDuoLayoutTests() {
    tests.test("half-open portrait 669x951: top above the band, touch screen below it") {
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(portraitInput())) else { return }
        tests.expectEqual(result.posture, .halfOpenPortrait)
        tests.expectEqual(result.arrangement, .clamshell)
        tests.expectEqual(result.band, portraitBand)
        tests.expect(result.topRect.maxY <= 455.5 + 0.01, "top maxY \(result.topRect.maxY)")
        tests.expect(result.topRect.minY >= 82 - 0.01, "top under the safe top \(result.topRect)")
        tests.expect(close(result.topRect.midX, 669 / 2), "top not centred \(result.topRect)")
        // Shoulder row (34 pt with 10 pt above and below) between the band and the touch screen.
        tests.expect(close(result.bottomRect.minY, 549.5), "bottom not under the shoulder row \(result.bottomRect)")
        tests.expect(close(result.bottomRect.midX, 669 / 2), "bottom not centred \(result.bottomRect)")
        tests.expect(result.bottomRect.maxY <= 951 - 34, "bottom under the home indicator")
        // Start/Select strip below the touch screen.
        tests.expect(result.controlZones.centreStrip.minY >= result.bottomRect.maxY - 0.01,
                     "centre strip not below the touch screen")
        tests.expect(result.controlZones.centreStrip.height >= 40, "centre strip too short")
        // The shoulder row's zone starts at the band.
        tests.expect(result.controlZones.shoulderLeft.minY >= portraitBand.maxY - 0.01,
                     "left shoulder above the band")
        checkInvariants(result, "half-open")
    }

    tests.test("flat portrait with an inactive division: same split as half open") {
        let input = portraitInput(status: .fullyOpen,
                                  divisions: [DuoDivisionRegion(frame: portraitBand, isActive: false)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.posture, .flatPortrait)
        tests.expectEqual(result.arrangement, .clamshell)
        tests.expectEqual(result.band, portraitBand)
        let half = DuoLayoutEngine.layout(portraitInput())
        tests.expectEqual(result.topRect, half?.topRect ?? .zero)
        tests.expectEqual(result.bottomRect, half?.bottomRect ?? .zero)
        checkInvariants(result, "flat-inactive")
    }

    tests.test("flat portrait with no division on the inner display: split at the mid-line") {
        let input = portraitInput(status: .fullyOpen, divisions: [])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.posture, .flatPortrait)
        guard let band = tests.expectNotNil(result.band) else { return }
        tests.expect(close(band.minY, 475.5) && band.height == 0, "mid-line band \(band)")
        tests.expect(result.topRect.maxY <= 475.5 + 0.01, "top crosses the mid-line")
        tests.expect(close(result.bottomRect.minY, 475.5 + 54), "bottom not under the shoulder row below the mid-line \(result.bottomRect)")
        checkInvariants(result, "flat-midline")
    }

    tests.test("flat landscape 951x669: stacked centre column, thumb zones beside the touch screen") {
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(landscapeInput())) else { return }
        tests.expectEqual(result.posture, .flatLandscape)
        tests.expectEqual(result.arrangement, .column)
        tests.expect(result.topRect.maxY <= result.bottomRect.minY + 0.01, "top not above bottom")
        tests.expect(close(result.topRect.midX, 951 / 2), "top not centred \(result.topRect)")
        tests.expect(close(result.bottomRect.midX, 951 / 2), "bottom not centred \(result.bottomRect)")
        // The wide top screen reaches over the side zones; the zones start below it.
        tests.expect(result.controlZones.left.maxX <= result.bottomRect.minX + 0.01, "left zone overlaps the touch screen")
        tests.expect(result.controlZones.right.minX >= result.bottomRect.maxX - 0.01, "right zone overlaps the touch screen")
        tests.expect(result.controlZones.left.minY >= result.topRect.maxY - 0.01, "left zone overlaps the top screen")
        checkInvariants(result, "flat-landscape")
    }

    tests.test("flat landscape: an inactive vertical division is ignored for placement") {
        let band = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let input = landscapeInput(divisions: [DuoDivisionRegion(frame: band, isActive: false)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.arrangement, .column)
        tests.expectEqual(result.topRect, DuoLayoutEngine.layout(landscapeInput())?.topRect ?? .zero)
    }

    tests.test("unknown status + division: portrait uses the clamshell split") {
        let input = portraitInput(status: .unknown,
                                  divisions: [DuoDivisionRegion(frame: portraitBand, isActive: false)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.posture, .unknownPortrait)
        tests.expectEqual(result.arrangement, .clamshell)
        tests.expectEqual(result.band, portraitBand)
        checkInvariants(result, "unknown-portrait")
    }

    tests.test("unknown status + division: landscape uses the centre column") {
        let band = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let input = landscapeInput(status: .unknown,
                                   divisions: [DuoDivisionRegion(frame: band, isActive: false)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.posture, .unknownLandscape)
        tests.expectEqual(result.arrangement, .column)
        checkInvariants(result, "unknown-landscape")
    }

    tests.test("unknown status + division on a window that is not inner sized still lays out") {
        var input = portraitInput(status: .unknown,
                                  divisions: [DuoDivisionRegion(frame: CGRect(x: 0, y: 319, width: 466, height: 40),
                                                                isActive: false)])
        input.boundsSize = outer
        input.isInnerDisplay = false
        input.controlsVisible = false
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.arrangement, .clamshell)
        checkInvariants(result, "unknown-outer-sized")
    }

    tests.test("closed -> nil (stock), even on an inner-sized window with a division") {
        tests.expectNil(DuoLayoutEngine.layout(portraitInput(status: .closed)))
    }

    tests.test("outer display 466x678 without a division -> nil (stock)") {
        let input = DuoLayoutInput(boundsSize: outer, safeArea: portraitSafe, status: .unknown,
                                   divisions: [], occlusions: [], isInnerDisplay: false,
                                   controlsVisible: true, swapScreens: false)
        tests.expectNil(DuoLayoutEngine.layout(input))
        var landscape = input
        landscape.boundsSize = CGSize(width: 678, height: 466)
        tests.expectNil(DuoLayoutEngine.layout(landscape))
        var flat = input
        flat.status = .fullyOpen
        tests.expectNil(DuoLayoutEngine.layout(flat))
    }

    tests.test("controls hidden: the touch screen fills the lower pane") {
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(portraitInput(controls: false))) else { return }
        tests.expect(!result.controlsVisible, "controlsVisible not passed through")
        let lowerPane = CGRect(x: 0, y: 495.5, width: 669, height: 951 - 34 - 495.5)
        let fitted = DuoLayoutEngine.aspectFit(4.0 / 3.0, in: lowerPane)
        tests.expect(close(result.bottomRect.width, fitted.width) && close(result.bottomRect.height, fitted.height),
                     "bottom \(result.bottomRect) is not the lower-pane fit \(fitted)")
        tests.expect(close(result.bottomRect.minY, 495.5), "bottom not top-aligned below the band")
        let shown = DuoLayoutEngine.layout(portraitInput())!
        tests.expect(result.bottomRect.width > shown.bottomRect.width, "hidden controls did not grow the screen")
        checkInvariants(result, "controls-hidden")
    }

    tests.test("swap flag is passed through and does not move the places") {
        let plain = DuoLayoutEngine.layout(portraitInput())
        let swapped = DuoLayoutEngine.layout(portraitInput(swap: true))
        tests.expectEqual(swapped?.swapScreens, true)
        tests.expectEqual(plain?.swapScreens, false)
        tests.expectEqual(swapped?.topRect, plain?.topRect)
        tests.expectEqual(swapped?.bottomRect, plain?.bottomRect)
    }

    tests.test("landscape occlusion strip is avoided") {
        let camera = CGRect(x: 0, y: 0, width: 54, height: 669)
        let input = landscapeInput(occlusions: [camera])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        for rect in [result.topRect, result.bottomRect, result.controlZones.left,
                     result.controlZones.shoulderLeft] {
            tests.expect(rect.minX >= 54 - 0.01, "\(rect) inside the occlusion strip")
        }
        let plan = DuoControlPlan.spots(for: result)
        for (key, spot) in plan {
            tests.expect(spot.center.x - spot.width / 2 >= 54 - 0.01, "control \(key) inside the strip")
        }
        checkInvariants(result, "occlusion")
    }

    tests.test("portrait occlusion at the top edge shrinks the upper pane") {
        var input = portraitInput()
        input.safeArea = .zero
        input.occlusions = [CGRect(x: 200, y: 0, width: 269, height: 50)]
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expect(result.topRect.minY >= 50 - 0.01, "top screen under the occlusion \(result.topRect)")
        checkInvariants(result, "portrait-occlusion")
    }

    tests.test("rotation: half-open portrait -> landscape with a vertical division -> landscape layout") {
        let portrait = DuoLayoutEngine.layout(portraitInput())
        tests.expectEqual(portrait?.arrangement, .clamshell)
        // After the rotation UIKit reports the region again in the new bounds;
        // the fold is now vertical and still bent (active).
        let band = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        let input = landscapeInput(status: .partiallyOpen,
                                   divisions: [DuoDivisionRegion(frame: band, isActive: true)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.posture, .halfOpenLandscape)
        tests.expect(result.arrangement != .clamshell, "landscape kept the portrait split")
        tests.expectEqual(result.band, band)
        tests.expect(!DuoLayoutEngine.crosses(result.topRect, band: band), "top crosses the active band")
        tests.expect(!DuoLayoutEngine.crosses(result.bottomRect, band: band), "bottom crosses the active band")
        checkInvariants(result, "rotated")
    }

    tests.test("a division that does not span the view is not a division") {
        let partial = CGRect(x: 500, y: 455.5, width: 169, height: 40)
        let input = portraitInput(status: .fullyOpen,
                                  divisions: [DuoDivisionRegion(frame: partial, isActive: true)])
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expect(close(result.band?.minY ?? -1, 475.5) && result.band?.height == 0,
                     "invalid region used: \(String(describing: result.band))")
    }

    tests.test("an active region is preferred over an inactive one") {
        let inactive = DuoDivisionRegion(frame: CGRect(x: 0, y: 300, width: 669, height: 10), isActive: false)
        let active = DuoDivisionRegion(frame: portraitBand, isActive: true)
        let result = DuoLayoutEngine.layout(portraitInput(divisions: [inactive, active]))
        tests.expectEqual(result?.band, portraitBand)
    }

    tests.test("division frames are clipped to the bounds") {
        let wide = DuoDivisionRegion(frame: CGRect(x: -50, y: 455.5, width: 769, height: 40), isActive: true)
        let result = DuoLayoutEngine.layout(portraitInput(divisions: [wide]))
        tests.expectEqual(result?.band, portraitBand)
    }

    tests.test("all postures x controls x safe areas keep the invariants") {
        let statuses: [DuoHingeStatus] = [.unknown, .partiallyOpen, .fullyOpen]
        for status in statuses {
            for controls in [true, false] {
                for division in [true, false] {
                    var p = portraitInput(status: status,
                                          divisions: division ? [DuoDivisionRegion(frame: portraitBand, isActive: status == .partiallyOpen)] : [],
                                          controls: controls)
                    if let r = DuoLayoutEngine.layout(p) { checkInvariants(r, "p \(status) \(controls) \(division)") }
                    else { tests.fail("portrait \(status) nil") }
                    p.safeArea = .zero
                    if let r = DuoLayoutEngine.layout(p) { checkInvariants(r, "p0 \(status) \(controls) \(division)") }
                    let band = CGRect(x: 455.5, y: 0, width: 40, height: 669)
                    let l = landscapeInput(status: status,
                                           divisions: division ? [DuoDivisionRegion(frame: band, isActive: status == .partiallyOpen)] : [],
                                           safe: DuoInsets(top: 0, left: 0, bottom: 21, right: 0),
                                           controls: controls)
                    if let r = DuoLayoutEngine.layout(l) { checkInvariants(r, "l \(status) \(controls) \(division)") }
                    else { tests.fail("landscape \(status) nil") }
                }
            }
        }
    }

    tests.test("outer-display stand-in (-duoFakeInner) lays out in the actual 466x678 window") {
        let config = DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "half", "-duoFakeInner", "1"])
        guard let config = tests.expectNotNil(config) else { return }
        let state = config.state(for: outer)
        tests.expectEqual(state.status, .partiallyOpen)
        tests.expect(state.isInnerDisplay, "fake inner flag lost")
        let input = state.layoutInput(boundsSize: outer, safeArea: .zero, controlsVisible: true, swapScreens: false)
        guard let result = tests.expectNotNil(DuoLayoutEngine.layout(input)) else { return }
        tests.expectEqual(result.boundsSize, outer)
        tests.expectEqual(result.band, CGRect(x: 0, y: 319, width: 466, height: 40))
        checkInvariants(result, "stand-in")
    }

    tests.test("fake fold launch arguments") {
        tests.expectNil(DuoFakeFoldConfig.parse(arguments: ["app"]))
        tests.expectNil(DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "off"]))
        tests.expectNil(DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "bogus"]))
        let flat = DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "flat",
                                                       "-duoFakeDivision", "0,400,669,24"])
        tests.expectEqual(flat?.mode, .flat)
        tests.expectEqual(flat?.division, CGRect(x: 0, y: 400, width: 669, height: 24))
        tests.expectEqual(flat?.forceInner, false)
        let flatState = flat?.state(for: inner)
        tests.expectEqual(flatState?.status, .fullyOpen)
        tests.expectEqual(flatState?.divisions.first?.isActive, false)
        tests.expectEqual(flatState?.isInnerDisplay, true)
        let none = DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "flat", "-duoFakeDivision", "none"])
        tests.expectEqual(none?.state(for: inner).divisions.count, 0)
        let closed = DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "closed", "-duoFakeInner", "1"])
        tests.expectEqual(closed?.state(for: inner).status, .closed)
        tests.expectEqual(closed?.state(for: inner).divisions.count, 0)
        // Landscape fakes a vertical band (the fold axis follows the device).
        let half = DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "half"])
        tests.expectEqual(half?.state(for: innerLandscape).divisions.first?.frame,
                          CGRect(x: 455.5, y: 0, width: 40, height: 669))
        tests.expectEqual(DuoFakeFoldConfig.parse(arguments: ["app", "-duoFakeFold", "unknown"])?.state(for: inner).status,
                          .unknown)
    }

    tests.test("live state regions are dropped when the stage does not match their bounds") {
        let state = DuoFoldState(status: .partiallyOpen,
                                 divisions: [DuoDivisionRegion(frame: portraitBand, isActive: true)],
                                 occlusions: [],
                                 regionBoundsSize: inner,
                                 isInnerDisplay: true)
        tests.expectEqual(state.layoutInput(boundsSize: inner, safeArea: .zero,
                                            controlsVisible: true, swapScreens: false).divisions.count, 1)
        tests.expectEqual(state.layoutInput(boundsSize: innerLandscape, safeArea: .zero,
                                            controlsVisible: true, swapScreens: false).divisions.count, 0)
    }

    tests.test("inner display size detection") {
        tests.expect(DuoLayoutEngine.isInnerDisplaySized(inner), "669x951")
        tests.expect(DuoLayoutEngine.isInnerDisplaySized(innerLandscape), "951x669")
        tests.expect(!DuoLayoutEngine.isInnerDisplaySized(outer), "466x678")
        tests.expect(!DuoLayoutEngine.isInnerDisplaySized(CGSize(width: 393, height: 852)), "iPhone")
    }

    tests.test("normalised placement and the log line") {
        guard let result = DuoLayoutEngine.layout(portraitInput()) else { return tests.fail("nil") }
        let n = result.normalisedRects()
        tests.expect(close(CGFloat(n.top.x) * 669, result.topRect.minX, 0.01), "top x")
        tests.expect(close(CGFloat(n.bottom.height) * 951, result.bottomRect.height, 0.01), "bottom h")
        let line = result.logLine(path: "presenter")
        tests.expect(line.hasPrefix("[3ds2apple] duo layout half-open-portrait top="), line)
        tests.expect(line.contains(" bottom=") && line.contains(" band=0,455.5,669,40") && line.hasSuffix(" path=presenter"),
                     line)
        let noBand = DuoLayoutEngine.layout(landscapeInput())!.logLine(path: "readback")
        tests.expect(noBand.contains(" band=none ") && noBand.hasSuffix("path=readback"), noBand)
    }
    runRealSimulatorTests()
    runSessionGuardTests()
    runSpacingTests()
    runFoldTimingTests()
}
