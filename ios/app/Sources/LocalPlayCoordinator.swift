//
//  LocalPlayCoordinator.swift
//  3ds2apple
//
//  Process-level Local Play session (0.6.1 M1b): wraps the zk_room_* C ABI
//  (status JSON schema 2, ios/ZakuroBridge.h, implemented in
//  ios/zakuro-ios/src/room.rs by the M1a runtime task), polls the status every
//  0.5 s while the page is visible, detects the local network permission with a
//  read-only NWBrowser probe, and retries once with an automatic 4-hex suffix
//  when the room rejects a duplicate nickname.
//
//  The product page uses only the automatic discovery/relay flow (nearby rooms,
//  Start Local Play, Leave, Retry); it has no manual IP:port entry, no port
//  field and no nickname editor. The nickname always comes from the System user
//  name (AppSettings.username), else "player". The low-level manual host/join
//  methods remain for the diagnostic tools and headless hooks.
//
//  Threading: the coordinator is main-actor; all FFI calls happen on the main
//  queue and the Rust join happens on its own background thread. The runtime
//  status document is read-only from here.
//

import Combine
import Darwin
import Foundation
import Network

/// Thin wrapper around the Local Play C ABI (schema 2). Every method is
/// non-blocking except the synchronous host bind (milliseconds).
enum LocalPlayRuntime {
    /// The raw status document from the runtime, nil when there is none.
    /// zk_room_status_json() points into a thread-local buffer that the next
    /// status call on this thread reuses, so the text is copied before any
    /// other work (Lead decision, M1a).
    static func statusJSON() -> String? {
        guard let pointer = zk_room_status_json() else { return nil }
        let json = String(cString: pointer)
        return json.isEmpty ? nil : json
    }

    /// The decoded status document, nil when unreadable.
    static func status() -> LocalPlayStatus? {
        LocalPlayStatus.decode(pointer: zk_room_status_json())
    }

    /// Opens a room on this device. Returns nil on success, the FFI error text
    /// otherwise (the structured kind comes from the next status poll).
    static func host(port: UInt16, roomName: String, password: String, nickname: String) -> String? {
        roomName.withCString { roomPointer in
            password.withCString { passwordPointer in
                nickname.withCString { nicknamePointer in
                    zk_room_host(port, roomPointer, passwordPointer, nicknamePointer) == 0
                        ? nil
                        : lastError()
                }
            }
        }
    }

    /// Starts joining another device's room in the background. Returns nil once
    /// the attempt started (poll the status), the FFI error text otherwise.
    static func join(address: String, password: String, nickname: String) -> String? {
        address.withCString { addressPointer in
            password.withCString { passwordPointer in
                nickname.withCString { nicknamePointer in
                    zk_room_join(addressPointer, passwordPointer, nicknamePointer) == 0
                        ? nil
                        : lastError()
                }
            }
        }
    }

    /// Starts a candidate relay listener (task-46): no join, no UDS attach.
    /// Returns the actual listening port (>0), or nil with lastError() set.
    /// The caller publishes the Bonjour candidate and later joins the elected
    /// relay (this one over loopback or a peer over the LAN).
    static func startRelay(port: UInt16, roomName: String, password: String) -> UInt16? {
        let result = roomName.withCString { roomPointer in
            password.withCString { passwordPointer in
                zk_relay_start(port, roomPointer, passwordPointer)
            }
        }
        guard result > 0 else { return nil }
        return UInt16(exactly: result)
    }

    /// Stops the candidate relay listener; safe when none is running.
    static func stopRelay() {
        _ = zk_relay_stop()
    }

    /// Leaves the room or closes the room this device opened.
    static func leave() {
        _ = zk_room_leave()
    }

    /// Reports the title name this device is playing to the room (member list
    /// "game" field); empty clears it. The M1b product page does not load a
    /// game, so this wrapper is here for the load hook the next milestone adds.
    static func setPlaying(_ game: String) -> String? {
        game.withCString { pointer in
            zk_room_set_playing(pointer) == 0 ? nil : lastError()
        }
    }

    /// The last FFI error text on this thread; never an empty string.
    static func lastError() -> String {
        guard let pointer = zk_last_error(),
              let text = String(validatingUTF8: pointer),
              !text.isEmpty else {
            return "Unknown Local Play error"
        }
        return text
    }

    #if THREEDS2APPLE_DIAG_LOCAL_PLAY
    /// Diagnostic echo: starts one run of count messages of bytes bytes.
    static func sendEcho(count: UInt32, bytes: UInt32) -> String? {
        zk_room_echo_send(count, bytes) == 0 ? nil : lastError()
    }

    /// Diagnostic echo: drains the room mailbox into the status counters.
    static func pollEcho() {
        _ = zk_room_echo_poll()
    }
    #endif
}

/// The product page's view model: one process-wide room session plus the
/// local-network permission state and the input/status helpers the page needs.
@MainActor
final class LocalPlayCoordinator: ObservableObject {
    static let shared = LocalPlayCoordinator()

    /// A client-side failure that never reached a structured runtime status
    /// (synchronous host/join argument or bind failure, permission denial).
    struct ClientError: Equatable {
        let kind: LocalPlayErrorKind
        let detail: String?
    }

    struct HostRequest: Equatable {
        let roomName: String
        let port: UInt16
        let password: String
        let nickname: String
    }

    struct JoinRequest: Equatable {
        let address: String
        let password: String
        let nickname: String
    }

    /// What the automatic flow was last asked to do. Kept after a failure that
    /// resets the auto flow (for example the candidate relay could not start) so
    /// the error card's Retry button can start the same request again. Leave and
    /// the background-close path clear it.
    private enum AutoIntent {
        case host(roomName: String, password: String)
        case guest(room: LocalPlayNearbyRoom, password: String)
    }

    /// The last status document (nil until the first poll).
    @Published private(set) var status: LocalPlayStatus?
    /// The raw schema-2 JSON, for the diagnostics page only.
    @Published private(set) var lastRawStatusJSON: String?
    /// Local network privacy as proved by positive evidence only; the default
    /// is unknown (a ready browser does not prove access on iOS 26 Wi-Fi).
    @Published private(set) var permission: LocalPlayPermissionState = .unknown
    @Published private(set) var clientError: ClientError?
    @Published private(set) var localIPv4Addresses: [String] = []
    /// True while the page is visible and polling (foreground-only feature).
    @Published private(set) var isActive = false

    private var pollTimer: Timer?
    /// Task-61 W1: periodic peer-TXT refresh for the Nearby list.
    private var nearbyRefreshTimer: Timer?
    private var rebrowseSweepWorkItem: DispatchWorkItem?
    /// Self-advertise + self-browse probe: a listener advertises a uniquely
    /// named _3ds2apple._tcp service and the browser must discover that name.
    private var permissionListener: NWListener?
    private var permissionBrowser: NWBrowser?
    private var permissionProbeServiceName: String?
    private var permissionTimeout: DispatchWorkItem?
    private var hostRequest: HostRequest?
    private var joinRequest: JoinRequest?
    private var didAutoSuffixNickname = false
    /// One automatic nickname-suffix retry per auto run (task-63 T9): both
    /// devices default to the System user name, so a guest joining a same-named
    /// host (or a losing host joining a same-named peer) would otherwise fail
    /// with refusedNickname and never retry.
    private var autoDidSuffixNickname = false
    /// Task-64: auto-start liveness state. Peer host candidates are TCP-probed
    /// before they may take part in the automatic election; unreachable/idle
    /// residuals are excluded and a failed join falls back to self-host/retry.
    private var autoReachability: [String: Bool] = [:]
    private var autoProbeInFlight: Set<String> = []
    private var autoProbeTokens: [String: UUID] = [:]
    private var autoProbeMeta: [String: (signature: String, at: Date)] = [:]
    private var autoProbeGeneration = 0
    private var autoExcludedTargetIDs: Set<String> = []
    private var autoJoinFallbackCount = 0
    /// True when this auto run started as host-intent (survives the temporary
    /// downgrade before a peer join, so a failed peer join can fall back to
    /// hosting locally).
    private var autoStartedAsHost = false

    // MARK: - Automatic discovery/relay flow (task-48)

    /// Where the automatic (Bonjour discovery + election) flow is. The
    /// low-level diagnostic host/join keeps using the status document directly
    /// and never starts a candidate relay.
    ///
    /// `.hosting`: the elected relay runs on this device (a host-intent device
    /// that joined its own loopback relay reports room role guest, so the
    /// elected target's isSelf flag decides this, not the status role).
    /// `.connected`: joined another device's relay.
    enum AutoPhase: Equatable {
        case off
        case browsing
        case startingRelay
        case electing
        case joining
        case hosting
        case connected
        case roomLost
    }

    @Published private(set) var autoPhase: AutoPhase = .off
    /// Nearby rooms grouped from the discovery engine's peer candidates.
    @Published private(set) var nearbyRooms: [LocalPlayNearbyRoom] = []
    @Published private(set) var selectedRoomID: String?
    /// The candidate relay block from the last status document.
    @Published private(set) var relayStatus: LocalPlayRelay?
    @Published private(set) var autoElectionTarget: LocalPlayCandidate?
    /// One short UI hint (waiting for host / wrong password / relay lost).
    @Published private(set) var autoMessage: String?
    @Published private(set) var needsPurposeExplanation = !UserDefaults.standard.bool(forKey: LocalPlayCoordinator.purposeKey)
    @Published private(set) var isAutoActive = false
    /// Shown after a background return closed a previous room (task-114).
    @Published private(set) var launchNotice: String?

    private static let purposeKey = "localPlay.discoveryPurposeAcknowledged"
    private static let electionPollInterval: TimeInterval = 0.5
    private static let autoElectionTimeout: TimeInterval = 10
    private lazy var discoveryTransport = LocalPlayNSNetServiceTransport(log: { message in
        AppLog.log("[3ds2apple] local play discovery: %@", message)
    })
    private var discoveryEngine: LocalPlayDiscoveryEngine?
    private var settleTracker = LocalPlaySettleTracker()
    private var electionTimer: Timer?
    private var autoHostIntent = false
    private var autoRoomName = ""
    private var autoPassword = ""
    private var autoNickname = ""
    private var autoStartedAt: Date?
    private var lastAutoIntent: AutoIntent?
    /// True between didEnterBackground and the next foreground return, so the
    /// old in-memory room/relay is closed instead of restored (task-114).
    private var wasInBackground = false

    private init() {}

    // MARK: - Page lifecycle

    /// Called when the page appears: read the current room, probe the local
    /// network permission and start polling. Safe to call repeatedly.
    func start() {
        isActive = true
        if wasInBackground {
            wasInBackground = false
            closeLocalPlayAfterBackground()
        }
        refreshLocalAddresses()
        refresh()
        startPolling()
        if needsPurposeExplanation {
            // The purpose explanation comes first; the probe and discovery
            // start from acknowledgePurpose() (design 4.5/9.2).
        } else {
            probePermission(force: false)
            startDiscoveryIfPossible()
        }
        startNearbyRefreshTimer()
        if isAutoActive, autoPhase == .electing {
            beginElectionPolling()
        }
    }

    /// Called when the page disappears or the app leaves the foreground: stop
    /// the timer and the probe. The room itself keeps running in the runtime.
    func stop() {
        isActive = false
        stopPolling()
        stopNearbyRefreshTimer()
        cancelAutoReachabilityProbes()
        // A probe interrupted by leaving the page must not stay "checking"
        // forever (probePermission refuses to re-run for a checking state).
        if permission == .checking {
            permission = .unknown
        }
        cancelPermissionProbe()
        if isAutoActive || status?.state == .hosting {
            // Keep the relay/discovery alive for a live room so the ! marker
            // and late joiners still work (auto room, or a manually opened
            // host room that now publishes a Bonjour candidate, task-115);
            // only the UI polling pauses.
            stopElectionPolling()
        } else {
            discoveryEngine?.stop()
            discoveryEngine = nil
            nearbyRooms = []
            if autoPhase == .browsing { autoPhase = .off }
        }
    }

    // MARK: - Queries the page uses

    /// The nickname: the user name from Settings -> System (the same value as
    /// the emulated console profile), else "player". No per-device suffix; if
    /// two devices use the same name, the duplicate is given a short 4-hex
    /// number automatically (handled by the retry below / the auto flow).
    var defaultNickname: String {
        LocalPlayNickname.defaultNickname(consoleUsername: AppSettings.shared.username)
    }

    /// The structured error to display, nil when nothing failed.
    var activeErrorKind: LocalPlayErrorKind? {
        if let clientError { return clientError.kind }
        if let status, status.isFailed, let kind = status.failureKind { return kind }
        return nil
    }

    /// Ready-to-present error card for the page.
    var activeErrorPresentation: LocalPlayErrorPresentation? {
        if let clientError {
            return LocalPlayErrorMessage.presentation(for: clientError.kind)
        }
        if let status, status.isFailed {
            return LocalPlayErrorMessage.presentation(for: status.error)
                ?? LocalPlayErrorMessage.genericFailure
        }
        return nil
    }

    /// Whether a retry/rejoin makes sense (a host or join request was tried, or
    /// the automatic flow remembers a request it could not start).
    var canRetry: Bool { hostRequest != nil || joinRequest != nil || lastAutoIntent != nil }

    /// The room's real port once it is up (internal/diagnostic use only; the
    /// product page does not display or copy room ports).
    var effectivePort: UInt16? { status?.roomPort }

    /// The nickname a diagnostic/manual host or join request sends: the entered
    /// value when present, else the system user name default.
    func nicknameForRequest(_ raw: String) -> String {
        LocalPlayNickname.normalized(raw) ?? defaultNickname
    }

    // MARK: - Actions

    /// Opens a room through the low-level manual path (diagnostic tools and
    /// headless hooks; the product page uses the automatic relay flow). The
    /// default port (9527) falls back to 19527/29527/... while the port is
    /// reported busy; a custom port is tried once. Fallback details stay in the
    /// log; the product page shows no port.
    func host(roomName: String, port: UInt16, password: String, nickname: String) {
        guard !isAutoActive, relayStatus?.running != true else {
            clientError = ClientError(kind: .internalError,
                                      detail: "leave the automatic room first")
            return
        }
        let request = HostRequest(roomName: roomName,
                                  port: port,
                                  password: password,
                                  nickname: nickname)
        hostRequest = request
        joinRequest = nil
        clientError = nil
        didAutoSuffixNickname = false
        performHost(request)
    }

    /// Binds the room for one host request, walking the default-port fallback
    /// candidates when the port is reported busy. Separated from host() so the
    /// duplicate-nickname retry can re-run it without clearing its one-shot flag.
    private func performHost(_ request: HostRequest) {
        let candidates = LocalPlayPortFallback.candidates(requestedPort: request.port)
        var lastErrorText = ""
        for (index, candidate) in candidates.enumerated() {
            AppLog.log("[3ds2apple] local play: opening a room (port %ld)", Int(candidate))
            let errorText = LocalPlayRuntime.host(port: candidate,
                                                  roomName: request.roomName,
                                                  password: request.password,
                                                  nickname: request.nickname)
            if let errorText {
                lastErrorText = errorText
                let hasNext = index + 1 < candidates.count
                if hasNext && LocalPlayPortFallback.isAddressInUseError(errorText) {
                    AppLog.log("[3ds2apple] local play: port %ld is busy; trying the next fallback port",
                               Int(candidate))
                    continue
                }
                AppLog.log("[3ds2apple] local play: opening the room failed: %@", errorText)
                refresh()
                if status?.failureKind == nil {
                    clientError = ClientError(kind: Self.synchronousFailureKind(errorText),
                                              detail: errorText)
                }
                return
            }
            if request.port != 0 && candidate != request.port {
                AppLog.log("[3ds2apple] local play: port %ld was busy; the room opened on %ld",
                           Int(request.port), Int(candidate))
            }
            refresh()
            return
        }
        // Only the default sequence can exhaust: every candidate was busy.
        AppLog.log("[3ds2apple] local play: every fallback port was busy")
        refresh()
        if status?.failureKind == nil {
            clientError = ClientError(kind: .portInUse, detail: lastErrorText)
        }
    }

    /// Joins a room at an already-resolved host:port (diagnostic tools, headless
    /// hooks and the automatic flow's internal join; there is no product entry).
    func join(address: String, password: String, nickname: String) {
        guard !isAutoActive, relayStatus?.running != true else {
            clientError = ClientError(kind: .internalError,
                                      detail: "leave the automatic room first")
            return
        }
        let request = JoinRequest(address: address,
                                  password: password,
                                  nickname: nickname)
        joinRequest = request
        hostRequest = nil
        clientError = nil
        didAutoSuffixNickname = false
        AppLog.log("[3ds2apple] local play: joining a room")
        AppLog.log("[3ds2apple] local play: join requested address=%@", address)
        if let errorText = LocalPlayRuntime.join(address: address,
                                                 password: password,
                                                 nickname: nickname) {
            AppLog.log("[3ds2apple] local play: joining started but failed: %@", errorText)
            refresh()
            if status?.failureKind == nil {
                clientError = ClientError(kind: Self.synchronousFailureKind(errorText),
                                          detail: errorText)
            }
        } else {
            refresh()
        }
    }

    /// Leaves the room (or closes the hosted room). Clears the retry request and
    /// tears the automatic flow down in the clean order: session leave, relay
    /// stop, then engine stop (design 6.3; manual sessions have no relay).
    func leave() {
        AppLog.log("[3ds2apple] local play: leaving the room")
        stopElectionPolling()
        cancelRebrowseSweep()
        cancelAutoReachabilityProbes()
        settleTracker.unfreeze()
        launchNotice = nil
        wasInBackground = false
        isAutoActive = false
        autoPhase = .off
        autoElectionTarget = nil
        autoMessage = nil
        autoStartedAt = nil
        lastAutoIntent = nil
        selectedRoomID = nil
        nearbyRooms = []
        discoveryEngine?.stop()
        discoveryEngine = nil
        relayStatus = nil
        LocalPlayRuntime.leave()
        LocalPlayRuntime.stopRelay()
        hostRequest = nil
        joinRequest = nil
        clientError = nil
        didAutoSuffixNickname = false
        resetAutoTargetState(clearReachability: true)
        refresh()
        if isActive, !needsPurposeExplanation {
            startDiscoveryIfPossible()
        }
    }

    /// Re-runs the last request (the Retry / Rejoin button). The automatic flow
    /// remembers its intent even when a failure reset the flow; the diagnostic
    /// manual path replays its raw host/join request.
    func retry() {
        clientError = nil
        if isAutoActive || (hostRequest == nil && joinRequest == nil && lastAutoIntent != nil) {
            retryAuto()
            return
        }
        if let request = hostRequest {
            host(roomName: request.roomName,
                 port: request.port,
                 password: request.password,
                 nickname: request.nickname)
        } else if let request = joinRequest {
            join(address: request.address,
                 password: request.password,
                 nickname: request.nickname)
        }
        refresh()
    }

    func dismissClientError() {
        clientError = nil
    }

    // MARK: - Status polling

    /// Reads the runtime status once (also used by the page before the first
    /// timer tick and by the diagnostics extras).
    func refresh() {
        let raw = LocalPlayRuntime.statusJSON()
        lastRawStatusJSON = raw
        if let raw, let decoded = LocalPlayStatus.decode(json: raw) {
            apply(decoded)
        }
        if localIPv4Addresses.isEmpty {
            refreshLocalAddresses()
        }
    }

    private func apply(_ newStatus: LocalPlayStatus) {
        let previous = status
        status = newStatus
        if previous?.state != newStatus.state
            || previous?.error?.kind != newStatus.error?.kind
            || previous?.relay?.running != newStatus.relay?.running
            || previous?.relay?.hasMembers != newStatus.relay?.hasMembers {
            AppLog.log("[3ds2apple] local play: status state=%@ role=%@ kind=%@ relayRunning=%@ relayMembers=%@",
                       newStatus.state.rawValue,
                       newStatus.role?.rawValue ?? "none",
                       newStatus.error?.kind?.rawValue ?? "none",
                       newStatus.relay?.running == true ? "1" : "0",
                       String(newStatus.relay?.members ?? 0))
        }
        relayStatus = newStatus.relay
        if let previous, previous.isRoomUp, newStatus.state == .roomLost {
            AppLog.log("[3ds2apple] local play: the room was lost")
        }
        // A room can only be hosted/joined over the local network, so a real
        // room session is positive evidence that access is granted.
        if newStatus.isRoomUp {
            confirmPermissionFromRoomSuccess()
        }
        updateAutoFlow(with: newStatus)
        if !isAutoActive {
            syncManualHostCandidateIfNeeded()
        }
        handleDuplicateNicknameIfNeeded(newStatus)
    }

    /// Positive evidence path 2: an actual room was opened or joined.
    private func confirmPermissionFromRoomSuccess() {
        guard permission != .granted else { return }
        permission = .granted
        cancelPermissionProbe()
        AppLog.log("[3ds2apple] local play: permission confirmed by a successful room session")
        startDiscoveryIfPossible()
    }

    /// Q5: a duplicate nickname gets a 4-digit hex suffix and the manual host/
    /// join request is retried once automatically (the automatic flow owns its
    /// own one-shot retry, auto host included). If the retry also fails, the
    /// error card asks the user to change the System user name.
    private func handleDuplicateNicknameIfNeeded(_ newStatus: LocalPlayStatus) {
        // The automatic flow owns its own one-shot retry (autoDidSuffixNickname);
        // do not let this manual/diagnostic handler double-retry the same join.
        guard !isAutoActive else { return }
        guard newStatus.state == .failed,
              newStatus.failureKind == .refusedNickname,
              !didAutoSuffixNickname else { return }
        if let request = joinRequest {
            guard let retryNickname = LocalPlayNicknameRetry.retryName(attempted: request.nickname,
                                                                       alreadyRetried: didAutoSuffixNickname) else { return }
            didAutoSuffixNickname = true
            joinRequest = JoinRequest(address: request.address,
                                      password: request.password,
                                      nickname: retryNickname)
            AppLog.log("[3ds2apple] local play: nickname already in the room; retrying the join with a hex suffix")
            _ = LocalPlayRuntime.join(address: request.address,
                                      password: request.password,
                                      nickname: retryNickname)
        } else if let request = hostRequest {
            guard let retryNickname = LocalPlayNicknameRetry.retryName(attempted: request.nickname,
                                                                       alreadyRetried: didAutoSuffixNickname) else { return }
            didAutoSuffixNickname = true
            let retryRequest = HostRequest(roomName: request.roomName,
                                           port: request.port,
                                           password: request.password,
                                           nickname: retryNickname)
            hostRequest = retryRequest
            AppLog.log("[3ds2apple] local play: host nickname already in use; retrying the host with a hex suffix")
            performHost(retryRequest)
        }
    }

    private func startPolling() {
        stopPolling()
        let timer = Timer(timeInterval: LocalPlayProtocol.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - Nearby capacity freshness (task-61 W1)

    /// Re-resolve peer TXT records periodically while the page is visible so
    /// Nearby member count/capacity and the Full state follow a host's
    /// in-place mem/cap updates (W1: B stayed at 1/8 while the room was 8/8).
    private func startNearbyRefreshTimer() {
        stopNearbyRefreshTimer()
        let timer = Timer(timeInterval: LocalPlayNearbyRefreshPolicy.resolveInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNearbyCandidatesTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        nearbyRefreshTimer = timer
    }

    private func stopNearbyRefreshTimer() {
        nearbyRefreshTimer?.invalidate()
        nearbyRefreshTimer = nil
        cancelRebrowseSweep()
    }

    private func refreshNearbyCandidatesTick() {
        guard isActive, permission == .granted, !needsPurposeExplanation, !wasInBackground,
              let engine = discoveryEngine else { return }
        // Long-lived browser + TXT monitoring stay intact; a lightweight
        // re-resolve picks up mem/cap changes without restarting browsing.
        engine.refreshCandidates()
        // task-64: keep peer liveness fresh as well (a host may start/stop).
        refreshAutoReachability()
    }

    /// An explicit Refresh restarts browsing; drop cached rows that were not
    /// re-resolved within the grace period (e.g. the host closed the room).
    private func scheduleRebrowseSweep() {
        cancelRebrowseSweep()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.discoveryEngine?.sweepStaleCandidatesAfterRebrowse()
            }
        }
        rebrowseSweepWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LocalPlayNearbyRefreshPolicy.rebrowseSweepDelay,
                                      execute: work)
    }

    private func cancelRebrowseSweep() {
        rebrowseSweepWorkItem?.cancel()
        rebrowseSweepWorkItem = nil
    }

    private static func synchronousFailureKind(_ errorText: String) -> LocalPlayErrorKind {
        let lower = errorText.lowercased()
        if lower.contains("already in use") || lower.contains("address in use")
            || lower.contains("eaddrinuse") {
            return .portInUse
        }
        if lower.contains("permission") || lower.contains("not permitted")
            || lower.contains("denied") {
            return .permissionDenied
        }
        if lower.contains("invalid") || lower.contains("address") {
            return .badAddress
        }
        return .internalError
    }

    // MARK: - Local network permission (positive evidence only; task-31)

    /// How long the self-advertise + self-browse probe may take.
    private static let permissionProbeTimeout: TimeInterval = 6

    /// Probes the local network permission with a self-advertise + self-browse
    /// round trip of the app's own Bonjour service type. On iOS 26 Wi-Fi the
    /// browser's first .ready can fire before the user allows local network
    /// access (T0 evidence), so a ready browser alone NEVER means granted.
    /// Only discovering the uniquely named service this call just advertised
    /// (or a real room opening/connecting) proves access; a DNS-SD policy or
    /// no-auth failure means denied; anything else stays unknown and the page
    /// keeps the room controls available so the user can still try a room.
    func probePermission(force: Bool = false) {
        guard force || (permission != .granted && permission != .checking) else { return }
        cancelPermissionProbe()
        permission = .checking
        let probeName = "3ds2apple-probe-" + String(UUID().uuidString.prefix(8))
        permissionProbeServiceName = probeName
        AppLog.log("[3ds2apple] local play: probing the local network permission (self-advertise + self-browse)")

        do {
            let listener = try NWListener(using: .tcp, on: .any)
            listener.service = NWListener.Service(name: probeName,
                                                  type: LocalPlayProtocol.bonjourServiceType)
            listener.newConnectionHandler = { connection in connection.cancel() }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    self?.handleProbeListenerState(state)
                }
            }
            permissionListener = listener
            listener.start(queue: .main)
        } catch {
            AppLog.log("[3ds2apple] local play: permission probe listener could not start: %@",
                       String(describing: error))
            permission = .unknown
            cancelPermissionProbe()
            return
        }

        let browser = NWBrowser(for: .bonjour(type: LocalPlayProtocol.bonjourServiceType, domain: "local."),
                                using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor [weak self] in
                self?.handleProbeResults(results)
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.handleProbeBrowserState(state)
            }
        }
        permissionBrowser = browser
        browser.start(queue: .main)

        let timeout = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.permission == .checking else { return }
                AppLog.log("[3ds2apple] local play: permission probe inconclusive; keeping unknown")
                self.permission = .unknown
                self.cancelPermissionProbe()
            }
        }
        permissionTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.permissionProbeTimeout,
                                      execute: timeout)
    }

    /// Positive evidence: the browser found the service this probe advertised.
    private func handleProbeResults(_ results: Set<NWBrowser.Result>) {
        guard permission == .checking, let probeName = permissionProbeServiceName else { return }
        let found = results.contains { result in
            if case let .service(name, _, _, _) = result.endpoint {
                return name == probeName
            }
            return false
        }
        guard found else { return }
        AppLog.log("[3ds2apple] local play: permission confirmed (own advertised service discovered)")
        permission = .granted
        cancelPermissionProbe()
        startDiscoveryIfPossible()
    }

    private func handleProbeListenerState(_ state: NWListener.State) {
        guard permission == .checking else { return }
        guard case .failed(let error) = state else { return }
        if Self.isPermissionDeniedError(error) {
            AppLog.log("[3ds2apple] local play: local network permission denied (advertisement): %@",
                       String(describing: error))
            permission = .denied
            cancelPermissionProbe()
        } else {
            // Advertising can fail for reasons unrelated to the permission;
            // the browser result / timeout still decides the state.
            AppLog.log("[3ds2apple] local play: probe advertisement failed: %@",
                       String(describing: error))
        }
    }

    private func handleProbeBrowserState(_ state: NWBrowser.State) {
        guard permission == .checking, permissionBrowser != nil else { return }
        switch state {
        case .ready:
            // NOT evidence of access (see probePermission): wait for our own
            // advertised service to show up in browseResults or the timeout.
            break
        case .failed(let error):
            let denied = Self.isPermissionDeniedError(error)
            permission = denied ? .denied : .unknown
            AppLog.log("[3ds2apple] local play: permission probe browser failed%@: %@",
                       denied ? " (denied)" : "",
                       String(describing: error))
            cancelPermissionProbe()
        case .cancelled:
            break
        default:
            break
        }
    }

    private func cancelPermissionProbe() {
        permissionTimeout?.cancel()
        permissionTimeout = nil
        permissionBrowser?.cancel()
        permissionBrowser = nil
        permissionListener?.cancel()
        permissionListener = nil
        permissionProbeServiceName = nil
    }

    private static func isPermissionDeniedError(_ error: NWError) -> Bool {
        let text = String(describing: error).lowercased()
        return text.contains("denied")
            || text.contains("policy")
            || text.contains("not permitted")
            || text.contains("no auth")
            || text.contains("noauth")
    }

    // MARK: - LAN IPv4 addresses (discovery, relay candidates, automatic join)

    /// Re-reads this device's LAN IPv4 addresses: only Wi-Fi/Ethernet (en*) and
    /// personal-hotspot bridge (bridge*) interfaces count. Cellular, tunnel,
    /// loopback and peer-to-peer interfaces are filtered out because a guest
    /// cannot reach them as a room address (T0: the page showed the cellular
    /// 10.92.5.49 next to the real Wi-Fi address).
    func refreshLocalAddresses() {
        localIPv4Addresses = Self.localIPv4Addresses()
    }

    private static func localIPv4Addresses() -> [String] {
        var interfaces: [LocalPlayLANInterface] = []
        var rawInterfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&rawInterfaces) == 0, let first = rawInterfaces else { return [] }
        defer { freeifaddrs(first) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let interface = pointer {
            let entry = interface.pointee
            if let address = entry.ifa_addr,
               let name = entry.ifa_name,
               entry.ifa_flags & UInt32(IFF_UP) != 0,
               entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
               address.pointee.sa_family == UInt8(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(address,
                                         socklen_t(address.pointee.sa_len),
                                         &host,
                                         socklen_t(host.count),
                                         nil,
                                         0,
                                         NI_NUMERICHOST)
                if result == 0 {
                    interfaces.append(LocalPlayLANInterface(name: String(cString: name),
                                                            address: String(cString: host)))
                }
            }
            pointer = entry.ifa_next
        }
        // Pure filter (host-testable in LocalPlayTests): en*/bridge* only.
        let lanAddresses = LocalPlayLANAddresses.addresses(from: interfaces)
        let ignored = interfaces.count - lanAddresses.count
        if ignored > 0 {
            AppLog.log(
                "[3ds2apple] local play: ignoring %ld non-LAN IPv4 interface address(es) (cellular/tunnel/loopback)",
                ignored
            )
        }
        return lanAddresses
    }
    // MARK: - Automatic discovery / relay flow (task-48)

    /// Whether Start Local Play is allowed right now (no manual session and no
    /// relay is already running; the UI disables the button otherwise).
    var canStartAuto: Bool {
        if status?.isSessionActive == true { return false }
        // A live auto flow owns the relay/session. A roomLost/failed stale auto
        // flow may be replaced by a fresh Start (cleared in startAutoHost/Guest),
        // so Start is never stuck disabled just because an old run ended.
        if isAutoActive, autoPhase != .roomLost { return false }
        if relayStatus?.running == true, autoPhase != .roomLost { return false }
        return true
    }

    /// Whether the page should show the prominent Current room banner/Leave
    /// control (automatic room/relay, manual session or a remembered notice).
    var hasActiveLocalPlay: Bool {
        isAutoActive || relayStatus?.running == true || status?.isSessionActive == true
    }

    /// Whether this device owns the current room: the room reports role host,
    /// or the automatic flow's elected relay target is this device (a host that
    /// won the election joins its own loopback relay and reports role guest).
    /// Drives the Current-room Close/Leave title (task-44 UI-1 decision A).
    var isRoomHost: Bool {
        LocalPlayRelayRole.isLocalRelay(
            roomRoleIsHost: status?.role == .host,
            targetIsSelf: isAutoActive ? autoElectionTarget?.isSelf : nil
        )
    }

    /// One line describing the automatic flow for the Current room status row.
    var autoRelayRoleText: String? {
        switch autoPhase {
        case .off, .browsing: return nil
        case .startingRelay: return LocalPlayDiscoveryCopy.startingRelay
        case .electing: return LocalPlayDiscoveryCopy.choosingRelay
        case .joining: return LocalPlayDiscoveryCopy.joiningRoom
        case .hosting: return LocalPlayDiscoveryCopy.relayOnThisDevice
        case .connected:
            // Defensive: .connected is only assigned for a peer relay now, but
            // never claim "another device" if the elected target is local.
            return LocalPlayDiscoveryCopy.connectedRelayText(
                roomRoleIsHost: status?.role == .host,
                targetIsSelf: autoElectionTarget?.isSelf
            )
        case .roomLost: return LocalPlayDiscoveryCopy.roomLostRejoin
        }
    }

    /// The user confirmed the local-network purpose explanation (persisted so
    /// it is shown once per install; design 4.5/9.2).
    func acknowledgePurpose() {
        UserDefaults.standard.set(true, forKey: Self.purposeKey)
        needsPurposeExplanation = false
        guard isActive else { return }
        probePermission(force: false)
        startDiscoveryIfPossible()
    }

    /// Refresh button for the Nearby rooms list.
    func reloadNearbyRooms() {
        if !needsPurposeExplanation { startDiscoveryIfPossible() }
        // task-61: an explicit Refresh must re-resolve/re-browse, not just
        // regroup the cached candidates (W1 stale 1/8 row).
        discoveryEngine?.refreshCandidates(forceRebrowse: true)
        scheduleRebrowseSweep()
        refreshAutoReachability(force: true)
        refreshNearbyRooms()
    }

    /// Host flow: start the host candidate relay (default 9527 with the busy
    /// fallback), publish host=1, settle/elect including this device, then join
    /// the elected relay (loopback when this device won, the peer otherwise).
    /// The nickname is always the System user name (fallback "player").
    func startAutoHost(roomName: String, password: String) {
        guard canStartAuto else {
            clientError = ClientError(kind: .internalError, detail: "leave the current room or relay first")
            return
        }
        closeStaleSessionBeforeNewStart()
        launchNotice = nil
        autoHostIntent = true
        autoDidSuffixNickname = false
        resetAutoTargetState()
        autoStartedAsHost = true
        autoRoomName = LocalPlayRoomName.normalized(roomName)
        autoPassword = password
        autoNickname = defaultNickname
        lastAutoIntent = .host(roomName: autoRoomName, password: autoPassword)
        isAutoActive = true
        autoPhase = .startingRelay
        autoStartedAt = Date()
        clientError = nil
        autoMessage = nil
        selectedRoomID = nil
        settleTracker.unfreeze()
        AppLog.log("[3ds2apple] local play: starting a host candidate relay for the automatic flow (interfaces %@)",
                   LocalPlayInterfaceSelection.currentInterfaceDescriptions())
        guard startRelayForAutoFlow() else {
            resetAutoAfterFailure()
            return
        }
        refreshAutoReachability(force: true)
        autoPhase = .electing
        settleTracker.discoveryChanged()
        beginElectionPolling()
    }

    /// Guest flow: join the selected nearby room. The entered password must
    /// match the room's password group before a standby relay is started (an
    /// empty/wrong password must not create an empty room: design 4.4/6.2). The
    /// nickname is always the System user name (fallback "player").
    func startAutoGuest(room: LocalPlayNearbyRoom, password: String) {
        AppLog.log("[3ds2apple] local play: startAutoGuest room=%@ passwordRequired=%@ autoActive=%@ relayRunning=%@",
                   room.roomName,
                   room.passwordRequired ? "1" : "0",
                   isAutoActive ? "1" : "0",
                   relayStatus?.running == true ? "1" : "0")
        guard canStartAuto else {
            AppLog.log("[3ds2apple] local play: startAutoGuest rejected (canStartAuto=false)")
            clientError = ClientError(kind: .internalError, detail: "leave the current room or relay first")
            return
        }
        let effectivePassword = room.passwordRequired ? password : ""
        let fingerprint = LocalPlayPasswordFingerprint.fingerprint(room: room.roomName,
                                                                   password: effectivePassword)
        let matches = room.hosts.contains { candidate in
            LocalPlayElection.passwordGroupMatches(localPasswordRequired: !effectivePassword.isEmpty,
                                                   localFingerprint: fingerprint,
                                                   candidate: candidate)
        }
        guard matches else {
            AppLog.log("[3ds2apple] local play: startAutoGuest password/room group did not match")
            clientError = ClientError(kind: .refusedPassword, detail: nil)
            autoMessage = LocalPlayDiscoveryCopy.wrongRoomPassword
            return
        }
        closeStaleSessionBeforeNewStart()
        launchNotice = nil
        autoHostIntent = false
        autoStartedAsHost = false
        autoDidSuffixNickname = false
        resetAutoTargetState()
        autoRoomName = room.roomName
        autoPassword = effectivePassword
        autoNickname = defaultNickname
        lastAutoIntent = .guest(room: room, password: effectivePassword)
        isAutoActive = true
        autoPhase = .startingRelay
        autoStartedAt = Date()
        clientError = nil
        autoMessage = nil
        selectedRoomID = room.id
        settleTracker.unfreeze()
        AppLog.log("[3ds2apple] local play: starting a standby relay for the selected nearby room")
        guard startRelayForAutoFlow() else {
            resetAutoAfterFailure()
            return
        }
        autoPhase = .electing
        settleTracker.discoveryChanged()
        refreshAutoReachability(force: true)
        beginElectionPolling()
    }

    /// Retry button for the automatic flow (error card / roomLost). Also restarts
    /// the remembered request when a failure reset the flow (for example the
    /// candidate relay could not start).
    func retryAuto() {
        if !isAutoActive, let intent = lastAutoIntent {
            clientError = nil
            autoMessage = nil
            switch intent {
            case .host(let roomName, let password):
                startAutoHost(roomName: roomName, password: password)
            case .guest(let room, let password):
                startAutoGuest(room: room, password: password)
            }
            return
        }
        guard isAutoActive else { return }
        clientError = nil
        autoMessage = nil
        autoDidSuffixNickname = false
        let wasStartedAsHost = autoStartedAsHost
        resetAutoTargetState()
        autoStartedAsHost = wasStartedAsHost
        autoHostIntent = wasStartedAsHost
        refreshAutoReachability(force: true)
        stopElectionPolling()
        settleTracker.unfreeze()
        if let state = status?.state, state == .failed || state == .roomLost {
            LocalPlayRuntime.leave()
        }
        refresh()
        if relayStatus?.running == true {
            autoPhase = .electing
            settleTracker.discoveryChanged()
            beginElectionPolling()
        } else {
            autoPhase = .startingRelay
            guard startRelayForAutoFlow() else {
                resetAutoAfterFailure()
                return
            }
            autoPhase = .electing
            settleTracker.discoveryChanged()
            beginElectionPolling()
        }
    }

    /// App background: Bonjour stops and polling pauses. The in-memory room is
    /// NOT restored on the next foreground return (task-114): the foreground
    /// handler closes it and shows a notice instead.
    func appDidEnterBackground() {
        AppLog.log("[3ds2apple] local play: app went to the background; stopping Bonjour")
        wasInBackground = true
        stopElectionPolling()
        stopPolling()
        stopNearbyRefreshTimer()
        cancelAutoReachabilityProbes()
        discoveryEngine?.enterBackground()
    }

    /// App foreground: close any previous room/relay/auto flow left in memory
    /// (task-114: no silent restore of the old joined/connected state), then
    /// probe permission, restart Bonjour/discovery and polling. Runs even when
    /// the Local Play page is not visible, so opening the page later starts in
    /// an operable state with Start Local Play enabled.
    func appWillEnterForeground() {
        AppLog.log("[3ds2apple] local play: app returned to the foreground")
        if wasInBackground {
            wasInBackground = false
            closeLocalPlayAfterBackground()
        }
        guard isActive else { return }
        probePermission(force: false)
        startPolling()
        startNearbyRefreshTimer()
        refresh()
        if discoveryEngine != nil {
            discoveryEngine?.enterForeground()
        } else if !needsPurposeExplanation {
            startDiscoveryIfPossible()
        }
        if isAutoActive, autoPhase == .electing {
            beginElectionPolling()
        }
    }

    /// Task-114: a room/relay/auto flow remembered across an app background
    /// must not reappear as "already in a room". Close it in the clean order
    /// (session leave -> relay stop -> discovery stop), reset all local state
    /// and leave a visible notice; Start Local Play becomes enabled again.
    private func closeLocalPlayAfterBackground() {
        let previousState = status?.state
        let hadLocalPlay = LocalPlaySessionPolicy.shouldClosePreviousRoom(
            isAutoActive: isAutoActive,
            relayRunning: relayStatus?.running == true,
            sessionActive: status?.isSessionActive == true,
            state: previousState
        )
        guard hadLocalPlay else { return }
        AppLog.log("[3ds2apple] local play: closing the previous room after returning from the background (task-114)")
        stopElectionPolling()
        settleTracker.unfreeze()
        LocalPlayRuntime.leave()
        LocalPlayRuntime.stopRelay()
        discoveryEngine?.stop()
        discoveryEngine = nil
        isAutoActive = false
        autoPhase = .off
        autoDidSuffixNickname = false
        autoElectionTarget = nil
        autoMessage = nil
        autoStartedAt = nil
        lastAutoIntent = nil
        selectedRoomID = nil
        nearbyRooms = []
        relayStatus = nil
        hostRequest = nil
        joinRequest = nil
        clientError = nil
        didAutoSuffixNickname = false
        resetAutoTargetState(clearReachability: true)
        launchNotice = LocalPlayDiscoveryCopy.roomClosedAfterBackground
        refresh()
    }

    /// A stale auto flow (roomLost/failed/relay-only) or a failed manual
    /// session may be replaced by a fresh Start: close it first so the runtime
    /// relay/session slots are free (canStartAuto allows this case).
    private func closeStaleSessionBeforeNewStart() {
        let hasStale = isAutoActive || relayStatus?.running == true || status?.isFailed == true
        guard hasStale else { return }
        AppLog.log("[3ds2apple] local play: clearing a stale room/auto session before a new Start")
        stopElectionPolling()
        settleTracker.unfreeze()
        LocalPlayRuntime.leave()
        LocalPlayRuntime.stopRelay()
        discoveryEngine?.clearOwnCandidate()
        isAutoActive = false
        autoPhase = .off
        autoDidSuffixNickname = false
        autoElectionTarget = nil
        autoMessage = nil
        relayStatus = nil
        autoStartedAt = nil
        lastAutoIntent = nil
        selectedRoomID = nil
        hostRequest = nil
        joinRequest = nil
        clientError = nil
        didAutoSuffixNickname = false
        resetAutoTargetState(clearReachability: false)
        refresh()
    }

    // MARK: - Automatic flow internals

    private func startDiscoveryIfPossible() {
        guard isActive, !needsPurposeExplanation else { return }
        ensureDiscoveryBrowsing()
        refreshNearbyRooms()
        if permission == .granted, autoPhase == .off {
            autoPhase = .browsing
        }
        // A manually opened host room also publishes a Bonjour candidate so it
        // appears in other devices' Nearby rooms (task-115).
        if !isAutoActive {
            syncManualHostCandidateIfNeeded()
        }
    }

    /// Publishes the manually hosted room (zk_room_host path) as a host=1
    /// Bonjour candidate so other devices can discover and join it, and clears
    /// it when the manual room ends. Uses the room's real port and active "!"
    /// marker (members >= 1). No relay is started for the manual path: the
    /// candidate only advertises the existing host room.
    private func syncManualHostCandidateIfNeeded() {
        guard !isAutoActive, permission == .granted || discoveryEngine != nil else {
            return
        }
        let hostingManually = status?.state == .hosting && status?.role == .host
        guard hostingManually, let roomPort = status?.roomPort else {
            if let engine = discoveryEngine, engine.ownCandidate != nil {
                engine.clearOwnCandidate()
            }
            return
        }
        ensureDiscoveryBrowsing()
        guard let engine = discoveryEngine else { return }
        if localIPv4Addresses.isEmpty {
            refreshLocalAddresses()
        }
        guard !localIPv4Addresses.isEmpty else { return }
        let roomName = hostRequest?.roomName ?? status?.room?.name ?? LocalPlayProtocol.defaultRoomName
        let password = hostRequest?.password ?? ""
        let passwordRequired = status?.room?.requiresPassword ?? !password.isEmpty
        let fingerprint = passwordRequired
            ? LocalPlayPasswordFingerprint.fingerprint(room: roomName, password: password)
            : nil
        let nickname = hostRequest?.nickname ?? defaultNickname
        let deviceID = discoveryDeviceID
        let memberCount = status?.members.count ?? 0
        let capacity = status?.memberCapacity ?? LocalPlayProtocol.maxMembers
        let active = memberCount >= 1
        let candidate = LocalPlayCandidate(
            name: LocalPlayElection.fullServiceName(deviceID: deviceID, isActive: active),
            deviceID: deviceID,
            nickname: nickname,
            roomName: roomName,
            passwordRequired: passwordRequired,
            passwordFingerprint: fingerprint,
            isHostCandidate: true,
            port: roomPort,
            addresses: localIPv4Addresses,
            isSelf: true,
            isActive: active,
            state: "connected",
            memberCount: memberCount,
            capacity: capacity
        )
        engine.setPermissionGranted(permission == .granted)
        if engine.ownCandidate != candidate {
            AppLog.log("[3ds2apple] local play: publishing the manually opened room as a host candidate (port %ld, members %ld/%ld)",
                       Int(roomPort), Int(memberCount), Int(capacity))
            engine.updateOwnCandidate(candidate)
        }
    }

    private func ensureDiscoveryBrowsing() {
        guard !needsPurposeExplanation else { return }
        if discoveryEngine == nil {
            let engine = LocalPlayDiscoveryEngine(transport: discoveryTransport,
                                                  configuration: LocalPlayDiscoveryConfiguration.standard(),
                                                  permissionGranted: permission == .granted)
            engine.onCandidatesChanged = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.discoveryCandidatesChanged()
                }
            }
            engine.log = { message in
                AppLog.log("[3ds2apple] local play discovery: %@", message)
            }
            discoveryEngine = engine
            AppLog.log("[3ds2apple] local play discovery: interfaces %@",
                       LocalPlayInterfaceSelection.currentInterfaceDescriptions())
        }
        guard let engine = discoveryEngine else { return }
        engine.setPermissionGranted(permission == .granted)
        switch engine.state {
        case .idle:
            engine.startBrowsingOnly()
        case .denied, .failed(_):
            engine.stop()
            engine.startBrowsingOnly()
        default:
            break
        }
    }

    private func discoveryCandidatesChanged() {
        refreshAutoReachability()
        refreshNearbyRooms()
        if isAutoActive, autoPhase == .electing {
            settleTracker.discoveryChanged()
            evaluateElection()
        }
    }

    private func refreshNearbyRooms() {
        let groups = LocalPlayNearbyRooms.groups(from: discoveryEngine?.candidates ?? [])
        // task-64: hide idle ghost rows (0/8 residual candidates); keep active
        // rooms (including full ones, which render Full + disabled Join).
        let rooms = LocalPlayAutoTargetPolicy.visibleNearbyRooms(groups,
                                                                reachability: autoReachability)
        if rooms != nearbyRooms { nearbyRooms = rooms }
    }

    private func startRelayForAutoFlow() -> Bool {
        ensureDiscoveryBrowsing()
        let candidates = LocalPlayPortFallback.candidates(requestedPort: LocalPlayPortFallback.defaultPort)
        var lastErrorText = ""
        for (index, candidate) in candidates.enumerated() {
            AppLog.log("[3ds2apple] local play: starting the candidate relay (port %ld)", Int(candidate))
            if let actualPort = LocalPlayRuntime.startRelay(port: candidate,
                                                            roomName: autoRoomName,
                                                            password: autoPassword) {
                if candidate != LocalPlayPortFallback.defaultPort {
                    AppLog.log("[3ds2apple] local play: relay port %ld was busy; the relay uses %ld",
                               Int(LocalPlayPortFallback.defaultPort), Int(actualPort))
                }
                refresh()
                syncOwnCandidate()
                return true
            }
            lastErrorText = LocalPlayRuntime.lastError()
            let hasNext = index + 1 < candidates.count
            if hasNext && LocalPlayPortFallback.isAddressInUseError(lastErrorText) {
                continue
            }
            break
        }
        AppLog.log("[3ds2apple] local play: the candidate relay could not start: %@", lastErrorText)
        clientError = ClientError(kind: Self.synchronousFailureKind(lastErrorText), detail: lastErrorText)
        return false
    }

    private func resetAutoAfterFailure() {
        stopElectionPolling()
        settleTracker.unfreeze()
        isAutoActive = false
        autoPhase = .off
        autoElectionTarget = nil
        autoStartedAt = nil
        autoStartedAsHost = false
    }

    private func beginElectionPolling() {
        stopElectionPolling()
        let timer = Timer(timeInterval: Self.electionPollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateElection()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        electionTimer = timer
        evaluateElection()
    }

    private func stopElectionPolling() {
        electionTimer?.invalidate()
        electionTimer = nil
    }

    // MARK: - Auto-start liveness probes (task-64)

    private func resetAutoTargetState(clearReachability: Bool = false) {
        autoExcludedTargetIDs.removeAll()
        autoJoinFallbackCount = 0
        autoStartedAsHost = false
        if clearReachability {
            cancelAutoReachabilityProbes()
            autoReachability.removeAll()
            autoProbeMeta.removeAll()
        }
    }

    private func cancelAutoReachabilityProbes() {
        autoProbeGeneration += 1
        autoProbeTokens.removeAll()
        autoProbeInFlight.removeAll()
    }

    /// Probes every peer host candidate (host=1, not self); the cache is
    /// refreshed after 8 s or when the candidate's address/port changes.
    /// Explicit Refresh forces a re-probe. Unreachable results are cached per
    /// device and used by the election and Nearby visibility.
    private func refreshAutoReachability(force: Bool = false) {
        guard isActive, permission == .granted, !needsPurposeExplanation, !wasInBackground,
              let engine = discoveryEngine else { return }
        let peers = engine.candidates.filter { $0.isHostCandidate && !$0.isSelf }
        let liveIDs = Set(peers.map(\.deviceID))
        autoReachability = autoReachability.filter { liveIDs.contains($0.key) }
        autoProbeMeta = autoProbeMeta.filter { liveIDs.contains($0.key) }
        autoExcludedTargetIDs = Set(autoExcludedTargetIDs.filter { liveIDs.contains($0) })
        let now = Date()
        for peer in peers {
            guard !autoProbeInFlight.contains(peer.deviceID) else { continue }
            // Name encodes the idle/active transition, so a real host starting
            // after a ghost idle candidate is re-probed immediately (not after
            // the 8 s cache lifetime).
            let signature = peer.name + "|" + LocalPlayAutoTargetPolicy.probeSignature(addresses: peer.addresses,
                                                                                      port: peer.port)
            if !force, let meta = autoProbeMeta[peer.deviceID], meta.signature == signature,
               now.timeIntervalSince(meta.at) < LocalPlayAutoTargetPolicy.probeCacheLifetime {
                continue
            }
            startPeerReachabilityProbe(peer, signature: signature)
        }
    }

    private func startPeerReachabilityProbe(_ peer: LocalPlayCandidate, signature: String) {
        guard !peer.addresses.isEmpty, peer.port > 0 else {
            autoReachability[peer.deviceID] = false
            autoProbeMeta[peer.deviceID] = (signature: signature, at: Date())
            AppLog.log("[3ds2apple] local play: peer relay candidate name=%@ has no usable address; excluding", peer.name)
            return
        }
        // Probe the same address the join would use (best route); one attempt
        // per timeout keeps the self-host fallback fast even if a peer has
        // multiple interfaces.
        let preferred = LocalPlayInterfaceSelection.targetAddress(
            from: peer.addresses,
            localAddresses: localIPv4Addresses
        ) ?? peer.addresses[0]
        let probeAddresses = [preferred]
        let generation = autoProbeGeneration
        let token = UUID()
        autoProbeInFlight.insert(peer.deviceID)
        autoProbeTokens[peer.deviceID] = token
        AppLog.log("[3ds2apple] local play: probing peer relay candidate name=%@ address=%@ port=%ld",
                   peer.name, preferred, Int(peer.port))
        LocalPlayReachabilityProbe.probeWithRetry(addresses: probeAddresses, port: peer.port) { [weak self] reachable in
            Task { @MainActor [weak self] in
                self?.finishPeerReachabilityProbe(peer, signature: signature, reachable: reachable,
                                                  generation: generation, token: token)
            }
        }
    }

    private func finishPeerReachabilityProbe(_ peer: LocalPlayCandidate,
                                             signature: String,
                                             reachable: Bool,
                                             generation: Int,
                                             token: UUID) {
        guard generation == autoProbeGeneration, autoProbeTokens[peer.deviceID] == token else { return }
        autoProbeTokens.removeValue(forKey: peer.deviceID)
        autoProbeInFlight.remove(peer.deviceID)
        autoProbeMeta[peer.deviceID] = (signature: signature, at: Date())
        autoReachability[peer.deviceID] = reachable
        AppLog.log("[3ds2apple] local play: peer relay candidate name=%@ reachable=%@",
                   peer.name, reachable ? "1" : "0")
        refreshNearbyRooms()
        // Only a same-room peer probe can change this auto flow's target; other
        // rooms' probes must not reset A's settle window while it self-hosts.
        if isAutoActive, autoPhase == .electing,
           !autoExcludedTargetIDs.contains(peer.deviceID),
           peer.roomName == autoRoomName,
           LocalPlayElection.passwordGroupMatches(
               localPasswordRequired: !autoPassword.isEmpty,
               localFingerprint: LocalPlayPasswordFingerprint.fingerprint(room: autoRoomName,
                                                                          password: autoPassword),
               candidate: peer) {
            settleTracker.discoveryChanged()
            evaluateElection()
        }
    }

    /// The elected peer could not be joined (probe never proved it dead, or
    /// the join raced its shutdown). Exclude it; host-intent restarts its own
    /// relay and re-elects (normally self -> 1/8); guest re-elects among live
    /// peers or waits/Retries. Only real dead-target failures take this path;
    /// refusedFull/refusedNickname keep their existing error/retry UI.
    private func handleAutoJoinFailure(_ target: LocalPlayCandidate, reason: String) {
        guard !target.isSelf, !autoExcludedTargetIDs.contains(target.deviceID) else { return }
        autoExcludedTargetIDs.insert(target.deviceID)
        autoReachability[target.deviceID] = false
        autoElectionTarget = nil
        joinRequest = nil
        autoJoinFallbackCount += 1
        stopElectionPolling()
        settleTracker.unfreeze()
        autoPhase = .startingRelay
        if status?.state == .failed || status?.state == .roomLost {
            LocalPlayRuntime.leave()
            refresh()
        }
        clientError = nil
        autoMessage = nil
        AppLog.log("[3ds2apple] local play: auto-join failed for unreachable peer (name=%@ reason=%@); excluding it",
                   target.name, reason)
        if autoStartedAsHost,
           autoJoinFallbackCount <= LocalPlayAutoTargetPolicy.maxJoinFallbacks {
            autoHostIntent = true
            AppLog.log("[3ds2apple] local play: falling back to hosting locally after the unreachable peer join")
            if relayStatus?.running != true {
                guard startRelayForAutoFlow() else {
                    resetAutoAfterFailure()
                    return
                }
            } else {
                syncOwnCandidate()
            }
            autoPhase = .electing
            settleTracker.discoveryChanged()
            beginElectionPolling()
            return
        }
        if autoJoinFallbackCount > LocalPlayAutoTargetPolicy.maxJoinFallbacks {
            autoPhase = .electing
            clientError = ClientError(kind: .unreachable, detail: "every elected peer was unreachable")
            stopElectionPolling()
            return
        }
        AppLog.log("[3ds2apple] local play: re-electing after excluding unreachable target name=%@", target.name)
        if relayStatus?.running != true {
            guard startRelayForAutoFlow() else {
                resetAutoAfterFailure()
                return
            }
        } else {
            syncOwnCandidate()
        }
        autoPhase = .electing
        settleTracker.discoveryChanged()
        beginElectionPolling()
    }

    private func evaluateElection() {
        guard isAutoActive, autoPhase == .electing else { return }
        // task-64: a peer probe in flight must finish before self-electing so
        // simultaneous double-Start converges and a stale residual cannot win.
        refreshAutoReachability()
        let pendingFingerprint = LocalPlayPasswordFingerprint.fingerprint(room: autoRoomName,
                                                                          password: autoPassword)
        if permission == .granted, LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: discoveryEngine?.candidates ?? [],
            localDeviceID: discoveryDeviceID,
            roomName: autoRoomName,
            passwordRequired: !autoPassword.isEmpty,
            passwordFingerprint: pendingFingerprint,
            reachability: autoReachability,
            inFlightDeviceIDs: autoProbeInFlight,
            excludedDeviceIDs: autoExcludedTargetIDs
        ) {
            autoElectionTarget = nil
            return
        }
        let mode: LocalPlayElectionMode = autoHostIntent ? .host : .join
        let passwordRequired = !autoPassword.isEmpty
        let fingerprint = LocalPlayPasswordFingerprint.fingerprint(room: autoRoomName,
                                                                   password: autoPassword)
        let target = LocalPlayElection.electTarget(engineCandidatesForElection(),
                                                   mode: mode,
                                                   localDeviceID: discoveryDeviceID,
                                                   roomName: autoRoomName,
                                                   passwordRequired: passwordRequired,
                                                   passwordFingerprint: fingerprint,
                                                   excludingDeviceIDs: autoExcludedTargetIDs)
        autoElectionTarget = target
        let decision = settleTracker.observe(target: target,
                                             now: ProcessInfo.processInfo.systemUptime)
        switch decision {
        case .ready(let chosen, let generation):
            guard settleTracker.isCurrent(generation: generation) else { return }
            performAutoJoin(chosen)
        case .frozen:
            break
        case .noCandidate:
            if !autoHostIntent, let started = autoStartedAt,
               Date().timeIntervalSince(started) > Self.autoElectionTimeout {
                autoMessage = LocalPlayDiscoveryCopy.waitingForHost
            }
        case .waiting:
            break
        }
    }

    private func engineCandidatesForElection() -> [LocalPlayCandidate] {
        // task-64: own candidate (host intent) + live, reachable, non-full peer
        // hosts; stale/idle residual candidates never take part in the election.
        return LocalPlayAutoTargetPolicy.autoEligibleCandidates(
            own: autoCandidate(),
            peers: discoveryEngine?.candidates ?? [],
            reachability: autoReachability,
            excludedDeviceIDs: autoExcludedTargetIDs
        )
    }

    private var discoveryDeviceID: String {
        discoveryEngine?.configuration.deviceID
            ?? LocalPlayDiscoveryConfiguration.standard().deviceID
    }

    private func autoCandidate() -> LocalPlayCandidate? {
        guard isAutoActive, let relay = relayStatus, relay.running, let port = relay.effectivePort else {
            return nil
        }
        let memberCount = max(0, relay.members)
        let capacity = LocalPlayProtocol.normalizedCapacity(relay.maxMembers)
        let active = relay.hasMembers
        return LocalPlayCandidate(
            name: LocalPlayElection.fullServiceName(deviceID: discoveryDeviceID, isActive: active),
            deviceID: discoveryDeviceID,
            nickname: autoNickname,
            roomName: autoRoomName,
            passwordRequired: !autoPassword.isEmpty,
            passwordFingerprint: LocalPlayPasswordFingerprint.fingerprint(room: autoRoomName,
                                                                           password: autoPassword),
            isHostCandidate: autoHostIntent,
            port: port,
            addresses: localIPv4Addresses,
            isSelf: true,
            isActive: active,
            state: autoStateText(),
            memberCount: memberCount,
            capacity: capacity
        )
    }

    private func autoStateText() -> String {
        switch autoPhase {
        case .joining: return "joining"
        case .hosting, .connected: return "connected"
        case .roomLost: return "lost"
        default: return "idle"
        }
    }

    private func syncOwnCandidate() {
        ensureDiscoveryBrowsing()
        guard let engine = discoveryEngine, let candidate = autoCandidate() else { return }
        engine.setPermissionGranted(permission == .granted)
        // The status poll runs every 0.5 s; only push a real candidate change so
        // the Bonjour service is not unpublished/republished on every tick
        // (task-54 T1 churn: 94 unpublish/95 publish in a few seconds).
        if engine.ownCandidate != candidate {
            engine.updateOwnCandidate(candidate)
        }
    }

    private func performAutoJoin(_ target: LocalPlayCandidate) {
        guard autoPhase == .electing else { return }
        let address: String
        if target.isSelf {
            address = "127.0.0.1:" + String(target.port)
        } else {
            guard let ip = LocalPlayInterfaceSelection.targetAddress(
                from: target.addresses,
                localAddresses: localIPv4Addresses
            ) else {
                clientError = ClientError(kind: .badAddress, detail: "the elected relay has no usable IPv4 address")
                return
            }
            address = ip + ":" + String(target.port)
        }
        stopElectionPolling()
        autoPhase = .joining
        autoElectionTarget = target
        // Task-52: a host-intent device that lost the election must stop its
        // own candidate relay (and stop advertising host=1) before joining the
        // peer, otherwise two host rooms can split (T5).
        if LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: target.isSelf,
                                                               hostIntent: autoHostIntent) {
            downgradeOwnRelayForGuestRole()
        }
        joinRequest = JoinRequest(address: address,
                                  password: autoPassword,
                                  nickname: autoNickname)
        hostRequest = nil
        clientError = nil
        AppLog.log("[3ds2apple] local play: auto-joining the elected relay (target self=\(target.isSelf) name=\(target.name) port=\(target.port) hostIntent=\(autoHostIntent) relayRunning=\(relayStatus?.running == true))")
        if let errorText = LocalPlayRuntime.join(address: address,
                                                 password: autoPassword,
                                                 nickname: autoNickname) {
            AppLog.log("[3ds2apple] local play: auto-join could not start: %@", errorText)
            if !target.isSelf, LocalPlayAutoTargetPolicy.isUnreachableErrorText(errorText) {
                handleAutoJoinFailure(target, reason: errorText)
            } else {
                clientError = ClientError(kind: Self.synchronousFailureKind(errorText), detail: errorText)
                autoPhase = .electing
                beginElectionPolling()
            }
        } else {
            refresh()
        }
    }

    /// The host lost the election: stop the own candidate relay, drop the host
    /// intent and clear the published host=1 candidate before the peer join
    /// (task-52). No room session exists yet, so no zk_room_leave is needed;
    /// the discovery browser stays up for the guest join. A later retry as a
    /// standby starts a host=0 relay again.
    private func downgradeOwnRelayForGuestRole() {
        guard autoHostIntent else { return }
        AppLog.log("[3ds2apple] local play: host candidate lost the election; stopping the own relay")
        LocalPlayRuntime.stopRelay()
        autoHostIntent = false
        relayStatus = nil
        discoveryEngine?.clearOwnCandidate()
        refresh()
    }

    private func updateAutoFlow(with newStatus: LocalPlayStatus) {
        if isAutoActive, relayStatus?.running == true {
            syncOwnCandidate()
            if autoPhase == .electing { evaluateElection() }
        }
        guard isAutoActive else { return }
        if autoPhase == .joining, newStatus.isRoomUp {
            let target = autoElectionTarget
            if let target {
                settleTracker.freeze(on: target)
            }
            // A host-intent device that won the election joins its own loopback
            // relay; the room then reports role guest. Decide the relay location
            // from the elected target (plus a host role as a direct signal) so a
            // single-device room says "This device is the relay", not "Connected
            // via another device".
            let localRelay = LocalPlayRelayRole.isLocalRelay(
                roomRoleIsHost: newStatus.role == .host,
                targetIsSelf: target?.isSelf
            )
            autoPhase = localRelay ? .hosting : .connected
            stopElectionPolling()
            autoMessage = nil
            AppLog.log("[3ds2apple] local play: automatic room is up (localRelay=%@ targetSelf=%@ role=%@)",
                       localRelay ? "1" : "0",
                       target?.isSelf == true ? "1" : "0",
                       newStatus.role?.rawValue ?? "none")
        }
        if newStatus.state == .roomLost,
           autoPhase == .hosting || autoPhase == .connected {
            autoPhase = .roomLost
            settleTracker.unfreeze()
            stopElectionPolling()
            autoMessage = LocalPlayDiscoveryCopy.roomLostRejoin
            AppLog.log("[3ds2apple] local play: the automatic room was lost")
        }
        // Task-64: while joining a peer, a dead/unreachable target must not end
        // as "the room was lost". Exclude it and fall back (host-intent: restart
        // own relay -> 1/8; guest: re-elect among live peers / wait + Retry).
        if isAutoActive, autoPhase == .joining,
           let target = autoElectionTarget, !target.isSelf,
           newStatus.state == .failed || newStatus.state == .roomLost,
           LocalPlayAutoTargetPolicy.shouldExcludeOnFailure(newStatus.failureKind) {
            handleAutoJoinFailure(target, reason: newStatus.failureKind?.rawValue ?? "join failed")
            return
        }
        // T9: the room refused our nickname (both devices now default to the
        // System user name, so this is the normal first-join path). Do one
        // one-shot hex-suffix retry against the same elected target: leave the
        // failed session, suffix the nickname, and rejoin once. This covers both
        // a guest joining a same-named host and a host that lost the election
        // and joins a peer host with the same name.
        if isAutoActive, autoPhase == .joining,
           newStatus.failureKind == .refusedNickname,
           let retryNickname = LocalPlayNicknameRetry.retryName(attempted: autoNickname,
                                                                 alreadyRetried: autoDidSuffixNickname),
           let target = autoElectionTarget {
            autoDidSuffixNickname = true
            AppLog.log("[3ds2apple] local play: automatic join refused the nickname; retrying once as %@",
                       retryNickname)
            autoNickname = retryNickname
            LocalPlayRuntime.leave()
            refresh()
            autoPhase = .electing
            performAutoJoin(target)
        }
    }
}

// MARK: - TCP reachability probe (task-64)

/// Small POSIX non-blocking TCP connect probe for auto-start liveness. Runs off
/// the main thread; a connection refused on the LAN returns immediately, a
/// silently dropped host times out after probeTimeout. One retry covers a
/// transient Wi-Fi hiccup; both live idle relays and active rooms accept TCP,
/// while residual Bonjour ghosts have no listener.
enum LocalPlayReachabilityProbe {
    static func probeWithRetry(addresses: [String],
                               port: UInt16,
                               completion: @escaping (Bool) -> Void) {
        let timeout = LocalPlayAutoTargetPolicy.probeTimeout
        let retryDelay = LocalPlayAutoTargetPolicy.probeRetryDelay
        let retry = LocalPlayAutoTargetPolicy.probeAttempts > 1
        probeOnce(addresses: addresses, port: port, timeout: timeout) { first in
            if first || !retry {
                completion(first)
                return
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + retryDelay) {
                probeOnce(addresses: addresses, port: port, timeout: timeout) { second in
                    completion(second)
                }
            }
        }
    }

    private static func probeOnce(addresses: [String],
                                  port: UInt16,
                                  timeout: TimeInterval,
                                  completion: @escaping (Bool) -> Void) {
        let usable = addresses.filter { LocalPlayInterfaceSelection.isUsableAddress($0) }
        guard !usable.isEmpty, port > 0 else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var reachable = false
            for host in usable where tcpConnect(host: host, port: port, timeout: timeout) {
                reachable = true
                break
            }
            DispatchQueue.main.async { completion(reachable) }
        }
    }

    private static func tcpConnect(host: String, port: UInt16, timeout: TimeInterval) -> Bool {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return false }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { _ = close(fd) }
        let flags = fcntl(fd, F_GETFL, 0)
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) >= 0 else { return false }
        let connectResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                connect(fd, socketAddress, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if connectResult == 0 { return true }
        guard errno == EINPROGRESS else { return false }
        var descriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollResult = poll(&descriptor, 1, Int32(max(0.1, timeout) * 1000))
        guard pollResult > 0 else { return false }
        var socketError: Int32 = 0
        var length = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &socketError, &length) == 0 else { return false }
        return socketError == 0
    }
}
