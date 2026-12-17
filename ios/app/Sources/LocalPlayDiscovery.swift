//
//  LocalPlayDiscovery.swift
//  3ds2apple
//
//  Bonjour discovery engine for the S2Arm-style Local Play (0.6.1 task-47,
//  design section 4). Independent implementation, not a port of S2Arm.
//
//  Responsibilities:
//  - TXT record encode/decode for proto/app/dev/nick/room/pw/pwh/host/port/state/mem/cap;
//  - stable per-install deviceId8 (UserDefaults persisted, no UDID/MAC);
//  - password fingerprint pwh = first 8 bytes of SHA-256(room NUL password) as
//    16 lowercase hex (CryptoKit; omitted when the password is empty);
//  - transport abstraction so the state machine is host-testable without
//    NSNetService (U7) plus the real NSNetService transport for iOS;
//  - publish/browse/resolve lifecycle, self-service identification, old-name
//    cleanup, background stop / foreground restart, permission failure hooks.
//
//  The engine never grants the local network permission by itself: ready/ready
//  callbacks are ignored for that decision (T0 task-31 evidence). The caller
//  owns the permission UI and calls setPermissionGranted(true) only after the
//  positive-evidence probe. Foundation only outside the iOS transport (the
//  host tests compile this file on the macOS build VM or a Linux host).
//

import Foundation

#if canImport(CryptoKit)
import CryptoKit
#endif

// MARK: - Discovery configuration

/// The discovery protocol configuration shared by the engine, the TXT codec
/// and the permission probe (0.6.1 task-47, design 4.1-4.3).
struct LocalPlayDiscoveryConfiguration: Equatable {
    let serviceType: String
    let domain: String
    let prefix: String
    let appIdentifier: String
    let protocolVersion: Int
    let deviceID: String

    init(serviceType: String = LocalPlayProtocol.bonjourServiceType,
         domain: String = LocalPlayProtocol.bonjourServiceDomain,
         prefix: String = LocalPlayProtocol.discoveryServicePrefix,
         appIdentifier: String = LocalPlayProtocol.discoveryAppIdentifier,
         protocolVersion: Int = LocalPlayProtocol.discoveryProtocolVersion,
         deviceID: String) {
        self.serviceType = serviceType
        self.domain = domain
        self.prefix = prefix
        self.appIdentifier = appIdentifier
        self.protocolVersion = protocolVersion
        self.deviceID = deviceID
    }

    /// The standard configuration for this install (persisted device id).
    static func standard(deviceID: String = LocalPlayDeviceIdentity.currentDeviceID()) -> LocalPlayDiscoveryConfiguration {
        LocalPlayDiscoveryConfiguration(deviceID: deviceID)
    }
}

// MARK: - TXT record

/// The TXT metadata published with every candidate relay (design 4.3).
/// TXT must never contain the plaintext password: pw is only the required flag
/// and pwh is a short password fingerprint used for grouping.
struct LocalPlayTXTRecord: Equatable {
    var protocolVersion: Int
    var appIdentifier: String
    var deviceID: String
    var nickname: String
    var roomName: String
    var passwordRequired: Bool
    var passwordFingerprint: String?
    var isHostCandidate: Bool
    var port: UInt16
    var state: String
    /// Current room member count (task-44 capacity UI; default 0 when an older
    /// peer omits the field).
    var memberCount: Int
    /// Room member capacity including the host (task-44; default 8).
    var capacity: Int

    static let protocolKey = "proto"
    static let appKey = "app"
    static let deviceKey = "dev"
    static let nicknameKey = "nick"
    static let roomKey = "room"
    static let passwordRequiredKey = "pw"
    static let passwordFingerprintKey = "pwh"
    static let hostKey = "host"
    static let portKey = "port"
    static let stateKey = "state"
    static let memberCountKey = "mem"
    static let capacityKey = "cap"

    /// TXT state values (UI/diagnostics only, never election input).
    static let validStates = ["idle", "joining", "connected", "lost"]

    init(protocolVersion: Int = LocalPlayProtocol.discoveryProtocolVersion,
         appIdentifier: String = LocalPlayProtocol.discoveryAppIdentifier,
         deviceID: String,
         nickname: String,
         roomName: String,
         passwordRequired: Bool,
         passwordFingerprint: String?,
         isHostCandidate: Bool,
         port: UInt16,
         state: String = "idle",
         memberCount: Int = 0,
         capacity: Int = LocalPlayProtocol.maxMembers) {
        self.protocolVersion = protocolVersion
        self.appIdentifier = appIdentifier
        self.deviceID = deviceID
        self.nickname = nickname
        self.roomName = roomName
        self.passwordRequired = passwordRequired
        self.passwordFingerprint = passwordFingerprint
        self.isHostCandidate = isHostCandidate
        self.port = port
        self.state = state
        let normalizedCapacity = LocalPlayProtocol.normalizedCapacity(capacity)
        self.capacity = normalizedCapacity
        self.memberCount = max(0, min(memberCount, normalizedCapacity))
    }

    /// Builds the record for one relay. The fingerprint is derived here so no
    /// caller stores or transmits the plaintext password.
    static func make(deviceID: String,
                     nickname: String,
                     roomName: String,
                     password: String,
                     isHostCandidate: Bool,
                     port: UInt16,
                     state: String = "idle",
                     memberCount: Int = 0,
                     capacity: Int = LocalPlayProtocol.maxMembers) -> LocalPlayTXTRecord {
        make(deviceID: deviceID,
             nickname: nickname,
             roomName: roomName,
             passwordRequired: !password.isEmpty,
             passwordFingerprint: LocalPlayPasswordFingerprint.fingerprint(room: roomName, password: password),
             isHostCandidate: isHostCandidate,
             port: port,
             state: state,
             memberCount: memberCount,
             capacity: capacity)
    }

    /// Builds the record when only the password requirement/fingerprint are
    /// known (the engine never stores the plaintext password of a peer).
    static func make(deviceID: String,
                     nickname: String,
                     roomName: String,
                     passwordRequired: Bool,
                     passwordFingerprint: String?,
                     isHostCandidate: Bool,
                     port: UInt16,
                     state: String = "idle",
                     memberCount: Int = 0,
                     capacity: Int = LocalPlayProtocol.maxMembers) -> LocalPlayTXTRecord {
        LocalPlayTXTRecord(deviceID: deviceID,
                           nickname: nickname,
                           roomName: roomName,
                           passwordRequired: passwordRequired,
                           passwordFingerprint: passwordFingerprint,
                           isHostCandidate: isHostCandidate,
                           port: port,
                           state: state,
                           memberCount: memberCount,
                           capacity: capacity)
    }

    /// Encodes the record as a Bonjour TXT dictionary. pw is always present;
    /// pwh is omitted when there is no password (or on a platform without
    /// CryptoKit, e.g. the Linux host tests).
    func encodedFields() -> [String: String] {
        var fields: [String: String] = [
            Self.protocolKey: String(protocolVersion),
            Self.appKey: appIdentifier,
            Self.deviceKey: deviceID,
            Self.nicknameKey: nickname,
            Self.roomKey: roomName,
            Self.passwordRequiredKey: passwordRequired ? "1" : "0",
            Self.hostKey: isHostCandidate ? "1" : "0",
            Self.portKey: String(port),
            Self.stateKey: state,
            Self.memberCountKey: String(memberCount),
            Self.capacityKey: String(capacity),
        ]
        if let passwordFingerprint, LocalPlayPasswordFingerprint.isValid(passwordFingerprint) {
            fields[Self.passwordFingerprintKey] = passwordFingerprint
        }
        return fields
    }

    /// Decodes a TXT dictionary; nil when a required field is missing or
    /// malformed. The app identifier and protocol version are checked by
    /// isCompatible(with:) so the caller can log a mismatch instead of hiding
    /// it as a decode failure.
    static func decode(_ fields: [String: String]) -> LocalPlayTXTRecord? {
        guard let protoText = fields[protocolKey],
              let protocolVersion = Int(protoText),
              let appIdentifier = fields[appKey],
              let deviceID = fields[deviceKey],
              let roomName = fields[roomKey],
              let passwordText = fields[passwordRequiredKey],
              let hostText = fields[hostKey],
              let portText = fields[portKey],
              let port = UInt16(portText),
              port > 0 else { return nil }
        guard LocalPlayElection.isValidDeviceID(deviceID) else { return nil }
        guard !appIdentifier.isEmpty, appIdentifier.utf8.count <= 64 else { return nil }
        guard !roomName.isEmpty, roomName.utf8.count <= LocalPlayProtocol.maximumRoomNameBytes else { return nil }
        guard let passwordRequired = boolValue(passwordText),
              let isHostCandidate = boolValue(hostText) else { return nil }
        let nickname = fields[nicknameKey] ?? ""
        guard nickname.utf8.count <= LocalPlayProtocol.discoveryNicknameMaximumBytes else { return nil }
        var fingerprint: String?
        if let rawFingerprint = fields[passwordFingerprintKey] {
            guard LocalPlayPasswordFingerprint.isValid(rawFingerprint) else { return nil }
            fingerprint = rawFingerprint
        }
        let state = fields[stateKey] ?? "idle"
        guard validStates.contains(state) else { return nil }
        // Capacity fields are optional for older peers: missing or malformed
        // mem/cap fall back to 0/8; memberCount is clamped to 0...capacity so
        // the UI never shows "9/8".
        let capacity = LocalPlayProtocol.normalizedCapacity(
            fields[capacityKey].flatMap { Int($0) }
        )
        let rawMemberCount = fields[memberCountKey].flatMap { Int($0) } ?? 0
        let memberCount = min(max(0, rawMemberCount), capacity)
        return LocalPlayTXTRecord(protocolVersion: protocolVersion,
                                  appIdentifier: appIdentifier,
                                  deviceID: deviceID,
                                  nickname: nickname,
                                  roomName: roomName,
                                  passwordRequired: passwordRequired,
                                  passwordFingerprint: fingerprint,
                                  isHostCandidate: isHostCandidate,
                                  port: port,
                                  state: state,
                                  memberCount: memberCount,
                                  capacity: capacity)
    }

    private static func boolValue(_ text: String) -> Bool? {
        switch text {
        case "0": return false
        case "1": return true
        default: return nil
        }
    }

    /// Whether the record speaks this build's discovery protocol/app.
    func isCompatible(with configuration: LocalPlayDiscoveryConfiguration) -> Bool {
        protocolVersion == configuration.protocolVersion && appIdentifier == configuration.appIdentifier
    }

    /// Builds the election candidate for the resolved service.
    func candidate(name: String,
                   addresses: [String],
                   isSelf: Bool,
                   isActive: Bool) -> LocalPlayCandidate {
        LocalPlayCandidate(name: name,
                           deviceID: deviceID,
                           nickname: nickname,
                           roomName: roomName,
                           passwordRequired: passwordRequired,
                           passwordFingerprint: passwordFingerprint,
                           isHostCandidate: isHostCandidate,
                           port: port,
                           addresses: addresses,
                           isSelf: isSelf,
                           isActive: isActive,
                           state: state,
                           memberCount: memberCount,
                           capacity: capacity)
    }
}

// MARK: - Password fingerprint

/// Short password verifier used only to group candidates of the same room and
/// password. It is not encryption and never replaces the room password check.
enum LocalPlayPasswordFingerprint {
    /// The fingerprint: first 8 bytes of SHA-256(room + NUL + password) as 16
    /// lowercase hex, nil for an empty password (or a platform without CryptoKit).
    static func fingerprint(room: String, password: String) -> String? {
        guard !password.isEmpty else { return nil }
        #if canImport(CryptoKit)
        let material = Data((room + "\0" + password).utf8)
        let digest = SHA256.hash(data: material)
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        #else
        return nil
        #endif
    }

    /// Whether a TXT pwh value has the expected 16 lowercase hex shape.
    static func isValid(_ value: String) -> Bool {
        guard value.count == LocalPlayProtocol.passwordFingerprintLength else { return false }
        return value.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }
}

// MARK: - Device identity

/// Storage abstraction so the host tests can create a device id without
/// touching UserDefaults (the engine is Foundation-only).
protocol LocalPlayDeviceIDStore: AnyObject {
    func string(forKey key: String) -> String?
    func set(_ value: String?, forKey key: String)
}

/// In-memory store for tests and previews.
final class LocalPlayInMemoryDeviceIDStore: LocalPlayDeviceIDStore {
    private var values: [String: String] = [:]

    init(values: [String: String] = [:]) {
        self.values = values
    }

    func string(forKey key: String) -> String? { values[key] }
    func set(_ value: String?, forKey key: String) {
        if let value {
            values[key] = value
        } else {
            values.removeValue(forKey: key)
        }
    }
}

#if os(iOS) || os(macOS)
/// UserDefaults-backed store for the app: the device id persists across
/// launches, is random and never derived from UDID/MAC (design 4.2, 13.7).
final class LocalPlayUserDefaultsDeviceIDStore: LocalPlayDeviceIDStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = UserDefaults.standard) {
        self.defaults = defaults
    }

    func string(forKey key: String) -> String? { defaults.string(forKey: key) }
    func set(_ value: String?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
#endif

/// The persistent install-level device id used in service names and TXT.
enum LocalPlayDeviceIdentity {
    /// The id of this install, creating and persisting a random one once.
    static func currentDeviceID() -> String {
        #if os(iOS) || os(macOS)
        return loadOrCreate(store: LocalPlayUserDefaultsDeviceIDStore())
        #else
        return loadOrCreate(store: LocalPlayInMemoryDeviceIDStore())
        #endif
    }

    /// Reads the stored id, or generates/persists a valid one when missing or
    /// malformed (a corrupted value is replaced, never advertised as-is).
    static func loadOrCreate(store: LocalPlayDeviceIDStore,
                             key: String = LocalPlayProtocol.deviceIdDefaultsKey) -> String {
        if let stored = store.string(forKey: key), LocalPlayElection.isValidDeviceID(stored) {
            return stored
        }
        let generated = generate()
        store.set(generated, forKey: key)
        return generated
    }

    /// 8 lowercase hex characters from the system random generator.
    static func generate() -> String {
        let hex = Array("0123456789abcdef")
        var generator = SystemRandomNumberGenerator()
        var value = ""
        for _ in 0..<LocalPlayProtocol.deviceIdLength {
            value.append(hex[Int.random(in: 0..<hex.count, using: &generator)])
        }
        return value
    }
}

// MARK: - Failure classification

/// What a publish/browse failure means for the caller. Only a foreground
/// policy/denied failure is a permission denial; a background -72000 is the
/// system suspending Bonjour and must not be reported as denied (design 4.5,
/// task-31). The engine never guesses a positive permission from ready events.
enum LocalPlayDiscoveryFailure: Equatable {
    case permissionDenied
    case backgroundSuspended
    case unknown(code: Int, message: String)

    /// NSNetService error code the system reports while the app is suspended.
    static let backgroundServiceErrorCode = -72000

    static func classify(code: Int, message: String, isInBackground: Bool) -> LocalPlayDiscoveryFailure {
        if isInBackground && code == backgroundServiceErrorCode {
            return .backgroundSuspended
        }
        let lower = message.lowercased()
        if lower.contains("denied")
            || lower.contains("not permitted")
            || lower.contains("policy")
            || lower.contains("no auth") {
            return .permissionDenied
        }
        return .unknown(code: code, message: message)
    }
}

// MARK: - Transport abstraction

/// One service publication: everything the NSNetService adapter needs.
struct LocalPlayDiscoveryServiceSpec: Equatable {
    let name: String
    let type: String
    let domain: String
    let port: UInt16
    let txt: [String: String]
}

/// Events the transport reports back to the engine. Asynchronous, monotonic
/// per operation; the engine tolerates stale events after a stop/republish.
enum LocalPlayDiscoveryEvent: Equatable {
    case published(name: String)
    case publishFailed(name: String, code: Int, message: String)
    case found(name: String)
    case removed(name: String)
    case resolved(name: String, addresses: [String], port: UInt16, txt: [String: String])
    case resolveFailed(name: String, code: Int, message: String)
    /// The browser started searching; NOT permission evidence (task-31).
    case browserReady
    case browserFailed(code: Int, message: String)
}

/// The NSNetService surface the engine uses. The iOS implementation is below;
/// tests inject a mock (U7) and drive events synchronously.
protocol LocalPlayDiscoveryTransport: AnyObject {
    var onEvent: ((LocalPlayDiscoveryEvent) -> Void)? { get set }
    func publish(_ spec: LocalPlayDiscoveryServiceSpec)
    func unpublish(name: String)
    func startBrowsing(type: String, domain: String)
    func stopBrowsing()
    func resolve(name: String)
    /// Updates the TXT record of an already-published service in place (same
    /// name/port/type/domain). Used for member-count/capacity changes so peers
    /// receive an mDNS TXT update instead of a same-name unpublish/publish race
    /// (task-61 W1: Nearby capacity stayed stale at 1/8).
    @discardableResult
    func updateTXTRecord(name: String, txt: [String: String]) -> Bool
}

// MARK: - Discovery engine

/// The discovery state machine used by the (later) UI integration. It owns no
/// relay/session: the caller supplies the own candidate (actual relay port,
/// host flag, room/password fingerprint, LAN addresses) and reacts to candidate
/// changes with LocalPlayElection/LocalPlaySettleTracker.
final class LocalPlayDiscoveryEngine {
    enum State: Equatable {
        case idle
        case waitingForPermission
        case browsing
        case background
        case denied
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lastFailure: LocalPlayDiscoveryFailure?
    private(set) var ownCandidate: LocalPlayCandidate?
    /// Peer candidates, sorted by service name (deterministic for tests/UI).
    private(set) var candidates: [LocalPlayCandidate] = []
    /// True only after the caller proved the permission elsewhere (task-31).
    private(set) var permissionGranted: Bool

    var onCandidatesChanged: (([LocalPlayCandidate]) -> Void)?
    var onStateChanged: ((State) -> Void)?
    /// Optional app log sink (the host tests leave it nil; LocalPlayCoordinator
    /// forwards it to AppLog). Used to diagnose discovery/interface failures
    /// such as the T1 hotspot-host empty-list case (task-54).
    var log: ((String) -> Void)?

    let configuration: LocalPlayDiscoveryConfiguration
    private let transport: LocalPlayDiscoveryTransport
    private var isStarted = false
    private var isInBackground = false
    private var isBrowsing = false
    private var publishedName: String?
    private var publishedSpec: LocalPlayDiscoveryServiceSpec?
    private var candidatesByDevice: [String: LocalPlayCandidate] = [:]
    private var deviceByServiceName: [String: String] = [:]
    /// Names cached before the last forced rebrowse; a resolved/removed event
    /// clears its name, and the coordinator sweeps leftovers after a grace
    /// period so a room that vanished during the browser restart is dropped.
    private var pendingRebrowseNames: Set<String> = []

    init(transport: LocalPlayDiscoveryTransport,
         configuration: LocalPlayDiscoveryConfiguration = LocalPlayDiscoveryConfiguration.standard(),
         permissionGranted: Bool = false) {
        self.transport = transport
        self.configuration = configuration
        self.permissionGranted = permissionGranted
        transport.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    /// The caller confirms the permission (positive evidence only, task-31).
    func setPermissionGranted(_ granted: Bool) {
        permissionGranted = granted
        logEvent("set permission granted=\(granted) started=\(isStarted) state=\(state)")
        guard isStarted else {
            if !granted, state != .idle { setState(.waitingForPermission) }
            return
        }
        if granted {
            lastFailure = nil
            startServicesIfPossible()
        } else {
            stopServices(keepCandidates: false)
            setState(.waitingForPermission)
        }
    }

    /// Starts discovery for this device. Safe to call repeatedly; the caller
    /// sets the own candidate (relay port/room/password/host flag) first.
    func start(ownCandidate: LocalPlayCandidate) {
        self.ownCandidate = ownCandidate
        isStarted = true
        isInBackground = false
        logEvent("start own=\(ownCandidate.name) port=\(ownCandidate.port) host=\(ownCandidate.isHostCandidate) active=\(ownCandidate.isActive) permission=\(permissionGranted)")
        guard permissionGranted else {
            setState(.waitingForPermission)
            return
        }
        startServicesIfPossible()
    }

    private func logEvent(_ message: String) {
        log?(message)
    }

    /// Browses nearby candidates without publishing an own relay yet (the page
    /// opens before Start Local Play starts a relay; task-48). The caller later
    /// calls updateOwnCandidate to publish once a relay is running.
    func startBrowsingOnly() {
        guard !isStarted else { return }
        ownCandidate = nil
        isStarted = true
        isInBackground = false
        logEvent("start browsing-only permission=\(permissionGranted)")
        guard permissionGranted else {
            setState(.waitingForPermission)
            return
        }
        startServicesIfPossible()
    }

    /// Updates the own candidate (relay started/stopped, port changed, room or
    /// nickname changed, active ! flag changed) and republishes when running.
    func updateOwnCandidate(_ candidate: LocalPlayCandidate) {
        let previous = ownCandidate
        ownCandidate = candidate

        if previous == candidate, publishedSpec != nil {
            // Polling calls this every 0.5 s with an unchanged relay/candidate.
            // Re-publishing would churn the mDNS record (and hide the service
            // from browsing peers), so an equivalent candidate is a no-op.
            return
        }
        logEvent("update own=\(candidate.name) port=\(candidate.port) host=\(candidate.isHostCandidate) active=\(candidate.isActive) mem=\(candidate.memberCount) cap=\(candidate.capacity) permission=\(permissionGranted) started=\(isStarted) background=\(isInBackground)")
        guard isStarted, permissionGranted, !isInBackground else {
            logEvent("update own ignored (not started / no permission / background)")
            return
        }
        // forceRepublish=false: publishOwnCandidate compares the full spec
        // (name/port/TXT) and only unpublishes/republishes on a real change.
        startServicesIfPossible(forceRepublish: false)
    }

    /// Drops the published own candidate while keeping the browser running.
    /// Used when a host candidate loses the election and becomes a guest
    /// (task-52): it must not keep advertising host=1. A later
    /// updateOwnCandidate (e.g. retry as standby) publishes again.
    func clearOwnCandidate() {
        ownCandidate = nil
        if let publishedName {
            logEvent("clear own candidate, unpublish \(publishedName)")
            transport.unpublish(name: publishedName)
        }
        publishedName = nil
        publishedSpec = nil
    }

    /// Stops publishing/browsing and clears peer candidates. The relay/session
    /// lifecycle belongs to the caller.
    func stop() {
        stopServices(keepCandidates: false)
        isStarted = false
        ownCandidate = nil
        setState(.idle)
        notifyCandidates()
    }

    /// App went to background: stop Bonjour, keep the relay/session in memory.
    /// The system may terminate the services; that is not a permission denial.
    func enterBackground() {
        guard isStarted else { return }
        isInBackground = true
        pendingRebrowseNames.removeAll()
        stopServices(keepCandidates: true)
        setState(.background)
    }

    /// App came back to the foreground: republish/rebrowse and clear stale
    /// candidates, then let the owner re-run settle/election.
    func enterForeground() {
        guard isStarted else { return }
        isInBackground = false
        guard permissionGranted else {
            setState(.waitingForPermission)
            return
        }
        candidatesByDevice.removeAll()
        deviceByServiceName.removeAll()
        pendingRebrowseNames.removeAll()
        notifyCandidates()
        startServicesIfPossible(forceRepublish: true)
    }

    /// The candidates to feed into LocalPlayElection: our own candidate (host
    /// flow) first, then peers in a stable order.
    func electionCandidates() -> [LocalPlayCandidate] {
        var all: [LocalPlayCandidate] = []
        if let ownCandidate = ownCandidate {
            all.append(ownCandidate)
        }
        all.append(contentsOf: candidates)
        return all
    }

    /// Refreshes peer candidates so a host's republished TXT (mem/cap, active)
    /// reaches the Nearby list (task-61 W1). The lightweight mode re-resolves
    /// the known peer services; `forceRebrowse` also restarts the browser as a
    /// fallback for caches that keep the old TXT. Cached rows are kept until a
    /// fresh resolve updates/removes them, so the list does not flicker.
    func refreshCandidates(forceRebrowse: Bool = false) {
        guard isStarted, permissionGranted, !isInBackground else { return }
        let names = candidates.map { $0.name }
        if forceRebrowse {
            logEvent("refresh candidates count=\(names.count) mode=rebrowse")
            pendingRebrowseNames.formUnion(names)
            if isBrowsing {
                transport.stopBrowsing()
                isBrowsing = false
            }
            startServicesIfPossible()
        } else {
            for name in names { transport.resolve(name: name) }
        }
    }

    // MARK: - Services

    private func startServicesIfPossible(forceRepublish: Bool = false) {
        guard isStarted, permissionGranted, !isInBackground else { return }
        // Browsing-only mode (page open, no relay yet) has no own candidate to
        // publish; the relay flow calls updateOwnCandidate later.
        if let candidate = ownCandidate {
            publishOwnCandidate(candidate, force: forceRepublish)
        }
        if !isBrowsing {
            isBrowsing = true
            transport.startBrowsing(type: configuration.serviceType, domain: configuration.domain)
        }
        // A fresh grant (or a foreground restart) clears a stale denied/failed
        // state: the services are running again.
        setState(.browsing)
    }

    private func publishOwnCandidate(_ candidate: LocalPlayCandidate, force: Bool) {
        let record = LocalPlayTXTRecord.make(deviceID: candidate.deviceID,
                                             nickname: candidate.nickname,
                                             roomName: candidate.roomName,
                                             passwordRequired: candidate.passwordRequired,
                                             passwordFingerprint: candidate.passwordFingerprint,
                                             isHostCandidate: candidate.isHostCandidate,
                                             port: candidate.port,
                                             state: candidate.state,
                                             memberCount: candidate.memberCount,
                                             capacity: candidate.capacity)
        let spec = LocalPlayDiscoveryServiceSpec(name: candidate.name,
                                                 type: configuration.serviceType,
                                                 domain: configuration.domain,
                                                 port: candidate.port,
                                                 txt: record.encodedFields())
        if !force, publishedSpec == spec {
            let publishedNameMatches = publishedName.map { $0 == spec.name } ?? false
            if publishedNameMatches {
                return
            }
        }
        // task-61: same service identity (name/port/type/domain) with only TXT
        // changes (member count/capacity) → update in place. An unpublish +
        // same-name publish can leave peers' resolved TXT cached at the old
        // member count, so Nearby rows stayed at 1/8 while the room was full.
        if !force, let oldSpec = publishedSpec, publishedName == spec.name,
           oldSpec.name == spec.name, oldSpec.port == spec.port,
           oldSpec.type == spec.type, oldSpec.domain == spec.domain,
           oldSpec.txt != spec.txt {
            if transport.updateTXTRecord(name: spec.name, txt: spec.txt) {
                publishedSpec = spec
                logEvent("update TXT name=\(spec.name) mem=\(candidate.memberCount) cap=\(candidate.capacity)")
                return
            }
            logEvent("update TXT failed; falling back to republish name=\(spec.name)")
        }
        if let oldName = publishedName {
            transport.unpublish(name: oldName)
        }
        publishedName = spec.name
        publishedSpec = spec
        logEvent("publish name=\(spec.name) type=\(spec.type) domain=\(spec.domain) port=\(spec.port) txt=\(spec.txt.keys.sorted()) mem=\(candidate.memberCount) cap=\(candidate.capacity)")
        transport.publish(spec)
    }

    private func stopServices(keepCandidates: Bool) {
        if let publishedName {
            transport.unpublish(name: publishedName)
        }
        publishedName = nil
        publishedSpec = nil
        if isBrowsing {
            isBrowsing = false
            transport.stopBrowsing()
        }
        if !keepCandidates {
            candidatesByDevice.removeAll()
            deviceByServiceName.removeAll()
            pendingRebrowseNames.removeAll()
        }
    }

    private func setState(_ newState: State) {
        guard state != newState else { return }
        state = newState
        onStateChanged?(newState)
    }

    private func notifyCandidates() {
        candidates = candidatesByDevice.values.sorted { lhs, rhs in
            LocalPlayElection.utf8Less(lhs.name, rhs.name)
        }
        onCandidatesChanged?(candidates)
    }

    // MARK: - Events

    func handle(_ event: LocalPlayDiscoveryEvent) {
        switch event {
        case .published(let name):
            let matchesPublishedName = publishedName.map { $0 == name } ?? false
            guard matchesPublishedName else { return }
            if state != .denied { setState(.browsing) }
        case .publishFailed(let name, let code, let message):
            logEvent("publish FAILED name=\(name) code=\(code) message=\(message)")
            let matchesPublishedName = publishedName.map { $0 == name } ?? true
            guard matchesPublishedName else { return }
            handleFailure(code: code, message: message)
        case .found(let name):
            logEvent("browser found name=\(name)")
            guard isStarted, permissionGranted, !isInBackground else { return }
            // Browser sees our own published (and possibly stale renamed)
            // services too; self identification happens on TXT (dev) as well.
            if LocalPlayElection.isSelfServiceName(name,
                                                   prefix: configuration.prefix,
                                                   deviceID: configuration.deviceID) {
                return
            }
            transport.resolve(name: name)
        case .removed(let name):
            removeCandidate(serviceName: name)
        case .resolved(let name, let addresses, let port, let txt):
            logEvent("resolved name=\(name) port=\(port) addresses=\(addresses) txtKeys=\(txt.keys.sorted())")
            handleResolved(name: name, addresses: addresses, port: port, txt: txt)
        case .resolveFailed:
            break
        case .browserReady:
            // NEVER permission evidence: ready fires before the user allows
            // local network access on iOS 26 (T0 task-31). Keep whatever the
            // caller proved; only refresh the browsing state.
            if isStarted, permissionGranted, !isInBackground, state != .denied {
                setState(.browsing)
            }
        case .browserFailed(let code, let message):
            logEvent("browser FAILED code=\(code) message=\(message)")
            handleFailure(code: code, message: message)
        }
    }

    private func handleFailure(code: Int, message: String) {
        let failure = LocalPlayDiscoveryFailure.classify(code: code,
                                                         message: message,
                                                         isInBackground: isInBackground)
        lastFailure = failure
        switch failure {
        case .permissionDenied:
            stopServices(keepCandidates: false)
            setState(.denied)
        case .backgroundSuspended:
            setState(.background)
        case .unknown:
            setState(.failed(message))
        }
    }

    private func handleResolved(name: String, addresses: [String], port: UInt16, txt: [String: String]) {
        guard isStarted, permissionGranted, !isInBackground else { return }
        guard port > 0 else { return }
        guard let record = LocalPlayTXTRecord.decode(txt) else { return }
        guard record.isCompatible(with: configuration) else { return }
        guard record.deviceID != configuration.deviceID else {
            // Self service (current or a stale old name): never a peer.
            removeCandidate(deviceID: record.deviceID)
            return
        }
        guard LocalPlayElection.isCandidateName(name,
                                                prefix: configuration.prefix,
                                                deviceID: record.deviceID) else { return }
        let usableAddresses = addresses.filter { LocalPlayInterfaceSelection.isUsableAddress($0) }
        guard !usableAddresses.isEmpty else { return }
        let isActive = LocalPlayElection.isActiveServiceName(name, prefix: configuration.prefix)
        let candidate = record.candidate(name: name,
                                         addresses: usableAddresses,
                                         isSelf: false,
                                         isActive: isActive)
        let previous = candidatesByDevice[record.deviceID]
        if let previous, previous.name != name {
            deviceByServiceName.removeValue(forKey: previous.name)
        }
        candidatesByDevice[record.deviceID] = candidate
        deviceByServiceName[name] = record.deviceID
        pendingRebrowseNames.remove(name)
        if previous == candidate {
            // A periodic re-resolve with unchanged TXT must not look like a
            // discovery change (it would reset the election settle window).
            logEvent("resolved unchanged name=\(name) mem=\(candidate.memberCount) cap=\(candidate.capacity)")
            return
        }
        notifyCandidates()
    }

    private func removeCandidate(serviceName: String) {
        pendingRebrowseNames.remove(serviceName)
        guard let deviceID = deviceByServiceName.removeValue(forKey: serviceName) else { return }
        if candidatesByDevice[deviceID]?.name == serviceName {
            candidatesByDevice.removeValue(forKey: deviceID)
            notifyCandidates()
        }
    }

    private func removeCandidate(deviceID: String) {
        guard let candidate = candidatesByDevice.removeValue(forKey: deviceID) else { return }
        deviceByServiceName.removeValue(forKey: candidate.name)
        pendingRebrowseNames.remove(candidate.name)
        notifyCandidates()
    }

    /// Drops cached rows that were not re-resolved after the last explicit
    /// rebrowse (e.g. the host closed its room while the browser restarted).
    /// Called by the coordinator after a short grace period; rows re-resolved
    /// in the meantime were removed from the pending set and are kept.
    func sweepStaleCandidatesAfterRebrowse() {
        guard !pendingRebrowseNames.isEmpty else { return }
        let stale = pendingRebrowseNames
        pendingRebrowseNames.removeAll()
        var removed = 0
        for candidate in Array(candidatesByDevice.values) where stale.contains(candidate.name) {
            candidatesByDevice.removeValue(forKey: candidate.deviceID)
            deviceByServiceName.removeValue(forKey: candidate.name)
            removed += 1
        }
        if removed > 0 {
            logEvent("swept stale candidates count=\(removed) after rebrowse")
            notifyCandidates()
        }
    }
}
// MARK: - iOS NSNetService transport

#if os(iOS)
import Darwin

/// The real Bonjour transport used by the iOS app. Deliberately NSNetService
/// (NetService), not Network.framework P2P: the LDN-style discovery follows
/// the S2Arm architecture (design 4.4) and the host tests inject a mock.
final class LocalPlayNSNetServiceTransport: NSObject, LocalPlayDiscoveryTransport {
    var onEvent: ((LocalPlayDiscoveryEvent) -> Void)?
    /// Optional app log sink; the coordinator forwards it to AppLog. The
    /// mock transport in the tests does not need it.
    var log: ((String) -> Void)?

    private var services: [String: NetService] = [:]

    init(log: ((String) -> Void)? = nil) {
        self.log = log
        super.init()
    }

    private func logEvent(_ message: String) {
        log?(message)
    }
    private var discovered: [String: NetService] = [:]
    private var browser: NetServiceBrowser?

    func publish(_ spec: LocalPlayDiscoveryServiceSpec) {
        logEvent("transport publish name=\(spec.name) type=\(spec.type) domain=\(spec.domain) port=\(spec.port)")
        let txtData = spec.txt.mapValues { Data($0.utf8) }
        let txtRecord = NetService.data(fromTXTRecord: txtData)
        let service = NetService(domain: spec.domain,
                                 type: normalizedType(spec.type),
                                 name: spec.name,
                                 port: Int32(spec.port))
        service.delegate = self
        _ = service.setTXTRecord(txtRecord)
        services[spec.name] = service
        service.publish()
    }

    @discardableResult
    func updateTXTRecord(name: String, txt: [String: String]) -> Bool {
        guard let service = services[name] else {
            logEvent("transport updateTXT missing name=\(name)")
            return false
        }
        let txtData = txt.mapValues { Data($0.utf8) }
        let record = NetService.data(fromTXTRecord: txtData)
        let ok = service.setTXTRecord(record)
        logEvent("transport updateTXT name=\(name) ok=\(ok) keys=\(txt.keys.sorted())")
        return ok
    }

    func unpublish(name: String) {
        logEvent("transport unpublish name=\(name)")
        services.removeValue(forKey: name)?.stop()
    }

    func startBrowsing(type: String, domain: String) {
        logEvent("transport startBrowsing type=\(type) domain=\(domain)")
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        browser.searchForServices(ofType: normalizedType(type), inDomain: domain)
    }

    func stopBrowsing() {
        for service in discovered.values { service.stopMonitoring() }
        browser?.stop()
        browser = nil
        discovered.removeAll()
    }

    func resolve(name: String) {
        guard let service = discovered[name] else {
            logEvent("transport resolve missing discovered service name=\(name)")
            return
        }
        logEvent("transport resolve name=\(name)")
        service.resolve(withTimeout: LocalPlayProtocol.discoveryResolveTimeout)
    }

    /// NetService type strings normally carry a trailing dot; accept both.
    private func normalizedType(_ type: String) -> String {
        type.hasSuffix(".") ? type : type + "."
    }

    /// NetService TXT data -> string fields; undecodable values are dropped
    /// (the record decoder then rejects a malformed record instead of guessing).
    private func textFields(from data: Data?) -> [String: String] {
        guard let data else { return [:] }
        let dictionary = NetService.dictionary(fromTXTRecord: data)
        var fields: [String: String] = [:]
        for (key, value) in dictionary {
            if let text = String(data: value, encoding: .utf8) {
                fields[key] = text
            }
        }
        return fields
    }
}

extension LocalPlayNSNetServiceTransport: NetServiceDelegate, NetServiceBrowserDelegate {
    func netServiceDidPublish(_ sender: NetService) {
        onEvent?(.published(name: sender.name))
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        logEvent("transport publishFailed name=\(sender.name) \(describe(errorDict))")
        onEvent?(.publishFailed(name: sender.name,
                                code: errorCode(errorDict),
                                message: describe(errorDict)))
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        // Ignore a resolve that finishes after the browser was restarted (the
        // old service object is no longer the current one for this name); its
        // TXT snapshot could overwrite a fresher resolve (task-61 rebrowse).
        guard let current = discovered[sender.name], current === sender else {
            logEvent("transport ignore stale resolve name=\(sender.name)")
            return
        }
        // Monitor TXT updates for this resolved peer; without this a host's
        // in-place mem/cap update never reaches the Nearby row (task-61 W1).
        sender.startMonitoring()
        let addresses = (sender.addresses ?? []).compactMap { ipv4Address(from: $0) }
        logEvent("transport didResolve name=\(sender.name) port=\(sender.port) ipv4=\(addresses)")
        onEvent?(.resolved(name: sender.name,
                          addresses: addresses,
                          port: UInt16(exactly: sender.port) ?? 0,
                          txt: textFields(from: sender.txtRecordData())))
    }

    func netService(_ sender: NetService, didUpdateTXTRecord data: Data) {
        // Our own published service (setTXTRecord): peers pick it up through
        // their monitoring/re-resolve; never emit it as a peer candidate.
        if services[sender.name] != nil {
            logEvent("transport didUpdateTXT own name=\(sender.name) keys=\(textFields(from: data).keys.sorted())")
            return
        }
        guard let current = discovered[sender.name], current === sender else {
            logEvent("transport ignore stale TXT update name=\(sender.name)")
            return
        }
        let addresses = (sender.addresses ?? []).compactMap { ipv4Address(from: $0) }
        logEvent("transport didUpdateTXT name=\(sender.name) port=\(sender.port) ipv4=\(addresses) keys=\(textFields(from: data).keys.sorted())")
        onEvent?(.resolved(name: sender.name,
                          addresses: addresses,
                          port: UInt16(exactly: sender.port) ?? 0,
                          txt: textFields(from: data)))
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        onEvent?(.resolveFailed(name: sender.name,
                                code: errorCode(errorDict),
                                message: describe(errorDict)))
    }

    func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        guard let activeBrowser = self.browser, browser === activeBrowser else { return }
        logEvent("transport browser willSearch")
        onEvent?(.browserReady)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser,
                           didFind service: NetService,
                           moreComing: Bool) {
        guard let activeBrowser = self.browser, browser === activeBrowser else { return }
        discovered[service.name] = service
        service.delegate = self
        onEvent?(.found(name: service.name))
    }

    func netServiceBrowser(_ browser: NetServiceBrowser,
                           didRemove service: NetService,
                           moreComing: Bool) {
        guard let activeBrowser = self.browser, browser === activeBrowser else { return }
        service.stopMonitoring()
        discovered.removeValue(forKey: service.name)
        onEvent?(.removed(name: service.name))
    }

    func netServiceBrowser(_ browser: NetServiceBrowser,
                           didNotSearch errorDict: [String: NSNumber]) {
        guard let activeBrowser = self.browser, browser === activeBrowser else { return }
        logEvent("transport browser didNotSearch \(describe(errorDict))")
        onEvent?(.browserFailed(code: errorCode(errorDict),
                                message: describe(errorDict)))
    }

    func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {}

    private func errorCode(_ errorDict: [String: NSNumber]) -> Int {
        errorDict[NetService.errorCode]?.intValue ?? 0
    }

    private func describe(_ errorDict: [String: NSNumber]) -> String {
        let domain = errorDict[NetService.errorDomain]?.stringValue ?? "NetService"
        return domain + " " + String(errorCode(errorDict))
    }

    /// Converts the sockaddr bytes NetService reports into dotted-quad IPv4.
    /// IPv6 addresses are skipped (the product path is IPv4 only, design 4.4).
    private func ipv4Address(from data: Data) -> String? {
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> String? in
            guard let base = raw.baseAddress else { return nil }
            let sockaddrPointer = base.assumingMemoryBound(to: sockaddr.self)
            guard sockaddrPointer.pointee.sa_family == UInt8(AF_INET) else { return nil }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(sockaddrPointer,
                                     socklen_t(data.count),
                                     &host,
                                     socklen_t(host.count),
                                     nil,
                                     0,
                                     NI_NUMERICHOST)
            guard result == 0 else { return nil }
            return String(cString: host)
        }
    }
}
#endif
