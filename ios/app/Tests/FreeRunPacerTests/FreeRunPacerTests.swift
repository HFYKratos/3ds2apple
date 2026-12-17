//
//  FreeRunPacerTests.swift
//  FreeRunPacer host tests: drive the pacer with synthetic frame costs the
//  way ROMSession.runFreeRunFrame does (start, run, ask for the next due
//  tick, wait or continue) and check the throughput and the timeline.
//

import Foundation

/// 1 tick = 1 microsecond in these tests.
private let period60: UInt64 = 16_667
private let period30: UInt64 = 33_333

/// Runs `costs` (microseconds per frame, cycled) through a loop the way the
/// app does. `wakeLate` is the dispatch latency added to every timed wait, and
/// the loop aims `aimEarly` before the due tick like the app's 1 ms
/// compensation. Returns the frame start ticks.
private func simulate(
    costs: [UInt64],
    frames: Int,
    period: UInt64 = period60,
    wakeLate: UInt64 = 0,
    aimEarly: UInt64 = 0,
    pacer: inout FreeRunPacer
) -> [UInt64] {
    var clock: UInt64 = 1_000_000
    var starts: [UInt64] = []
    for index in 0..<frames {
        let frameStart = clock
        starts.append(frameStart)
        clock += costs[index % costs.count]
        let due = pacer.frameFinished(startedAt: frameStart, now: clock, period: period)
        if due > clock {
            let wait = due - clock
            let delay = wait > aimEarly ? wait - aimEarly : 0
            if delay > 0 {
                clock += delay + wakeLate
            }
        }
    }
    return starts
}

/// The old per-slot rule, for comparison: next frame due one period after
/// this frame started.
private func simulateOldRule(costs: [UInt64], frames: Int, period: UInt64 = period60) -> [UInt64] {
    var clock: UInt64 = 1_000_000
    var starts: [UInt64] = []
    for index in 0..<frames {
        let frameStart = clock
        starts.append(frameStart)
        clock += costs[index % costs.count]
        let due = frameStart + period
        if due > clock { clock = due }
    }
    return starts
}

/// Frames per second over the start ticks (first to last).
private func fps(_ starts: [UInt64]) -> Double {
    guard let first = starts.first, let last = starts.last, last > first else { return 0 }
    return Double(starts.count - 1) * 1_000_000 / Double(last - first)
}

func runFreeRunPacerTests() {
    tests.test("fast frames keep exactly the old 60 Hz slots") {
        var pacer = FreeRunPacer()
        let starts = simulate(costs: [5_000], frames: 121, pacer: &pacer)
        let old = simulateOldRule(costs: [5_000], frames: 121)
        tests.expectEqual(starts, old, "a title that fits every slot must be paced as before")
        tests.expect(abs(fps(starts) - 60) < 0.01, "fps \(fps(starts))")
        tests.expectEqual(pacer.timelineRestarts, 0, "no restarts")
    }

    tests.test("alternating 30 ms / 3 ms frames reach 60 fps (3D drawn every second frame)") {
        var pacer = FreeRunPacer()
        let costs: [UInt64] = [30_000, 3_000]
        let starts = simulate(costs: costs, frames: 601, pacer: &pacer)
        let old = simulateOldRule(costs: costs, frames: 601)
        tests.expect(abs(fps(starts) - 60) < 0.05, "timeline fps \(fps(starts))")
        // the old rule: 16.667 + 30 per pair = ~42.9 fps
        tests.expect(fps(old) < 43.5 && fps(old) > 42.5, "old-rule fps \(fps(old))")
        tests.expectEqual(pacer.timelineRestarts, 0, "a 13 ms debt never restarts the timeline")
    }

    tests.test("frames stay on the timeline: no drift over 10 s") {
        var pacer = FreeRunPacer()
        let starts = simulate(costs: [31_000, 2_500, 14_000, 4_000], frames: 601, pacer: &pacer)
        // each pair averages < 2 periods, so frame 600 starts within one long frame of 600 periods in
        let ideal = starts[0] + 600 * period60
        let late = starts[600] > ideal ? starts[600] - ideal : 0
        tests.expect(late < 31_000, "frame 600 started \(late) us after its slot")
    }

    tests.test("a dispatch that wakes 1 ms late does not slow the timeline") {
        var pacer = FreeRunPacer()
        let starts = simulate(costs: [7_000], frames: 601, wakeLate: 1_000, aimEarly: 1_000, pacer: &pacer)
        tests.expect(abs(fps(starts) - 60) < 0.05, "fps \(fps(starts))")
        // even without the early aim the timeline does not drift: lateness is not carried
        var late = FreeRunPacer()
        let lateStarts = simulate(costs: [7_000], frames: 601, wakeLate: 1_000, aimEarly: 0, pacer: &late)
        tests.expect(abs(fps(lateStarts) - 60) < 0.05, "fps without early aim \(fps(lateStarts))")
    }

    tests.test("a title slower than the cap runs back to back, like before") {
        var pacer = FreeRunPacer()
        let starts = simulate(costs: [22_600], frames: 301, pacer: &pacer)
        let old = simulateOldRule(costs: [22_600], frames: 301)
        tests.expect(abs(fps(starts) - fps(old)) < 0.01, "timeline \(fps(starts)) vs old \(fps(old))")
        tests.expect(pacer.timelineRestarts > 1, "the debt is dropped instead of growing without bound")
    }

    tests.test("a long hitch is dropped, not replayed as a burst") {
        var pacer = FreeRunPacer()
        var costs = [UInt64](repeating: 5_000, count: 60)
        costs[30] = 350_000   // a shader-compile hitch
        let starts = simulate(costs: costs, frames: 60, pacer: &pacer)
        // after the hitch at most one frame starts back to back, then 60 Hz slots again
        let afterHitch = starts[31]
        let next = starts[32]
        tests.expect(next - afterHitch >= period60 - 1, "frame after the hitch waited \(next - afterHitch) us")
        tests.expectEqual(pacer.timelineRestarts, 1, "one restart for one hitch")
    }

    tests.test("a small debt is paid back with back-to-back frames") {
        var pacer = FreeRunPacer()
        let costs: [UInt64] = [5_000, 5_000, 45_000, 5_000, 5_000, 5_000, 5_000, 5_000]
        let starts = simulate(costs: costs, frames: 9, pacer: &pacer)
        // frame 2 overran by ~28 ms: frames 3 and 4 start immediately, then the slots resume
        tests.expectEqual(starts[3] - starts[2], 45_000, "frame 3 starts as soon as frame 2 ends")
        tests.expectEqual(starts[4] - starts[3], 5_000, "frame 4 also catches up")
        tests.expectEqual(starts[8], starts[0] + 8 * period60, "frame 8 is back on its slot")
        tests.expectEqual(pacer.timelineRestarts, 0, "no restart")
    }

    tests.test("reset starts a new timeline from the next frame") {
        var pacer = FreeRunPacer()
        _ = pacer.frameFinished(startedAt: 1_000, now: 6_000, period: period60)
        pacer.reset()
        tests.expect(pacer.nextDue == nil, "reset clears the due tick")
        // a frame after a long pause: the new timeline starts at its own start
        let due = pacer.frameFinished(startedAt: 10_000_000, now: 10_004_000, period: period60)
        tests.expectEqual(due, 10_000_000 + period60, "due one period after the first frame")
        tests.expectEqual(pacer.timelineRestarts, 0, "a reset is not a restart")
    }

    tests.test("a stale timeline after an unseen pause restarts once") {
        var pacer = FreeRunPacer()
        _ = pacer.frameFinished(startedAt: 0, now: 4_000, period: period60)
        // the loop sat idle for 2 s without a reset (keyboard applet)
        let due = pacer.frameFinished(startedAt: 2_000_000, now: 2_004_000, period: period60)
        tests.expectEqual(due, 2_000_000 + period60, "restarted from this frame")
        tests.expectEqual(pacer.timelineRestarts, 1, "one restart")
    }

    tests.test("the 30 fps cap keeps 30 Hz slots and catches up the same way") {
        var pacer = FreeRunPacer()
        let starts = simulate(costs: [50_000, 10_000], frames: 301, period: period30, pacer: &pacer)
        tests.expect(abs(fps(starts) - 30) < 0.05, "fps \(fps(starts))")
    }

    tests.test("debt boundary: next frame exactly 4 periods late catches up, one tick more restarts") {
        // First frame due at its start: next due = period; now = 5 periods is
        // exactly 4 periods late for the next frame, so the timeline keeps it.
        var pacer = FreeRunPacer()
        let due = pacer.frameFinished(startedAt: 0, now: 5 * period60, period: period60)
        tests.expectEqual(due, period60, "first frame still aims at its next slot")
        tests.expectEqual(pacer.timelineRestarts, 0, "4 periods of debt is allowed")
        var over = FreeRunPacer()
        let restarted = over.frameFinished(startedAt: 0, now: 5 * period60 + 1, period: period60)
        tests.expectEqual(restarted, 5 * period60 + 1, "one tick over restarts at now")
        tests.expectEqual(over.timelineRestarts, 1, "the timeline restarted once")

        // Same boundary once the timeline is running: next due = 2 * period;
        // finishing at 6 * period is 4 periods late, +1 tick restarts.
        var steady = FreeRunPacer()
        _ = steady.frameFinished(startedAt: 0, now: 5_000, period: period60)
        let steadyDue = steady.frameFinished(startedAt: period60, now: 6 * period60, period: period60)
        tests.expectEqual(steadyDue, 2 * period60, "steady timeline keeps the next slot")
        tests.expectEqual(steady.timelineRestarts, 0, "no restart at the boundary")
        var steadyOver = FreeRunPacer()
        _ = steadyOver.frameFinished(startedAt: 0, now: 5_000, period: period60)
        let steadyRestart = steadyOver.frameFinished(startedAt: period60, now: 6 * period60 + 1, period: period60)
        tests.expectEqual(steadyRestart, 6 * period60 + 1, "one tick over restarts at now")
        tests.expectEqual(steadyOver.timelineRestarts, 1, "steady timeline restarted once")
    }

    tests.test("cap switch 60 -> 30 -> 60 applies from the next due slot") {
        var pacer = FreeRunPacer()
        // frame 0: 60 fps, starts at 0, finishes at 5 ms -> next due 16.667 ms
        tests.expectEqual(pacer.frameFinished(startedAt: 0, now: 5_000, period: period60), period60)
        // frame 1 starts at 16.667 ms with the cap now 30 fps -> next due
        // 16.667 + 33.333 ms
        tests.expectEqual(
            pacer.frameFinished(startedAt: period60, now: period60 + 5_000, period: period30),
            period60 + period30
        )
        // frame 2 starts there with the cap back to 60 fps -> next due 16.667 ms later
        let start2 = period60 + period30
        tests.expectEqual(
            pacer.frameFinished(startedAt: start2, now: start2 + 5_000, period: period60),
            start2 + period60
        )
        tests.expectEqual(pacer.timelineRestarts, 0, "cap changes are not restarts")
    }

    tests.test("restart anchors: a late-starting short frame keeps a full slot, an overrun restarts at now") {
        var short = FreeRunPacer()
        _ = short.frameFinished(startedAt: 0, now: 4_000, period: period60)
        // Stale timeline (2 s without a reset), but this frame itself fits: the
        // new timeline starts one period after this frame's start, not at now.
        let shortDue = short.frameFinished(startedAt: 2_000_000, now: 2_004_000, period: period60)
        tests.expectEqual(shortDue, 2_000_000 + period60, "late-starting short frame gets a full slot")
        tests.expectEqual(short.timelineRestarts, 1, "one restart")

        var long = FreeRunPacer()
        _ = long.frameFinished(startedAt: 0, now: 4_000, period: period60)
        // This frame itself overran its slot: the next frame starts at once.
        let longDue = long.frameFinished(startedAt: 2_000_000, now: 2_350_000, period: period60)
        tests.expectEqual(longDue, 2_350_000, "overrun restarts at now")
        tests.expectEqual(long.timelineRestarts, 1, "one restart")
    }

    tests.test("timelineRestarts is cumulative over launches and reset() does not clear it") {
        var pacer = FreeRunPacer()
        _ = pacer.frameFinished(startedAt: 0, now: 5_000, period: period60)
        _ = pacer.frameFinished(startedAt: 2_000_000, now: 2_350_000, period: period60)
        tests.expectEqual(pacer.timelineRestarts, 1, "first restart")
        pacer.reset()
        _ = pacer.frameFinished(startedAt: 3_000_000, now: 3_350_000, period: period60)
        tests.expectEqual(pacer.timelineRestarts, 2, "counts both restarts")
        let due = pacer.frameFinished(startedAt: 3_350_000, now: 3_355_000, period: period60)
        tests.expectEqual(due, 3_350_000 + period60, "clean frame after a restart starts a fresh timeline")
        tests.expectEqual(pacer.timelineRestarts, 2, "no extra restart")
    }
}
