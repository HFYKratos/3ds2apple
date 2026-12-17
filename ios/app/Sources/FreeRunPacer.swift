//
//  FreeRunPacer.swift
//  3ds2apple
//
//  The free-run frame loop's 60 Hz timeline (I3-T9 follow-up).
//
//  The loop used to give every frame its own slot: the next frame was due one
//  period after THIS frame started. A frame that finished early waited out the
//  rest of its slot and one that overran started the next frame at once, but
//  the time an early frame left over was never credited to a late one. A
//  title that draws its 3D scene every second frame then loses that time on
//  every pair. One retail title measured ~30 ms for the frame that draws and
//  ~3 ms for the one that does not: each pair took 16.7 ms (the short frame's
//  whole slot) plus ~30 ms, ~47 ms instead of 33 ms, so it ran at ~40 fps and
//  ~68% speed with crackling audio while its average frame (~16 ms) fit 60 fps.
//
//  The pacer keeps a timeline instead: frame n is due at t0 + n periods. A
//  frame that overran makes the following ones start at once until the loop
//  is back on the timeline, so the short frames pay back what the long ones
//  borrowed. A title whose every frame fits its slot and starts on time runs
//  exactly as before: its timeline and the old per-slot deadline are the same
//  ticks.
//
//  The debt is bounded. `debt` is how late the NEXT frame is relative to its
//  timeline tick (`now - next`). When it is more than `maxDebtPeriods` periods
//  late (a title that cannot reach the cap at all, a shader-compile hitch, a
//  pause the loop did not see), the timeline restarts from the frame that just
//  ran and the lost time is dropped instead of being replayed as a burst of
//  back-to-back frames. Because one period is already counted in `next`, the
//  loop can be up to `maxDebtPeriods + 1` periods behind its current frame's
//  due tick before the restart. A slow title therefore behaves as before too:
//  every frame starts as soon as the previous one finished.
//
//  Pure value type on mach ticks, no clock of its own, so the host suite
//  (Tests/FreeRunPacerTests) can drive it with synthetic frame times.
//  ROMSession owns one and touches it on the runtime queue only.
//

struct FreeRunPacer {
    /// How many periods the NEXT frame may be late (debt = `now - nextDue`)
    /// and still catch up: 4 at 60 fps = 66.7 ms. Because one period is counted
    /// in the next due tick, the loop may be up to 5 periods behind the current
    /// frame's due tick before the timeline restarts. A frame pair of 30 ms +
    /// 3 ms borrows ~13 ms at most, so this only ends a catch-up the title
    /// cannot finish.
    static let maxDebtPeriods: UInt64 = 4

    /// The tick the next frame is due at; nil before the first frame and after
    /// `reset()`.
    private(set) var nextDue: UInt64?

    /// How many times the next frame was more than `maxDebtPeriods` periods
    /// late and the timeline restarted (cumulative over this launch, not
    /// cleared by `reset()`), for the log.
    private(set) var timelineRestarts: UInt64 = 0

    /// Forgets the timeline: the next finished frame starts a new one from its
    /// own start. Called when the loop (re)starts after a stop or a pause.
    mutating func reset() {
        nextDue = nil
    }

    /// Records a finished frame and returns the tick the next frame is due at.
    /// The tick may already be past: the next frame then starts at once. When
    /// the next frame is more than `maxDebtPeriods` periods late, the timeline
    /// restarts (see the header); the returned tick is then one period after
    /// this frame's start, or `now` when this frame itself overran that tick.
    ///
    /// - Parameters:
    ///   - frameStart: tick the frame that just finished started at.
    ///   - now: tick it finished at.
    ///   - period: one slot in ticks (1/60 s, or 1/30 s with the 30 fps cap);
    ///     read per frame, so a cap change applies from the next slot on.
    mutating func frameFinished(startedAt frameStart: UInt64, now: UInt64, period: UInt64) -> UInt64 {
        // when this frame was due: on the timeline, or its own start for the
        // first frame of a timeline
        let due = nextDue ?? frameStart
        var next = due &+ period
        // `now - next` is the next frame's lateness. More than maxDebtPeriods
        // periods late is too far behind to catch up: restart the timeline at
        // this frame's own per-slot deadline (one period after it started), or
        // now when this frame itself overran that deadline, so the next frame is
        // the first of the new timeline and one hitch restarts it once.
        // (Because `next` already includes one period, the loop may be up to
        // maxDebtPeriods + 1 periods behind the current due before this runs.)
        if now > next, now - next > Self.maxDebtPeriods &* period {
            next = max(frameStart &+ period, now)
            timelineRestarts &+= 1
        }
        nextDue = next
        return next
    }
}
