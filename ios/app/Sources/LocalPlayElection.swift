//
//  LocalPlayElection.swift
//  3ds2apple
//
//  Pure, deterministic relay election for the S2Arm-style Local Play
//  discovery (0.6.1 task-47, design section 5).
//
//  Rules (independent implementation of the S2Arm architecture, not a port):
//  - candidates are host relays advertising _3ds2apple-ldn._tcp; a standby
//    relay (TXT host=0) is never a join target;
//  - the room name and the optional password fingerprint (pwh) group
//    candidates; different room/password candidates never merge;
//  - a service name with "!" marks a relay that already has members; active
//    relays win over idle ones ("!" is 0x21, so it sorts before digits/letters
//    in UTF-8, matching the S2Arm rule);
//  - among the preferred group the byte-wise smallest UTF-8 service name wins;
//    on exact ties this device's own candidate wins, otherwise the first
//    candidate keeps the win;
//  - a settle window plus two consecutive identical results stabilises the
//    target before joining (not distributed consensus, see design R2);
//  - once a join succeeded the target is frozen and later discovery changes
//    do not switch relays while the room is live.
//
//  Foundation only so ios/app/Tests/LocalPlayTests covers U1/U3 on a host.
//

import Foundation

/// One relay candidate from the discovery layer (our own relay or a peer).
/// name is the full Bonjour service name and is the election key; the TXT
/// metadata only filters/groups candidates.
struct LocalPlayCandidate: Equatable, Hashable {
    /// Full service name: prefix + optional "!" + deviceId8.
    let name: String
    /// Stable per-install device id (8 lowercase hex), not the nickname.
    let deviceID: String
    let nickname: String
    let roomName: String
    let passwordRequired: Bool
    /// 16 lowercase hex chars when passwordRequired, nil otherwise.
    let passwordFingerprint: String?
    /// TXT host flag: only host candidates take part in target election.
    let isHostCandidate: Bool
    /// The relay's actual TCP port.
    let port: UInt16
    /// Usable IPv4 addresses the service resolved to (best address first is
    /// chosen by LocalPlayInterfaceSelection at join time).
    let addresses: [String]
    /// True for the candidate this device publishes itself.
    let isSelf: Bool
    /// True when the service name carries "!" (relay has at least one member).
    let isActive: Bool
    /// TXT state hint (idle/joining/connected/lost); never election input.
    let state: String
    /// Current room member count advertised in TXT mem (task-44 capacity UI;
    /// never election input).
    let memberCount: Int
    /// Room member capacity advertised in TXT cap (including the host;
    /// defaults to 8 for peers that omit the field).
    let capacity: Int

    init(name: String,
         deviceID: String,
         nickname: String,
         roomName: String,
         passwordRequired: Bool,
         passwordFingerprint: String?,
         isHostCandidate: Bool,
         port: UInt16,
         addresses: [String],
         isSelf: Bool = false,
         isActive: Bool = false,
         state: String = "idle",
         memberCount: Int = 0,
         capacity: Int = LocalPlayProtocol.maxMembers) {
        self.name = name
        self.deviceID = deviceID
        self.nickname = nickname
        self.roomName = roomName
        self.passwordRequired = passwordRequired
        self.passwordFingerprint = passwordFingerprint
        self.isHostCandidate = isHostCandidate
        self.port = port
        self.addresses = addresses
        self.isSelf = isSelf
        self.isActive = isActive
        self.state = state
        self.capacity = LocalPlayProtocol.normalizedCapacity(capacity)
        self.memberCount = max(0, min(memberCount, self.capacity))
    }
}

/// Which side is electing: the host flow includes this device's own host
/// candidate, the join flow only considers peers' host candidates.
enum LocalPlayElectionMode: String, Equatable {
    case host
    case join
}

/// The S2Arm election test unit: a service name plus whether it is this
/// device's own candidate (the byte-min tie breaker).
struct LocalPlayElectionEntry: Equatable {
    let name: String
    let isSelf: Bool

    init(name: String, isSelf: Bool = false) {
        self.name = name
        self.isSelf = isSelf
    }
}

/// The stabilized election outcome the caller may act on.
enum LocalPlaySettleDecision: Equatable {
    /// The target is not stable yet (settle window or repeated-result count).
    case waiting(generation: Int, deadline: TimeInterval)
    /// Two consecutive identical results after the settle window: safe to join.
    case ready(target: LocalPlayCandidate, generation: Int)
    /// No eligible candidate (join mode: no room/password match yet).
    case noCandidate(generation: Int)
    /// A room is live: the frozen target is kept and never switched.
    case frozen(target: LocalPlayCandidate)

    /// The generation the decision belongs to; stale decisions must be dropped
    /// after a discovery change (the caller compares with the tracker's).
    var generation: Int? {
        switch self {
        case .waiting(let generation, _): return generation
        case .ready(_, let generation): return generation
        case .noCandidate(let generation): return generation
        case .frozen: return nil
        }
    }
}

enum LocalPlayElection {
    // MARK: - Service names

    /// Whether a device id is exactly deviceIdLength lowercase hex chars.
    static func isValidDeviceID(_ value: String) -> Bool {
        guard value.count == LocalPlayProtocol.deviceIdLength else { return false }
        return value.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    /// The full Bonjour name for a device/relay.
    static func fullServiceName(prefix: String = LocalPlayProtocol.discoveryServicePrefix,
                                deviceID: String,
                                isActive: Bool) -> String {
        prefix + (isActive ? "!" : "") + deviceID
    }

    /// Whether the name is a syntactically valid candidate name.
    static func isCandidateName(_ name: String,
                                prefix: String = LocalPlayProtocol.discoveryServicePrefix,
                                deviceID: String) -> Bool {
        guard let parsed = parseDeviceID(from: name, prefix: prefix) else { return false }
        return parsed == deviceID
    }

    /// Same as isCandidateName: our own advertised (or stale renamed) service.
    static func isSelfServiceName(_ name: String,
                                  prefix: String = LocalPlayProtocol.discoveryServicePrefix,
                                  deviceID: String) -> Bool {
        isCandidateName(name, prefix: prefix, deviceID: deviceID)
    }

    /// Whether the name carries the active-room "!" marker.
    static func isActiveServiceName(_ name: String,
                                    prefix: String = LocalPlayProtocol.discoveryServicePrefix) -> Bool {
        guard name.hasPrefix(prefix) else { return false }
        return name.dropFirst(prefix.count).hasPrefix("!")
    }

    /// The 8-hex device id from a service name, nil when the shape is invalid.
    static func parseDeviceID(from name: String,
                              prefix: String = LocalPlayProtocol.discoveryServicePrefix) -> String? {
        guard name.hasPrefix(prefix) else { return nil }
        var remainder = name.dropFirst(prefix.count)
        if remainder.hasPrefix("!") {
            remainder = remainder.dropFirst()
        }
        let deviceID = String(remainder)
        return isValidDeviceID(deviceID) ? deviceID : nil
    }

    /// Byte-wise UTF-8 string order (no locale, no case folding).
    static func utf8Less(_ lhs: String, _ rhs: String) -> Bool {
        Array(lhs.utf8).lexicographicallyPrecedes(Array(rhs.utf8))
    }

    /// Picks the smallest valid entry, preferring the active ("!") group, then
    /// this device's own entry on exact ties. Nil when nothing is valid.
    static func electEntry(_ entries: [LocalPlayElectionEntry],
                           prefix: String = LocalPlayProtocol.discoveryServicePrefix) -> LocalPlayElectionEntry? {
        let valid = entries.filter { entry in
            entry.name.hasPrefix(prefix) &&
            entry.name.utf8.count > prefix.utf8.count &&
            !entry.name.dropFirst(prefix.count).isEmpty
        }
        guard !valid.isEmpty else { return nil }
        let active = valid.filter { isActiveServiceName($0.name, prefix: prefix) }
        let pool = active.isEmpty ? valid : active
        var best: LocalPlayElectionEntry?
        for entry in pool {
            guard let current = best else {
                best = entry
                continue
            }
            if utf8Less(entry.name, current.name) {
                best = entry
            } else if entry.name == current.name && entry.isSelf && !current.isSelf {
                best = entry
            }
        }
        return best
    }

    // MARK: - Candidate filtering / target election

    /// Password group: a host that needs no password accepts any local input;
    /// a host that needs a password requires the same fingerprint. A missing
    /// fingerprint never matches (an old/foreign peer cannot be trusted).
    static func passwordGroupMatches(localPasswordRequired: Bool,
                                     localFingerprint: String?,
                                     candidate: LocalPlayCandidate) -> Bool {
        guard candidate.passwordRequired else { return true }
        guard localPasswordRequired, let localFingerprint else { return false }
        guard let candidateFingerprint = candidate.passwordFingerprint else { return false }
        return localFingerprint == candidateFingerprint
    }

    /// Candidates that may become the target for this election.
    /// - host mode: our own host candidate plus peer host candidates in the
    ///   same room/password group;
    /// - join mode: peer host candidates in the same room/password group;
    ///   standby candidates (host=0) and our own candidates are excluded.
    static func eligibleCandidates(_ candidates: [LocalPlayCandidate],
                                   mode: LocalPlayElectionMode,
                                   localDeviceID: String,
                                   roomName: String,
                                   passwordRequired: Bool,
                                   passwordFingerprint: String?,
                                   excludingDeviceIDs: Set<String> = []) -> [LocalPlayCandidate] {
        var eligible: [LocalPlayCandidate] = []
        for candidate in candidates {
            if excludingDeviceIDs.contains(candidate.deviceID) { continue }
            guard candidate.port > 0, candidate.roomName == roomName else { continue }
            guard isCandidateName(candidate.name, deviceID: candidate.deviceID) else { continue }
            if candidate.isSelf {
                guard mode == .host, candidate.isHostCandidate else { continue }
                eligible.append(candidate)
                continue
            }
            guard candidate.isHostCandidate else { continue }
            guard candidate.deviceID != localDeviceID else { continue }
            guard passwordGroupMatches(localPasswordRequired: passwordRequired,
                                       localFingerprint: passwordFingerprint,
                                       candidate: candidate) else { continue }
            eligible.append(candidate)
        }
        return eligible
    }

    /// Deterministic target: active ("!") candidates first, then the byte-wise
    /// smallest name; exact ties prefer this device's own candidate, otherwise
    /// the first candidate keeps the win.
    static func electTarget(_ candidates: [LocalPlayCandidate],
                            mode: LocalPlayElectionMode,
                            localDeviceID: String,
                            roomName: String,
                            passwordRequired: Bool,
                            passwordFingerprint: String?,
                            excludingDeviceIDs: Set<String> = []) -> LocalPlayCandidate? {
        let eligible = eligibleCandidates(candidates,
                                          mode: mode,
                                          localDeviceID: localDeviceID,
                                          roomName: roomName,
                                          passwordRequired: passwordRequired,
                                          passwordFingerprint: passwordFingerprint,
                                          excludingDeviceIDs: excludingDeviceIDs)
        guard !eligible.isEmpty else { return nil }
        let active = eligible.filter { $0.isActive }
        let pool = active.isEmpty ? eligible : active
        var best: LocalPlayCandidate?
        for candidate in pool {
            guard let current = best else {
                best = candidate
                continue
            }
            if utf8Less(candidate.name, current.name) {
                best = candidate
            } else if candidate.name == current.name && candidate.isSelf && !current.isSelf {
                best = candidate
            }
        }
        return best
    }
}

/// Settle window + repeated-result gate + generation/freeze for the target.
///
/// The owner calls discoveryChanged() on every Bonjour change, evaluates the
/// election target after the settle timer and submits it via observe(). Only a
/// .ready decision may start a join. generation lets the owner drop results
/// computed before a newer discovery change; freeze(on:) pins the target once
/// a join succeeded, unfreeze() is for leave/roomLost.
struct LocalPlaySettleTracker {
    let settleInterval: TimeInterval
    let requiredStableResults: Int

    /// Monotonic discovery generation; incremented by discoveryChanged().
    private(set) var generation: Int = 0
    private(set) var frozenTarget: LocalPlayCandidate?

    private var pendingTarget: LocalPlayCandidate?
    private var pendingDeadline: TimeInterval = 0
    private var stableCount = 0

    init(settleInterval: TimeInterval = LocalPlayProtocol.discoverySettleInterval,
         requiredStableResults: Int = LocalPlayProtocol.discoveryRequiredStableResults) {
        self.settleInterval = settleInterval
        self.requiredStableResults = max(1, requiredStableResults)
    }

    var isFrozen: Bool { frozenTarget != nil }

    /// A discovery change invalidates the pending target (unless a room is
    /// frozen): stale decisions from the old generation must be dropped.
    mutating func discoveryChanged() {
        generation += 1
        guard frozenTarget == nil else { return }
        pendingTarget = nil
        pendingDeadline = 0
        stableCount = 0
    }

    /// Pins the target after a successful join / while the room is live.
    mutating func freeze(on target: LocalPlayCandidate) {
        frozenTarget = target
    }

    /// Leave/roomLost: allow a new election.
    mutating func unfreeze() {
        frozenTarget = nil
        pendingTarget = nil
        pendingDeadline = 0
        stableCount = 0
    }

    /// Submits the current election target at now and returns the decision.
    /// A different target restarts the settle window; the same target must
    /// survive the window and requiredStableResults observations.
    mutating func observe(target: LocalPlayCandidate?, now: TimeInterval) -> LocalPlaySettleDecision {
        if let frozen = frozenTarget {
            return .frozen(target: frozen)
        }
        guard let target else {
            pendingTarget = nil
            stableCount = 0
            return .noCandidate(generation: generation)
        }
        if pendingTarget != target {
            pendingTarget = target
            pendingDeadline = now + settleInterval
            stableCount = 0
            return .waiting(generation: generation, deadline: pendingDeadline)
        }
        if now < pendingDeadline {
            return .waiting(generation: generation, deadline: pendingDeadline)
        }
        stableCount += 1
        if stableCount >= requiredStableResults {
            return .ready(target: target, generation: generation)
        }
        return .waiting(generation: generation, deadline: pendingDeadline)
    }

    /// Whether a decision belongs to the current discovery generation.
    func isCurrent(generation decisionGeneration: Int) -> Bool {
        decisionGeneration == generation
    }
}
