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
}
