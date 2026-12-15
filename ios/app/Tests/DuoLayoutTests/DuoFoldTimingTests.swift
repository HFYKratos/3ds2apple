//
//  DuoFoldTimingTests.swift
//  The fold source's timing rules: hinge readiness per game view, the status
//  debounce, the bounded settle retry, layouts from regions read in other
//  bounds, and swap screens as a picture-only change.
//

import CoreGraphics
import Foundation

private let tClamSize = CGSize(width: 669, height: 951)
private let tBookSize = CGSize(width: 951, height: 669)
private let tClamBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
private let tClamOccl = CGRect(x: 525, y: 0, width: 144, height: 82)

private func tClamState(status: DuoHingeStatus = .partiallyOpen) -> DuoFoldState {
    DuoFoldState(status: status,
                 divisions: [DuoDivisionRegion(frame: tClamBand, isActive: status == .partiallyOpen)],
                 occlusions: [tClamOccl], regionBoundsSize: tClamSize, isInnerDisplay: true)
}

private func tLayout(_ state: DuoFoldState, stage: CGSize, swap: Bool = false,
                     lastApplied: DuoLayoutResult? = nil) -> DuoLayoutResult? {
    state.layout(stage: stage, safeArea: DuoInsets(top: 82, left: 0, bottom: 34, right: 0),
                 controlsVisible: true, swapScreens: swap, lastApplied: lastApplied)
}

func runFoldTimingTests() {
    tests.test("hinge readiness starts over for every new game view") {
        var readiness = DuoHingeReadiness()
        let first = readiness.beginView()
        tests.expect(!readiness.isReady, "first view: not ready before the first report")
        tests.expect(readiness.report(hasHinge: true), "first report of the first view")
        tests.expect(readiness.isReady, "first view ready after its report")
        tests.expect(!readiness.report(hasHinge: true), "a later report is not the first")

        // Second game: the interaction moved to a new view.
        let second = readiness.beginView()
        tests.expect(second != first, "new generation")
        tests.expect(!readiness.isReady, "second view must wait for its own first report")
        // UIKit may send a nil hinge when the interaction leaves the old view.
        tests.expect(!readiness.report(hasHinge: false), "a nil hinge is not a report")
        tests.expect(!readiness.isReady, "a nil hinge does not make the second view ready")
        // The first view's 1 s wait runs out late: ignored.
        readiness.expireWait(generation: first)
        tests.expect(!readiness.isReady, "an old view's wait must not make the new view ready")
        tests.expect(readiness.report(hasHinge: true), "first real report of the second view")
        tests.expect(readiness.isReady, "second view ready")

        // Third view on a device that never reports a hinge: the wait ends it.
        let third = readiness.beginView()
        tests.expect(!readiness.isReady, "third view waits")
        readiness.expireWait(generation: third)
        tests.expect(readiness.isReady, "third view ready after its own wait")
    }

    tests.test("the first known hinge status applies at once; later status changes are debounced") {
        tests.expect(!DuoFoldState.debouncesStatusChange(from: .unknown, to: .partiallyOpen),
                     "unknown -> half open (a new view's first report) must not wait 0.35 s")
        tests.expect(!DuoFoldState.debouncesStatusChange(from: .unknown, to: .fullyOpen), "unknown -> flat")
        tests.expect(DuoFoldState.debouncesStatusChange(from: .partiallyOpen, to: .fullyOpen), "half -> flat")
        tests.expect(DuoFoldState.debouncesStatusChange(from: .fullyOpen, to: .partiallyOpen), "flat -> half")
        tests.expect(DuoFoldState.debouncesStatusChange(from: .partiallyOpen, to: .unknown), "half -> unknown")
    }

    tests.test("settle retry: at most 40 attempts, stops when cancelled, resumes on a new appearance") {
        let retry = DuoSettleRetry()
        var count = 0
        while retry.shouldRetry() { count += 1 }
        tests.expectEqual(count, DuoSettleRetry.maxAttempts)
        tests.expect(retry.gaveUp, "gave up after the attempts ran out")
        retry.settled()
        tests.expect(!retry.gaveUp && retry.shouldRetry(), "settled resets the attempts")
        retry.cancel()
        tests.expect(retry.isCancelled && !retry.shouldRetry(), "a cancelled retry schedules nothing")
        retry.resume()
        tests.expect(!retry.isCancelled && retry.shouldRetry(), "resumed when the view appears again")
    }

    tests.test("regions from other bounds never give a layout across the band: last layout or stock") {
        let state = tClamState()
        guard let clamshell = tests.expectNotNil(tLayout(state, stage: tClamSize)) else { return }
        tests.expectEqual(clamshell.arrangement, .clamshell)
        // Rotated window, the regions were never reported in it: stock, not a
        // column built without the band.
        tests.expectNil(tLayout(state, stage: tBookSize, lastApplied: clamshell))
        tests.expectNil(tLayout(state, stage: tBookSize))
        // Regions stale but the last applied layout was made for this stage: kept.
        var stale = state
        stale.regionBoundsSize = tBookSize
        let kept = tLayout(stale, stage: tClamSize, lastApplied: clamshell)
        tests.expectEqual(kept, clamshell)
        // Kept with the current swap value; the places do not move.
        let keptSwapped = tLayout(stale, stage: tClamSize, swap: true, lastApplied: clamshell)
        tests.expectEqual(keptSwapped?.swapScreens, true)
        tests.expectEqual(keptSwapped?.topRect, clamshell.topRect)
        // No regions read yet (launch): the engine decides as before.
        var none = state
        none.regionBoundsSize = nil
        tests.expectEqual(tLayout(none, stage: tClamSize)?.arrangement, .clamshell)
    }

    tests.test("swap screens alone is not a layout change") {
        let state = tClamState()
        guard let plain = tests.expectNotNil(tLayout(state, stage: tClamSize)),
              let swapped = tests.expectNotNil(tLayout(state, stage: tClamSize, swap: true)) else { return }
        tests.expect(plain != swapped, "the results still carry the swap value")
        tests.expect(DuoLayoutResult.samePlaces(plain, swapped), "swap toggle must not count as a new layout")
        tests.expect(DuoLayoutResult.samePlaces(nil, nil), "stock == stock")
        tests.expect(!DuoLayoutResult.samePlaces(plain, nil), "Duo -> stock is a change")
        guard let flat = tests.expectNotNil(tLayout(tClamState(status: .fullyOpen), stage: tClamSize)) else { return }
        tests.expect(!DuoLayoutResult.samePlaces(plain, flat), "a posture change is a change")
    }
}
