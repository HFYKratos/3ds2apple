//
//  DuoLayoutEngine.swift
//  3ds2apple
//
//  iPhone Duo layout engine: a pure function from the fold state (window
//  bounds, safe area, hinge status, division/occlusion reserved regions) to the
//  two 3DS screen rectangles and the on-screen control zones.
//
//  No UIKit here on purpose: UIHinge and UIView.ReservedRegion cannot be
//  constructed outside UIKit, so the live source (DuoFoldSource.swift) copies
//  their values into these plain types, and the host tests
//  (ios/app/Tests/DuoLayoutTests) drive the engine with synthetic values.
//
//  Rules:
//  - Portrait (half open, flat or unknown) = "clamshell": the upper screen is
//    aspect-fitted (5:3) into the pane above the division band and centred; the
//    touch screen (4:3) sits just below the band, horizontally centred, sized so
//    that side zones of at least 112 pt stay free for the D-pad/Circle Pad and
//    ABXY while the virtual controls are shown. Hidden controls let the touch
//    screen fit the whole lower pane. Without a usable division region a 0 pt
//    band at the mid-line is used.
//  - Landscape with an ACTIVE vertical band (half open, device upright) =
//    "book": the upper screen in the left pane, the touch screen in the right
//    pane, both at least 12 pt from the band and from the window's outer
//    edges, at one height on one row; the
//    controls below each screen (L and R on the same line) and Start/Select/
//    Settings in the right pane's bottom strip.
//  - Other landscape = both screens stacked in a centre column, each
//    aspect-fitted, controls in the left/right thumb zones. An inactive
//    vertical division is ignored for placement. An active horizontal band in
//    landscape splits like the portrait clamshell.
//  - Closed hinge, portrait window on the outer display: the upper screen
//    below the camera, the touch screen under it, non-overlapping controls
//    over its lower part. The outer display reports its camera column as a
//    right safe-area inset at full height; that inset is treated as the
//    camera's top-corner rect, so the screens keep the display's full width.
//  - Closed hinge in landscape or on an inner-sized window, or no division on
//    a window that is not inner-display sized: nil (the caller keeps its
//    stock behaviour).
//  - Occlusion regions (camera/sensor) never overlap a screen: each screen's
//    pane loses the occluded part (the cut that keeps the biggest picture) and
//    the screen is re-fitted into what is left, whatever the safe area.
//
//  The division band is the region frame as reported (it already includes the
//  region margins); it is never hard-coded.
//

import CoreGraphics
import Foundation

// MARK: - Inputs

/// The hinge posture as UIKit reports it (UIHinge.Status), or unknown.
enum DuoHingeStatus: String, Equatable {
    case unknown
    case closed
    case partiallyOpen
    case fullyOpen
}

/// Safe-area insets in points (a UIKit-free UIEdgeInsets).
struct DuoInsets: Equatable {
    var top: CGFloat
    var left: CGFloat
    var bottom: CGFloat
    var right: CGFloat

    static let zero = DuoInsets(top: 0, left: 0, bottom: 0, right: 0)
}

/// One reserved region of kind division, in the laid-out view's coordinates
/// (frame includes the region's margins, as UIKit reports it).
struct DuoDivisionRegion: Equatable {
    var frame: CGRect
    var isActive: Bool
}

struct DuoLayoutInput: Equatable {
    /// The view the screens are laid out in (the game's window/stage), points.
    var boundsSize: CGSize
    var safeArea: DuoInsets
    var status: DuoHingeStatus
    var divisions: [DuoDivisionRegion]
    /// Occlusion regions (active ones), same coordinate space.
    var occlusions: [CGRect]
    /// True when the window is the inner (unfolded) display, or a debug
    /// override says so (`-duoFakeInner 1`).
    var isInnerDisplay: Bool
    /// Whether the on-screen controls are shown (they need the side zones).
    var controlsVisible: Bool
    /// Swap screens: passed through; the places never move (only the pictures
    /// trade places, so two results that differ only here have the same rects).
    var swapScreens: Bool
}

// MARK: - Result

enum DuoPosture: String, Equatable {
    case halfOpenPortrait = "half-open-portrait"
    case flatPortrait = "flat-portrait"
    case unknownPortrait = "unknown-portrait"
    case halfOpenLandscape = "half-open-landscape"
    case flatLandscape = "flat-landscape"
    case unknownLandscape = "unknown-landscape"
    /// Hinge closed, portrait window on the outer display.
    case closedPortrait = "closed-portrait"
}

/// How the two screens are arranged.
enum DuoArrangement: String, Equatable {
    /// Upper screen above the band, touch screen below it (like a 3DS).
    case clamshell
    /// Both screens stacked in a centre column (landscape).
    case column
    /// Upper screen in the left half, touch screen in the right half (an
    /// active vertical band in landscape).
    case book
    /// Hinge closed (outer display, portrait): both screens stacked below the
    /// camera, the controls over the lower part of the touch screen.
    case closed
}

/// Where the on-screen controls go, in the same points as the screens.
struct DuoControlZones: Equatable {
    /// D-pad / Circle Pad side.
    var left: CGRect
    /// ABXY / C-stick side.
    var right: CGRect
    /// L / ZL.
    var shoulderLeft: CGRect
    /// R / ZR.
    var shoulderRight: CGRect
    /// Start / Select / Settings (below the touch screen in the clamshell).
    var centreStrip: CGRect
}

struct DuoLayoutResult: Equatable {
    var posture: DuoPosture
    var arrangement: DuoArrangement
    /// The bounds the rectangles were computed in.
    var boundsSize: CGSize
    var topRect: CGRect
    var bottomRect: CGRect
    /// The division band kept empty (nil when no band applies: landscape
    /// column without an active band). A 0 pt band marks the mid-line fallback.
    var band: CGRect?
    var controlZones: DuoControlZones
    var controlsVisible: Bool
    var swapScreens: Bool
    /// The occlusion rectangles the layout avoided (for the log line).
    var occlusions: [CGRect] = []

    /// The two rectangles normalised to the engine bounds (0...1, top-left
    /// origin), i.e. the shape `CustomScreenPlacement` stores. The engine runs
    /// in the picture stage's own points, so the fractions hold for that stage.
    func normalisedRects() -> (top: DuoNormalisedRect, bottom: DuoNormalisedRect) {
        (DuoNormalisedRect(topRect, in: boundsSize), DuoNormalisedRect(bottomRect, in: boundsSize))
    }

    /// The log line: `[3ds2apple] duo layout <posture> top=<rect>
    /// bottom=<rect> band=<rect|none> occlusion=<rect;rect|none>
    /// hinge=<degrees|unknown> path=<presenter|readback>`.
    func logLine(path: String, hingeDegrees: Double? = nil) -> String {
        let occlusionText = occlusions.isEmpty ? "none" : occlusions.map(Self.format).joined(separator: ";")
        let hingeText = hingeDegrees.map { Self.formatNumber(CGFloat($0)) } ?? "unknown"
        return "[3ds2apple] duo layout \(posture.rawValue) top=\(Self.format(topRect)) bottom=\(Self.format(bottomRect)) band=\(band.map(Self.format) ?? "none") occlusion=\(occlusionText) hinge=\(hingeText) path=\(path)"
    }

    /// True when two results put the screens and controls in the same places.
    /// Swap screens only trades the pictures between the two fixed rects, so a
    /// swap toggle alone is not a layout change (no log line, no touch release).
    static func samePlaces(_ a: DuoLayoutResult?, _ b: DuoLayoutResult?) -> Bool {
        guard var a, let b else { return a == nil && b == nil }
        a.swapScreens = b.swapScreens
        return a == b
    }

    static func format(_ rect: CGRect) -> String {
        [rect.minX, rect.minY, rect.width, rect.height].map(formatNumber).joined(separator: ",")
    }

    private static func formatNumber(_ value: CGFloat) -> String {
        let rounded = (Double(value) * 10).rounded() / 10
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.1f", rounded)
    }
}

/// A rectangle normalised to the stage (0...1).
struct DuoNormalisedRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(_ rect: CGRect, in size: CGSize) {
        let w = max(Double(size.width), 1)
        let h = max(Double(size.height), 1)
        x = Double(rect.minX) / w
        y = Double(rect.minY) / h
        width = Double(rect.width) / w
        height = Double(rect.height) / h
    }
}

// MARK: - Engine

enum DuoLayoutEngine {
    static let topAspect: CGFloat = 400.0 / 240.0
    static let bottomAspect: CGFloat = 320.0 / 240.0
    /// Minimum width of each clamshell side zone while the controls are shown.
    static let minimumSideZone: CGFloat = 112
    /// Side zones of the landscape centre column (the column is
    /// height-limited on the inner display).
    static let columnSideZone: CGFloat = 130
    /// Shoulder (L/R/ZL/ZR) strip height at the top of each side zone.
    static let shoulderHeight: CGFloat = 56
    /// Clamshell with the controls shown: the shoulder row's height, the
    /// touch screen's largest width and the narrowest control column beside
    /// it (ABXY of 48 pt one face + 6 pt apart, plus clearances).
    static let clamshellShoulderRow: CGFloat = 34
    static let clamshellTouchWidth: CGFloat = 363
    static let clamshellColumn: CGFloat = 145
    /// Below this touch width the clamshell keeps the compact arrangement.
    static let clamshellMinimumTouchWidth: CGFloat = 300
    /// Room kept below the touch screen for Start/Select/Settings.
    static let centreStripMinimum: CGFloat = 56
    /// Gap between the two screens of the landscape column.
    static let columnGap: CGFloat = 8
    /// Clearance kept between every control and the touch screen, the band
    /// and the window/safe-area edge.
    static let controlClearance: CGFloat = 10
    /// Smallest hit target for the Circle Pad, the D-pad arms and ABXY.
    static let minimumHitTarget: CGFloat = 44
    /// The ABXY diamond spans 2.44 buttons (offset 0.72: the diagonal
    /// neighbours just clear each other).
    static let faceSpanFactor: CGFloat = 2.44
    static let faceOffsetFactor: CGFloat = 0.72
    /// Clamshell side zone actually used while the controls are shown: at
    /// least `minimumSideZone`, and wide enough that the widest group (ABXY at
    /// 44 pt) keeps `controlClearance` on both sides (127.36 pt). The
    /// controls are scaled down to 44 pt first; the touch screen gives up
    /// only the rest.
    static var clamshellSideZone: CGFloat {
        max(minimumSideZone,
            faceSpanFactor * minimumHitTarget + 2 * controlClearance,
            2 * minimumHitTarget + 2 * controlClearance)
    }
    /// Book: distance kept between each screen and the band.
    static let bookBandInset: CGFloat = 12
    /// Book: distance kept between each screen and the window's outer edges
    /// (the left and right edges; the safe area wins where it is larger).
    static let bookEdgeInset: CGFloat = 12
    /// Book: gap between the screens' bottom edge and the first control row.
    static let bookScreenGap: CGFloat = 12
    /// Book: the L/R shoulder row, the sticks/buttons row (ABXY at its 54 pt
    /// maximum plus the clearance above and below) and the right pane's
    /// Start/Select/Settings strip.
    static let bookShoulderHeight: CGFloat = 36
    static let bookControlRowHeight: CGFloat = 152
    static let bookStripHeight: CGFloat = 52
    /// Book: the whole control block below the screens.
    static var bookControlsHeight: CGFloat { bookShoulderHeight + bookControlRowHeight + bookStripHeight }
    /// The inner display in points (iPhone Duo simulator profile, iPhone19,4).
    static let innerDisplaySize = CGSize(width: 669, height: 951)

    /// The outer display in points (iPhone Duo, hinge closed).
    static let outerDisplaySize = CGSize(width: 466, height: 678)

    /// Whether a window has the outer display's size (either orientation).
    /// Used only to read the picture stage from the fold probe there; the
    /// closed layout itself needs a closed hinge report.
    static func isOuterDisplaySized(_ size: CGSize, tolerance: CGFloat = 2) -> Bool {
        let short = min(size.width, size.height)
        let long = max(size.width, size.height)
        return abs(short - outerDisplaySize.width) <= tolerance
            && abs(long - outerDisplaySize.height) <= tolerance
    }

    /// Whether a window has the inner display's size (either orientation).
    /// Used only to decide whether the Duo layout may apply without a
    /// reported division; never to choose the band.
    static func isInnerDisplaySized(_ size: CGSize, tolerance: CGFloat = 2) -> Bool {
        let short = min(size.width, size.height)
        let long = max(size.width, size.height)
        return abs(short - innerDisplaySize.width) <= tolerance
            && abs(long - innerDisplaySize.height) <= tolerance
    }

    /// The camera/sensor occlusion of the inner display, as the iPhone Duo
    /// simulator (iOS 27.2, iPhone19,4) reports it while the status bar is
    /// visible. The game view hides the status bar, and then the simulator
    /// reports no occlusion at all, so a window size the app has never seen
    /// with its status bar (for example a rotation during a game) would place a
    /// screen under the camera. The fold source uses these only for an
    /// inner-display-sized window for which no occlusion was ever reported.
    static func fallbackOcclusions(forInnerWindow size: CGSize) -> [CGRect] {
        guard isInnerDisplaySized(size) else { return [] }
        if size.width < size.height {
            return [CGRect(x: size.width - 144, y: 0, width: 144, height: 82)]
        }
        return [CGRect(x: size.width - 84, y: 0, width: 84, height: 124)]
    }

    static func layout(_ input: DuoLayoutInput) -> DuoLayoutResult? {
        let bounds = CGRect(origin: .zero, size: input.boundsSize)
        guard bounds.width >= 100, bounds.height >= 100 else { return nil }
        // Closed: the outer display's own layout in portrait, stock
        // elsewhere.
        if input.status == .closed { return closedLayout(input) }

        let horizontal = horizontalDivision(input.divisions, in: bounds)
        let vertical = verticalDivision(input.divisions, in: bounds)
        guard input.isInnerDisplay || horizontal != nil || vertical != nil else { return nil }

        let isLandscape = bounds.width > bounds.height
        let posture = Self.posture(status: input.status, isLandscape: isLandscape)
        // The clamshell and the book avoid occlusions per screen pane;
        // the centre column cuts them off the whole usable area.
        let safe = usableRect(bounds: bounds, safeArea: input.safeArea, occlusions: [])
        let usable = usableRect(bounds: bounds, safeArea: input.safeArea, occlusions: input.occlusions)
        guard safe.width >= 100, safe.height >= 100, usable.width >= 100, usable.height >= 100 else { return nil }
        var result = arrange(input: input, posture: posture, bounds: bounds, safe: safe, usable: usable,
                             horizontal: horizontal, vertical: vertical, isLandscape: isLandscape)
        result?.occlusions = input.occlusions
        return result
    }

    private static func arrange(input: DuoLayoutInput, posture: DuoPosture, bounds: CGRect,
                                safe: CGRect, usable: CGRect,
                                horizontal: DuoDivisionRegion?, vertical: DuoDivisionRegion?,
                                isLandscape: Bool) -> DuoLayoutResult? {
        if !isLandscape {
            // Portrait (half open, flat or unknown): the clamshell split; a vertical region in portrait is
            // not a fold we can split on, so it falls back to the mid-line.
            let band = horizontal?.frame
                ?? CGRect(x: bounds.minX, y: bounds.midY, width: bounds.width, height: 0)
            return clamshell(input: input, posture: posture, bounds: bounds, usable: safe, band: band)
        }
        // Landscape. An active horizontal band (laptop-style hold) splits like
        // the clamshell; an active vertical band is the book; otherwise
        // the centre column.
        if let horizontal, horizontal.isActive,
           let result = clamshell(input: input, posture: posture, bounds: bounds,
                                  usable: safe, band: horizontal.frame) {
            return result
        }
        if let vertical, vertical.isActive {
            if let result = book(input: input, posture: posture, bounds: bounds, usable: safe, band: vertical.frame) {
                return result
            }
            // Panes too narrow for the book: the column only if it stays off the band.
            guard var kept = column(input: input, posture: posture, bounds: bounds, usable: usable),
                  !crosses(kept.topRect, band: vertical.frame),
                  !crosses(kept.bottomRect, band: vertical.frame) else { return nil }
            kept.band = vertical.frame
            return kept
        }
        if posture == .flatLandscape, input.controlsVisible,
           let wide = wideTopColumn(input: input, posture: posture, bounds: bounds, usable: usable) {
            return wide
        }
        return column(input: input, posture: posture, bounds: bounds, usable: usable)
    }

    // MARK: Posture

    static func posture(status: DuoHingeStatus, isLandscape: Bool) -> DuoPosture {
        switch (status, isLandscape) {
        case (.partiallyOpen, false): return .halfOpenPortrait
        case (.fullyOpen, false): return .flatPortrait
        case (_, false): return .unknownPortrait
        case (.partiallyOpen, true): return .halfOpenLandscape
        case (.fullyOpen, true): return .flatLandscape
        case (_, true): return .unknownLandscape
        }
    }

    // MARK: Regions

    /// The first usable horizontal division (active ones first): clipped to the
    /// bounds, spanning at least 90 % of the width and strictly inside the
    /// height (nxnative's validity rule; zero-height regions are kept).
    static func horizontalDivision(_ regions: [DuoDivisionRegion],
                                   in bounds: CGRect) -> DuoDivisionRegion? {
        ordered(regions).lazy.compactMap { region -> DuoDivisionRegion? in
            guard let clipped = clip(region.frame, to: bounds),
                  clipped.width > clipped.height,
                  clipped.width >= bounds.width * 0.9,
                  clipped.minY > bounds.minY, clipped.maxY < bounds.maxY else { return nil }
            return DuoDivisionRegion(frame: clipped, isActive: region.isActive)
        }.first
    }

    /// The first usable vertical division (active ones first), same rules on the
    /// other axis.
    static func verticalDivision(_ regions: [DuoDivisionRegion],
                                 in bounds: CGRect) -> DuoDivisionRegion? {
        ordered(regions).lazy.compactMap { region -> DuoDivisionRegion? in
            guard let clipped = clip(region.frame, to: bounds),
                  clipped.height > clipped.width,
                  clipped.height >= bounds.height * 0.9,
                  clipped.minX > bounds.minX, clipped.maxX < bounds.maxX else { return nil }
            return DuoDivisionRegion(frame: clipped, isActive: region.isActive)
        }.first
    }

    private static func ordered(_ regions: [DuoDivisionRegion]) -> [DuoDivisionRegion] {
        regions.filter(\.isActive) + regions.filter { !$0.isActive }
    }

    /// Intersection that keeps zero-thickness rectangles (CGRect.intersection
    /// returns null for them).
    private static func clip(_ rect: CGRect, to bounds: CGRect) -> CGRect? {
        let r = rect.standardized
        let minX = max(r.minX, bounds.minX), maxX = min(r.maxX, bounds.maxX)
        let minY = max(r.minY, bounds.minY), maxY = min(r.maxY, bounds.maxY)
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// True when `rect` overlaps the band's interior or straddles a 0 pt band.
    static func crosses(_ rect: CGRect, band: CGRect) -> Bool {
        let eps: CGFloat = 0.01
        if band.width >= band.height {
            // Horizontal band: the rect must lie entirely above or below it,
            // unless it does not reach the band horizontally at all.
            guard rect.maxX > band.minX + eps, rect.minX < band.maxX - eps else { return false }
            return rect.maxY > band.minY + eps && rect.minY < band.maxY - eps
        }
        guard rect.maxY > band.minY + eps, rect.minY < band.maxY - eps else { return false }
        return rect.maxX > band.minX + eps && rect.minX < band.maxX - eps
    }

    /// The safe area minus every occlusion region, each cut off along the side
    /// that loses the least area (occlusions are edge strips in practice).
    static func usableRect(bounds: CGRect, safeArea: DuoInsets, occlusions: [CGRect]) -> CGRect {
        var r = CGRect(x: bounds.minX + safeArea.left,
                       y: bounds.minY + safeArea.top,
                       width: bounds.width - safeArea.left - safeArea.right,
                       height: bounds.height - safeArea.top - safeArea.bottom)
        for occlusion in occlusions {
            let o = r.intersection(occlusion)
            guard !o.isNull, o.width > 0, o.height > 0 else { continue }
            let cuts: [(CGFloat, CGRect)] = [
                ((o.maxX - r.minX) * r.height,
                 CGRect(x: o.maxX, y: r.minY, width: r.maxX - o.maxX, height: r.height)),
                ((r.maxX - o.minX) * r.height,
                 CGRect(x: r.minX, y: r.minY, width: o.minX - r.minX, height: r.height)),
                ((o.maxY - r.minY) * r.width,
                 CGRect(x: r.minX, y: o.maxY, width: r.width, height: r.maxY - o.maxY)),
                ((r.maxY - o.minY) * r.width,
                 CGRect(x: r.minX, y: r.minY, width: r.width, height: o.minY - r.minY)),
            ]
            if let best = cuts.min(by: { $0.0 < $1.0 }) { r = best.1 }
        }
        return r
    }

    // MARK: Geometry helpers

    /// The largest rect of `aspect` (width / height) inside `rect`, centred.
    static func aspectFit(_ aspect: CGFloat, in rect: CGRect) -> CGRect {
        guard rect.width > 0, rect.height > 0, aspect > 0 else {
            return CGRect(x: rect.midX, y: rect.midY, width: 0, height: 0)
        }
        var width = rect.width
        var height = width / aspect
        if height > rect.height {
            height = rect.height
            width = height * aspect
        }
        return CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    /// The part of a screen pane that no occlusion overlaps. Each
    /// overlapping occlusion is cut off along the side that leaves room for the
    /// biggest picture of `aspect` (a camera notch at the top edge of the upper
    /// pane moves the top screen below it rather than narrowing it).
    static func clearPane(_ pane: CGRect, aspect: CGFloat, occlusions: [CGRect]) -> CGRect {
        var r = pane
        for occlusion in occlusions {
            let o = r.intersection(occlusion)
            guard !o.isNull, o.width > 0.01, o.height > 0.01 else { continue }
            let cuts = [
                CGRect(x: o.maxX, y: r.minY, width: r.maxX - o.maxX, height: r.height),
                CGRect(x: r.minX, y: r.minY, width: o.minX - r.minX, height: r.height),
                CGRect(x: r.minX, y: o.maxY, width: r.width, height: r.maxY - o.maxY),
                CGRect(x: r.minX, y: r.minY, width: r.width, height: o.minY - r.minY),
            ].filter { $0.width > 0 && $0.height > 0 }
            func area(_ rect: CGRect) -> CGFloat {
                let fitted = aspectFit(aspect, in: rect)
                return fitted.width * fitted.height
            }
            guard let best = cuts.max(by: { area($0) < area($1) }) else {
                return CGRect(x: r.midX, y: r.midY, width: 0, height: 0)
            }
            r = best
        }
        return r
    }

    // MARK: Clamshell

    private static func clamshell(input: DuoLayoutInput, posture: DuoPosture, bounds: CGRect,
                                  usable: CGRect, band: CGRect) -> DuoLayoutResult? {
        let upperPane = CGRect(x: usable.minX, y: usable.minY,
                               width: usable.width, height: band.minY - usable.minY)
        let lowerPane = CGRect(x: usable.minX, y: band.maxY,
                               width: usable.width, height: usable.maxY - band.maxY)
        guard upperPane.height >= 60, lowerPane.height >= 60 else { return nil }
        // The top screen is re-fitted below (or beside) any camera/sensor
        // occlusion, even where the safe area passed in does not cover it.
        let upper = clearPane(upperPane, aspect: topAspect, occlusions: input.occlusions)
        let lower = clearPane(lowerPane, aspect: bottomAspect, occlusions: input.occlusions)
        guard upper.height >= 40, lower.height >= 60 else { return nil }
        let top = aspectFit(topAspect, in: upper)

        let bottom: CGRect
        let skinWidth = min(clamshellTouchWidth, lower.width - 2 * clamshellColumn)
        if input.controlsVisible, skinWidth >= clamshellMinimumTouchWidth {
            // Laid out like a hand-held skin: the shoulder row right under
            // the band, the touch screen (at most `clamshellTouchWidth`)
            // centred under it, a control column of at least
            // `clamshellColumn` on each side and the utility row under it.
            let c = controlClearance
            let top = lower.minY + c + clamshellShoulderRow + c
            let maxHeight = lower.maxY - top - c - DuoControlPlan.smallButton - c
            let width = min(skinWidth, maxHeight * bottomAspect)
            guard width >= clamshellMinimumTouchWidth else { return nil }
            bottom = CGRect(x: lower.midX - width / 2, y: top, width: width, height: width / bottomAspect)
            let zones = DuoControlZones(
                left: CGRect(x: lower.minX, y: lower.minY, width: bottom.minX - lower.minX, height: lower.maxY - lower.minY),
                right: CGRect(x: bottom.maxX, y: lower.minY, width: lower.maxX - bottom.maxX, height: lower.maxY - lower.minY),
                shoulderLeft: CGRect(x: lower.minX, y: lower.minY, width: lower.width / 2, height: top - lower.minY),
                shoulderRight: CGRect(x: lower.midX, y: lower.minY, width: lower.width / 2, height: top - lower.minY),
                centreStrip: CGRect(x: bottom.minX, y: bottom.maxY, width: bottom.width,
                                    height: max(lower.maxY - bottom.maxY, 0)))
            return DuoLayoutResult(posture: posture, arrangement: .clamshell, boundsSize: bounds.size,
                                   topRect: aspectFit(topAspect, in: upper), bottomRect: bottom,
                                   band: band, controlZones: zones,
                                   controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
        } else if input.controlsVisible {
            // A narrower window: side zones of `clamshellSideZone`, the touch
            // screen centred between them, top-aligned under the band.
            let maxWidth = lower.width - 2 * clamshellSideZone
            let maxHeight = lower.height - centreStripMinimum
            let width = min(maxWidth, maxHeight * bottomAspect)
            guard width >= 80 else { return nil }
            bottom = CGRect(x: lower.midX - width / 2, y: lower.minY,
                            width: width, height: width / bottomAspect)
        } else {
            let fitted = aspectFit(bottomAspect, in: lower)
            bottom = CGRect(x: fitted.minX, y: lower.minY, width: fitted.width, height: fitted.height)
        }

        let sideLeft = bottom.minX - lower.minX
        let sideRight = lower.maxX - bottom.maxX
        let shoulder = min(shoulderHeight, lower.height / 4)
        let zones = DuoControlZones(
            left: CGRect(x: lower.minX, y: lower.minY + shoulder,
                         width: sideLeft, height: lower.height - shoulder),
            right: CGRect(x: bottom.maxX, y: lower.minY + shoulder,
                          width: sideRight, height: lower.height - shoulder),
            shoulderLeft: CGRect(x: lower.minX, y: lower.minY, width: sideLeft, height: shoulder),
            shoulderRight: CGRect(x: bottom.maxX, y: lower.minY, width: sideRight, height: shoulder),
            centreStrip: CGRect(x: bottom.minX, y: bottom.maxY,
                                width: bottom.width, height: max(lower.maxY - bottom.maxY, 0))
        )
        return DuoLayoutResult(posture: posture, arrangement: .clamshell, boundsSize: bounds.size,
                               topRect: top, bottomRect: bottom, band: band, controlZones: zones,
                               controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
    }

    // MARK: Closed (outer display, portrait)

    /// Height of the outer display's camera region, as the device reports it
    /// (382,0 84x82 on a 466x678 window). Used for a side inset that comes
    /// without an occlusion region.
    static let outerCameraHeight: CGFloat = 82

    /// The outer display's layout while the hinge is closed (portrait window
    /// that is not inner-display sized), or nil. `layout(_:)` returns it for a
    /// closed hinge.
    static func closedLayout(_ input: DuoLayoutInput) -> DuoLayoutResult? {
        let bounds = CGRect(origin: .zero, size: input.boundsSize)
        guard input.status == .closed, bounds.width >= 100, bounds.height >= 100 else { return nil }
        var result = closed(input: input, bounds: bounds)
        result?.occlusions = input.occlusions
        return result
    }

    /// Closed with the controls shown: the hand-held skin arrangement under
    /// the upper screen (shoulder row, touch screen centred between two
    /// control columns sized for 40 pt ABXY, utility row under it). Nil when
    /// it does not fit (the controls then go over the touch screen).
    private static func closedSkin(input: DuoLayoutInput, bounds: CGRect, safe: CGRect,
                                   top: CGRect) -> DuoLayoutResult? {
        let c = controlClearance
        let face = DuoControlPlan.skinMinimums(
            DuoLayoutResult(posture: .closedPortrait, arrangement: .closed, boundsSize: bounds.size,
                            topRect: top, bottomRect: top, band: nil,
                            controlZones: DuoControlZones(left: .zero, right: .zero, shoulderLeft: .zero,
                                                          shoulderRight: .zero, centreStrip: .zero),
                            controlsVisible: true, swapScreens: false)).face
        let column = face + 2 * (face + DuoControlPlan.faceGap) / 2.squareRoot() + 2 * c
        let touchTop = top.maxY + c + clamshellShoulderRow + c
        let maxHeight = safe.maxY - c - DuoControlPlan.smallButton - c - touchTop
        let width = min(safe.width - 2 * column, maxHeight * bottomAspect)
        guard width >= 160 else { return nil }
        let bottom = CGRect(x: safe.midX - width / 2, y: touchTop, width: width, height: width / bottomAspect)
        let zones = DuoControlZones(
            left: CGRect(x: safe.minX, y: top.maxY, width: bottom.minX - safe.minX, height: safe.maxY - top.maxY),
            right: CGRect(x: bottom.maxX, y: top.maxY, width: safe.maxX - bottom.maxX, height: safe.maxY - top.maxY),
            shoulderLeft: CGRect(x: safe.minX, y: top.maxY, width: safe.width / 2, height: touchTop - top.maxY),
            shoulderRight: CGRect(x: safe.midX, y: top.maxY, width: safe.width / 2, height: touchTop - top.maxY),
            centreStrip: CGRect(x: bottom.minX, y: bottom.maxY, width: bottom.width, height: safe.maxY - bottom.maxY))
        let result = DuoLayoutResult(posture: .closedPortrait, arrangement: .closed, boundsSize: bounds.size,
                                     topRect: top, bottomRect: bottom, band: nil, controlZones: zones,
                                     controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
        return DuoControlPlan.skinFits(result) ? result : nil
    }

    private static func closed(input: DuoLayoutInput, bounds: CGRect) -> DuoLayoutResult? {
        guard bounds.height > bounds.width, !isInnerDisplaySized(bounds.size) else { return nil }
        // The outer display reports its camera twice: as an occlusion region
        // at the top-right corner and as a right safe-area inset that runs
        // the full height. Taking the inset as given leaves a 382 pt wide
        // column for the screens and controls, so only the top and bottom
        // insets bound the layout here and each side inset counts as the
        // camera's corner rect (the reported region, or the inset's width x
        // outerCameraHeight at the top when no region is reported).
        let safe = CGRect(x: bounds.minX, y: bounds.minY + input.safeArea.top, width: bounds.width,
                          height: bounds.height - input.safeArea.top - input.safeArea.bottom)
        guard safe.width >= 200, safe.height >= 300 else { return nil }
        // While the display changes, the camera region is briefly reported
        // taller than it is (same origin and width, larger height); the
        // fold source remembers every report for a window size, so only the
        // shortest report of each region counts and the screens do not jump.
        var camera = input.occlusions.filter { o in
            !input.occlusions.contains { other in
                abs(other.minX - o.minX) < 0.5 && abs(other.minY - o.minY) < 0.5
                    && abs(other.width - o.width) < 0.5 && other.height < o.height - 0.5
            }
        }
        let sideStrips = [
            CGRect(x: bounds.minX, y: bounds.minY, width: input.safeArea.left, height: bounds.height),
            CGRect(x: bounds.maxX - input.safeArea.right, y: bounds.minY,
                   width: input.safeArea.right, height: bounds.height),
        ]
        for strip in sideStrips where strip.width > 0.5 {
            let reported = camera.contains { !$0.intersection(strip).isNull && $0.intersection(strip).width > 0.5 }
            if !reported {
                camera.append(CGRect(x: strip.minX, y: strip.minY, width: strip.width, height: outerCameraHeight))
            }
        }
        let upper = clearPane(safe, aspect: topAspect, occlusions: camera)
        guard upper.width >= 100, upper.height >= 200 else { return nil }
        // The upper screen as large as the pane allows, at its top; the touch
        // screen fills what is left below it, centred.
        var top = aspectFit(topAspect, in: upper)
        top.origin.y = upper.minY
        if input.controlsVisible, let skin = closedSkin(input: input, bounds: bounds, safe: safe, top: top) {
            return skin
        }
        var bottom = aspectFit(bottomAspect, in: CGRect(x: safe.minX, y: top.maxY,
                                                        width: safe.width, height: safe.maxY - top.maxY))
        bottom.origin.y = top.maxY
        if bottom.width < safe.width * 0.6 {
            // Not enough room below: both screens one width, stacked.
            let width = min(upper.width, (safe.maxY - upper.minY) / (1 / topAspect + 1 / bottomAspect))
            top = CGRect(x: upper.midX - width / 2, y: upper.minY, width: width, height: width / topAspect)
            bottom = CGRect(x: upper.midX - width / 2, y: top.maxY, width: width, height: width / bottomAspect)
        }
        guard bottom.width >= 80 else { return nil }
        // The controls go over the touch screen's lower part, across the
        // safe width: the plan anchors them at the bottom safe edge.
        let area = CGRect(x: safe.minX, y: bottom.minY, width: safe.width, height: safe.maxY - bottom.minY)
        let half = area.width / 2
        let zones = DuoControlZones(
            left: CGRect(x: area.minX, y: area.minY, width: half, height: area.height),
            right: CGRect(x: area.minX + half, y: area.minY, width: half, height: area.height),
            shoulderLeft: CGRect(x: area.minX, y: area.minY, width: half, height: 0),
            shoulderRight: CGRect(x: area.minX + half, y: area.minY, width: half, height: 0),
            centreStrip: CGRect(x: area.minX, y: area.maxY, width: area.width, height: 0)
        )
        return DuoLayoutResult(posture: .closedPortrait, arrangement: .closed, boundsSize: bounds.size,
                               topRect: top, bottomRect: bottom, band: nil, controlZones: zones,
                               controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
    }

    // MARK: Column

    private static func column(input: DuoLayoutInput, posture: DuoPosture, bounds: CGRect,
                               usable: CGRect) -> DuoLayoutResult? {
        let side = input.controlsVisible ? columnSideZone : 0
        let maxWidth = usable.width - 2 * side
        let heightPerWidth = 1 / topAspect + 1 / bottomAspect
        let width = min(maxWidth, (usable.height - columnGap) / heightPerWidth)
        guard width >= 80 else { return nil }
        let total = width * heightPerWidth + columnGap
        let originY = usable.minY + (usable.height - total) / 2
        let x = usable.midX - width / 2
        let top = CGRect(x: x, y: originY, width: width, height: width / topAspect)
        let bottom = CGRect(x: x, y: top.maxY + columnGap, width: width, height: width / bottomAspect)
        let sideLeft = x - usable.minX
        let sideRight = usable.maxX - (x + width)
        let shoulder = min(shoulderHeight, usable.height / 4)
        let zones = DuoControlZones(
            left: CGRect(x: usable.minX, y: usable.minY + shoulder,
                         width: sideLeft, height: usable.height - shoulder),
            right: CGRect(x: x + width, y: usable.minY + shoulder,
                          width: sideRight, height: usable.height - shoulder),
            shoulderLeft: CGRect(x: usable.minX, y: usable.minY, width: sideLeft, height: shoulder),
            shoulderRight: CGRect(x: x + width, y: usable.minY, width: sideRight, height: shoulder),
            centreStrip: CGRect(x: x, y: bottom.maxY, width: width, height: max(usable.maxY - bottom.maxY, 0))
        )
        return DuoLayoutResult(posture: posture, arrangement: .column, boundsSize: bounds.size,
                               topRect: top, bottomRect: bottom, band: nil, controlZones: zones,
                               controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
    }

    // MARK: Wide-top column (flat landscape)

    /// Smallest top screen width of the wide-top column, and the smallest
    /// touch screen width it keeps.
    static let wideTopMinimumWidth: CGFloat = 540
    static let wideTopMinimumTouchWidth: CGFloat = 340

    /// Flat landscape with the controls shown: the top screen first, as wide
    /// as the hand-held skin arrangement beside the touch screen allows at
    /// full size (54 pt ABXY, the 128 pt D-pad, a 60 pt C-stick), top-aligned under the safe
    /// top and centred in the width left of the camera; the touch screen
    /// centred below it in the remaining height (at least
    /// `wideTopMinimumTouchWidth`); the controls in the two columns beside
    /// it. The top width is tried in 10 pt steps from the usable width down
    /// to `wideTopMinimumWidth`; nil when nothing fits (the caller uses the
    /// equal-width column).
    private static func wideTopColumn(input: DuoLayoutInput, posture: DuoPosture, bounds: CGRect,
                                      usable: CGRect) -> DuoLayoutResult? {
        var width = (min(usable.width, (usable.height - columnGap) * topAspect) / 10).rounded(.down) * 10
        while width >= wideTopMinimumWidth {
            defer { width -= 10 }
            let top = CGRect(x: usable.midX - width / 2, y: usable.minY, width: width, height: width / topAspect)
            let height = usable.maxY - top.maxY - columnGap
            let bottomWidth = height * bottomAspect
            guard bottomWidth >= wideTopMinimumTouchWidth else { continue }
            let bottom = CGRect(x: usable.midX - bottomWidth / 2, y: top.maxY + columnGap,
                                width: bottomWidth, height: height)
            let zones = DuoControlZones(
                left: CGRect(x: usable.minX, y: top.maxY, width: bottom.minX - usable.minX, height: usable.maxY - top.maxY),
                right: CGRect(x: bottom.maxX, y: top.maxY, width: usable.maxX - bottom.maxX, height: usable.maxY - top.maxY),
                shoulderLeft: CGRect(x: usable.minX, y: top.maxY, width: bottom.minX - usable.minX, height: 0),
                shoulderRight: CGRect(x: bottom.maxX, y: top.maxY, width: usable.maxX - bottom.maxX, height: 0),
                centreStrip: CGRect(x: bottom.minX, y: bottom.maxY, width: bottom.width, height: 0))
            let result = DuoLayoutResult(posture: posture, arrangement: .column, boundsSize: bounds.size,
                                         topRect: top, bottomRect: bottom, band: nil, controlZones: zones,
                                         controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
            if DuoControlPlan.skinFitsAtFullSize(result) { return result }
        }
        return nil
    }

    // MARK: Book (active vertical band in a landscape window)

    private static func book(input: DuoLayoutInput, posture: DuoPosture, bounds: CGRect,
                             usable: CGRect, band: CGRect) -> DuoLayoutResult? {
        // Each pane keeps bookBandInset from the band; an occlusion in a pane
        // (the camera at the right edge) ends that pane's usable width at the
        // occlusion, so screens and controls both stay clear of it.
        // Both panes also keep bookEdgeInset from the window's left and right
        // edges (rounded display corners), or the safe area where it is larger.
        let outerLeft = max(usable.minX, bounds.minX + bookEdgeInset)
        let outerRight = min(usable.maxX, bounds.maxX - bookEdgeInset)
        let leftPane = narrowed(CGRect(x: outerLeft, y: usable.minY,
                                       width: band.minX - bookBandInset - outerLeft, height: usable.height),
                                by: input.occlusions)
        let rightPane = narrowed(CGRect(x: band.maxX + bookBandInset, y: usable.minY,
                                        width: outerRight - band.maxX - bookBandInset, height: usable.height),
                                 by: input.occlusions)
        guard leftPane.width >= minimumSideZone, rightPane.width >= minimumSideZone else { return nil }
        // Both screens one height and top-aligned, each centred in its
        // pane; the block (screens, gap, control rows) centred vertically.
        let controls = input.controlsVisible ? bookControlsHeight : 0
        let gap = input.controlsVisible ? bookScreenGap : 0
        let height = min(leftPane.width / topAspect, rightPane.width / bottomAspect,
                         usable.height - gap - controls)
        guard height >= 48 else { return nil }
        let y = usable.minY + (usable.height - (height + gap + controls)) / 2
        let top = CGRect(x: leftPane.midX - height * topAspect / 2, y: y,
                         width: height * topAspect, height: height)
        let bottom = CGRect(x: rightPane.midX - height * bottomAspect / 2, y: y,
                            width: height * bottomAspect, height: height)

        // Controls below the screens in each pane: L and R on one row, the
        // sticks/buttons row, then Start/Select/Settings in the right pane.
        let controlTop = y + height + bookScreenGap
        let zones: DuoControlZones
        if input.controlsVisible {
            let rowTop = controlTop + bookShoulderHeight
            zones = DuoControlZones(
                left: CGRect(x: leftPane.minX, y: rowTop, width: leftPane.width, height: bookControlRowHeight),
                right: CGRect(x: rightPane.minX, y: rowTop, width: rightPane.width, height: bookControlRowHeight),
                shoulderLeft: CGRect(x: leftPane.minX, y: controlTop, width: leftPane.width, height: bookShoulderHeight),
                shoulderRight: CGRect(x: rightPane.minX, y: controlTop, width: rightPane.width, height: bookShoulderHeight),
                centreStrip: CGRect(x: rightPane.minX, y: rowTop + bookControlRowHeight,
                                    width: rightPane.width, height: bookStripHeight)
            )
        } else {
            // Only Settings is drawn: it takes the free area below the screens.
            let below = max(usable.maxY - controlTop, 0)
            zones = DuoControlZones(
                left: CGRect(x: leftPane.minX, y: controlTop, width: leftPane.width, height: below),
                right: CGRect(x: rightPane.minX, y: controlTop, width: rightPane.width, height: below),
                shoulderLeft: CGRect(x: leftPane.minX, y: controlTop, width: leftPane.width, height: 0),
                shoulderRight: CGRect(x: rightPane.minX, y: controlTop, width: rightPane.width, height: 0),
                centreStrip: CGRect(x: rightPane.minX, y: usable.maxY, width: rightPane.width, height: 0)
            )
        }
        return DuoLayoutResult(posture: posture, arrangement: .book, boundsSize: bounds.size,
                               topRect: top, bottomRect: bottom, band: band, controlZones: zones,
                               controlsVisible: input.controlsVisible, swapScreens: input.swapScreens)
    }

    /// A book pane without the occlusions that overlap it: each one ends the
    /// pane at its near edge (an occlusion right of the pane's centre moves
    /// the right edge in, one left of it the left edge).
    static func narrowed(_ pane: CGRect, by occlusions: [CGRect]) -> CGRect {
        var r = pane
        for occlusion in occlusions {
            let o = r.intersection(occlusion)
            guard !o.isNull, o.width > 0.01, o.height > 0.01 else { continue }
            if o.midX >= r.midX {
                r = CGRect(x: r.minX, y: r.minY, width: max(o.minX - r.minX, 0), height: r.height)
            } else {
                r = CGRect(x: o.maxX, y: r.minY, width: max(r.maxX - o.maxX, 0), height: r.height)
            }
        }
        return r
    }
}

// MARK: - Control plan

/// One on-screen control: centre and diameter in points (`width` is the drawn
/// width; the L/R/ZL/ZR pills are 1.65x wider than their diameter).
struct DuoControlSpot: Equatable {
    var center: CGPoint
    var diameter: CGFloat
    var width: CGFloat
}

/// The Duo default control positions for a layout result, keyed by the app's
/// `ControlElement` raw values. GameView turns them into a ControlLayoutProfile
/// (normalised to the stage) instead of touching the user's saved layout.
enum DuoControlPlan {
    /// Drawn width / diameter of the shoulder pills (VirtualControlsView).
    static let pillWidthFactor: CGFloat = 1.65
    /// Drawn width / diameter of the Select and Start capsules
    /// (ControlElement.widthRatio).
    static let capsuleWidthFactor: CGFloat = 1.55

    /// Drawn width / diameter of a round (non-pill) control.
    static func widthFactor(_ key: String) -> CGFloat {
        key == "buttonSelect" || key == "buttonStart" ? capsuleWidthFactor : 1
    }

    /// The face buttons of the Duo profile are drawn and hit-tested as
    /// circles: the diamond puts diagonal neighbours one face + faceGap apart
    /// centre to centre, where square frames would meet at the corners.
    static let circularFaceKeys: Set<String> = ["buttonA", "buttonB", "buttonX", "buttonY"]

    /// Whether the app draws and hit-tests a control of the Duo profile as a
    /// circle (the face buttons and the analog sticks); every other control
    /// is its box.
    static func isCircularTouchTarget(_ key: String) -> Bool {
        circularFaceKeys.contains(key) || key == "circlePad" || key == "cStick"
    }

    static func spots(for result: DuoLayoutResult) -> [String: DuoControlSpot] {
        var spots: [String: DuoControlSpot] = [:]
        let zones = result.controlZones
        func put(_ key: String, _ center: CGPoint, _ diameter: CGFloat, pill: Bool = false) {
            let d = max(diameter, 18)
            spots[key] = DuoControlSpot(center: center, diameter: d, width: d * (pill ? pillWidthFactor : widthFactor(key)))
        }

        if !result.controlsVisible {
            // Only the Settings button is drawn while the virtual controls
            // are hidden, so it is the only spot planned.
            placeSettingsOnly(result, into: &spots)
            return spots
        }

        // Hand-held placements: the controls sit low, where the thumbs rest
        // when the phone is held at its lower edge. Each falls back to the
        // zone-filling placement below when the window is too small for it.
        let placed: Bool
        switch result.arrangement {
        case .clamshell: placed = placeClamshell(result, into: &spots)
        case .column: placed = placeColumn(result, into: &spots)
        case .closed: placed = placeClosed(result, into: &spots)
        case .book: placed = false
        }
        if placed { return spots }
        spots.removeAll()

        let strip = zones.centreStrip
        let stripItems = ["quickLoad", "fastForward", "buttonSelect", "settings",
                          "buttonStart", "swapScreens", "quickSave"]
        let stripUsable = strip.height >= 30 && strip.width >= CGFloat(stripItems.count) * 30
        // When the strip cannot take the small buttons they go to a bottom row
        // in each side zone, and the sticks move up to make room.
        let sideRow: CGFloat = stripUsable ? 0 : 44

        // Every group keeps `controlClearance` from its zone's edges (the
        // touch screen, the band and the window edge are the zone edges), and
        // shrinks towards the 44 pt hit target before the engine narrows the
        // touch screen.
        let c = DuoLayoutEngine.controlClearance

        // Left: Circle Pad above the D-pad (stacked), or side by side in a wide zone.
        let left = CGRect(x: zones.left.minX, y: zones.left.minY,
                          width: zones.left.width, height: max(zones.left.height - sideRow, 0))
        if left.height >= left.width * 1.2 || left.width < 260 {
            let d = min(100, left.width - 2 * c, left.height * 0.42)
            put("circlePad", CGPoint(x: left.midX, y: left.minY + left.height * 0.27), d)
            dpad(center: CGPoint(x: left.midX, y: left.minY + left.height * 0.70), span: d, into: &spots)
        } else {
            let d = min(100, left.height - 2 * c, left.width * 0.42)
            put("circlePad", CGPoint(x: left.minX + left.width * 0.28, y: left.midY), d)
            dpad(center: CGPoint(x: left.minX + left.width * 0.72, y: left.midY), span: d, into: &spots)
        }

        // Right: ABXY diamond above the C-stick.
        let right = CGRect(x: zones.right.minX, y: zones.right.minY,
                           width: zones.right.width, height: max(zones.right.height - sideRow, 0))
        let stacked = right.height >= right.width * 1.2 || right.width < 260
        // The diamond puts diagonal neighbours one face + faceGap apart
        // (span face + 2 x offset), inside the zone less the clearance.
        let faceRoom = min(right.width - 2 * c, stacked ? right.height * 0.55 - 4 : right.height - 2 * c)
        let face = min(54, (faceRoom - faceGap * 2.squareRoot()) / (1 + 2.squareRoot()))
        let faceCenter = stacked
            ? CGPoint(x: right.midX, y: right.minY + right.height * 0.30)
            : CGPoint(x: right.minX + right.width * 0.34, y: right.midY)
        let offset = (face + faceGap) / 2.squareRoot()
        put("buttonA", CGPoint(x: faceCenter.x + offset, y: faceCenter.y), face)
        put("buttonB", CGPoint(x: faceCenter.x, y: faceCenter.y + offset), face)
        put("buttonX", CGPoint(x: faceCenter.x, y: faceCenter.y - offset), face)
        put("buttonY", CGPoint(x: faceCenter.x - offset, y: faceCenter.y), face)
        let stick = min(70, right.width - 2 * c, right.height * 0.3)
        put("cStick", stacked
                ? CGPoint(x: right.midX, y: right.minY + right.height * 0.76)
                : CGPoint(x: right.minX + right.width * 0.78, y: right.midY), stick)

        // Shoulders: L outside, ZL inside (towards the screen); mirrored right.
        // Each pill is kept `controlClearance` inside its zone horizontally.
        let shoulderD = min(30, zones.shoulderLeft.height - 8, zones.shoulderLeft.width / 4.2)
        let triggerD = shoulderD * 0.85
        let sl = zones.shoulderLeft, sr = zones.shoulderRight
        func pillX(_ x: CGFloat, _ d: CGFloat, in zone: CGRect) -> CGFloat {
            let half = d * pillWidthFactor / 2
            let lo = zone.minX + c + half, hi = zone.maxX - c - half
            return lo <= hi ? min(max(x, lo), hi) : zone.midX
        }
        put("buttonL", CGPoint(x: pillX(sl.minX + sl.width * 0.31, shoulderD, in: sl), y: sl.midY), shoulderD, pill: true)
        put("buttonZL", CGPoint(x: pillX(sl.minX + sl.width * 0.76, triggerD, in: sl), y: sl.midY), triggerD, pill: true)
        put("buttonR", CGPoint(x: pillX(sr.minX + sr.width * 0.69, shoulderD, in: sr), y: sr.midY), shoulderD, pill: true)
        put("buttonZR", CGPoint(x: pillX(sr.minX + sr.width * 0.24, triggerD, in: sr), y: sr.midY), triggerD, pill: true)

        if stripUsable {
            smallRow(stripItems, minX: strip.minX, maxX: strip.maxX, y: strip.minY + min(strip.height / 2, 34),
                     maxDiameter: strip.height - 6, into: &spots)
        } else {
            let leftRow = ["quickLoad", "buttonSelect", "settings"]
            let rightRow = ["fastForward", "buttonStart", "swapScreens", "quickSave"]
            for (keys, zone) in [(leftRow, zones.left), (rightRow, zones.right)] {
                smallRow(keys, minX: zone.minX, maxX: zone.maxX, y: zone.maxY - 26, maxDiameter: 34, into: &spots)
            }
        }
        return spots
    }


    // MARK: Hand-held placements

    /// Face button size where there is room (ABXY), and the space kept
    /// between two face buttons.
    static let comfortableFace: CGFloat = 54
    static let faceGap: CGFloat = 6
    /// Start/Select/Settings and the other small round buttons.
    static let smallButton: CGFloat = 34
    /// Space kept between the small buttons of one row.
    static let smallButtonGap: CGFloat = 10

    private static func put(_ key: String, _ center: CGPoint, _ diameter: CGFloat, pill: Bool = false,
                            into spots: inout [String: DuoControlSpot]) {
        let d = max(diameter, 18)
        spots[key] = DuoControlSpot(center: center, diameter: d, width: d * (pill ? pillWidthFactor : widthFactor(key)))
    }

    /// ABXY around `center`: A right, B below, X above, Y left.
    private static func diamond(_ center: CGPoint, face: CGFloat, dx: CGFloat, dy: CGFloat,
                                into spots: inout [String: DuoControlSpot]) {
        put("buttonA", CGPoint(x: center.x + dx, y: center.y), face, into: &spots)
        put("buttonB", CGPoint(x: center.x, y: center.y + dy), face, into: &spots)
        put("buttonX", CGPoint(x: center.x, y: center.y - dy), face, into: &spots)
        put("buttonY", CGPoint(x: center.x - dx, y: center.y), face, into: &spots)
    }

    /// The small buttons along a row from `minX` to `maxX` at their drawn
    /// widths (Select and Start are wider capsules), with equal gaps of at
    /// least `smallButtonGap` between them and half a gap at each end.
    /// With `maxGap` the row is kept together, centred.
    static func smallRow(_ keys: [String], minX: CGFloat, maxX: CGFloat, y: CGFloat, maxDiameter: CGFloat,
                         maxGap: CGFloat = .infinity, into spots: inout [String: DuoControlSpot]) {
        let factors = keys.map(widthFactor)
        let sum = factors.reduce(0, +)
        let count = CGFloat(keys.count)
        let d = max(min(smallButton, maxDiameter, (maxX - minX - count * smallButtonGap) / sum), 18)
        let gap = min((maxX - minX - d * sum) / count, maxGap)
        var x = (minX + maxX) / 2 - (d * sum + gap * (count - 1)) / 2
        for (key, factor) in zip(keys, factors) {
            put(key, CGPoint(x: x + d * factor / 2, y: y), d, into: &spots)
            x += d * factor + gap
        }
    }

    private static let stripKeys = ["quickLoad", "fastForward", "buttonSelect", "settings",
                                    "buttonStart", "swapScreens", "quickSave"]

    /// Clamshell, laid out like a hand-held skin (see placeSkin); a narrow
    /// window keeps the compact arrangement.
    private static func placeClamshell(_ result: DuoLayoutResult, into spots: inout [String: DuoControlSpot]) -> Bool {
        guard result.bottomRect.minY > result.controlZones.shoulderLeft.minY + 1 else {
            return placeClamshellCompact(result, into: &spots)
        }
        return placeSkin(result, into: &spots)
    }

    /// Largest gap between the utility buttons under the touch screen (the
    /// row stays together, centred).
    static let utilityGap: CGFloat = 30

    /// Largest D-pad span of the skin arrangement, and its least gap to the
    /// Circle Pad.
    static let dpadSpan: CGFloat = 128
    static let dpadGap: CGFloat = 16
    /// Smallest C-stick placed beside Start/Select in the right column.
    static let minimumSideStick: CGFloat = 40

    /// The stick diameter that fits a column width, capped at `minimum`.
    private static func stackRange(_ minimum: CGFloat, _ width: CGFloat) -> CGFloat { min(minimum, width) }

    /// Smallest face buttons and Circle Pad the skin arrangement accepts in
    /// each arrangement (the outer display is small).
    static func skinMinimums(_ result: DuoLayoutResult) -> (face: CGFloat, pad: CGFloat) {
        switch result.arrangement {
        case .closed: return (40, 70)
        case .column: return (comfortableFace, 90)
        default: return (48, 90)
        }
    }

    /// Whether the skin arrangement fits a layout's zones.
    static func skinFits(_ result: DuoLayoutResult) -> Bool {
        var scratch: [String: DuoControlSpot] = [:]
        return placeSkin(result, into: &scratch)
    }

    /// Whether the skin arrangement fits with the largest D-pad and a full
    /// size (60 pt) C-stick.
    static func skinFitsAtFullSize(_ result: DuoLayoutResult) -> Bool {
        var spots: [String: DuoControlSpot] = [:]
        guard placeSkin(result, into: &spots) else { return false }
        return (spots["cStick"]?.diameter ?? 0) >= 60 - 0.01
            && (spots["dpadUp"]?.diameter ?? 0) * 2 >= dpadSpan - 0.01
    }

    /// The hand-held skin arrangement shared by the clamshell, the flat
    /// landscape column and the closed outer display. The zones are the two
    /// columns beside the touch screen (outer edge to touch screen, from the
    /// shoulder row's top less the clearance to the bottom safe edge):
    /// - a shoulder row at the top: L and ZL at the left edge, ZR and R at
    ///   the right edge;
    /// - left column: the Circle Pad above the D-pad (its lower edge level
    ///   with the touch screen's where there is room);
    /// - right column: ABXY (circles one face + 6 pt apart), Start above
    ///   Select with Settings beside Select under it (the pair level with
    ///   the touch screen's lower edge where there is room), or beside it on
    ///   the inner side when the column is too short;
    /// - the C-stick under the right column, else under the D-pad, else with
    ///   the Circle Pad and D-pad made smaller;
    /// - the utility buttons in a row centred under the touch screen, else
    ///   two each in the shoulder row's free inner part.
    /// Reference: the portrait skins of hand-held 3DS emulators.
    /// Everything keeps `controlClearance` from the screens, the edges and
    /// each other.
    static func placeSkin(_ result: DuoLayoutResult, into spots: inout [String: DuoControlSpot]) -> Bool {
        let c = DuoLayoutEngine.controlClearance
        let touch = result.bottomRect
        let left = result.controlZones.left.insetBy(dx: c, dy: c)
        let right = result.controlZones.right.insetBy(dx: c, dy: c)
        guard left.width > 0, right.width > 0, left.height > 0 else { return false }
        let limits = skinMinimums(result)
        let rowTop = left.minY, bottom = min(left.maxY, right.maxY)

        // Shoulder row. Beside the touch screen (it starts higher) the row
        // stays inside the columns.
        let shoulder = DuoLayoutEngine.clamshellShoulderRow
        let trigger = shoulder * 0.85
        let rowY = rowTop + shoulder / 2
        let lHalf = shoulder * pillWidthFactor / 2, zHalf = trigger * pillWidthFactor / 2
        let lX = left.minX + lHalf, rX = right.maxX - lHalf
        let zlX = lX + lHalf + c + zHalf, zrX = rX - lHalf - c - zHalf
        let rowBesideTouch = touch.minY < rowTop + shoulder + c - 0.01
        let rowLeftEnd = rowBesideTouch ? left.maxX : touch.midX - c / 2
        let rowRightStart = rowBesideTouch ? right.minX : touch.midX + c / 2
        guard zlX + zHalf <= rowLeftEnd + 0.01, zrX - zHalf >= rowRightStart - 0.01 else { return false }
        let top = rowTop + shoulder + c

        // Right column: ABXY, then Start/Select and Settings.
        let face = min(comfortableFace, (right.width - faceGap * 2.squareRoot()) / (1 + 2.squareRoot()))
        guard face >= limits.face - 0.01 else { return false }
        let offset = (face + faceGap) / 2.squareRoot()
        let span = face + 2 * offset
        guard top + span <= bottom else { return false }
        let small = smallButton
        let capsule = small * capsuleWidthFactor
        let group = capsule + c + small
        var stack: [(String, CGPoint)] = []
        let faceCenter: CGPoint
        let rightLowest: CGFloat
        var stickX = right.midX
        let anchor = min(touch.maxY, bottom)
        let stickRange: (min: CGFloat, max: CGFloat) = (DuoLayoutEngine.minimumHitTarget, 60)
        if group <= right.width, top + span + c + 2 * small + c <= bottom {
            faceCenter = CGPoint(x: right.midX, y: top + span / 2)
            // Select's lower edge level with the touch screen's, unless the
            // C-stick then no longer fits under it.
            let compactBottom = top + span + c + 2 * small + c
            var stackBottom = max(compactBottom, anchor)
            if bottom - stackBottom - c < stackRange(stickRange.min, right.width) { stackBottom = compactBottom }
            let startX = right.midX - group / 2 + capsule / 2
            let selectY = stackBottom - small / 2
            stack = [("buttonStart", CGPoint(x: startX, y: selectY - small - c)),
                     ("buttonSelect", CGPoint(x: startX, y: selectY)),
                     ("settings", CGPoint(x: right.midX + group / 2 - small / 2, y: selectY))]
            rightLowest = stackBottom
        } else {
            let innerMaxX = right.maxX - span - c
            guard innerMaxX - right.minX >= capsule, 3 * small + 2 * c <= span + 0.01 else { return false }
            faceCenter = CGPoint(x: right.maxX - span / 2, y: top + span / 2)
            let x = (right.minX + innerMaxX) / 2
            stack = [("buttonStart", CGPoint(x: x, y: top + small / 2)),
                     ("buttonSelect", CGPoint(x: x, y: top + small * 1.5 + c)),
                     ("settings", CGPoint(x: x, y: top + small * 2.5 + 2 * c))]
            rightLowest = top + span
            stickX = faceCenter.x
        }

        // Left column: the Circle Pad above the D-pad. The D-pad is as large
        // as the column allows (up to dpadSpan) and keeps dpadGap from the
        // Circle Pad. When the column is too short for both at full size, a
        // wide column puts the D-pad lower and further in (as on the
        // hand-held); otherwise the Circle Pad, then the D-pad, shrink.
        let height = bottom - top
        var cross = min(dpadSpan, left.width)
        var pad = min(100, left.width)
        guard pad >= limits.pad - 0.01, cross >= limits.pad - 0.01 else { return false }
        var staggered = false
        if pad + dpadGap + cross > height {
            let beside = min(100, left.width - cross - dpadGap)
            if beside >= limits.pad - 0.01, cross <= anchor - top {
                staggered = true
                pad = beside
            } else {
                pad = min(pad, max(limits.pad, height - dpadGap - cross))
                cross = min(cross, height - dpadGap - pad)
                guard cross >= limits.pad - 0.01 else { return false }
            }
        }
        // The C-stick: under the right column, else under the D-pad, else
        // beside Start/Select in the right column (Settings under it), else
        // with the Circle Pad and D-pad made smaller.
        var stick: (center: CGPoint, diameter: CGFloat)?
        var dpadBottom = staggered ? anchor : max(top + pad + dpadGap + cross, anchor)
        let underRight = min(stickRange.max, right.width, bottom - rightLowest - c)
        let sideStick = min(stickRange.min, right.width - capsule - c)
        let sideTop = top + span + c
        if underRight >= stickRange.min {
            stick = (CGPoint(x: stickX, y: rightLowest + c + underRight / 2), underRight)
        } else if !staggered, height - (pad + dpadGap + cross + c) >= stickRange.min {
            dpadBottom = top + pad + dpadGap + cross
            let d = min(stickRange.max, left.width, bottom - dpadBottom - c)
            stick = (CGPoint(x: left.midX, y: dpadBottom + c + d / 2), d)
        } else if stack.count == 3, abs(stack[2].1.y - stack[1].1.y) < 0.01, sideStick >= minimumSideStick - 0.01,
                  sideTop + max(2 * small + c, sideStick + c + small) <= bottom + 0.01 {
            let startX = right.minX + capsule / 2, stickCenterX = right.maxX - sideStick / 2
            stack = [("buttonStart", CGPoint(x: startX, y: sideTop + small / 2)),
                     ("buttonSelect", CGPoint(x: startX, y: sideTop + small * 1.5 + c)),
                     ("settings", CGPoint(x: stickCenterX, y: sideTop + sideStick + c + small / 2))]
            stick = (CGPoint(x: stickCenterX, y: sideTop + sideStick / 2), sideStick)
        } else {
            let smaller = (height - dpadGap - c - stickRange.min) / 2
            guard smaller >= limits.pad - 0.01 else { return false }
            pad = min(pad, smaller)
            cross = min(cross, smaller)
            staggered = false
            dpadBottom = top + pad + dpadGap + cross
            stick = (CGPoint(x: left.midX, y: dpadBottom + c + stickRange.min / 2), stickRange.min)
        }
        let padCenter = staggered ? CGPoint(x: left.minX + pad / 2, y: top + pad / 2)
                                  : CGPoint(x: left.midX, y: top + pad / 2)
        let dpadCenter = staggered ? CGPoint(x: left.maxX - cross / 2, y: dpadBottom - cross / 2)
                                   : CGPoint(x: left.midX, y: dpadBottom - cross / 2)

        // Utility row.
        let utility = ["quickLoad", "fastForward", "swapScreens", "quickSave"]
        let underTouch = touch.maxY + c + small <= bottom + 0.01
        let leftFree = (zlX + zHalf + c, rowLeftEnd), rightFree = (rowRightStart, zrX - zHalf - c)
        let pairWidth = 2 * small + 2 * smallButtonGap
        guard underTouch || (leftFree.1 - leftFree.0 >= pairWidth && rightFree.1 - rightFree.0 >= pairWidth) else {
            return false
        }

        put("buttonL", CGPoint(x: lX, y: rowY), shoulder, pill: true, into: &spots)
        put("buttonZL", CGPoint(x: zlX, y: rowY), trigger, pill: true, into: &spots)
        put("buttonR", CGPoint(x: rX, y: rowY), shoulder, pill: true, into: &spots)
        put("buttonZR", CGPoint(x: zrX, y: rowY), trigger, pill: true, into: &spots)
        put("circlePad", padCenter, pad, into: &spots)
        dpad(center: dpadCenter, span: cross, into: &spots)
        diamond(faceCenter, face: face, dx: offset, dy: offset, into: &spots)
        for (key, center) in stack { put(key, center, small, into: &spots) }
        if let stick { put("cStick", stick.center, stick.diameter, into: &spots) }
        if underTouch {
            smallRow(utility, minX: touch.minX, maxX: touch.maxX, y: touch.maxY + c + small / 2,
                     maxDiameter: small, maxGap: utilityGap, into: &spots)
        } else {
            smallRow(Array(utility.prefix(2)), minX: leftFree.0, maxX: leftFree.1, y: rowY, maxDiameter: small, into: &spots)
            smallRow(Array(utility.suffix(2)), minX: rightFree.0, maxX: rightFree.1, y: rowY, maxDiameter: small, into: &spots)
        }
        return true
    }

    /// Clamshell in a narrow window (the touch screen right under the band),
    /// held like a 3DS: ABXY in the lower-right corner, the
    /// Circle Pad with the D-pad below it in the lower-left, L and R just
    /// above each cluster (ZL/ZR above them, the C-stick above ZR), and
    /// Start/Select/Settings centred under the touch screen. The full-width
    /// strip under the touch screen takes the diamond's Y/A row; the diamond
    /// is made wider than tall when that strip is too low for a square one.
    private static func placeClamshellCompact(_ result: DuoLayoutResult, into spots: inout [String: DuoControlSpot]) -> Bool {
        let z = result.controlZones
        let touch = result.bottomRect
        let c = DuoLayoutEngine.controlClearance
        let minX = z.left.minX + c, maxX = z.right.maxX - c
        let bottomY = z.left.maxY - c
        let underTouch = touch.maxY + c
        let face = comfortableFace
        let pitch = face + faceGap
        // Diamond: Y/A row below the touch screen, B on the bottom line.
        let dy = min(pitch / 2.squareRoot(), bottomY - face - underTouch)
        guard dy >= pitch / 2 else { return false }
        let dx = max(pitch / 2.squareRoot(), (pitch * pitch - dy * dy).squareRoot())
        let faceCenter = CGPoint(x: maxX - face / 2 - dx, y: bottomY - face / 2 - dy)
        // X and B stay right of the touch screen.
        guard faceCenter.x - face / 2 >= touch.maxX + c else { return false }

        // Left: D-pad on the bottom line, the Circle Pad above it.
        let sideWidth = z.left.width - 2 * c
        let span = min(100, sideWidth)
        let pad = min(100, sideWidth)
        let leftX = z.left.midX
        let dpadCenter = CGPoint(x: leftX, y: bottomY - span / 2)
        guard leftX + span / 2 <= touch.minX - c || dpadCenter.y - span / 2 >= underTouch else { return false }
        let padCenter = CGPoint(x: leftX, y: dpadCenter.y - span / 2 - c - pad / 2)

        // Shoulders: L above the Circle Pad, R above X; ZL/ZR above those.
        let shoulder = min(30, z.shoulderLeft.width / 4.2)
        let trigger = shoulder * 0.85
        let lY = padCenter.y - pad / 2 - c - shoulder / 2
        let rY = faceCenter.y - dy - face / 2 - c - shoulder / 2
        let zlY = lY - shoulder / 2 - c - trigger / 2
        let zrY = rY - shoulder / 2 - c - trigger / 2
        let stick = min(70, z.right.width - 2 * c)
        let stickY = zrY - trigger / 2 - c - stick / 2
        let zoneTop = min(z.shoulderLeft.minY, z.left.minY) + c
        guard zlY - trigger / 2 >= zoneTop, stickY - stick / 2 >= zoneTop else { return false }
        let lX = min(max(z.left.minX + z.left.width * 0.31, minX + shoulder * pillWidthFactor / 2),
                     z.left.maxX - c - shoulder * pillWidthFactor / 2)
        let rX = max(min(z.right.minX + z.right.width * 0.69, maxX - shoulder * pillWidthFactor / 2),
                     z.right.minX + c + shoulder * pillWidthFactor / 2)

        // Start/Select/Settings: centred under the touch screen, between the
        // D-pad and Y.
        let stripLeft = leftX + max(span, pad) / 2 + c
        let stripRight = faceCenter.x - dx - face / 2 - c
        let halfStrip = min(touch.midX - stripLeft, stripRight - touch.midX)
        guard halfStrip * 2 >= CGFloat(stripKeys.count) * 30, bottomY - underTouch >= 30 else { return false }

        diamond(faceCenter, face: face, dx: dx, dy: dy, into: &spots)
        put("circlePad", padCenter, pad, into: &spots)
        dpad(center: dpadCenter, span: span, into: &spots)
        put("buttonL", CGPoint(x: lX, y: lY), shoulder, pill: true, into: &spots)
        put("buttonZL", CGPoint(x: lX, y: zlY), trigger, pill: true, into: &spots)
        put("buttonR", CGPoint(x: rX, y: rY), shoulder, pill: true, into: &spots)
        put("buttonZR", CGPoint(x: rX, y: zrY), trigger, pill: true, into: &spots)
        put("cStick", CGPoint(x: z.right.midX, y: stickY), stick, into: &spots)
        smallRow(stripKeys, minX: touch.midX - halfStrip, maxX: touch.midX + halfStrip,
                 y: (underTouch + bottomY) / 2, maxDiameter: bottomY - underTouch, into: &spots)
        return true
    }

    /// Landscape column, held at the lower edge: in each side zone the small
    /// buttons on the bottom line; above them the D-pad and the Circle Pad
    /// (left) or the C-stick and ABXY (right), L and R just above the Circle
    /// Pad and X. The Circle Pad and ABXY share one centre line.
    private static func placeColumn(_ result: DuoLayoutResult, into spots: inout [String: DuoControlSpot]) -> Bool {
        if result.topRect.width > result.bottomRect.width + 1 {
            return placeSkin(result, into: &spots)
        }
        let z = result.controlZones
        let c = DuoLayoutEngine.controlClearance
        let left = z.shoulderLeft.union(z.left), right = z.shoulderRight.union(z.right)
        let width = min(left.width, right.width) - 2 * c
        // Largest face that keeps the diamond (face + 2 x pitch / sqrt 2) in the zone.
        let face = min(comfortableFace, (width - faceGap * 2.squareRoot()) / (1 + 2.squareRoot()))
        guard face >= DuoLayoutEngine.minimumHitTarget else { return false }
        let offset = (face + faceGap) / 2.squareRoot()

        let leftRow = ["quickLoad", "buttonSelect", "settings"]
        let rightRow = ["fastForward", "buttonStart", "swapScreens", "quickSave"]
        let rowD = min(smallButton, width / CGFloat(rightRow.count) - smallButtonGap)
        let bottomY = min(left.maxY, right.maxY) - c
        let rowY = bottomY - rowD / 2
        let rowTop = bottomY - rowD

        let span = min(100, width)
        let pad = min(100, width)
        let dpadCenter = CGPoint(x: left.midX, y: rowTop - c - span / 2)
        let stick = min(60, width)
        // One centre line for the Circle Pad and ABXY, as low as both allow.
        let centreY = min(dpadCenter.y - span / 2 - c - pad / 2,
                          rowTop - c - stick - c - offset - face / 2)
        let shoulder = min(30, z.shoulderLeft.width / 4.2)
        let trigger = shoulder * 0.85
        let lY = centreY - pad / 2 - c - shoulder / 2
        let rY = centreY - offset - face / 2 - c - shoulder / 2
        let top = min(left.minY, right.minY) + c
        guard min(lY, rY) - shoulder / 2 >= top else { return false }

        put("circlePad", CGPoint(x: left.midX, y: centreY), pad, into: &spots)
        dpad(center: dpadCenter, span: span, into: &spots)
        diamond(CGPoint(x: right.midX, y: centreY), face: face, dx: offset, dy: offset, into: &spots)
        let bTop = centreY + offset + face / 2 + c
        put("cStick", CGPoint(x: right.midX, y: (bTop + rowTop - c) / 2), min(stick, rowTop - c - bTop), into: &spots)
        func pill(_ x: CGFloat, _ d: CGFloat, in zone: CGRect) -> CGFloat {
            let half = d * pillWidthFactor / 2
            return min(max(x, zone.minX + c + half), zone.maxX - c - half)
        }
        put("buttonL", CGPoint(x: pill(left.minX + left.width * 0.31, shoulder, in: left), y: lY), shoulder,
            pill: true, into: &spots)
        put("buttonZL", CGPoint(x: pill(left.minX + left.width * 0.76, trigger, in: left), y: lY), trigger,
            pill: true, into: &spots)
        put("buttonR", CGPoint(x: pill(right.minX + right.width * 0.69, shoulder, in: right), y: rY), shoulder,
            pill: true, into: &spots)
        put("buttonZR", CGPoint(x: pill(right.minX + right.width * 0.24, trigger, in: right), y: rY), trigger,
            pill: true, into: &spots)
        smallRow(leftRow, minX: left.minX + c, maxX: left.maxX - c, y: rowY, maxDiameter: rowD, into: &spots)
        smallRow(rightRow, minX: right.minX + c, maxX: right.maxX - c, y: rowY, maxDiameter: rowD, into: &spots)
        return true
    }

    /// Closed (outer display): the controls over the touch screen's lower
    /// part, on the bottom safe edge: the Circle Pad left, the D-pad in the
    /// middle, ABXY right; above them one row with L, Start/Select/Settings
    /// and R (ZL/ZR above L and R, the C-stick above ZR). Nothing overlaps.
    private static func placeClosed(_ result: DuoLayoutResult, into spots: inout [String: DuoControlSpot]) -> Bool {
        if result.bottomRect.minY > result.controlZones.left.minY + 1 { return placeSkin(result, into: &spots) }
        let z = result.controlZones
        let c = DuoLayoutEngine.controlClearance
        let area = z.left.union(z.right)
        let minX = area.minX + c, maxX = area.maxX - c
        let bottomY = area.maxY - c
        let face: CGFloat = 46
        let offset = (face + faceGap) / 2.squareRoot()
        let diamondWidth = face + 2 * offset
        let pad = min(90, (maxX - minX - diamondWidth - 2 * c) / 2)
        guard pad >= DuoLayoutEngine.minimumHitTarget else { return false }
        let span = pad
        let faceCenter = CGPoint(x: maxX - diamondWidth / 2, y: bottomY - face / 2 - offset)
        let padCenter = CGPoint(x: minX + pad / 2, y: faceCenter.y)
        let dpadLeft = padCenter.x + pad / 2 + c, dpadRight = faceCenter.x - diamondWidth / 2 - c
        let dpadCenter = CGPoint(x: (dpadLeft + dpadRight) / 2, y: bottomY - span / 2)

        let shoulder: CGFloat = 30
        let trigger = shoulder * 0.85
        let clusterTop = min(faceCenter.y - offset - face / 2, padCenter.y - pad / 2, dpadCenter.y - span / 2)
        let rowY = clusterTop - c - shoulder / 2
        let triggerY = rowY - shoulder / 2 - c - trigger / 2
        let stick: CGFloat = 44
        let stickY = triggerY - trigger / 2 - c - stick / 2
        guard stickY - stick / 2 >= area.minY + c else { return false }
        let pillHalf = shoulder * pillWidthFactor / 2
        let lX = minX + pillHalf, rX = maxX - pillHalf

        diamond(faceCenter, face: face, dx: offset, dy: offset, into: &spots)
        put("circlePad", padCenter, pad, into: &spots)
        dpad(center: dpadCenter, span: span, into: &spots)
        put("buttonL", CGPoint(x: lX, y: rowY), shoulder, pill: true, into: &spots)
        put("buttonR", CGPoint(x: rX, y: rowY), shoulder, pill: true, into: &spots)
        put("buttonZL", CGPoint(x: lX, y: triggerY), trigger, pill: true, into: &spots)
        put("buttonZR", CGPoint(x: rX, y: triggerY), trigger, pill: true, into: &spots)
        put("cStick", CGPoint(x: rX, y: stickY), stick, into: &spots)
        smallRow(stripKeys, minX: lX + pillHalf + c, maxX: rX - pillHalf - c, y: rowY,
                 maxDiameter: smallButton, into: &spots)
        return true
    }

    /// Controls hidden: the touch screen has taken most of the lower pane, so
    /// Settings goes into the first free spot big enough.
    private static func placeSettingsOnly(_ result: DuoLayoutResult,
                                          into spots: inout [String: DuoControlSpot]) {
        let zones = result.controlZones
        let top = result.topRect
        let band = result.band ?? CGRect(x: 0, y: top.maxY, width: result.boundsSize.width, height: 0)
        let candidates = [
            zones.left, zones.right, zones.centreStrip,
            CGRect(x: 0, y: top.maxY, width: result.boundsSize.width, height: max(band.minY - top.maxY, 0)),
            CGRect(x: 0, y: 0, width: result.boundsSize.width, height: max(top.minY, 0)),
        ]
        let spot = candidates.first { $0.width >= 30 && $0.height >= 30 }
            ?? candidates.max { $0.width * $0.height < $1.width * $1.height }!
        let d = max(min(34, spot.width - 4, spot.height - 4), 18)
        let y = spot == zones.left || spot == zones.right ? spot.maxY - d / 2 - 8 : spot.midY
        spots["settings"] = DuoControlSpot(center: CGPoint(x: spot.midX, y: y), diameter: d, width: d)
    }

    /// The four D-pad arms: arm size = span / 2, arm centres = centre +/- arm / 2
    /// (the shape ControlLayoutProfile's dpad group expects).
    private static func dpad(center: CGPoint, span: CGFloat, into spots: inout [String: DuoControlSpot]) {
        let arm = max(span, 36) / 2
        let half = arm / 2
        spots["dpadUp"] = DuoControlSpot(center: CGPoint(x: center.x, y: center.y - half), diameter: arm, width: arm)
        spots["dpadDown"] = DuoControlSpot(center: CGPoint(x: center.x, y: center.y + half), diameter: arm, width: arm)
        spots["dpadLeft"] = DuoControlSpot(center: CGPoint(x: center.x - half, y: center.y), diameter: arm, width: arm)
        spots["dpadRight"] = DuoControlSpot(center: CGPoint(x: center.x + half, y: center.y), diameter: arm, width: arm)
    }

    /// Most the D-pad's touch zone reaches past its drawn square on each side,
    /// and the room it leaves to any other touch target or screen.
    static let dpadTouchExtension: CGFloat = 12
    static let dpadTouchMargin: CGFloat = 4

    /// The D-pad's touch zone: the drawn square grown on each side by up to
    /// `dpadTouchExtension`, as far as it stays `dpadTouchMargin` clear of
    /// every other control, both screens and the reported occlusions, and
    /// inside the window. Nil when the plan has no D-pad.
    static func dpadTouchZone(for result: DuoLayoutResult,
                              spots: [String: DuoControlSpot]) -> DuoDpadTouchZone? {
        let arms: Set<String> = ["dpadUp", "dpadDown", "dpadLeft", "dpadRight"]
        func box(_ s: DuoControlSpot) -> CGRect {
            CGRect(x: s.center.x - s.width / 2, y: s.center.y - s.diameter / 2, width: s.width, height: s.diameter)
        }
        var drawn: CGRect?
        for key in arms { if let s = spots[key] { drawn = drawn.map { $0.union(box(s)) } ?? box(s) } }
        guard let drawn else { return nil }
        let m = dpadTouchMargin
        let obstacles = (spots.filter { !arms.contains($0.key) }.map { box($0.value) }
                         + [result.topRect, result.bottomRect] + result.occlusions)
            .map { $0.insetBy(dx: -m, dy: -m) }
        let bounds = CGRect(origin: .zero, size: result.boundsSize).insetBy(dx: -0.01, dy: -0.01)
        var e = DuoInsets.zero
        func zone(_ e: DuoInsets) -> CGRect {
            CGRect(x: drawn.minX - e.left, y: drawn.minY - e.top,
                   width: drawn.width + e.left + e.right, height: drawn.height + e.top + e.bottom)
        }
        func fits(_ e: DuoInsets) -> Bool {
            let r = zone(e)
            return bounds.contains(r) && !obstacles.contains { $0.intersects(r) }
        }
        let paths: [WritableKeyPath<DuoInsets, CGFloat>] = [\.top, \.left, \.bottom, \.right]
        for side in paths {
            var v = dpadTouchExtension
            while v > 0 {
                var trial = e
                trial[keyPath: side] = v
                if fits(trial) { break }
                v -= 0.5
            }
            e[keyPath: side] = max(v, 0)
        }
        return DuoDpadTouchZone(rect: zone(e), reach: e)
    }
}

/// The Duo D-pad's touch zone in window points, and how far it reaches past
/// the drawn square on each side.
struct DuoDpadTouchZone: Equatable {
    var rect: CGRect
    var reach: DuoInsets
}

/// The directions a D-pad touch presses (one, or two for a diagonal).
struct DuoDpadDirection: OptionSet, Hashable {
    let rawValue: UInt8
    static let up = DuoDpadDirection(rawValue: 1)
    static let down = DuoDpadDirection(rawValue: 2)
    static let left = DuoDpadDirection(rawValue: 4)
    static let right = DuoDpadDirection(rawValue: 8)
}

/// The angle-based 8-way D-pad mapping. A touch closer to the centre than
/// `deadZone` x the radius presses nothing; elsewhere its angle picks one of
/// eight sectors: the four directions get `cardinalSector` degrees each and
/// the diagonals the rest (30 degrees each with the default 60). The
/// distance only matters for the dead zone, so a finger that slides past the
/// edge keeps steering by angle until it lifts.
enum DuoDpadMapping {
    static let deadZone: CGFloat = 0.18
    static let cardinalSector: Double = 60

    /// The direction for a touch at (dx, dy) from the pad centre (screen
    /// coordinates, y down) on a pad of `radius` (half the drawn span).
    static func direction(dx: CGFloat, dy: CGFloat, radius: CGFloat) -> DuoDpadDirection {
        let distance = (dx * dx + dy * dy).squareRoot()
        guard radius > 0, distance >= radius * deadZone, distance > 0 else { return [] }
        let degrees = atan2(Double(dy), Double(dx)) * 180 / .pi
        let half = cardinalSector / 2
        func near(_ target: Double) -> Bool {
            var delta = abs(degrees - target).truncatingRemainder(dividingBy: 360)
            if delta > 180 { delta = 360 - delta }
            return delta <= half
        }
        if near(0) { return .right }
        if near(90) { return .down }
        if near(180) { return .left }
        if near(-90) { return .up }
        var result: DuoDpadDirection = dx > 0 ? .right : .left
        result.insert(dy > 0 ? .down : .up)
        return result
    }
}

// MARK: - Fold state and the debug override

/// What a fold source reports: hinge status plus the reserved regions in the
/// coordinates of a view of `regionBoundsSize`.
struct DuoFoldState: Equatable {
    var status: DuoHingeStatus
    var divisions: [DuoDivisionRegion]
    var occlusions: [CGRect]
    /// The size of the view the regions were read in (nil = no regions yet).
    var regionBoundsSize: CGSize?
    var isInnerDisplay: Bool

    static let none = DuoFoldState(status: .unknown, divisions: [], occlusions: [],
                                   regionBoundsSize: nil, isInnerDisplay: false)

    /// True when the regions were read in a view of this stage's size. While
    /// false (a rotation or launch in progress: the window has its new size
    /// but the probe has not reported the regions in it yet) the layout is
    /// mid-change and must not be applied or logged.
    func regionsMatch(_ stage: CGSize) -> Bool {
        regionBoundsSize.map {
            abs($0.width - stage.width) <= 1 && abs($0.height - stage.height) <= 1
        } ?? false
    }

    /// The engine input for a stage. Regions read in a view of another size
    /// (for example the old orientation during a rotation) are dropped until
    /// the source reports them again in the new bounds.
    func layoutInput(boundsSize: CGSize, safeArea: DuoInsets,
                     controlsVisible: Bool, swapScreens: Bool) -> DuoLayoutInput {
        let regionsMatch = regionsMatch(boundsSize)
        return DuoLayoutInput(boundsSize: boundsSize,
                              safeArea: safeArea,
                              status: status,
                              divisions: regionsMatch ? divisions : [],
                              occlusions: regionsMatch ? occlusions : [],
                              isInnerDisplay: isInnerDisplay
                                  || (status != .unknown && DuoLayoutEngine.isInnerDisplaySized(boundsSize)),
                              controlsVisible: controlsVisible,
                              swapScreens: swapScreens)
    }
}

/// `-duoFakeFold <closed|half|flat|unknown|off>` with optional
/// `-duoFakeDivision x,y,w,h|none` (points) and `-duoFakeInner 1`.
/// Read at launch; works in Release builds; inert without the arguments.
struct DuoFakeFoldConfig: Equatable {
    enum Mode: String {
        case closed, half, flat, unknown
    }

    var mode: Mode
    /// An explicit division frame; nil = synthesise one (unless noDivision).
    var division: CGRect?
    var noDivision: Bool
    var forceInner: Bool

    static let foldArgument = "-duoFakeFold"
    static let divisionArgument = "-duoFakeDivision"
    static let innerArgument = "-duoFakeInner"
    /// Synthesised band thickness (the nxnative fixture value; a debug
    /// stand-in only, the live path always uses the reported frame).
    static let fakeBandThickness: CGFloat = 40

    /// nil when the override is absent, `off` or not understood.
    static func parse(arguments: [String]) -> DuoFakeFoldConfig? {
        func value(_ name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        guard let raw = value(foldArgument)?.lowercased(), let mode = Mode(rawValue: raw) else { return nil }
        var division: CGRect?
        var noDivision = false
        if let rawDivision = value(divisionArgument) {
            if rawDivision.lowercased() == "none" {
                noDivision = true
            } else {
                let parts = rawDivision.split(separator: ",").compactMap {
                    Double($0.trimmingCharacters(in: .whitespaces))
                }
                if parts.count == 4 {
                    division = CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
                }
            }
        }
        let inner = value(innerArgument).map { ["1", "yes", "true"].contains($0.lowercased()) } ?? false
        return DuoFakeFoldConfig(mode: mode, division: division, noDivision: noDivision, forceInner: inner)
    }

    /// The fake fold state for a view of `bounds`: an explicit division is
    /// used as given; otherwise a band across the middle (horizontal in
    /// portrait, vertical in landscape) is synthesised, active only when half
    /// open. Closed has no division.
    func state(for bounds: CGSize) -> DuoFoldState {
        let status: DuoHingeStatus
        switch mode {
        case .closed: status = .closed
        case .half: status = .partiallyOpen
        case .flat: status = .fullyOpen
        case .unknown: status = .unknown
        }
        var divisions: [DuoDivisionRegion] = []
        if mode != .closed, !noDivision {
            let frame: CGRect
            if let division {
                frame = division
            } else if bounds.width > bounds.height {
                frame = CGRect(x: bounds.width / 2 - Self.fakeBandThickness / 2, y: 0,
                               width: Self.fakeBandThickness, height: bounds.height)
            } else {
                frame = CGRect(x: 0, y: bounds.height / 2 - Self.fakeBandThickness / 2,
                               width: bounds.width, height: Self.fakeBandThickness)
            }
            divisions = [DuoDivisionRegion(frame: frame, isActive: mode == .half)]
        }
        return DuoFoldState(status: status,
                            divisions: divisions,
                            occlusions: [],
                            regionBoundsSize: bounds,
                            isInnerDisplay: mode != .closed
                                && (forceInner || DuoLayoutEngine.isInnerDisplaySized(bounds)))
    }
}

// MARK: - Session guards (pure, host-tested)

/// Which probe view holds the one UIHingeInteraction. The game view, and
/// with it the probe view, is rebuilt for every game, so the interaction must
/// follow the current probe view instead of staying on the first one.
final class DuoInteractionAttachment<Host: AnyObject> {
    private(set) weak var host: Host?

    /// A probe view joined a window. True when the interaction must be added
    /// to it (first view, or a new view: UIKit moves an interaction that is
    /// already on another view).
    func attach(to newHost: Host) -> Bool {
        if host === newHost { return false }
        host = newHost
        return true
    }

    /// A probe view leaves its window. True when it holds the interaction and
    /// the interaction must be removed from it.
    func detach(from oldHost: Host) -> Bool {
        guard host === oldHost else { return false }
        host = nil
        return true
    }
}

/// The values ContentView and GameView push to the session while the Duo
/// layout is active. Duo is treated exactly like the skin lock.
enum DuoSessionGuard {
    /// The custom screen placement from Settings must not be pushed while a
    /// skin or the Duo layout owns the screen rectangles.
    static func screenLayoutPinned(duoActive: Bool, skinArtworkActive: Bool) -> Bool {
        duoActive || skinArtworkActive
    }

    /// Screen rotation: upright under Duo, the skin's while a skin owns the
    /// picture, the user's (per-game or global) value otherwise.
    static func rotation<Rotation>(duoActive: Bool, upright: Rotation,
                                   skin: Rotation?, user: Rotation) -> Rotation {
        if duoActive { return upright }
        return skin ?? user
    }

    /// Whether the app's own (Duo default) controls are shown. A selected
    /// skin hides the app's controls (the skin draws its own), but the Duo
    /// layout suppresses the skin, so its controls come back unless the user
    /// hid them while the Duo layout was active.
    static func controlsVisible(showTouchControls: Bool, duoActive: Bool,
                                skinSelected: Bool, hiddenByUserUnderDuo: Bool) -> Bool {
        if showTouchControls { return true }
        return duoActive && skinSelected && !hiddenByUserUnderDuo
    }
}

// MARK: - Fold source timing (pure, host-tested)

/// Whether the live hinge source can tell the hinge status for the current
/// game view. The hinge interaction moves to every new game view's probe and
/// reports again there, so readiness starts over for each view: until that
/// view's first real hinge report (or a 1 s wait on a device that never sends
/// one) the first layout of a game is held back instead of being built from
/// the previous game's status.
struct DuoHingeReadiness: Equatable {
    /// How long a new view waits for its first hinge report.
    static let firstReportWait: TimeInterval = 1.0

    private(set) var hasReport = false
    private(set) var waitExpired = false
    /// Identifies the view the current wait belongs to.
    private(set) var generation = 0

    var isReady: Bool { hasReport || waitExpired }

    /// The interaction moved to a new view: wait for its first report again.
    /// Returns the generation to pass to `expireWait(generation:)`.
    mutating func beginView() -> Int {
        generation &+= 1
        hasReport = false
        waitExpired = false
        return generation
    }

    /// The wait started by `beginView()` ran out. A wait from an earlier view
    /// is ignored.
    mutating func expireWait(generation expired: Int) {
        if expired == generation { waitExpired = true }
    }

    /// A hinge report arrived. A nil hinge (the interaction left a view that
    /// provides updates) does not make the source ready. Returns true for
    /// the first real report of the current view.
    @discardableResult
    mutating func report(hasHinge: Bool) -> Bool {
        guard hasHinge else { return false }
        defer { hasReport = true }
        return !hasReport
    }
}

extension DuoFoldState {
    /// The Duo layout for a picture stage from this state. Regions read in a
    /// view of another size (a rotation whose new regions have not arrived)
    /// produce no new layout, because a layout built without them could put
    /// a screen across the active band: the last applied layout is kept when
    /// it was made for this stage, otherwise nil (the stock layout).
    func layout(stage: CGSize, safeArea: DuoInsets, controlsVisible: Bool,
                swapScreens: Bool, lastApplied: DuoLayoutResult?) -> DuoLayoutResult? {
        if regionBoundsSize != nil, !regionsMatch(stage) {
            guard var kept = lastApplied,
                  abs(kept.boundsSize.width - stage.width) <= 1,
                  abs(kept.boundsSize.height - stage.height) <= 1,
                  kept.controlsVisible == controlsVisible else { return nil }
            kept.swapScreens = swapScreens
            return kept
        }
        return DuoLayoutEngine.layout(layoutInput(boundsSize: stage, safeArea: safeArea,
                                                  controlsVisible: controlsVisible,
                                                  swapScreens: swapScreens))
    }

    /// Status-only changes wait `DuoFoldCoordinator.statusDebounce` because the
    /// hinge passes through intermediate states while it moves. The first
    /// known status after unknown (a new game view's first hinge report) is
    /// not an intermediate state and applies at once.
    static func debouncesStatusChange(from old: DuoHingeStatus, to new: DuoHingeStatus) -> Bool {
        old != .unknown && old != new
    }
}

/// The bounded re-sync while the Duo inputs settle (launch, rotation): one
/// attempt every 50 ms, at most 40. The game view cancels it when it goes
/// away, so no attempt runs on a view that is no longer installed.
final class DuoSettleRetry {
    static let interval: TimeInterval = 0.05
    static let maxAttempts = 40

    private(set) var attempts = 0
    private(set) var isCancelled = false

    /// The inputs are still mid-change: true when another attempt should be
    /// scheduled, false when the view went away or the attempts ran out.
    func shouldRetry() -> Bool {
        guard !isCancelled, attempts < Self.maxAttempts else { return false }
        attempts += 1
        return true
    }

    /// The attempts ran out without the inputs settling.
    var gaveUp: Bool { attempts >= Self.maxAttempts }

    /// The inputs settled (or no Duo layout is in play).
    func settled() { attempts = 0 }

    /// The game view went away: pending attempts do nothing.
    func cancel() { isCancelled = true }

    /// The game view is on screen again.
    func resume() {
        isCancelled = false
        attempts = 0
    }
}
