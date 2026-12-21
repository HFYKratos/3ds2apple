//
//  ControlLayoutTests.swift
//  Pure tests for the 0.6.2-beta2 Azahar-aligned shipped default, the one-time
//  migration from the old Delta default, the visibility set, the square button
//  geometry and the safe-area margin anchors for Quick save/load (task-101).
//

import CoreGraphics
import Foundation

// MARK: - Helpers

private func placement(_ profile: ControlLayoutProfile, _ element: ControlElement) -> ControlPlacement {
    profile.placement(for: element)
}

private func checkPlacement(_ profile: ControlLayoutProfile,
                            _ element: ControlElement,
                            x: Double, y: Double, size: Double,
                            tol: Double = 0.0015,
                            label: String = "") {
    let p = placement(profile, element)
    tests.expectClose(p.x, x, tol, "\(label) \(element.rawValue).x")
    tests.expectClose(p.y, y, tol, "\(label) \(element.rawValue).y")
    tests.expectClose(p.size, size, tol, "\(label) \(element.rawValue).size")
    tests.expectClose(p.opacity, 0.85, 0.0001, "\(label) \(element.rawValue).opacity")
}

/// Frame of one content-box control in container points (widthRatio is the
/// real drawn ratio, 1.0 for every control since the Azahar default).
private func controlRect(_ element: ControlElement,
                         _ placement: ControlPlacement,
                         in container: CGSize) -> CGRect {
    let shortSide = ControlLayoutMetrics.sizeReferenceShortSide(for: container)
    let diameter = max(shortSide * CGFloat(placement.size), ControlElement.minimumDiameter)
    let width = diameter * element.widthRatio
    let center = CGPoint(x: container.width * CGFloat(placement.x),
                         y: container.height * CGFloat(placement.y))
    return CGRect(x: center.x - width / 2, y: center.y - diameter / 2,
                  width: width, height: diameter)
}

private func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let w = min(a.maxX, b.maxX) - max(a.minX, b.minX)
    let h = min(a.maxY, b.maxY) - max(a.minY, b.minY)
    return max(0, min(w, h))
}

/// The four face buttons are arranged diagonally (Azahar's default layout) and
/// have circular/rounded faces. Their axis-aligned bounding boxes can overlap by
/// up to ~4 pt on narrower phones even though the visible faces do not overlap
/// at all, so face-button pairs are checked by centre distance instead of
/// bounding-box intersection. All other pairs keep the conservative rectangle
/// overlap.
private let roundFaceElements: Set<ControlElement> = [
    .buttonA, .buttonB, .buttonX, .buttonY
]

private func materialOverlap(_ a: (ControlElement, CGRect), _ b: (ControlElement, CGRect)) -> CGFloat {
    if roundFaceElements.contains(a.0), roundFaceElements.contains(b.0) {
        let ra = min(a.1.width, a.1.height) / 2
        let rb = min(b.1.width, b.1.height) / 2
        let dx = a.1.midX - b.1.midX
        let dy = a.1.midY - b.1.midY
        return max(0, ra + rb - sqrt(dx * dx + dy * dy))
    }
    return overlap(a.1, b.1)
}

private func contentStage(full: CGSize, top: CGFloat, leading: CGFloat,
                          bottom: CGFloat, trailing: CGFloat) -> GameViewContentStage {
    GameViewContentStage(fullSize: full, top: top, leading: leading,
                         bottom: bottom, trailing: trailing)
}

private let visibleDefaultElements: [ControlElement] = [
    .buttonA, .buttonB, .buttonX, .buttonY, .buttonL, .buttonR,
    .buttonStart, .buttonSelect, .settings, .quickSave, .quickLoad
]

// MARK: - Table

func runControlLayoutTests() {
    tests.test("landscape shipped default matches the Azahar table (centres/sizes)") {
        let p = ControlLayoutProfile.standard(for: .landscape)
        checkPlacement(p, .buttonA, x: 0.9554, y: 0.6750, size: 0.11, label: "ls")
        checkPlacement(p, .buttonB, x: 0.8954, y: 0.7750, size: 0.11, label: "ls")
        checkPlacement(p, .buttonX, x: 0.8954, y: 0.5750, size: 0.11, label: "ls")
        checkPlacement(p, .buttonY, x: 0.8354, y: 0.6750, size: 0.11, label: "ls")
        checkPlacement(p, .buttonL, x: 0.0545, y: 0.0900, size: 0.18, label: "ls")
        checkPlacement(p, .buttonR, x: 0.9365, y: 0.0900, size: 0.18, label: "ls")
        checkPlacement(p, .buttonZL, x: 0.0545, y: 0.2000, size: 0.18, label: "ls")
        checkPlacement(p, .buttonZR, x: 0.9365, y: 0.2000, size: 0.18, label: "ls")
        checkPlacement(p, .buttonStart, x: 0.5685, y: 0.8900, size: 0.08, label: "ls")
        checkPlacement(p, .buttonSelect, x: 0.4885, y: 0.8900, size: 0.08, label: "ls")
        checkPlacement(p, .settings, x: 0.5285, y: 0.8900, size: 0.08, label: "ls")
        checkPlacement(p, .circlePad, x: 0.1635, y: 0.8075, size: 0.275, label: "ls")
        checkPlacement(p, .cStick, x: 0.7717, y: 0.8387, size: 0.1375, label: "ls")
        checkPlacement(p, .swapScreens, x: 0.3885, y: 0.8900, size: 0.08, label: "ls")
        checkPlacement(p, .fastForward, x: 0.6531, y: 0.9000, size: 0.10, label: "ls")
    }

    tests.test("portrait shipped default matches the Azahar table with PR #2468 applied") {
        let p = ControlLayoutProfile.standard(for: .portrait)
        checkPlacement(p, .buttonA, x: 0.8650, y: 0.8754, size: 0.11, label: "pt")
        checkPlacement(p, .buttonB, x: 0.7650, y: 0.9304, size: 0.11, label: "pt")
        checkPlacement(p, .buttonX, x: 0.7650, y: 0.8204, size: 0.11, label: "pt")
        checkPlacement(p, .buttonY, x: 0.6650, y: 0.8754, size: 0.11, label: "pt")
        checkPlacement(p, .buttonL, x: 0.1000, y: 0.6815, size: 0.18, label: "pt")
        checkPlacement(p, .buttonR, x: 0.9000, y: 0.6815, size: 0.18, label: "pt")
        checkPlacement(p, .buttonZL, x: 0.3000, y: 0.6815, size: 0.18, label: "pt")
        checkPlacement(p, .buttonZR, x: 0.7000, y: 0.6815, size: 0.18, label: "pt")
        checkPlacement(p, .buttonStart, x: 0.5600, y: 0.8125, size: 0.08, label: "pt")
        checkPlacement(p, .buttonSelect, x: 0.4400, y: 0.8125, size: 0.08, label: "pt")
        checkPlacement(p, .settings, x: 0.5000, y: 0.8585, size: 0.08, label: "pt")
        checkPlacement(p, .circlePad, x: 0.2175, y: 0.9135, size: 0.275, label: "pt")
        checkPlacement(p, .cStick, x: 0.8688, y: 0.7517, size: 0.1375, label: "pt")
        checkPlacement(p, .swapScreens, x: 0.5000, y: 0.6935, size: 0.08, label: "pt")
        checkPlacement(p, .fastForward, x: 0.5030, y: 0.7431, size: 0.10, label: "pt")
        // PR #2468: portrait A/B/X/Y moved up 20 per-mille; landscape unchanged.
        tests.expectEqual(AzaharControlDefaults.portraitEntries[.buttonA]?.y, 850)
        tests.expectEqual(AzaharControlDefaults.portraitEntries[.buttonB]?.y, 905)
        tests.expectEqual(AzaharControlDefaults.portraitEntries[.buttonX]?.y, 795)
        tests.expectEqual(AzaharControlDefaults.portraitEntries[.buttonY]?.y, 850)
        tests.expectEqual(AzaharControlDefaults.landscapeEntries[.buttonA]?.y, 620)
        tests.expectEqual(AzaharControlDefaults.landscapeEntries[.buttonB]?.y, 720)
    }

    tests.test("D-pad group is the Azahar cross: 0.22 span, 0.11 arms, centred on the table") {
        let ls = ControlLayoutProfile.standard(for: .landscape)
        let lp = placement(ls, .dpadUp)
        let ldown = placement(ls, .dpadDown)
        let lleft = placement(ls, .dpadLeft)
        let lright = placement(ls, .dpadRight)
        tests.expectClose((lp.x + ldown.x + lleft.x + lright.x) / 4, 0.06575, 0.0015, "ls dpad x")
        tests.expectClose((lp.y + ldown.y + lleft.y + lright.y) / 4, 0.58, 0.0015, "ls dpad y")
        tests.expectClose(lp.y, 0.525, 0.0015, "ls up")
        tests.expectClose(ldown.y, 0.635, 0.0015, "ls down")
        tests.expectClose(lleft.x, 0.04038, 0.0015, "ls left")
        tests.expectClose(lright.x, 0.09113, 0.0015, "ls right")
        for arm in [lp, ldown, lleft, lright] {
            tests.expectClose(arm.size, 0.11, 0.0001, "arm size")
        }
        let pt = ControlLayoutProfile.standard(for: .portrait)
        let up = placement(pt, .dpadUp), down = placement(pt, .dpadDown)
        let left = placement(pt, .dpadLeft), right = placement(pt, .dpadRight)
        tests.expectClose((up.x + down.x + left.x + right.x) / 4, 0.12, 0.0015, "pt dpad x")
        tests.expectClose((up.y + down.y + left.y + right.y) / 4, 0.78075, 0.0015, "pt dpad y")
        tests.expectClose(left.x, 0.065, 0.0015, "pt left")
        tests.expectClose(right.x, 0.175, 0.0015, "pt right")
        tests.expectClose(up.y, 0.75538, 0.0015, "pt up")
    }

    tests.test("every button is square (widthRatio 1.0); shoulder/Start/Select no longer wide capsules") {
        for element in ControlElement.allCases {
            tests.expectClose(Double(element.widthRatio), 1.0, 0.0001, element.rawValue)
        }
        let p = ControlLayoutProfile.standard(for: .landscape)
        let container = CGSize(width: 932, height: 430)
        for element in [ControlElement.buttonL, .buttonR, .buttonZL, .buttonZR,
                        .buttonStart, .buttonSelect, .settings] {
            let frame = controlRect(element, placement(p, element), in: container)
            tests.expectClose(Double(frame.width), Double(frame.height), 0.001, "\(element.rawValue) square")
        }
    }

    tests.test("default visibility matches Azahar plus visible app-only Settings/Quick") {
        let hidden = ControlOptionItem.shippedDefaultHidden
        tests.expectEqual(hidden, Set([.cStick, .buttonZL, .buttonZR, .fastForward, .swapScreens]))
        let azaharVisible: Set<ControlOptionItem> = [
            .buttonA, .buttonB, .buttonX, .buttonY, .buttonL, .buttonR,
            .buttonStart, .buttonSelect, .dpad, .circlePad
        ]
        for item in azaharVisible {
            tests.expect(!hidden.contains(item), "\(item.rawValue) visible like Azahar")
        }
        tests.expect(!hidden.contains(.settings), "Settings/HOME stays visible")
        tests.expect(!hidden.contains(.quickSave), "Quick save stays visible")
        tests.expect(!hidden.contains(.quickLoad), "Quick load stays visible")
        tests.expect(hidden.contains(.buttonZL) && hidden.contains(.buttonZR), "ZL/ZR hidden like Azahar")
        tests.expect(hidden.contains(.cStick), "C-stick hidden like Azahar")
        tests.expect(hidden.contains(.swapScreens), "Swap hidden like Azahar")
        tests.expect(hidden.contains(.fastForward), "Fast-forward (Turbo slot) hidden like Azahar")
        tests.expect(!ControlOptionItem.settings.canToggleVisibility, "Settings cannot be hidden")
        tests.expect(ControlOptionItem.quickSave.canToggleVisibility, "Quick save is toggleable")
        tests.expect(!ControlOptionItem.allCases.contains(where: { $0.rawValue == "home" || $0.rawValue == "turbo" || $0.rawValue == "combo" }), "no Home/Turbo/Combo rows are introduced")
    }

    tests.test("app-only mapping: Settings=HOME, FF=Turbo, Swap=Swap; Quick keep fallback and margin anchors") {
        let ls = ControlLayoutProfile.standard(for: .landscape)
        let pt = ControlLayoutProfile.standard(for: .portrait)
        checkPlacement(ls, .settings, x: 0.5285, y: 0.8900, size: 0.08, label: "ls home")
        checkPlacement(pt, .settings, x: 0.5000, y: 0.8585, size: 0.08, label: "pt home")
        checkPlacement(ls, .fastForward, x: 0.6531, y: 0.90, size: 0.10, label: "ls turbo slot")
        checkPlacement(pt, .fastForward, x: 0.5030, y: 0.7431, size: 0.10, label: "pt turbo slot")
        checkPlacement(ls, .swapScreens, x: 0.3885, y: 0.89, size: 0.08, label: "ls swap slot")
        checkPlacement(pt, .swapScreens, x: 0.50, y: 0.6935, size: 0.08, label: "pt swap slot")
        tests.expectEqual(placement(ls, .quickSave).marginAnchor, .leadingLower)
        tests.expectEqual(placement(ls, .quickLoad).marginAnchor, .leadingUpper)
        tests.expectEqual(placement(pt, .quickSave).marginAnchor, .topTrailing)
        tests.expectEqual(placement(pt, .quickLoad).marginAnchor, .topLeading)
        tests.expectClose(placement(ls, .quickSave).size, 0.07, 0.0001, "quick size")
        tests.expectClose(placement(pt, .quickSave).size, 0.07, 0.0001, "quick size")
    }

    tests.test("migration: old Delta default moves once to Azahar; custom stays; new default idempotent") {
        let oldPt = ControlLayoutProfile.deltaSkinShippedDefault(for: .portrait)
        let oldLs = ControlLayoutProfile.deltaSkinShippedDefault(for: .landscape)
        tests.expect(!oldPt.isShippedDefault(for: .portrait), "old Delta portrait is not the new default")
        tests.expect(!oldLs.isShippedDefault(for: .landscape), "old Delta landscape is not the new default")
        tests.expectEqual(ControlLayoutProfile.migratingPreviousShippedDefault(oldPt, for: .portrait),
                          ControlLayoutProfile.standard(for: .portrait), "old portrait migrates")
        tests.expectEqual(ControlLayoutProfile.migratingPreviousShippedDefault(oldLs, for: .landscape),
                          ControlLayoutProfile.standard(for: .landscape), "old landscape migrates")
        var custom = oldPt
        var moved = custom.placement(for: .buttonA)
        moved.x += 0.05
        custom.setPlacement(moved, for: .buttonA)
        tests.expectEqual(ControlLayoutProfile.migratingPreviousShippedDefault(custom, for: .portrait),
                          custom, "a customised old profile is kept")
        let newDefault = ControlLayoutProfile.standard(for: .portrait)
        tests.expect(newDefault.isShippedDefault(for: .portrait))
        tests.expectEqual(ControlLayoutProfile.migratingPreviousShippedDefault(newDefault, for: .portrait),
                          newDefault, "migration is idempotent")
        // A profile that only stored a subset heals with the Azahar default + anchors.
        let partial = ControlLayoutProfile(placements: ["buttonA": newDefault.placement(for: .buttonA)])
        let healed = partial.withDefaultsFilled(for: .portrait)
        tests.expectEqual(healed.placement(for: .quickSave).marginAnchor, .some(.topTrailing))
        tests.expectEqual(healed.placement(for: .buttonB).x, newDefault.placement(for: .buttonB).x)
    }

    tests.test("Codable round-trip keeps margin anchors; an old profile without the key decodes as nil") {
        let standard = ControlLayoutProfile.standard(for: .portrait)
        guard let data = standard.encoded(),
              let decoded = ControlLayoutProfile.decode(data, orientation: .portrait) else {
            tests.fail("round trip failed"); return
        }
        tests.expectEqual(decoded.placement(for: .quickSave).marginAnchor, .some(.topTrailing))
        tests.expectEqual(decoded.placement(for: .quickLoad).marginAnchor, .some(.topLeading))
        let legacy = ControlLayoutProfile.deltaSkinShippedDefault(for: .portrait)
        guard let legacyData = legacy.encoded(),
              let legacyDecoded = ControlLayoutProfile.decode(legacyData, orientation: .portrait) else {
            tests.fail("legacy decode failed"); return
        }
        tests.expectNil(legacyDecoded.placement(for: .quickSave).marginAnchor, "old JSON has no anchor")
    }

    tests.test("clearing margin anchors keeps the in-content fallback and drops only the anchor") {
        let standard = ControlLayoutProfile.standard(for: .portrait)
        let cleared = standard.clearingMarginAnchors()
        let quick = cleared.placement(for: .quickSave)
        tests.expectNil(quick.marginAnchor)
        tests.expectClose(quick.x, standard.placement(for: .quickSave).x, 0.0001, "fallback x kept")
        tests.expectClose(quick.y, standard.placement(for: .quickSave).y, 0.0001, "fallback y kept")
        tests.expectEqual(cleared.placement(for: .buttonA), standard.placement(for: .buttonA))
    }

    tests.test("centeredDefault (app controls over a skin) keeps anchors and centres the cluster") {
        let centered = ControlLayoutProfile.centeredDefault(for: .portrait)
        tests.expectEqual(centered.placement(for: .quickSave).marginAnchor, .some(.topTrailing))
        let xs = centered.placements.values.map(\.x)
        let ys = centered.placements.values.map(\.y)
        tests.expectClose((xs.min()! + xs.max()!) / 2, 0.5, 0.02, "cluster x centre")
        tests.expectClose((ys.min()! + ys.max()!) / 2, 0.5, 0.02, "cluster y centre")
    }

    tests.test("default visible controls fit and do not materially overlap on A/B content boxes") {
        // (name, full window, content insets top/leading/bottom/trailing, content size)
        let containers: [(String, CGSize, (CGFloat, CGFloat, CGFloat, CGFloat), CGSize)] = [
            ("A portrait", CGSize(width: 375, height: 812), (44, 0, 34, 0), CGSize(width: 375, height: 734)),
            ("B portrait", CGSize(width: 430, height: 932), (59, 0, 34, 0), CGSize(width: 430, height: 839)),
            ("A landscape", CGSize(width: 812, height: 375), (0, 44, 21, 44), CGSize(width: 724, height: 354)),
            ("B landscape", CGSize(width: 932, height: 430), (0, 59, 21, 59), CGSize(width: 814, height: 410))
        ]
        for (name, full, insets, container) in containers {
            let orientation: ControlLayoutOrientation = container.width > container.height ? .landscape : .portrait
            let profile = ControlLayoutProfile.standard(for: orientation)
            let content = contentStage(full: full, top: insets.0, leading: insets.1,
                                       bottom: insets.2, trailing: insets.3)
            let origin = content.rect.origin
            let short = ControlLayoutMetrics.sizeReferenceShortSide(for: container)
            var rects: [(ControlElement, CGRect)] = []
            for element in visibleDefaultElements {
                let p = placement(profile, element)
                var r: CGRect
                if let anchor = p.marginAnchor {
                    let diameter = max(short * CGFloat(p.size), ControlElement.minimumDiameter)
                    let resolved = ControlMarginLayout.frame(for: anchor, diameter: diameter, content: content)
                    tests.expect(resolved.isInMargin, "\(name) \(element.rawValue) in margin")
                    r = CGRect(x: resolved.center.x - diameter / 2, y: resolved.center.y - diameter / 2,
                               width: diameter, height: diameter)
                    tests.expect(r.minX >= 0 && r.maxX <= full.width && r.minY >= 0 && r.maxY <= full.height,
                                 "\(name) \(element.rawValue) in window: \(r)")
                    if anchor == .topLeading || anchor == .topTrailing {
                        tests.expect(r.maxY <= content.rect.minY + 0.01, "\(name) quick in top band")
                    } else if anchor == .leadingUpper || anchor == .leadingLower {
                        tests.expect(r.maxX <= content.rect.minX + 0.01, "\(name) quick in leading strip")
                    } else {
                        tests.expect(r.minX >= content.rect.maxX - 0.01, "\(name) quick in trailing strip")
                    }
                } else {
                    r = controlRect(element, p, in: container).offsetBy(dx: origin.x, dy: origin.y)
                    tests.expect(r.minX >= -0.5 && r.minY >= -0.5 && r.maxX <= full.width + 0.5 && r.maxY <= full.height + 0.5,
                                 "\(name) \(element.rawValue) inside content: \(r)")
                }
                rects.append((element, r))
            }
            for i in 0..<rects.count {
                for j in (i + 1)..<rects.count {
                    let ov = materialOverlap(rects[i], rects[j])
                    // B landscape's Start/Settings/Select squares are 0.24 pt
                    // adjacent because our content box is slightly wider than
                    // Azahar's 932x430 reference; allow a sub-point touch only.
                    // Face-button pairs are compared as round faces (see
                    // materialOverlap): Azahar's diagonal cluster has slightly
                    // overlapping bounding boxes but no visible overlap.
                    tests.expect(ov <= 0.75,
                                 "\(name) overlap \(rects[i].0.rawValue)/\(rects[j].0.rawValue) = \(ov) pt")
                }
            }
            // D-pad cross and Circle Pad stay inside the content box (window coords).
            let arms = ControlLayoutProfile.dpadDirections.map { placement(profile, $0) }
            let cx = arms.map(\.x).reduce(0, +) / 4 * Double(container.width) + Double(origin.x)
            let cy = arms.map(\.y).reduce(0, +) / 4 * Double(container.height) + Double(origin.y)
            let arm = arms.map(\.size).reduce(0, +) / 4 * Double(short)
            let halfSpan = arm
            tests.expect(cx - halfSpan >= -0.5 && cx + halfSpan <= Double(full.width) + 0.5,
                         "\(name) D-pad x inside")
            tests.expect(cy - halfSpan >= -0.5 && cy + halfSpan <= Double(full.height) + 0.5,
                         "\(name) D-pad y inside")
            let circle = controlRect(.circlePad, placement(profile, .circlePad), in: container)
                .offsetBy(dx: origin.x, dy: origin.y)
            tests.expect(circle.minX >= -0.5 && circle.maxX <= full.width + 0.5
                         && circle.minY >= -0.5 && circle.maxY <= full.height + 0.5,
                         "\(name) Circle Pad inside")
        }
    }
    tests.test("margin anchors: portrait inward beside the sensor; landscape both in the leading strip above/below the sensor") {
        // The sensor bands model the physical housing in the current orientation:
        // A notch x 83..292 in portrait / y 83..292 in landscape; B island
        // x 152..278 in portrait / y 152..278 in landscape. Quick buttons must
        // clear them with a gap, sit in the margin, stay out of the corners and
        // keep at least 40 pt from the top/bottom window edges.
        let cases: [(String, CGSize, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, Bool)] = [
            ("A portrait", CGSize(width: 375, height: 812), 44, 0, 34, 0, 83, 292, false),
            ("B portrait", CGSize(width: 430, height: 932), 59, 0, 34, 0, 152, 278, false),
            ("A landscape", CGSize(width: 812, height: 375), 0, 44, 21, 44, 83, 292, true),
            ("B landscape", CGSize(width: 932, height: 430), 0, 59, 21, 59, 152, 278, true)
        ]
        for (name, full, top, leading, bottom, trailing, sensorMin, sensorMax, isLandscape) in cases {
            let content = contentStage(full: full, top: top, leading: leading, bottom: bottom, trailing: trailing)
            let orientation: ControlLayoutOrientation = isLandscape ? .landscape : .portrait
            let profile = ControlLayoutProfile.standard(for: orientation)
            let short = ControlLayoutMetrics.sizeReferenceShortSide(for: content.size)
            for element in [ControlElement.quickLoad, .quickSave] {
                let p = placement(profile, element)
                guard let anchor = p.marginAnchor else { tests.fail("\(name) \(element.rawValue) anchor"); continue }
                let diameter = max(short * CGFloat(p.size), ControlElement.minimumDiameter)
                let resolved = ControlMarginLayout.frame(for: anchor, diameter: diameter, content: content)
                tests.expect(resolved.isInMargin, "\(name) \(element.rawValue) resolves in margin")
                let rect = CGRect(x: resolved.center.x - diameter / 2, y: resolved.center.y - diameter / 2,
                                  width: diameter, height: diameter)
                tests.expect(rect.minX >= 0 && rect.maxX <= full.width && rect.minY >= 0 && rect.maxY <= full.height,
                             "\(name) \(element.rawValue) inside window: \(rect)")
                if !isLandscape {
                    let isLoad = element == .quickLoad
                    tests.expectEqual(anchor, isLoad ? .topLeading : .topTrailing)
                    let cx = resolved.center.x / full.width
                    tests.expect(cx >= 0.14 && cx <= 0.18 || cx >= 0.82 && cx <= 0.86,
                                 "\(name) \(element.rawValue) x centre inward (~16%/84%): \(cx)")
                    tests.expect(isLoad ? (cx >= 0.14 && cx <= 0.18) : (cx >= 0.82 && cx <= 0.86),
                                 "\(name) \(element.rawValue) on its side of the sensor")
                    tests.expect(rect.maxY <= content.rect.minY + 0.01,
                                 "\(name) \(element.rawValue) sits in top band: \(rect)")
                    tests.expect(isLoad ? rect.maxX <= sensorMin - 4 : rect.minX >= sensorMax + 4,
                                 "\(name) \(element.rawValue) clears the sensor housing: \(rect) vs \(sensorMin)..\(sensorMax)")
                    // Inward, not hugging the top corners.
                    tests.expect(rect.minX >= 4 && rect.maxX <= full.width - 4 && rect.minY >= 4,
                                 "\(name) \(element.rawValue) is not in a corner: \(rect)")
                } else {
                    let isLoad = element == .quickLoad
                    tests.expectEqual(anchor, isLoad ? .leadingUpper : .leadingLower)
                    tests.expect(rect.maxX <= content.rect.minX + 0.01,
                                 "\(name) \(element.rawValue) in leading strip: \(rect) vs content left \(content.rect.minX)")
                    let cy = resolved.center.y / full.height
                    tests.expect(isLoad ? (cy >= 0.14 && cy <= 0.18) : (cy >= 0.82 && cy <= 0.86),
                                 "\(name) \(element.rawValue) in upper/lower quarter (~16%/84%): \(cy)")
                    tests.expect(isLoad ? rect.maxY <= sensorMin - 4 : rect.minY >= sensorMax + 4,
                                 "\(name) \(element.rawValue) clears the sensor housing: \(rect) vs \(sensorMin)..\(sensorMax)")
                    // Not hugging the top/bottom window corners.
                    tests.expect(rect.minY >= 40 && rect.maxY <= full.height - 40,
                                 "\(name) \(element.rawValue) is not in a corner: \(rect)")
                }
            }
        }
    }

    tests.test("margin fallback: no-notch and iPad keep quick buttons inside content without overlapping") {
        let cases: [(String, CGSize, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            ("no-notch portrait", CGSize(width: 375, height: 667), 0, 0, 0, 0),
            ("no-notch landscape", CGSize(width: 812, height: 375), 0, 0, 0, 0),
            ("iPad portrait", CGSize(width: 768, height: 1024), 24, 0, 20, 0),
            ("iPad landscape", CGSize(width: 1024, height: 768), 0, 0, 20, 0)
        ]
        for (name, full, top, leading, bottom, trailing) in cases {
            let content = contentStage(full: full, top: top, leading: leading, bottom: bottom, trailing: trailing)
            let orientation: ControlLayoutOrientation = full.width > full.height ? .landscape : .portrait
            let profile = ControlLayoutProfile.standard(for: orientation)
            let short = ControlLayoutMetrics.sizeReferenceShortSide(for: content.size)
            // The Azahar table (with the 430 pt iPad size cap) must stay inside
            // the content box and non-overlapping on these fallback devices too.
            let nonQuick = visibleDefaultElements.filter { $0 != .quickSave && $0 != .quickLoad }
            let nonQuickRects = nonQuick.map { element -> (ControlElement, CGRect) in
                let r = controlRect(element, placement(profile, element), in: content.size)
                    .offsetBy(dx: content.rect.minX, dy: content.rect.minY)
                return (element, r)
            }
            for (element, r) in nonQuickRects {
                tests.expect(content.rect.insetBy(dx: -0.5, dy: -0.5).contains(r),
                             "\(name) \(element.rawValue) fits content: \(r)")
            }
            for i in 0..<nonQuickRects.count {
                for j in (i + 1)..<nonQuickRects.count {
                    let ov = materialOverlap(nonQuickRects[i], nonQuickRects[j])
                    tests.expect(ov <= 0.75,
                                 "\(name) overlap \(nonQuickRects[i].0.rawValue)/\(nonQuickRects[j].0.rawValue) = \(ov) pt")
                }
            }
            for element in [ControlElement.quickSave, .quickLoad] {
                let p = placement(profile, element)
                guard let anchor = p.marginAnchor else { continue }
                let diameter = max(short * CGFloat(p.size), ControlElement.minimumDiameter)
                let resolved = ControlMarginLayout.frame(for: anchor, diameter: diameter, content: content)
                tests.expect(!resolved.isInMargin, "\(name) \(element.rawValue) falls back inside content")
                let rect = CGRect(x: resolved.center.x - diameter / 2, y: resolved.center.y - diameter / 2,
                                  width: diameter, height: diameter)
                tests.expect(content.rect.contains(rect), "\(name) fallback inside content: \(rect)")
                for other in visibleDefaultElements where other != element && other != .quickSave && other != .quickLoad {
                    let otherRect = controlRect(other, placement(profile, other), in: content.size)
                                     .offsetBy(dx: content.rect.minX, dy: content.rect.minY)
                    tests.expect(overlap(rect, otherRect) <= 0.75,
                                 "\(name) fallback \(element.rawValue) overlaps \(other.rawValue) by \(overlap(rect, otherRect)) pt")
                }
            }
        }
    }
    runControlEditGeometryTests()
}

// MARK: - Edit layout geometry (0.6.3)

private func editGeometry(full: CGSize,
                          top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat,
                          skin: Bool) -> ControlEditGeometry {
    let content = GameViewContentStage(fullSize: full, top: top, leading: leading,
                                       bottom: bottom, trailing: trailing)
    return ControlEditGeometry.make(content: content, skinArtworkActive: skin)
}

private func editTarget(_ point: CGPoint,
                        profile: ControlLayoutProfile,
                        geometry: ControlEditGeometry) -> ControlEditDragTarget? {
    geometry.hitTest(point, profile: profile, isVisible: { _ in true }, sizeScale: 1)
}

func runControlEditGeometryTests() {
    let bLandscape = (full: CGSize(width: 932, height: 430), top: 0.0, leading: 59.0, bottom: 21.0, trailing: 59.0)

    tests.test("edit geometry: stock canvas is the content box; whole-skin canvas is the full window") {
        let stock = editGeometry(full: bLandscape.full, top: bLandscape.top, leading: bLandscape.leading,
                                 bottom: bLandscape.bottom, trailing: bLandscape.trailing, skin: false)
        let skin = editGeometry(full: bLandscape.full, top: bLandscape.top, leading: bLandscape.leading,
                                bottom: bLandscape.bottom, trailing: bLandscape.trailing, skin: true)
        tests.expectEqual(stock.container, CGRect(x: 59, y: 0, width: 814, height: 409))
        tests.expectEqual(skin.container, CGRect(origin: .zero, size: bLandscape.full))
        let profile = ControlLayoutProfile.standard(for: .landscape)
        let stockA = stock.itemFrame(for: .buttonA, profile: profile, sizeScale: 1)
        let skinA = skin.itemFrame(for: .buttonA, profile: profile, sizeScale: 1)
        // Runtime container = content box for stock; full window for a skin.
        tests.expectClose(Double(stockA.frame.center.x), 59 + 0.9554 * 814, 0.05, "stock A x")
        tests.expectClose(Double(stockA.frame.center.y), 0.675 * 409, 0.05, "stock A y")
        tests.expectClose(Double(skinA.frame.center.x), 0.9554 * 932, 0.05, "skin A x")
        tests.expectClose(Double(skinA.frame.center.y), 0.675 * 430, 0.05, "skin A y")
        // The old editor drew stock controls at full-window normalized positions;
        // that is > 10 pt away from where the runtime overlay really draws them.
        tests.expect(abs(stockA.frame.center.x - 0.9554 * 932) > 10,
                     "stock A is not at the full-window-normalised position")
        let runtimeA = stock.runtimeCenter(for: profile.placement(for: .buttonA))
        tests.expectClose(Double(runtimeA.x), Double(stockA.frame.center.x), 0.001, "runtime A x == editor A x")
        tests.expectClose(Double(runtimeA.y), Double(stockA.frame.center.y), 0.001, "runtime A y == editor A y")
        // Anchored Quick stays at the safe-area anchor in both modes.
        let stockQuick = stock.itemFrame(for: .quickLoad, profile: profile, sizeScale: 1)
        let skinQuick = skin.itemFrame(for: .quickLoad, profile: profile, sizeScale: 1)
        tests.expect(stockQuick.isAnchored && skinQuick.isAnchored, "Quick stays margin-anchored")
        let diameter = max(ControlLayoutMetrics.sizeReferenceShortSide(for: stock.content.size)
                           * CGFloat(profile.placement(for: .quickLoad).size),
                           ControlElement.minimumDiameter)
        let anchor = ControlMarginLayout.frame(for: .leadingUpper, diameter: diameter, content: stock.content)
        tests.expect(anchor.isInMargin, "landscape Quick sits in the leading strip")
        tests.expectClose(Double(stockQuick.frame.center.x), Double(anchor.center.x), 0.001, "stock quick x")
        tests.expectClose(Double(stockQuick.frame.center.y), Double(anchor.center.y), 0.001, "stock quick y")
        tests.expectClose(Double(skinQuick.frame.center.x), Double(anchor.center.x), 0.001, "skin quick x")
        tests.expectClose(Double(skinQuick.frame.center.y), Double(anchor.center.y), 0.001, "skin quick y")
        tests.expect(stockQuick.frame.bounds.maxX <= stock.content.rect.minX + 0.01,
                     "stock Quick is in the safe-area leading strip")
        tests.expect(skinQuick.frame.bounds.maxX <= skin.content.rect.minX + 0.01,
                     "skin Quick stays in the safe-area leading strip")
    }

    tests.test("edit drag round-trip: anchored Quick preview == saved placement == runtime position") {
        let geo = editGeometry(full: bLandscape.full, top: bLandscape.top, leading: bLandscape.leading,
                               bottom: bLandscape.bottom, trailing: bLandscape.trailing, skin: false)
        let profile = ControlLayoutProfile.standard(for: .landscape)
        let quickFrame = geo.itemFrame(for: .quickLoad, profile: profile, sizeScale: 1)
        let target = editTarget(quickFrame.frame.center, profile: profile, geometry: geo)
        guard case .control(let element, let base, _, let anchored)? = target else {
            tests.fail("hit test missed the Quick anchor"); return
        }
        tests.expectEqual(element, .quickLoad)
        tests.expect(anchored, "Quick is anchored before the drag")
        tests.expectClose(Double(base.x), Double(quickFrame.frame.center.x), 0.001, "Quick base == runtime anchor")
        tests.expectClose(Double(base.x), 29.5, 0.05, "Quick anchor x (leading strip centre)")
        tests.expectClose(Double(base.y), 68.8, 0.05, "Quick anchor y (16% of the window height)")
        // Drag into the picture: the anchor detaches and the preview is inside
        // the content box the runtime uses for non-anchored controls.
        let preview = geo.previewCenter(for: target!, delta: CGSize(width: 300, height: 120))
        tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(preview),
                     "preview clamped inside the runtime container")
        let moved = profile.moving(.quickLoad, toNormalized: geo.normalizedPoint(forFullWindowCenter: preview))
        let movedPlacement = moved.placement(for: .quickLoad)
        tests.expectNil(movedPlacement.marginAnchor, "dragging a Quick clears its margin anchor")
        tests.expectEqual(moved.placement(for: .quickSave).marginAnchor,
                          profile.placement(for: .quickSave).marginAnchor,
                          "the untouched Quick keeps its anchor")
        let runtime = geo.runtimeCenter(for: movedPlacement)
        tests.expectClose(Double(runtime.x), Double(preview.x), 0.05, "runtime x == preview x")
        tests.expectClose(Double(runtime.y), Double(preview.y), 0.05, "runtime y == preview y")
        let reopened = geo.itemFrame(for: .quickLoad, profile: moved, sizeScale: 1)
        tests.expect(!reopened.isAnchored, "re-entering edit shows the detached Quick")
        tests.expectClose(Double(reopened.frame.center.x), Double(preview.x), 0.05, "reopened x == preview x")
        tests.expectClose(Double(reopened.frame.center.y), Double(preview.y), 0.05, "reopened y == preview y")
        // A tiny drag from the margin clamps to the content-box edge, and that
        // clamped point is what is saved and drawn after Done.
        let small = geo.previewCenter(for: target!, delta: CGSize(width: 10, height: 0))
        let diameter = quickFrame.frame.diameter
        tests.expectClose(Double(small.x), 59 + Double(diameter) / 2, 0.1,
                          "tiny drag from the margin clamps to the content edge")
        let smallMoved = profile.moving(.quickLoad,
                                        toNormalized: geo.normalizedPoint(forFullWindowCenter: small))
        let smallRuntime = geo.runtimeCenter(for: smallMoved.placement(for: .quickLoad))
        tests.expectClose(Double(smallRuntime.x), Double(small.x), 0.05, "clamped drop round-trips x")
        tests.expectClose(Double(smallRuntime.y), Double(small.y), 0.05, "clamped drop round-trips y")
    }

    tests.test("edit drag round-trip: anchored Quick in a whole-skin full-window canvas and in portrait") {
        let cases: [(name: String, full: CGSize, insets: (CGFloat, CGFloat, CGFloat, CGFloat), skin: Bool, orientation: ControlLayoutOrientation, anchor: CGPoint, delta: CGSize)] = [
            // Skin landscape: editor container is the whole 932x430 window, but the
            // Quick anchor is still the safe-area leading strip (29.5, 68.8).
            ("B landscape skin", CGSize(width: 932, height: 430), (0, 59, 21, 59), true, .landscape,
             CGPoint(x: 29.5, y: 68.8), CGSize(width: 300, height: 120)),
            // Portrait notch: anchor in the top band at 16% width; drag into the
            // content box and save container-relative coordinates.
            ("B portrait stock", CGSize(width: 430, height: 932), (59, 0, 34, 0), false, .portrait,
             CGPoint(x: 68.8, y: 29.5), CGSize(width: 120, height: 200))
        ]
        for item in cases {
            let geo = editGeometry(full: item.full, top: item.insets.0, leading: item.insets.1,
                                   bottom: item.insets.2, trailing: item.insets.3, skin: item.skin)
            let profile = ControlLayoutProfile.standard(for: item.orientation)
            let target = editTarget(item.anchor, profile: profile, geometry: geo)
            guard case .control(let element, let base, _, let anchored)? = target else {
                tests.fail("\(item.name): hit test missed the anchored Quick"); continue
            }
            tests.expectEqual(element, .quickLoad)
            tests.expect(anchored, "\(item.name): Quick starts anchored")
            tests.expectClose(Double(base.x), Double(item.anchor.x), 0.05, "\(item.name): anchor x")
            tests.expectClose(Double(base.y), Double(item.anchor.y), 0.05, "\(item.name): anchor y")
            tests.expect(base.x < geo.content.rect.minX || base.y < geo.content.rect.minY,
                         "\(item.name): anchor sits in the safe-area margin outside the content box")
            let preview = geo.previewCenter(for: target!, delta: item.delta)
            tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(preview),
                         "\(item.name): preview clamped inside the runtime container")
            let moved = profile.moving(.quickLoad,
                                       toNormalized: geo.normalizedPoint(forFullWindowCenter: preview))
            let placement = moved.placement(for: .quickLoad)
            tests.expectNil(placement.marginAnchor, "\(item.name): drag clears the anchor")
            let runtime = geo.runtimeCenter(for: placement)
            tests.expectClose(Double(runtime.x), Double(preview.x), 0.05, "\(item.name): runtime x == preview x")
            tests.expectClose(Double(runtime.y), Double(preview.y), 0.05, "\(item.name): runtime y == preview y")
            let reopened = geo.itemFrame(for: .quickLoad, profile: moved, sizeScale: 1)
            tests.expect(!reopened.isAnchored, "\(item.name): reopened Quick is not anchored")
            tests.expectClose(Double(reopened.frame.center.x), Double(preview.x), 0.05, "\(item.name): reopened x")
            tests.expectClose(Double(reopened.frame.center.y), Double(preview.y), 0.05, "\(item.name): reopened y")
            // The other Quick button keeps its anchor and stays at the runtime anchor.
            let other = geo.itemFrame(for: .quickSave, profile: moved, sizeScale: 1)
            tests.expect(other.isAnchored, "\(item.name): untouched Quick stays anchored")
            let otherRuntime = ControlMarginLayout.frame(
                for: profile.placement(for: .quickSave).marginAnchor!,
                diameter: other.frame.diameter,
                content: geo.content
            )
            tests.expectClose(Double(other.frame.center.x), Double(otherRuntime.center.x), 0.001,
                              "\(item.name): untouched Quick x at runtime anchor")
            tests.expectClose(Double(other.frame.center.y), Double(otherRuntime.center.y), 0.001,
                              "\(item.name): untouched Quick y at runtime anchor")
        }
    }

    tests.test("edit drag round-trip: normal control preview == Done == re-entry for stock/skin, portrait/landscape, notch/no-notch") {
        let cases: [(name: String, full: CGSize, insets: (CGFloat, CGFloat, CGFloat, CGFloat), skin: Bool, orientation: ControlLayoutOrientation)] = [
            ("A portrait stock", CGSize(width: 375, height: 812), (44, 0, 34, 0), false, .portrait),
            ("B portrait stock", CGSize(width: 430, height: 932), (59, 0, 34, 0), false, .portrait),
            ("A landscape stock", CGSize(width: 812, height: 375), (0, 44, 21, 44), false, .landscape),
            ("B landscape stock", CGSize(width: 932, height: 430), (0, 59, 21, 59), false, .landscape),
            ("no-notch portrait stock", CGSize(width: 375, height: 667), (0, 0, 0, 0), false, .portrait),
            ("B portrait skin", CGSize(width: 430, height: 932), (59, 0, 34, 0), true, .portrait),
            ("B landscape skin", CGSize(width: 932, height: 430), (0, 59, 21, 59), true, .landscape),
            ("iPad landscape skin", CGSize(width: 1024, height: 768), (0, 0, 20, 0), true, .landscape)
        ]
        for item in cases {
            let geo = editGeometry(full: item.full, top: item.insets.0, leading: item.insets.1,
                                   bottom: item.insets.2, trailing: item.insets.3, skin: item.skin)
            let profile = ControlLayoutProfile.standard(for: item.orientation)
            let baseItem = geo.itemFrame(for: .buttonA, profile: profile, sizeScale: 1)
            let target = editTarget(baseItem.frame.center, profile: profile, geometry: geo)
            guard case .control(let hitElement, _, _, let anchored)? = target else {
                tests.fail("\(item.name): hit test missed A"); continue
            }
            tests.expectEqual(hitElement, .buttonA)
            tests.expect(!anchored)
            let preview = geo.previewCenter(for: target!, delta: CGSize(width: -120, height: -80))
            tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(preview),
                         "\(item.name): preview clamped inside the runtime container")
            let moved = profile.moving(.buttonA,
                                       toNormalized: geo.normalizedPoint(forFullWindowCenter: preview))
            let placement = moved.placement(for: .buttonA)
            let runtime = geo.runtimeCenter(for: placement)
            tests.expectClose(Double(runtime.x), Double(preview.x), 0.05, "\(item.name): runtime x == preview x")
            tests.expectClose(Double(runtime.y), Double(preview.y), 0.05, "\(item.name): runtime y == preview y")
            let reopened = geo.itemFrame(for: .buttonA, profile: moved, sizeScale: 1)
            tests.expectClose(Double(reopened.frame.center.x), Double(preview.x), 0.05, "\(item.name): reopened x")
            tests.expectClose(Double(reopened.frame.center.y), Double(preview.y), 0.05, "\(item.name): reopened y")
            // The runtime overlay formula (container origin + normalized * size)
            // gives exactly the same point after Done.
            let overlayX = geo.container.minX + placement.x * geo.container.width
            let overlayY = geo.container.minY + placement.y * geo.container.height
            tests.expectClose(Double(overlayX), Double(preview.x), 0.05, "\(item.name): overlay x")
            tests.expectClose(Double(overlayY), Double(preview.y), 0.05, "\(item.name): overlay y")
            // Untouched Quick anchors stay anchored and unchanged.
            let untouchedQuick = geo.itemFrame(for: .quickSave, profile: moved, sizeScale: 1)
            tests.expect(untouchedQuick.isAnchored, "\(item.name): untouched Quick keeps its anchor")
            tests.expectEqual(moved.placement(for: .quickSave).marginAnchor,
                              profile.placement(for: .quickSave).marginAnchor)
        }
    }

    tests.test("edit drag round-trip: D-pad cross moves as one group; preview == saved == re-entry") {
        let cases: [(name: String, full: CGSize, insets: (CGFloat, CGFloat, CGFloat, CGFloat), skin: Bool, orientation: ControlLayoutOrientation)] = [
            ("A portrait stock", CGSize(width: 375, height: 812), (44, 0, 34, 0), false, .portrait),
            ("B landscape stock", CGSize(width: 932, height: 430), (0, 59, 21, 59), false, .landscape),
            ("B landscape skin", CGSize(width: 932, height: 430), (0, 59, 21, 59), true, .landscape)
        ]
        for item in cases {
            let geo = editGeometry(full: item.full, top: item.insets.0, leading: item.insets.1,
                                   bottom: item.insets.2, trailing: item.insets.3, skin: item.skin)
            let profile = ControlLayoutProfile.standard(for: item.orientation)
            let group = geo.dpadFrame(profile: profile, sizeScale: 1)
            let target = editTarget(group.center, profile: profile, geometry: geo)
            guard case .dpad(let base, let span)? = target else {
                tests.fail("\(item.name): hit test missed the D-pad"); continue
            }
            tests.expectClose(Double(base.x), Double(group.center.x), 0.001, "\(item.name): dpad base x")
            tests.expectClose(Double(base.y), Double(group.center.y), 0.001, "\(item.name): dpad base y")
            tests.expectClose(Double(span), Double(group.span), 0.001, "\(item.name): dpad span")
            let preview = geo.previewCenter(for: target!, delta: CGSize(width: 60, height: -40))
            tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(preview),
                         "\(item.name): dpad preview inside container")
            let moved = profile.moving(.dpadUp,
                                       toNormalized: geo.normalizedPoint(forFullWindowCenter: preview))
            let reopened = geo.dpadFrame(profile: moved, sizeScale: 1)
            tests.expectClose(Double(reopened.center.x), Double(preview.x), 0.05, "\(item.name): dpad x")
            tests.expectClose(Double(reopened.center.y), Double(preview.y), 0.05, "\(item.name): dpad y")
            let dx = moved.dpadGroupCenterNormalized.x - profile.dpadGroupCenterNormalized.x
            let dy = moved.dpadGroupCenterNormalized.y - profile.dpadGroupCenterNormalized.y
            for element in ControlLayoutProfile.dpadDirections {
                let before = profile.placement(for: element)
                let after = moved.placement(for: element)
                tests.expectClose(after.x - before.x, Double(dx), 0.0001, "\(item.name) \(element.rawValue) dx")
                tests.expectClose(after.y - before.y, Double(dy), 0.0001, "\(item.name) \(element.rawValue) dy")
            }
            // A drag far past the edge clamps inside the container and still round-trips.
            let clamped = geo.previewCenter(for: target!, delta: CGSize(width: 5000, height: 5000))
            tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(clamped),
                         "\(item.name): far D-pad drag is clamped")
            let clampedMoved = profile.moving(.dpadUp,
                                              toNormalized: geo.normalizedPoint(forFullWindowCenter: clamped))
            let clampedFrame = geo.dpadFrame(profile: clampedMoved, sizeScale: 1)
            tests.expectClose(Double(clampedFrame.center.x), Double(clamped.x), 0.05, "\(item.name): clamped dpad x")
            tests.expectClose(Double(clampedFrame.center.y), Double(clamped.y), 0.05, "\(item.name): clamped dpad y")
        }
    }

    tests.test("edit done: untouched Quick anchors survive; only a dragged Quick loses its anchor") {
        let geometry = editGeometry(full: CGSize(width: 430, height: 932), top: 59, leading: 0,
                                    bottom: 34, trailing: 0, skin: false)
        let profile = ControlLayoutProfile.standard(for: .portrait)
        let movedA = profile.moving(.buttonA, toNormalized: CGPoint(x: 0.5, y: 0.5))
        tests.expectEqual(movedA.placement(for: .quickSave).marginAnchor, .some(.topTrailing))
        tests.expectEqual(movedA.placement(for: .quickLoad).marginAnchor, .some(.topLeading))
        let movedQuick = profile.moving(.quickSave, toNormalized: CGPoint(x: 0.5, y: 0.5))
        tests.expectNil(movedQuick.placement(for: .quickSave).marginAnchor)
        tests.expectEqual(movedQuick.placement(for: .quickLoad).marginAnchor, .some(.topLeading))
        let anchor = geometry.itemFrame(for: .quickLoad, profile: movedQuick, sizeScale: 1)
        tests.expect(anchor.isAnchored, "the untouched Quick still resolves to its margin anchor")
        let diameter = max(ControlLayoutMetrics.sizeReferenceShortSide(for: geometry.content.size)
                           * CGFloat(movedQuick.placement(for: .quickLoad).size),
                           ControlElement.minimumDiameter)
        let resolved = ControlMarginLayout.frame(for: .topLeading, diameter: diameter,
                                                 content: geometry.content)
        tests.expectClose(Double(anchor.frame.center.x), Double(resolved.center.x), 0.001)
        tests.expectClose(Double(anchor.frame.center.y), Double(resolved.center.y), 0.001)
    }

    tests.test("edit geometry: margin-anchored Quick uses no-notch/iPad fallback positions in both modes") {
        let cases: [(name: String, full: CGSize, insets: (CGFloat, CGFloat, CGFloat, CGFloat), orientation: ControlLayoutOrientation)] = [
            ("no-notch portrait", CGSize(width: 375, height: 667), (0, 0, 0, 0), .portrait),
            ("iPad landscape", CGSize(width: 1024, height: 768), (0, 0, 20, 0), .landscape)
        ]
        for item in cases {
            let stock = editGeometry(full: item.full, top: item.insets.0, leading: item.insets.1,
                                     bottom: item.insets.2, trailing: item.insets.3, skin: false)
            let skin = editGeometry(full: item.full, top: item.insets.0, leading: item.insets.1,
                                    bottom: item.insets.2, trailing: item.insets.3, skin: true)
            let profile = ControlLayoutProfile.standard(for: item.orientation)
            let anchor = profile.placement(for: .quickSave).marginAnchor!
            let diameter = max(ControlLayoutMetrics.sizeReferenceShortSide(for: stock.content.size)
                               * CGFloat(profile.placement(for: .quickSave).size),
                               ControlElement.minimumDiameter)
            let resolved = ControlMarginLayout.frame(for: anchor, diameter: diameter, content: stock.content)
            tests.expect(!resolved.isInMargin, "\(item.name): Quick falls back inside content")
            for (mode, geo) in [("stock", stock), ("skin", skin)] {
                let frame = geo.itemFrame(for: .quickSave, profile: profile, sizeScale: 1)
                tests.expect(frame.isAnchored, "\(item.name) \(mode): anchor kept")
                tests.expectClose(Double(frame.frame.center.x), Double(resolved.center.x), 0.001,
                                  "\(item.name) \(mode): fallback Quick x")
                tests.expectClose(Double(frame.frame.center.y), Double(resolved.center.y), 0.001,
                                  "\(item.name) \(mode): fallback Quick y")
                tests.expect(geo.container.insetBy(dx: -0.01, dy: -0.01).contains(frame.frame.center),
                             "\(item.name) \(mode): fallback anchor inside the runtime container")
            }
        }
    }

    // MARK: Skin-drawn Quick chips suppression (custom+skin dedupe)

    tests.test("skin Quick chips: an anchored app Quick is always owned by the app") {
        for orientation in [ControlLayoutOrientation.portrait, .landscape] {
            let standard = ControlLayoutProfile.standard(for: orientation)
            for element in [ControlElement.quickSave, .quickLoad] {
                tests.expect(standard.suppressesSkinQuickChip(element, showTouchControls: false),
                             "\(orientation) \(element.rawValue): anchored Quick suppresses the skin chip with controls hidden")
                tests.expect(standard.suppressesSkinQuickChip(element, showTouchControls: true),
                             "\(orientation) \(element.rawValue): anchored Quick suppresses the skin chip with controls shown")
            }
            tests.expect(!standard.suppressesSkinQuickChip(.buttonA, showTouchControls: true),
                         "non-Quick controls are never skin Quick chips")
            tests.expect(!standard.suppressesSkinQuickChip(.settings, showTouchControls: false))
        }
    }

    tests.test("skin Quick chips: anchorless custom Quick is suppressed only while controls are shown") {
        for orientation in [ControlLayoutOrientation.portrait, .landscape] {
            let standard = ControlLayoutProfile.standard(for: orientation)
            let anchorless = standard.moving(.quickSave, toNormalized: CGPoint(x: 0.5, y: 0.5))
                .moving(.quickLoad, toNormalized: CGPoint(x: 0.25, y: 0.75))
            tests.expectNil(anchorless.placement(for: .quickSave).marginAnchor)
            tests.expectNil(anchorless.placement(for: .quickLoad).marginAnchor)
            for element in [ControlElement.quickSave, .quickLoad] {
                tests.expect(!anchorless.suppressesSkinQuickChip(element, showTouchControls: false),
                             "\(orientation) \(element.rawValue): anchorless Quick with controls hidden leaves the skin chip visible")
                tests.expect(anchorless.suppressesSkinQuickChip(element, showTouchControls: true),
                             "\(orientation) \(element.rawValue): anchorless Quick with controls shown suppresses the skin chip")
            }
            // A profile with only one Quick dragged loses only that Quick's anchor.
            let half = standard.moving(.quickSave, toNormalized: CGPoint(x: 0.5, y: 0.5))
            tests.expect(!half.suppressesSkinQuickChip(.quickSave, showTouchControls: false),
                         "\(orientation): the dragged Quick has no anchor, so hidden controls leave the skin chip")
            tests.expect(half.suppressesSkinQuickChip(.quickLoad, showTouchControls: false),
                         "\(orientation): the untouched Quick keeps its anchor")
            // Default/standard + skin merges the shipped anchors back in at runtime.
            let merged = ControlLayoutProfile.resolvedForRuntime(modeIsCustom: false,
                                                                 customProfile: .standard(for: orientation),
                                                                 skinProfile: anchorless,
                                                                 orientation: orientation)
            tests.expect(merged.suppressesSkinQuickChip(.quickSave, showTouchControls: false),
                         "\(orientation): standard + skin merges shipped anchors so the skin chips stay suppressed")
            // Custom mode returns the anchorless profile untouched.
            let customResolved = ControlLayoutProfile.resolvedForRuntime(modeIsCustom: true,
                                                                        customProfile: anchorless,
                                                                        skinProfile: anchorless,
                                                                        orientation: orientation)
            tests.expect(!customResolved.suppressesSkinQuickChip(.quickSave, showTouchControls: false),
                         "\(orientation): custom + skin keeps the skin chips when controls are hidden")
        }
    }
}
