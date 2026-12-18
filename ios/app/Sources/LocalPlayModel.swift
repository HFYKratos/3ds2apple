//
//  LocalPlayModel.swift
//  3ds2apple
//
//  Swift mirror of zk_room_status_json() schema 2 (0.6.1 Local Play) and the
//  pure helpers the product page, the diagnostics extras and the host tests
//  share: state/role/member/error decoding, room name and nickname defaults, and
//  the host-port fallback policy. The product page has no manual IP:port entry;
//  the runtime/relay chooses the port internally.
//
//  Foundation only (no Network/UIKit/Darwin/FFI) so ios/app/Tests/LocalPlayTests
//  compiles it on a host. LocalPlayCoordinator owns the FFI wrapper and the
//  permission probe; this file is the frozen schema contract with the Rust
//  runtime (design section 5.2, ios/ZakuroBridge.h).
//
//  Status JSON schema 2 shape:
//
//    {"schema":2,
//     "state":"off|hosting|joining|connected|failed|roomLost",
//     "role":"host|guest",
//     "room":{"name":"3ds2apple","port":24873,"protocol":1,"passwordRequired":false},
//     "address":"192.168.1.11:24873",
//     "members":[{"nickname":"player","game":"","mac":"02:5A:4B:00:00:01"}],
//     "error":{"kind":"none|permissionDenied|unreachable|timeout|refusedVersion|refusedPassword|refusedFull|refusedNickname|badAddress|portInUse|roomLost","message":""},
//     "elapsedMs":0,
//     "echo":{"sent":0,"received":0,"verified":0,"bytes":0}}
//
//  The page never shows the raw Rust error text: error.kind is mapped to
//  localized copy in LocalPlayErrorMessage.swift. The MAC and the protocol
//  version are diagnostics-only (product page shows nicknames/room name only).
//

import Foundation

// MARK: - Protocol constants

/// Frozen Local Play constants shared with the Rust room module and the UI.
enum LocalPlayProtocol {
    /// Room protocol version this build speaks (upstream zakuro room::VERSION).
    static let version = 1
    /// Legacy schema/design default TCP port of the room server. The product
    /// host flow uses LocalPlayPortFallback.defaultPort (9527) with its busy
    /// fallback; this constant remains part of the frozen schema contract.
    static let defaultPort: UInt16 = 24873
    /// Default room name when the field is left empty.
    static let defaultRoomName = "3ds2apple"
    /// Maximum room name length in UTF-8 bytes (kept short for Bonjour labels).
    static let maximumRoomNameBytes = 32
    /// Nickname when the console user name (Settings -> System) is empty.
    static let fallbackNickname = "player"
    /// Room member capacity including the host (Rust ROOM_MAX_MEMBERS = 8,
    /// task-45). Used when status JSON maxMembers or TXT cap is absent/invalid;
    /// the UI displays "Joined X/8" and disables joining full rooms.
    static let maxMembers = 8
    /// Upper bound for a capacity read from TXT/status (guards absurd values).
    static let maximumSupportedMembers = 64
    /// Normalizes a decoded capacity: positive 1...maximumSupportedMembers,
    /// else the default 8 (older runtimes/TXT records omit the field).
    static func normalizedCapacity(_ raw: Int?) -> Int {
        guard let raw, raw > 0, raw <= maximumSupportedMembers else { return maxMembers }
        return raw
    }
    /// Room join deadline implemented by the runtime (room.rs JOIN_TIMEOUT).
    static let joinTimeout: TimeInterval = 5
    /// Status polling interval for the page while it is visible.
    static let pollInterval: TimeInterval = 0.5
    /// How long the permission probe waits for the browser to become ready.
    static let permissionProbeTimeout: TimeInterval = 3
    /// Bonjour service type for the S2Arm-style discovery list (0.6.1 task-47):
    /// candidate relays advertise this type and the permission probe uses it.
    /// NSBonjourServices in ios/app/project.yml must declare exactly this type.
    static let bonjourServiceType = "_3ds2apple-ldn._tcp"
    /// The previous probe-only type; kept for the migration tests only. The
    /// product must not advertise or browse it anymore (design 4.1).
    static let legacyBonjourServiceType = "_3ds2apple._tcp"
    /// Bonjour domain for the service type above.
    static let bonjourServiceDomain = "local."
    /// Discovery service-name prefix; the full name is
    /// prefix + optional "!" (relay has members) + deviceId8 (design 4.2).
    static let discoveryServicePrefix = "3ds2apple-ldn-"
    /// Discovery TXT protocol version; different versions never mix (design 4.3).
    static let discoveryProtocolVersion = 1
    /// Bundle identifier used to ignore other apps advertising the same type.
    static let discoveryAppIdentifier = "com.kratos.3ds2apple"
    /// Persistent per-install random device id: lowercase hex characters.
    static let deviceIdLength = 8
    /// UserDefaults key for the persistent device id.
    static let deviceIdDefaultsKey = "localPlay.discovery.deviceId"
    /// Password fingerprint length: 8 SHA-256 bytes rendered as 16 hex chars.
    static let passwordFingerprintLength = 16
    /// Settle window before an election result may be used (design 5.3).
    static let discoverySettleInterval: TimeInterval = 1.0
    /// Consecutive identical election results required before joining.
    static let discoveryRequiredStableResults = 2
    /// Timeout for resolving one Bonjour service (design 4.4).
    static let discoveryResolveTimeout: TimeInterval = 5
    /// Maximum UTF-8 bytes of the advertised nickname (TXT value limit budget).
    static let discoveryNicknameMaximumBytes = 64
}

// MARK: - Status document (schema 2)

/// The room states the runtime reports. An unknown future value decodes as
/// .off so a newer document cannot make the page refuse to render.
enum LocalPlayState: String, Codable, Hashable {
    case off
    case hosting
    case joining
    case connected
    case failed
    case roomLost
}

/// Which side of the room this device is. The runtime reports "none" while no
/// room exists (the other two values are the hosted/joined sides).
enum LocalPlayRole: String, Codable, Hashable {
    case none
    case host
    case guest
}

/// Structured error kinds (schema 2). The Swift UI maps these to localized
/// copy; rust's free-text message stays in the log/diagnostics only.
enum LocalPlayErrorKind: String, Codable, Hashable, CaseIterable {
    case none
    case permissionDenied
    case unreachable
    case timeout
    case refusedVersion
    case refusedPassword
    case refusedFull
    case refusedNickname
    case badAddress
    case portInUse
    case roomLost
    /// The runtime could not classify the failure (or a newer build added a
    /// kind this shell does not know yet): show the generic retry copy.
    case internalError = "internal"

    /// Whether the kind is a real failure (not the schema's "none" placeholder).
    var isFailure: Bool { self != .none }
}

/// One member of a Local Play room, as the room server reports it. The virtual
/// MAC is diagnostics-only; the product page shows the nickname.
struct LocalPlayMember: Decodable, Hashable, Identifiable {
    let nickname: String
    let game: String?
    let mac: String?

    var id: String { mac ?? nickname }
}

/// The room a session hosts or joined.
struct LocalPlayRoom: Decodable, Hashable {
    let name: String
    let port: Int
    let protocolVersion: Int?
    let passwordRequired: Bool?
    /// Member capacity including the host (task-45 status JSON); defaults to 8
    /// when an older runtime document omits it.
    let maxMembers: Int

    enum CodingKeys: String, CodingKey {
        case name
        case port
        case protocolVersion = "protocol"
        case passwordRequired
        case maxMembers
    }

    init(name: String,
         port: Int,
         protocolVersion: Int? = nil,
         passwordRequired: Bool? = false,
         maxMembers: Int = LocalPlayProtocol.maxMembers) {
        self.name = name
        self.port = port
        self.protocolVersion = protocolVersion
        self.passwordRequired = passwordRequired
        self.maxMembers = LocalPlayProtocol.normalizedCapacity(maxMembers)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = ((try? container.decodeIfPresent(String.self, forKey: .name)) ?? nil) ?? ""
        port = ((try? container.decodeIfPresent(Int.self, forKey: .port)) ?? nil) ?? 0
        protocolVersion = (try? container.decodeIfPresent(Int.self, forKey: .protocolVersion)) ?? nil
        passwordRequired = (try? container.decodeIfPresent(Bool.self, forKey: .passwordRequired)) ?? nil
        maxMembers = LocalPlayProtocol.normalizedCapacity(
            (try? container.decodeIfPresent(Int.self, forKey: .maxMembers)) ?? nil
        )
    }

    /// Whether the room needs a password to join (schema default: false).
    var requiresPassword: Bool { passwordRequired ?? false }

    /// The room port as a usable UInt16, nil when the runtime reported 0.
    var effectivePort: UInt16? {
        guard port > 0, port <= Int(UInt16.max) else { return nil }
        return UInt16(port)
    }
}

/// The candidate relay block of the status document (schema 2 additive data,
/// task-46). Always present in current runtime documents; optional here so an
/// older document still decodes. hostFlag is runtime-derived (loopback session)
/// and is NOT the discovery layer's host=1/standby=0 election intent.
struct LocalPlayRelay: Decodable, Hashable {
    let running: Bool
    let port: Int
    let name: String
    let passwordRequired: Bool
    let hasMembers: Bool
    let members: Int
    /// Member capacity including the host (task-45 status JSON); defaults to 8.
    let maxMembers: Int
    let owned: Bool
    let hostFlag: Bool

    enum CodingKeys: String, CodingKey {
        case running
        case port
        case name
        case passwordRequired
        case hasMembers
        case members
        case maxMembers
        case owned
        case hostFlag
    }

    init(running: Bool = false,
         port: Int = 0,
         name: String = "",
         passwordRequired: Bool = false,
         hasMembers: Bool = false,
         members: Int = 0,
         maxMembers: Int = LocalPlayProtocol.maxMembers,
         owned: Bool = false,
         hostFlag: Bool = false) {
        self.running = running
        self.port = port
        self.name = name
        self.passwordRequired = passwordRequired
        self.hasMembers = hasMembers
        self.members = members
        self.maxMembers = LocalPlayProtocol.normalizedCapacity(maxMembers)
        self.owned = owned
        self.hostFlag = hostFlag
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        running = (try? container.decodeIfPresent(Bool.self, forKey: .running)) ?? nil ?? false
        port = (try? container.decodeIfPresent(Int.self, forKey: .port)) ?? nil ?? 0
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? nil ?? ""
        passwordRequired = (try? container.decodeIfPresent(Bool.self, forKey: .passwordRequired)) ?? nil ?? false
        hasMembers = (try? container.decodeIfPresent(Bool.self, forKey: .hasMembers)) ?? nil ?? false
        members = (try? container.decodeIfPresent(Int.self, forKey: .members)) ?? nil ?? 0
        maxMembers = LocalPlayProtocol.normalizedCapacity(
            (try? container.decodeIfPresent(Int.self, forKey: .maxMembers)) ?? nil
        )
        owned = (try? container.decodeIfPresent(Bool.self, forKey: .owned)) ?? nil ?? false
        hostFlag = (try? container.decodeIfPresent(Bool.self, forKey: .hostFlag)) ?? nil ?? false
    }

    /// The listening port as a usable UInt16, nil when the relay is not up.
    var effectivePort: UInt16? {
        guard running, port > 0, port <= Int(UInt16.max) else { return nil }
        return UInt16(port)
    }
}

/// The structured error block. An unknown future kind decodes as nil so the UI
/// falls back to the generic error copy instead of mislabelling it.
struct LocalPlayError: Decodable, Hashable {
    let kind: LocalPlayErrorKind?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case message
    }

    init(kind: LocalPlayErrorKind?, message: String? = nil) {
        self.kind = kind
        self.message = message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let rawKind = try? container.decodeIfPresent(String.self, forKey: .kind) {
            // Unknown future kinds fall back to the generic "internal" copy
            // instead of silently showing nothing (Lead decision, M1a merge).
            kind = LocalPlayErrorKind(rawValue: rawKind) ?? .internalError
        } else {
            kind = nil
        }
        message = try? container.decodeIfPresent(String.self, forKey: .message)
    }

    /// The kind as a failure, nil for the "none" placeholder.
    var failureKind: LocalPlayErrorKind? {
        guard let kind, kind.isFailure else { return nil }
        return kind
    }
}

/// The diagnostics echo counters the runtime keeps (diag builds only).
struct LocalPlayEcho: Decodable, Hashable {
    let sent: UInt32?
    let received: UInt32?
    let verified: UInt32?
    let bytes: UInt64?

    init(sent: UInt32? = 0, received: UInt32? = 0, verified: UInt32? = 0, bytes: UInt64? = 0) {
        self.sent = sent
        self.received = received
        self.verified = verified
        self.bytes = bytes
    }
}

/// One Local Play room session, as zk_room_status_json() reports it (schema 2).
/// Decoding is deliberately lenient: an unreadable document is nil (the page
/// shows "no status"), and missing optional fields fall back to neutral values.
struct LocalPlayStatus: Decodable, Hashable {
    let schema: Int
    let state: LocalPlayState
    let role: LocalPlayRole?
    let room: LocalPlayRoom?
    let address: String
    let members: [LocalPlayMember]
    let error: LocalPlayError?
    /// Candidate relay status (task-46 additive block; nil on older documents).
    let relay: LocalPlayRelay?
    let elapsedMs: Int
    let echo: LocalPlayEcho?

    enum CodingKeys: String, CodingKey {
        case schema
        case state
        case role
        case room
        case address
        case members
        case error
        case relay
        case elapsedMs
        case echo
    }

    init(schema: Int = 2,
         state: LocalPlayState = .off,
         role: LocalPlayRole? = nil,
         room: LocalPlayRoom? = nil,
         address: String = "",
         members: [LocalPlayMember] = [],
         error: LocalPlayError? = nil,
         relay: LocalPlayRelay? = nil,
         elapsedMs: Int = 0,
         echo: LocalPlayEcho? = nil) {
        self.schema = schema
        self.state = state
        self.role = role
        self.room = room
        self.address = address
        self.members = members
        self.error = error
        self.relay = relay
        self.elapsedMs = elapsedMs
        self.echo = echo
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = ((try? container.decodeIfPresent(Int.self, forKey: .schema)) ?? nil) ?? 2
        let rawState = (try? container.decodeIfPresent(String.self, forKey: .state)) ?? nil
        state = rawState.flatMap { LocalPlayState(rawValue: $0) } ?? .off
        if let rawRole = (try? container.decodeIfPresent(String.self, forKey: .role)) ?? nil {
            role = LocalPlayRole(rawValue: rawRole) ?? .none
        } else {
            role = nil
        }
        if let rawRoom = (try? container.decodeIfPresent(LocalPlayRoom.self, forKey: .room)) ?? nil {
            room = rawRoom
        } else {
            room = nil
        }
        address = ((try? container.decodeIfPresent(String.self, forKey: .address)) ?? nil) ?? ""
        if let decodedMembers = (try? container.decodeIfPresent([LocalPlayMember].self, forKey: .members)) ?? nil {
            members = decodedMembers
        } else {
            members = []
        }
        if let rawError = (try? container.decodeIfPresent(LocalPlayError.self, forKey: .error)) ?? nil {
            error = rawError
        } else {
            error = nil
        }
        relay = (try? container.decodeIfPresent(LocalPlayRelay.self, forKey: .relay)) ?? nil
        elapsedMs = ((try? container.decodeIfPresent(Int.self, forKey: .elapsedMs)) ?? nil) ?? 0
        if let rawEcho = (try? container.decodeIfPresent(LocalPlayEcho.self, forKey: .echo)) ?? nil {
            echo = rawEcho
        } else {
            echo = nil
        }
    }

    // MARK: - Queries

    /// The page's neutral starting document (before the first status call).
    static let off = LocalPlayStatus()

    /// Whether the room is hosting or connected (member list and the echo
    /// test make sense only after a room exists; "joining" does not count yet).
    var isRoomUp: Bool { state == .hosting || state == .connected }

    /// Whether a room session is in progress (joining, hosting or connected):
    /// the page offers the leave button and disables Start for all three.
    var isSessionActive: Bool { state == .joining || isRoomUp }

    /// True while a failed/room-lost card should be shown.
    var isFailed: Bool { state == .failed || state == .roomLost }

    /// The structured failure kind, nil when nothing failed.
    var failureKind: LocalPlayErrorKind? {
        guard isFailed else { return nil }
        return error?.failureKind
    }

    /// Nicknames only: the product page never shows the virtual MAC/game.
    var memberNicknames: [String] { members.map { $0.nickname } }

    /// Member capacity including the host: room.maxMembers, else relay
    /// maxMembers, else the default 8 when an older runtime omits the field.
    var memberCapacity: Int {
        LocalPlayProtocol.normalizedCapacity(room?.maxMembers ?? relay?.maxMembers)
    }

    /// The room's real port when known (internal/diagnostic use only; the
    /// product page does not display or copy room ports).
    var roomPort: UInt16? { room?.effectivePort }

    /// Decodes one status document; nil for malformed/unreadable JSON.
    static func decode(json: String) -> LocalPlayStatus? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(LocalPlayStatus.self, from: data)
    }

    /// Decodes the C string the FFI returned; nil for a null or malformed one.
    /// zk_room_status_json() points into a thread-local buffer that is only
    /// valid until the next status call on the same thread, so it is copied
    /// with String(cString:) before anything else runs (Lead decision, M1a).
    static func decode(pointer: UnsafePointer<CChar>?) -> LocalPlayStatus? {
        guard let pointer else { return nil }
        let json = String(cString: pointer)
        guard !json.isEmpty else { return nil }
        return decode(json: json)
    }
}


// MARK: - Nearby rooms (discovery list, task-48)

/// One row of the Nearby rooms list: the host candidates that advertise the
/// same room name and password group (design 4.4/9.1). Standby candidates are
/// never shown as join targets.
struct LocalPlayNearbyRoom: Equatable, Identifiable {
    let roomName: String
    let passwordRequired: Bool
    let passwordFingerprint: String?
    /// Host candidates in this group, byte-wise name order (at least one).
    let hosts: [LocalPlayCandidate]
    /// Current member count from the active host's TXT mem field (default 0
    /// when an older peer omits it).
    let memberCount: Int
    /// Member capacity from the active host's TXT cap field (default 8).
    let capacity: Int

    /// Stable row identity: room name + password group.
    var id: String { roomName + "|" + (passwordFingerprint ?? "-") }

    /// Host nickname shown in the row (the first host by name order).
    var hostNickname: String { hosts.first?.nickname ?? "" }

    /// Whether one of the hosts already has members (the ! badge).
    var isActive: Bool { hosts.contains { $0.isActive } }

    /// Whether the room has reached its member capacity (join is disabled and
    /// the row is marked Full; the runtime still rejects a racing 9th member
    /// with refusedFull).
    var isFull: Bool { capacity > 0 && memberCount >= capacity }
}

enum LocalPlayNearbyRooms {
    /// Groups peer host candidates by room + password fingerprint. The own
    /// candidate and standby candidates (host=0) never appear. Rows with an
    /// active (!) host sort first, then by room name and password group.
    static func groups(from candidates: [LocalPlayCandidate]) -> [LocalPlayNearbyRoom] {
        var byKey: [String: LocalPlayNearbyRoom] = [:]
        for candidate in candidates {
            guard candidate.isHostCandidate, !candidate.isSelf, candidate.port > 0 else { continue }
            let key = candidate.roomName + "|" + (candidate.passwordFingerprint ?? "-")
            if let existing = byKey[key] {
                byKey[key] = Self.group(roomName: existing.roomName,
                                        passwordRequired: existing.passwordRequired,
                                        passwordFingerprint: existing.passwordFingerprint,
                                        hosts: existing.hosts + [candidate])
            } else {
                byKey[key] = Self.group(roomName: candidate.roomName,
                                        passwordRequired: candidate.passwordRequired,
                                        passwordFingerprint: candidate.passwordFingerprint,
                                        hosts: [candidate])
            }
        }
        return byKey.values.sorted { lhs, rhs in
            if lhs.isActive != rhs.isActive { return lhs.isActive }
            if lhs.roomName != rhs.roomName {
                return LocalPlayElection.utf8Less(lhs.roomName, rhs.roomName)
            }
            return LocalPlayElection.utf8Less(lhs.passwordFingerprint ?? "",
                                              rhs.passwordFingerprint ?? "")
        }
    }

    /// Rebuilds one row from its hosts (byte-wise name order). Member count and
    /// capacity come from the active host when there is one, else the first
    /// host; values are clamped to a sane 0...capacity range.
    static func group(roomName: String,
                      passwordRequired: Bool,
                      passwordFingerprint: String?,
                      hosts: [LocalPlayCandidate]) -> LocalPlayNearbyRoom {
        let sorted = hosts.sorted { LocalPlayElection.utf8Less($0.name, $1.name) }
        let representative = sorted.first(where: { $0.isActive }) ?? sorted.first
        let capacity = LocalPlayProtocol.normalizedCapacity(representative?.capacity)
        let memberCount = min(max(0, representative?.memberCount ?? 0), capacity)
        return LocalPlayNearbyRoom(roomName: roomName,
                                   passwordRequired: passwordRequired,
                                   passwordFingerprint: passwordFingerprint,
                                   hosts: sorted,
                                   memberCount: memberCount,
                                   capacity: capacity)
    }
}

/// Nearby-list freshness policy (task-61 W1). The page keeps its long-lived
/// browser and re-resolves peer TXT records periodically so member
/// count/capacity (mem/cap) and the Full state follow a host's in-place TXT
/// updates. An explicit Refresh restarts browsing and after a grace period
/// drops cached rows that were not re-resolved (e.g. the host closed the room).
enum LocalPlayNearbyRefreshPolicy {
    /// Lightweight re-resolve cadence while the page is visible (seconds).
    static let resolveInterval: TimeInterval = 2.0
    /// Grace period after an explicit rebrowse before un-resolved rows are
    /// swept. Slightly longer than the transport resolve timeout so a slow
    /// resolve cannot be swept early; the continuous browser handles normal
    /// removes, this only covers rooms that vanished during the restart.
    static let rebrowseSweepDelay: TimeInterval = 5.5
}

/// Host-vs-host lifecycle rule (task-52): when a host-intent device loses the
/// relay election to a peer, it must stop/degrade its own candidate relay before
/// joining the peer. Otherwise it keeps advertising host=1 and two host rooms
/// can split (design R2/T5). Guest-intent devices and the winning host keep
/// their relay.
enum LocalPlayHostElectionPolicy {
    static func shouldDowngradeOwnRelay(targetIsSelf: Bool, hostIntent: Bool) -> Bool {
        hostIntent && !targetIsSelf
    }
}

/// Auto-start liveness policy (task-64 W1-fix2). A Bonjour host candidate can
/// be a live host still electing/starting (idle, mem=0), a full room, or a
/// stale/idle residual record left by a killed host (e.g. W1b's
/// `3ds2apple-ldn-6077f779`). TXT state alone cannot tell the first from the
/// third, so auto-join peers are gated by a TCP reachability probe to their
/// advertised relay address:port:
/// - self candidate is always eligible;
/// - a peer host candidate is eligible only when reachable and not full;
/// - pending probes make the election wait instead of self-electing early, and
///   an unreachable peer is excluded (never elected/joined);
/// - a join failure against the elected peer excludes it, then host-intent
///   falls back to its own relay (1/8) or guest re-elects among live peers.
/// Live idle peers stay eligible so simultaneous double-Start still converges
/// through the deterministic election.
enum LocalPlayAutoTargetPolicy {
    /// Per-attempt TCP connect timeout; one retry covers a Wi-Fi hiccup.
    static let probeTimeout: TimeInterval = 0.7
    static let probeRetryDelay: TimeInterval = 0.2
    static let probeAttempts = 2
    /// Re-probe a live peer after this interval (e.g. it started hosting later).
    static let probeCacheLifetime: TimeInterval = 8.0
    /// Bound join-failure fallbacks so a broken path cannot loop forever.
    static let maxJoinFallbacks = 3
    /// Failure kinds proving the elected peer cannot be joined: exclude it and
    /// fall back/re-elect. refusedFull/refusedPassword/refusedNickname are real
    /// room answers and keep their existing UI (error card / nickname retry).
    static let deadTargetFailureKinds: Set<LocalPlayErrorKind> = [
        .unreachable, .timeout, .roomLost, .badAddress,
    ]

    static func isFull(_ candidate: LocalPlayCandidate) -> Bool {
        candidate.capacity > 0 && candidate.memberCount >= candidate.capacity
    }

    /// Whether a peer candidate may be auto-joined: a non-self host candidate,
    /// live-probed reachable, and not full. Unknown (nil) is not eligible yet.
    static func isJoinablePeer(_ candidate: LocalPlayCandidate,
                               reachability: Bool?) -> Bool {
        guard !candidate.isSelf, candidate.isHostCandidate, !isFull(candidate) else { return false }
        return reachability == true
    }

    /// Candidates for the automatic election: own candidate (always, host
    /// intent) plus live, reachable, non-full, non-excluded peer hosts.
    static func autoEligibleCandidates(own: LocalPlayCandidate?,
                                       peers: [LocalPlayCandidate],
                                       reachability: [String: Bool],
                                       excludedDeviceIDs: Set<String>) -> [LocalPlayCandidate] {
        var result: [LocalPlayCandidate] = []
        if let own { result.append(own) }
        for peer in peers {
            guard !excludedDeviceIDs.contains(peer.deviceID) else { continue }
            guard isJoinablePeer(peer, reachability: reachability[peer.deviceID]) else { continue }
            result.append(peer)
        }
        return result
    }

    /// Whether an in-room peer host candidate has no probe result yet or a
    /// probe is currently running. The election waits for it instead of
    /// self-electing before a simultaneous live host has been checked, and an
    /// explicit Start's forced re-probe can invalidate a cached true before a
    /// dead ghost is selected. A full peer never blocks the election.
    static func hasPendingPeerProbe(peers: [LocalPlayCandidate],
                                    localDeviceID: String,
                                    roomName: String,
                                    passwordRequired: Bool,
                                    passwordFingerprint: String?,
                                    reachability: [String: Bool],
                                    inFlightDeviceIDs: Set<String>,
                                    excludedDeviceIDs: Set<String>) -> Bool {
        peers.contains { candidate in
            guard candidate.isHostCandidate, !candidate.isSelf,
                  candidate.deviceID != localDeviceID,
                  candidate.roomName == roomName,
                  !excludedDeviceIDs.contains(candidate.deviceID),
                  !isFull(candidate),
                  LocalPlayElection.passwordGroupMatches(localPasswordRequired: passwordRequired,
                                                         localFingerprint: passwordFingerprint,
                                                         candidate: candidate) else { return false }
            return reachability[candidate.deviceID] == nil
                || inFlightDeviceIDs.contains(candidate.deviceID)
        }
    }

    static func shouldExcludeOnFailure(_ kind: LocalPlayErrorKind?) -> Bool {
        guard let kind else { return false }
        return deadTargetFailureKinds.contains(kind)
    }

    static func shouldFallbackToSelfHost(isHostIntent: Bool,
                                         failureKind: LocalPlayErrorKind?) -> Bool {
        isHostIntent && shouldExcludeOnFailure(failureKind)
    }

    /// Synchronous join errors are plain text from the runtime; classify the
    /// same dead-target cases so a failed auto join can fall back as well.
    static func isUnreachableErrorText(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = ["connection refused", "could not reach", "roomlost",
                       "timed out", "timeout", "network is unreachable", "no route to host"]
        return markers.contains { lower.contains($0) }
    }

    /// Nearby rows shown to the user: only rooms with an active host (room has
    /// members / is open) that has not been probe-proven unreachable. Idle
    /// ghost rows (0/8) are hidden; active full rows stay visible (Full +
    /// disabled) so capacity/refusedFull behavior is unchanged.
    static func visibleNearbyRooms(_ rooms: [LocalPlayNearbyRoom],
                                   reachability: [String: Bool]) -> [LocalPlayNearbyRoom] {
        rooms.filter { room in
            room.isActive && room.hosts.contains { host in
                host.isActive && reachability[host.deviceID] != false
            }
        }
    }

    static func probeSignature(addresses: [String], port: UInt16) -> String {
        addresses.sorted().joined(separator: ",") + "|" + String(port)
    }
}

/// Which device runs the elected relay once the automatic room is up.
///
/// A host-intent device that wins the election joins its own loopback relay;
/// the room status then reports role `guest` (the room client is a guest of the
/// local relay), so `roomRoleIsHost` alone is not enough. The elected target's
/// `isSelf` flag is the reliable signal: self -> this device runs the relay
/// (`.hosting` / "This device is the relay"); peer -> connected via another
/// device (`.connected` / "Connected via another device").
enum LocalPlayRelayRole {
    static func isLocalRelay(roomRoleIsHost: Bool, targetIsSelf: Bool?) -> Bool {
        if roomRoleIsHost { return true }
        return targetIsSelf == true
    }
}

/// Foreground/session recovery rule (task-114): when the app comes back from
/// the background, a previous Local Play room, relay or auto flow must not be
/// restored as if the user had just joined. The coordinator closes it instead
/// (zk_room_leave -> zk_relay_stop -> discovery stop) and shows a notice, so the
/// page starts in an operable state with Start Local Play enabled.
enum LocalPlaySessionPolicy {
    static func shouldClosePreviousRoom(isAutoActive: Bool,
                                        relayRunning: Bool,
                                        sessionActive: Bool,
                                        state: LocalPlayState?) -> Bool {
        if isAutoActive || relayRunning || sessionActive { return true }
        guard let state else { return false }
        switch state {
        case .roomLost, .failed, .joining, .hosting, .connected:
            return true
        case .off:
            return false
        }
    }
}

/// Create-room section visibility (0.6.2-beta2, task-101). Once any live room
/// state exists - the automatic flow is active (starting relay/electing/joining/
/// hosting/connected), the candidate relay is running, or a manual/diagnostic
/// session is active - the whole Create a room section is hidden. The Current
/// room card keeps Close/Leave; leaving clears all three flags in the
/// coordinator, so the create section returns. Nearby rooms and the permission
/// section stay visible.
enum LocalPlayPageVisibility {
    static func showsCreateRoom(isAutoActive: Bool,
                                relayRunning: Bool,
                                sessionActive: Bool) -> Bool {
        !(isAutoActive || relayRunning || sessionActive)
    }
}

/// Convenience relay queries used by the page and the auto flow.
extension LocalPlayStatus {
    /// The candidate relay listening port, nil when the relay is not up.
    var relayPort: UInt16? { relay?.effectivePort }
    /// Whether the candidate relay is running in this process.
    var relayRunning: Bool { relay?.running ?? false }
    /// Whether the candidate relay already has members (drives the ! name).
    var relayHasMembers: Bool { relay?.hasMembers ?? false }
}

// MARK: - Room name and nickname rules

/// Room name rules: default 3ds2apple, at most 32 UTF-8 bytes, control
/// characters removed.
enum LocalPlayRoomName {
    static func normalized(_ raw: String) -> String {
        let cleaned = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? LocalPlayProtocol.defaultRoomName : cleaned
        return truncatedToUTF8Bytes(base, maximum: LocalPlayProtocol.maximumRoomNameBytes)
    }

    /// Truncates on a unicode-scalar boundary without exceeding maximum bytes.
    static func truncatedToUTF8Bytes(_ text: String, maximum: Int) -> String {
        guard maximum > 0 else { return "" }
        var result = ""
        var bytes = 0
        for scalar in text.unicodeScalars {
            let width = String(scalar).utf8.count
            guard bytes + width <= maximum else { break }
            result.unicodeScalars.append(scalar)
            bytes += width
        }
        return result
    }
}

/// Nickname rules: the nickname is always the user name from Settings -> System
/// (the same value as the emulated console profile), else "player". There is no
/// manual nickname entry and no per-device suffix; a duplicate nickname gets a
/// 4-digit hex suffix automatically and the request is retried once.
enum LocalPlayNickname {
    static func normalized(_ raw: String) -> String? {
        let cleaned = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func defaultNickname(consoleUsername: String?) -> String {
        let base = normalized(consoleUsername ?? "") ?? LocalPlayProtocol.fallbackNickname
        let capped = LocalPlayRoomName.truncatedToUTF8Bytes(
            base,
            maximum: LocalPlayProtocol.discoveryNicknameMaximumBytes
        )
        return capped.isEmpty ? LocalPlayProtocol.fallbackNickname : capped
    }

    /// Adds the automatic duplicate-disambiguation suffix ("Zakuro-A1B2").
    /// The suffix is 4 upper-case hex digits; tests pass one explicitly.
    static func suffixed(_ nickname: String, suffix: String? = nil) -> String {
        let hex = suffix ?? String(format: "%04X", UInt32.random(in: 0...0xFFFF))
        return nickname + "-" + hex
    }
}

/// One-shot duplicate-nickname retry rule shared by the automatic and the
/// manual/diagnostic flows: a refused name is retried once with a 4-hex suffix
/// ("Zakuro-A1B2"); a second refusal is shown to the user (who can change the
/// System user name) instead of retrying again.
enum LocalPlayNicknameRetry {
    /// The retry name, or nil when this request already used its one retry.
    static func retryName(attempted: String, alreadyRetried: Bool) -> String? {
        guard !alreadyRetried else { return nil }
        return LocalPlayNickname.suffixed(attempted)
    }
}
