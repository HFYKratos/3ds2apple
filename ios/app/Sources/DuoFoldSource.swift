//
//  DuoFoldSource.swift
//  3ds2apple
//
//  Where the iPhone Duo layout engine (DuoLayoutEngine.swift) gets its fold
//  state from, and the one place the app asks for the current Duo layout.
//
//  - UIKitDuoFoldSource: a UIHingeInteraction on the game view's full-window
//    probe view plus that view's reserved regions of kind division (queried
//    with includeInactive) and occlusion. iOS 27.1+ only and compiled only with
//    an SDK that has the API (Swift 6.4 / Xcode 27 is used as the SDK proxy);
//    the iOS 16 deployment target and older SDKs build a source that never
//    reports a fold.
//  - FakeDuoFoldSource: the `-duoFakeFold` launch-argument override, for
//    simulator screenshots; parsing lives in DuoLayoutEngine.swift so
//    the host tests cover it.
//  - DuoFoldCoordinator: owns the source, publishes the state (Combine), and
//    debounces status-only changes 0.35 s; region and bounds changes apply at
//    once. Hinge status never locks the orientation.
//
//  Pattern adapted from nxnative (MIT, Copyright (c) 2026 seedds; see
//  THIRD_PARTY.md): read the regions from `updateConstraints` of a view that
//  requires constraint-based layout so UIKit invalidates it when the regions
//  change, and re-read them on every layout pass.
//

import Combine
import SwiftUI
import UIKit

// MARK: - Sources

/// A source of fold state for the game view.
@MainActor
protocol DuoFoldSource: AnyObject {
    /// Short name for the log.
    var name: String { get }
    /// Called on the main queue with each state the source reads.
    var onChange: ((DuoFoldState) -> Void)? { get set }
    /// False until the source can tell the hinge status (the live source waits
    /// for the interaction's first report in each new game view).
    var isReady: Bool { get }
    /// The last reported hinge angle in degrees, nil when unknown.
    var hingeDegrees: Double? { get }
    /// A probe view joined a window.
    func attach(to view: UIView)
    /// A probe view leaves its window (the game view is torn down).
    func detach(from view: UIView)
    /// The probe view was laid out (bounds or regions may have changed).
    func update(in view: UIView)
}

/// The live source: UIHingeInteraction + UIView reserved regions.
@MainActor
final class UIKitDuoFoldSource: DuoFoldSource {
    let name = "uikit"
    var onChange: ((DuoFoldState) -> Void)?
    private(set) var hingeDegrees: Double?
    private var status: DuoHingeStatus = .unknown
    /// Set once a hinge or a division region was reported in this process.
    /// Ordinary iPhones and iPads never report either, so they log nothing.
    private var hasSeenFold = false
    private weak var view: UIView?
    private var interaction: AnyObject?
    /// Which probe view holds the interaction (it follows every new game
    /// view's probe; DuoLayoutEngine.swift, host-tested).
    private let attachment = DuoInteractionAttachment<UIView>()
    /// Starts over for every new game view (DuoLayoutEngine.swift, host-tested).
    private var readiness = DuoHingeReadiness()
    private var lastRegionsLine: String?
    /// Active occlusion rects seen so far, per view size. In the iPhone
    /// Duo simulator the sensor occlusion (525,0 144x82 on the 669x951 inner
    /// display) is reported only while the status bar is shown; once the game
    /// view hides the status bar UIKit stops reporting it, although the sensor
    /// has not moved. The layout keeps avoiding every occlusion seen for this
    /// view size in this process.
    private var knownOcclusions: [String: [CGRect]] = [:]

    var isReady: Bool {
#if compiler(>=6.4)
        if #available(iOS 27.1, *) { return readiness.isReady }
#endif
        return true
    }

    func attach(to view: UIView) {
        self.view = view
#if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let hinge: UIHingeInteraction
            if let existing = interaction as? UIHingeInteraction {
                hinge = existing
            } else {
                hinge = UIHingeInteraction { [weak self] _, update in
                    self?.hingeChanged(update.hinge)
                }
                interaction = hinge
            }
            // The interaction moves to each new probe view (UIKit removes it
            // from the old view when it is added to another one). The new
            // view reports the hinge again: until then the status is unknown
            // and the source is not ready, as for the first game.
            if attachment.attach(to: view) {
                status = .unknown
                hingeDegrees = nil
                let generation = readiness.beginView()
                // Never wait forever for a first report (a device without a
                // hinge never sends one).
                DispatchQueue.main.asyncAfter(deadline: .now() + DuoHingeReadiness.firstReportWait) { [weak self] in
                    self?.readiness.expireWait(generation: generation)
                }
                view.addInteraction(hinge)
            }
        }
#endif
        update(in: view)
    }

    func detach(from view: UIView) {
#if compiler(>=6.4)
        if #available(iOS 27.1, *), attachment.detach(from: view),
           let hinge = interaction as? UIHingeInteraction {
            view.removeInteraction(hinge)
        }
#endif
        if self.view === view { self.view = nil }
    }

#if compiler(>=6.4)
    @available(iOS 27.1, *)
    private func hingeChanged(_ hinge: UIHinge?) {
        // A nil hinge: the interaction left a hierarchy that provides updates.
        let newStatus: DuoHingeStatus
        switch hinge?.status {
        case .some(.closed): newStatus = .closed
        case .some(.partiallyOpen): newStatus = .partiallyOpen
        case .some(.fullyOpen): newStatus = .fullyOpen
        default: newStatus = .unknown
        }
        // UIHinge.angle is in radians; the log and the layout line use degrees.
        hingeDegrees = hinge.map { Double($0.angle) * 180 / .pi }
        let firstReport = readiness.report(hasHinge: hinge != nil)
        if hinge != nil { noteFold() }
        if hinge != nil, newStatus != status || firstReport {
            AppLog.log("[3ds2apple] duo hinge: %@ angle %.1f deg", newStatus.rawValue, hingeDegrees ?? 0)
        }
        status = newStatus
        guard let view else { return }
        view.setNeedsUpdateConstraints()
        view.setNeedsLayout()
        update(in: view)
    }
#endif

    func update(in view: UIView) {
        var divisions: [DuoDivisionRegion] = []
        var occlusions: [CGRect] = []
#if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            divisions = view.reservedRegions(kind: .division, options: .includeInactive).map {
                DuoDivisionRegion(frame: $0.frame, isActive: $0.isActive)
            }
            let allOcclusions = view.reservedRegions(kind: .occlusion, options: .includeInactive)
            occlusions = rememberedOcclusions(allOcclusions.filter(\.isActive).map(\.frame),
                                              size: view.bounds.size)
            if !divisions.isEmpty { noteFold() }
            logRegions(size: view.bounds.size, divisions: divisions,
                       occlusions: allOcclusions.map { ($0.frame, $0.isActive) })
        }
#endif
        let windowSize = view.window?.bounds.size ?? view.bounds.size
        onChange?(DuoFoldState(status: status,
                               divisions: divisions,
                               occlusions: occlusions,
                               regionBoundsSize: view.bounds.size,
                               // An unknown hinge on an inner-sized window
                               // (an iPad window, say) is not the inner display.
                               isInnerDisplay: status != .unknown
                                   && DuoLayoutEngine.isInnerDisplaySized(windowSize)))
    }

    private func rememberedOcclusions(_ active: [CGRect], size: CGSize) -> [CGRect] {
        let key = "\(Int(size.width.rounded()))x\(Int(size.height.rounded()))"
        var known = knownOcclusions[key] ?? []
        for rect in active where !known.contains(where: { $0.equalTo(rect) }) {
            known.append(rect)
        }
        knownOcclusions[key] = known
        // Never seen with the status bar for this size (a rotation during a
        // game): use the inner display's measured occlusion.
        return known.isEmpty ? DuoLayoutEngine.fallbackOcclusions(forInnerWindow: size) : known
    }

    /// The first hinge or division report: from now on this device's raw
    /// regions are logged.
    private func noteFold() {
        guard !hasSeenFold else { return }
        hasSeenFold = true
        AppLog.log("[3ds2apple] duo fold source: %@", name)
    }

    /// One line per change of the raw regions (which occlusions UIKit
    /// reports, active or not, with the status bar hidden). Silent on devices
    /// that never reported a hinge or a division.
    private func logRegions(size: CGSize, divisions: [DuoDivisionRegion],
                            occlusions: [(CGRect, Bool)]) {
        guard hasSeenFold else { return }
        let text = { (rects: [(CGRect, Bool)]) -> String in
            rects.isEmpty ? "none" : rects.map {
                DuoLayoutResult.format($0.0) + ($0.1 ? "" : "(inactive)")
            }.joined(separator: ";")
        }
        let line = "[3ds2apple] duo regions: view=\(Int(size.width))x\(Int(size.height)) division=\(text(divisions.map { ($0.frame, $0.isActive) })) occlusion=\(text(occlusions))"
        guard line != lastRegionsLine else { return }
        lastRegionsLine = line
        AppLog.log("%@", line)
    }
}

/// The launch-argument override (`-duoFakeFold`, `-duoFakeDivision`,
/// `-duoFakeInner`): the same state for any build, no hinge needed.
@MainActor
final class FakeDuoFoldSource: DuoFoldSource {
    let config: DuoFakeFoldConfig
    var name: String { "fake(\(config.mode.rawValue)\(config.forceInner ? ",inner" : ""))" }
    var onChange: ((DuoFoldState) -> Void)?

    init(config: DuoFakeFoldConfig) {
        self.config = config
    }

    let isReady = true
    let hingeDegrees: Double? = nil

    func attach(to view: UIView) {
        update(in: view)
    }

    func detach(from view: UIView) {}

    func update(in view: UIView) {
        guard view.bounds.width >= 1, view.bounds.height >= 1 else { return }
        onChange?(config.state(for: view.bounds.size))
    }
}

// MARK: - Coordinator

/// Owns the fold source and answers "which Duo layout applies to this stage?"
/// for AppSettings and GameView. Main thread only: the UIKit-facing methods
/// are @MainActor; the queries AppSettings makes from its non-isolated code
/// (`metrics`, `layout`) and the state updates check the main queue with
/// dispatchPrecondition.
final class DuoFoldCoordinator: ObservableObject {
    static let shared = DuoFoldCoordinator()

    /// Status-only changes wait this long (the hinge often passes through
    /// intermediate states).
    static let statusDebounce: TimeInterval = 0.35

    /// The launch-argument override, read once at launch.
    let fakeConfig = DuoFakeFoldConfig.parse(arguments: ProcessInfo.processInfo.arguments)

    @Published private(set) var state: DuoFoldState = .none

    /// Bumped (on the next main-queue turn) whenever the fold state or the
    /// cached window metrics change: GameView re-syncs on it, so a safe-area
    /// change alone (the status bar hiding) also re-derives the layout.
    @Published private(set) var revision = 0

    /// The game window's metrics (stage size and safe area), cached by the
    /// probe view on each layout pass from its own bounds; nil until the game
    /// view is on screen (no Duo layout before that). One source for the stage
    /// and the insets the engine gets.
    /// The probe's last window size and safe area, and the last one logged.
    private var metricsText: String?
    private var lastMetricsText: String?

    private(set) var metrics: GameViewDeviceMetrics? {
        get { dispatchPrecondition(condition: .onQueue(.main)); return cachedMetrics }
        set { cachedMetrics = newValue }
    }
    private var cachedMetrics: GameViewDeviceMetrics?

    /// Set once the source reported a hinge status or a division region.
    /// Ordinary iPhones and iPads never do, so window-size checks alone never
    /// hold back or change their stock layout.
    private(set) var hasSeenFold = false

    /// Bumped when the applied Duo layout changes (logApplied). The Duo stage
    /// and the Duo controls observe it (DuoRelayout) to re-lay out in place.
    @Published private(set) var appliedRevision = 0

    /// The last layout applied to the presenter (nil = stock).
    private(set) var lastApplied: DuoLayoutResult?
    private var lastAppliedPath: String?
    private var hasApplied = false

    private var source: DuoFoldSource?
    private var pendingStatus: DispatchWorkItem?
    private var pendingImmediate: DuoFoldState?
    private var revisionScheduled = false

    /// For the fake source the regions follow the stage the engine is asked
    /// about (the `-previewLandscape` stage is the window turned on its side).
    private func foldState(for stage: CGSize) -> DuoFoldState {
        if let fakeConfig { return fakeConfig.state(for: stage) }
        return state
    }

    @MainActor
    func attach(to view: UIView) {
        cacheMetrics(from: view)
        if source == nil {
            let created: DuoFoldSource = fakeConfig.map { FakeDuoFoldSource(config: $0) }
                ?? UIKitDuoFoldSource()
            created.onChange = { [weak self] in self?.receive($0) }
            source = created
            if fakeConfig != nil {
                AppLog.log("[3ds2apple] duo fold source: %@", created.name)
            }
        }
        source?.attach(to: view)
    }

    /// The probe view leaves its window (game view torn down, or the setting
    /// turned Off): the hinge interaction leaves with it.
    @MainActor
    func detach(from view: UIView) {
        source?.detach(from: view)
    }

    @MainActor
    func viewDidLayout(_ view: UIView) {
        if view.window != nil { cacheMetrics(from: view) }
        source?.update(in: view)
    }

    private func cacheMetrics(from view: UIView) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard view.bounds.width >= 1, view.bounds.height >= 1 else { return }
        let new = GameViewDeviceMetrics.fromWindowView(size: view.bounds.size, safeArea: view.safeAreaInsets)
        // The window and safe area as read, for the log line next to each
        // applied layout (the outer display reports its camera as a right
        // inset).
        let insets = view.safeAreaInsets
        metricsText = String(format: "window=%.0fx%.0f safe=%.1f,%.1f,%.1f,%.1f",
                             Double(view.bounds.width), Double(view.bounds.height),
                             Double(insets.top), Double(insets.left), Double(insets.bottom), Double(insets.right))
        guard new != metrics else { return }
        metrics = new
        scheduleRevision()
    }

    /// Publishes a revision on the next main-queue turn (never inside a
    /// layout pass or a SwiftUI update), coalescing bursts.
    private func scheduleRevision() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !revisionScheduled else { return }
        revisionScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.revisionScheduled = false
            self.revision &+= 1
        }
    }

    private func receive(_ new: DuoFoldState) {
        dispatchPrecondition(condition: .onQueue(.main))
        if new.status != .unknown || !new.divisions.isEmpty { hasSeenFold = true }
        guard new != state else {
            pendingStatus?.cancel()
            pendingStatus = nil
            pendingImmediate = nil
            return
        }
        var sameRegions = new
        sameRegions.status = state.status
        if sameRegions == state,
           DuoFoldState.debouncesStatusChange(from: state.status, to: new.status) {
            // Status only: debounce (the hinge passes through intermediate
            // states while it moves).
            pendingStatus?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.state = new
                self?.scheduleRevision()
            }
            pendingStatus = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.statusDebounce, execute: work)
        } else {
            // Regions or bounds, or the first known status: apply now. The probe reports from inside a
            // layout pass, so publish on the next main-queue turn (SwiftUI must
            // not see a published change during its own view update).
            pendingStatus?.cancel()
            pendingStatus = nil
            pendingImmediate = new
            DispatchQueue.main.async { [weak self] in
                guard let self, let next = self.pendingImmediate else { return }
                self.pendingImmediate = nil
                if next != self.state {
                    self.state = next
                    self.scheduleRevision()
                }
            }
        }
    }

    /// True while a Duo layout for `stage` would be built from half-updated
    /// inputs: the window already has its new size but the probe has not
    /// reported the regions in it yet (launch, rotation), or the live hinge has
    /// not reported its first status in this game view. The caller then
    /// applies and logs nothing and re-syncs shortly. Never true where no Duo
    /// layout is in play (an ordinary iPhone or iPad window, whatever its
    /// size), so the stock path is not delayed.
    @MainActor
    func isMidChange(stage: CGSize) -> Bool {
        guard fakeConfig == nil, let source, metrics != nil else { return false }
        guard lastApplied != nil || isDuoCandidate(windowSize: stage) else { return false }
        return !source.isReady || !state.regionsMatch(stage) || pendingImmediate != nil
    }

    /// Whether a window of this size may get a Duo layout: the source reports
    /// a division, or the device has reported a fold and the window has the
    /// inner display's size. Size alone is not enough (an iPad window can
    /// have the same size).
    func isDuoCandidate(windowSize: CGSize) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        if fakeConfig != nil { return true }
        return !state.divisions.isEmpty
            || (hasSeenFold && DuoLayoutEngine.isInnerDisplaySized(windowSize))
    }

    /// The Duo layout for a picture stage, or nil when the stock layout applies
    /// (setting Off, outer display in landscape, no division on an open window that is not
    /// inner-display sized). While the regions are from other bounds, the last
    /// applied layout for this stage or the stock layout (DuoFoldState.layout).
    func layout(mode: DuoLayoutMode,
                stage: CGSize,
                safeArea: DuoInsets,
                controlsVisible: Bool,
                swapScreens: Bool) -> DuoLayoutResult? {
        dispatchPrecondition(condition: .onQueue(.main))
        guard mode == .auto, stage.width >= 1, stage.height >= 1 else { return nil }
        return foldState(for: stage).layout(stage: stage,
                                            safeArea: safeArea,
                                            controlsVisible: controlsVisible,
                                            swapScreens: swapScreens,
                                            lastApplied: lastApplied)
    }

    /// Records the layout just applied to the presenter and logs one line per
    /// change (with the hinge angle in degrees and the occlusion rects).
    /// Returns true when the places of the applied Duo layout changed (the
    /// caller then releases held touches). A swap-screens toggle alone keeps
    /// the places, so it neither logs nor releases touches.
    @MainActor
    @discardableResult
    func logApplied(_ result: DuoLayoutResult?, path: String) -> Bool {
        let changed = !DuoLayoutResult.samePlaces(result, lastApplied)
            || (result != nil && path != lastAppliedPath)
        let wasApplied = hasApplied
        hasApplied = true
        lastApplied = result
        lastAppliedPath = path
        guard changed else { return false }
        // The first "inactive" is not a change on a device that never had a
        // Duo layout.
        guard result != nil || wasApplied else { return false }
        let hinge = source?.hingeDegrees
        AppLog.log("%@", result?.logLine(path: path, hingeDegrees: hinge)
                   ?? "[3ds2apple] duo layout inactive (stock layout)")
        if result != nil, let metricsText, metricsText != lastMetricsText {
            lastMetricsText = metricsText
            AppLog.log("[3ds2apple] duo metrics: %@", metricsText)
        }
        appliedRevision &+= 1
        return true
    }
}

// MARK: - Re-layout in place

/// Re-evaluates its content whenever the applied Duo layout changes, with the
/// same view identity: the content's frames change, nothing is rebuilt or
/// re-parented. GameView builds its screen stage and its controls inside
/// GeometryReader content closures, which SwiftUI did not re-run for a fold
/// change in the simulator (GameView.body re-ran, the reader content did
/// not). An observed object in
/// a view of its own is re-run by SwiftUI whenever it publishes.
struct DuoRelayout<Content: View>: View {
    @ObservedObject var coordinator: DuoFoldCoordinator
    let content: () -> Content

    init(_ coordinator: DuoFoldCoordinator = .shared, @ViewBuilder content: @escaping () -> Content) {
        self.coordinator = coordinator
        self.content = content
    }

    var body: some View {
        let _ = coordinator.appliedRevision
        content()
    }
}

// MARK: - Probe view

/// A transparent full-window view under the game picture. It hosts the hinge
/// interaction and is the coordinate space the reserved regions are read in
/// (the same origin and size as the picture stage, which ignores the safe area).
final class DuoFoldProbeView: UIView {
    override class var requiresConstraintBasedLayout: Bool { true }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil, window != nil {
            DuoFoldCoordinator.shared.detach(from: self)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            DuoFoldCoordinator.shared.attach(to: self)
        }
    }

    override func updateConstraints() {
        // Reading the regions here registers UIKit's automatic reserved-region
        // invalidation (nxnative's finding), so a region change lays out again.
        DuoFoldCoordinator.shared.viewDidLayout(self)
        setNeedsLayout()
        super.updateConstraints()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        DuoFoldCoordinator.shared.viewDidLayout(self)
    }
}

struct DuoFoldProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> DuoFoldProbeView {
        let view = DuoFoldProbeView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: DuoFoldProbeView, context: Context) {}
}

// MARK: - Control profile

extension ControlLayoutProfile {
    /// The Duo default control profile for a layout (positions from
    /// DuoControlPlan, normalised to the stage like every profile). The user's
    /// saved layouts are never modified.
    static func duoDefault(for result: DuoLayoutResult) -> ControlLayoutProfile {
        let size = result.boundsSize
        let shortSide = max(min(size.width, size.height), 1)
        var placements = ControlLayoutProfile.defaultPlacements(
            for: size.width > size.height ? .landscape : .portrait
        )
        for (key, spot) in DuoControlPlan.spots(for: result) {
            let opacity = placements[key]?.opacity ?? 0.85
            placements[key] = ControlPlacement(x: Double(spot.center.x / max(size.width, 1)),
                                               y: Double(spot.center.y / max(size.height, 1)),
                                               size: Double(spot.diameter / shortSide),
                                               opacity: opacity).clamped()
        }
        return ControlLayoutProfile(placements: placements)
    }
}

extension GameViewInsets {
    var duoInsets: DuoInsets {
        DuoInsets(top: top, left: leading, bottom: bottom, right: trailing)
    }
}
