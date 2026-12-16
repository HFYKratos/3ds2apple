//
//  LocalPlayErrorMessage.swift
//  3ds2apple
//
//  Localized copy for the structured Local Play error kinds (status JSON schema
//  2). The page never shows the Rust error text: zk_room_status_json() carries a
//  machine-readable kind and a free-text message for the log/diagnostics, and
//  this file maps the kind to a title, an explanation and an actionable
//  suggestion (permission path, AP isolation/hotspot advice, version mismatch,
//  password, room lost). The product page has no manual IP:port path; the
//  runtime/relay chooses the room port internally.
//
//  Foundation only so ios/app/Tests/LocalPlayTests can assert every kind has
//  copy; no UIKit/SwiftUI here.
//

import Foundation

/// One ready-to-present error card.
struct LocalPlayErrorPresentation: Equatable {
    /// Short card title, e.g. "Cannot reach the other device".
    let title: String
    /// One concise explanation of what happened.
    let message: String
    /// Optional next step the user can act on (settings path, hotspot advice).
    let suggestion: String?
    /// Whether the page should offer its Retry button for this kind.
    let canRetry: Bool
    /// Whether the suggestion points at the system local-network permission
    /// (the page then also offers the app-settings shortcut).
    let showsSettingsShortcut: Bool
}

/// Kind -> localized copy. The "none" placeholder has no presentation.
enum LocalPlayErrorMessage {
    /// Copy used when a request failed without a structured kind (defensive;
    /// the runtime should always send one).
    static let genericFailure = LocalPlayErrorPresentation(
        title: L10n.tr("Local Play could not start"),
        message: L10n.tr("The room request failed."),
        suggestion: L10n.tr("Try again. If it keeps failing, check the local network permission and that both devices are on the same Wi-Fi or hotspot."),
        canRetry: true,
        showsSettingsShortcut: true
    )

    /// The presentation for a failure kind, nil for .none.
    static func presentation(for kind: LocalPlayErrorKind) -> LocalPlayErrorPresentation? {
        switch kind {
        case .none:
            return nil
        case .permissionDenied:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Local network access is off"),
                message: L10n.tr("3ds2apple cannot find or join a room without local network access."),
                suggestion: L10n.tr("Open Settings → Privacy & Security → Local Network and allow 3ds2apple, then try again."),
                canRetry: true,
                showsSettingsShortcut: true
            )
        case .unreachable:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Cannot reach the other device"),
                message: L10n.tr("There is no route to the other device. The local network permission may be off, the devices may be on different networks, or the router may isolate them."),
                suggestion: L10n.tr("Check Settings → Privacy & Security → Local Network and allow 3ds2apple. Use the same Wi-Fi or hotspot; if the router isolates clients, let one device open a personal hotspot and join it from the other."),
                canRetry: true,
                showsSettingsShortcut: true
            )
        case .timeout:
            return LocalPlayErrorPresentation(
                title: L10n.tr("The room did not answer"),
                message: L10n.tr("The other device did not respond within 5 seconds."),
                suggestion: L10n.tr("Check that the host's room is still open, then try again."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .refusedVersion:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Different app versions"),
                message: L10n.tr("The room was opened by another version of 3ds2apple."),
                suggestion: L10n.tr("Update both devices to the same 3ds2apple version, then try again."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .refusedPassword:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Wrong room password"),
                message: L10n.tr("The room's password does not match."),
                suggestion: L10n.tr("Type the password the host set, or join a room without a password."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .refusedFull:
            return LocalPlayErrorPresentation(
                title: L10n.tr("The room is full"),
                message: L10n.tr("This room has no free member slot."),
                suggestion: L10n.tr("Ask the host to free a slot, or open your own room."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .refusedNickname:
            return LocalPlayErrorPresentation(
                title: L10n.tr("That nickname is already in the room"),
                message: L10n.tr("Someone in the room already uses your user name."),
                suggestion: L10n.tr("A short number is added automatically when your user name is already taken. If it still fails, change your user name in Settings → System and try again."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .badAddress:
            return LocalPlayErrorPresentation(
                title: L10n.tr("The other device could not be located"),
                message: L10n.tr("The room was found, but the other device could not be reached on the local network."),
                suggestion: L10n.tr("Make sure both devices are on the same Wi-Fi or hotspot, then try again."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .portInUse:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Could not open the room"),
                message: L10n.tr("The app could not open the room on this device."),
                suggestion: L10n.tr("Close other apps or rooms that may be using the room, then try again."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .roomLost:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Room disconnected"),
                message: L10n.tr("The room was closed, the host left, or it no longer exists."),
                suggestion: L10n.tr("Join again, or ask the host to reopen the room. Rooms do not reconnect automatically."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        case .internalError:
            return LocalPlayErrorPresentation(
                title: L10n.tr("Local Play ran into an unexpected problem"),
                message: L10n.tr("The room request failed for an unknown reason."),
                suggestion: L10n.tr("Try again. If it keeps failing, reopen the app and check that both devices are on the same Wi-Fi or hotspot."),
                canRetry: true,
                showsSettingsShortcut: false
            )
        }
    }

    /// The presentation for a decoded error block, nil for .none/absent.
    static func presentation(for error: LocalPlayError?) -> LocalPlayErrorPresentation? {
        guard let kind = error?.failureKind else { return nil }
        return presentation(for: kind)
    }
}

// MARK: - Local network permission copy (0.6.1 task-31)

/// The local network privacy state the product page shows. The default is
/// unknown: on iOS 26 Wi-Fi a ready NWBrowser is NOT evidence of access (T0
/// evidence: the page claimed "allowed" before the user tapped Allow), so only
/// positive evidence (self-advertise + self-browse finding the app's own
/// service, or a real room opening/connecting) may switch to granted.
enum LocalPlayPermissionState: Equatable {
    case checking
    case granted
    case denied
    case unknown
}

/// One ready-to-present local network permission card.
struct LocalPlayPermissionPresentation: Equatable {
    /// Short card title (or the inline "checking" row text).
    let title: String
    /// One concise explanation of the state.
    let message: String
    /// Optional next step (settings path, hotspot advice).
    let suggestion: String?
    /// Whether the page offers the system-settings shortcut.
    let showsSettingsShortcut: Bool
    /// Whether the page offers the "Check again" probe.
    let canRecheck: Bool
    /// True only for the positively-confirmed state: the page then shows the
    /// green "allowed" row instead of an attention card.
    let isConfirmed: Bool
}

/// Permission state -> localized copy. "unknown" deliberately says the state
/// could not be proved and still lets the user try a room, instead of claiming
/// access is allowed.
enum LocalPlayPermissionMessage {
    static func presentation(for state: LocalPlayPermissionState) -> LocalPlayPermissionPresentation {
        switch state {
        case .checking:
            return LocalPlayPermissionPresentation(
                title: L10n.tr("Checking local network access…"),
                message: L10n.tr("iOS may ask for the local network permission the first time this page is used."),
                suggestion: nil,
                showsSettingsShortcut: false,
                canRecheck: false,
                isConfirmed: false
            )
        case .granted:
            return LocalPlayPermissionPresentation(
                title: L10n.tr("Local network access is allowed."),
                message: L10n.tr("A room feature worked on this device, so the permission is confirmed."),
                suggestion: nil,
                showsSettingsShortcut: false,
                canRecheck: false,
                isConfirmed: true
            )
        case .denied:
            return LocalPlayPermissionPresentation(
                title: L10n.tr("Local network access is off"),
                message: L10n.tr("Allow 3ds2apple in Settings → Privacy & Security → Local Network, then come back."),
                suggestion: L10n.tr("Open Settings → Privacy & Security → Local Network and allow 3ds2apple, then try again."),
                showsSettingsShortcut: true,
                canRecheck: true,
                isConfirmed: false
            )
        case .unknown:
            return LocalPlayPermissionPresentation(
                title: L10n.tr("Local network access is not confirmed"),
                message: L10n.tr("3ds2apple could not prove that local network access is allowed. iOS may ask for the permission the first time a room feature is used; you can try joining a room anyway."),
                suggestion: L10n.tr("If joining fails, the error card explains whether the permission or the network is the problem. To allow access, open Settings → Privacy & Security → Local Network."),
                showsSettingsShortcut: true,
                canRecheck: true,
                isConfirmed: false
            )
        }
    }
}

// MARK: - LAN address filtering (0.6.1 task-32)

/// One IPv4 interface/address pair collected from getifaddrs. Pure data so
/// ios/app/Tests/LocalPlayTests can feed synthetic interface lists into the
/// filter below (the coordinator itself needs Darwin/Network and is app-only).
struct LocalPlayLANInterface: Equatable {
    let name: String
    let address: String
}

/// Which IPv4 addresses Local Play may advertise/use as this device's LAN
/// address (discovery candidates, relay, automatic join). T0 Wi-Fi evidence:
/// the old page showed the cellular address 10.92.5.49 (pdp_ip0) next to the
/// real Wi-Fi address, which a guest cannot reach. Only Wi-Fi/Ethernet (`en*`)
/// and personal-hotspot bridge (`bridge*`) interfaces can carry a usable room
/// address; cellular (pdp_ip*), tunnels/VPN (utun*/ipsec*), loopback (lo*),
/// peer-to-peer (awdl*/llw*) and any other interface are filtered out.
enum LocalPlayLANAddresses {
    /// Interface-name prefixes that can carry a usable LAN IPv4 address.
    static let interfacePrefixes = ["en", "bridge"]

    /// Whether the interface name can be a LAN address for Local Play.
    static func isLANInterface(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return interfacePrefixes.contains { name.hasPrefix($0) }
    }

    /// Unique, sorted addresses from the allowed interfaces.
    static func addresses(from interfaces: [LocalPlayLANInterface]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for interface in interfaces where isLANInterface(interface.name) {
            let address = interface.address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !address.isEmpty, !seen.contains(address) else { continue }
            seen.insert(address)
            result.append(address)
        }
        return result.sorted()
    }
}

// MARK: - Host port default + busy fallback (0.6.1 task-37; internal automatic)

/// The internal host-port policy for opening a room: the product default is
/// 9527; when the default port is busy the app tries 19527, 29527, ... (+10000,
/// at most 10 candidates, bounded by the UInt16 port range) and keeps the first
/// port that binds. The product page has no port field and never shows or copies
/// a port; a custom port (diagnostic/manual path only) is tried once and never
/// shifted. Pure and Foundation-only so LocalPlayTests covers the rule.
enum LocalPlayPortFallback {
    /// The product default room port (user decision for the internal beta).
    static let defaultPort: UInt16 = 9527
    /// Distance between fallback candidates.
    static let step: UInt16 = 10_000
    /// Maximum number of candidates to try (the UInt16 range ends earlier).
    static let maximumAttempts = 10

    /// The ports to try, in order.
    /// - 0: let the system pick a free port; single attempt.
    /// - the default port: 9527, 19527, 29527, ... (no integer overflow).
    /// - any custom port (diagnostic/manual callers): exactly that port, no fallback.
    static func candidates(requestedPort: UInt16) -> [UInt16] {
        if requestedPort == 0 { return [0] }
        guard requestedPort == defaultPort else { return [requestedPort] }
        var ports: [UInt16] = []
        var port = defaultPort
        for _ in 0..<maximumAttempts {
            ports.append(port)
            let (next, overflow) = port.addingReportingOverflow(step)
            guard !overflow else { break }
            port = next
        }
        return ports
    }

    /// Whether a zk_room_host error text means the port is occupied (Rust
    /// reports "(AddrInUse)"; std maps it to "Address already in use").
    /// Only this failure advances to the next default-port candidate.
    static func isAddressInUseError(_ errorText: String) -> Bool {
        let lower = errorText.lowercased()
        return lower.contains("addrinuse")
            || lower.contains("address already in use")
            || lower.contains("address in use")
    }
}

// MARK: - Discovery / automatic flow UI copy (0.6.1 task-48)

/// UI-only copy for the automatic discovery/relay flow. Runtime failures keep
/// using the structured LocalPlayErrorKind copy above; this covers the page
/// states that never reach the runtime (purpose explanation, empty list,
/// waiting/electing, relay role, duplicate-name numbering).
enum LocalPlayDiscoveryCopy {
    static var purposeTitle: String { L10n.tr("Before you start") }
    static var purposeMessage: String {
        L10n.tr("Local Play uses the local network to find rooms on the same Wi-Fi or hotspot. iOS asks for the local network permission the first time. The password is only an entry code, not encryption.")
    }
    static var purposeConfirm: String { L10n.tr("Continue") }
    static var nearbyRooms: String { L10n.tr("Nearby rooms") }
    static var noRooms: String {
        L10n.tr("No rooms found yet. Make sure both devices are on the same Wi-Fi or hotspot and the other device has tapped Start Local Play.")
    }
    static var reload: String { L10n.tr("Refresh") }
    static var startLocalPlay: String { L10n.tr("Start Local Play") }
    static var startHint: String {
        L10n.tr("Starts a room on this device.")
    }
    static var currentRoomEmptyHint: String {
        L10n.tr("Start a room below, or join a nearby room.")
    }
    static var permissionFooter: String {
        L10n.tr("iOS asks for the local network permission the first time a room feature is used.")
    }
    static var startingRelay: String { L10n.tr("Starting the room relay…") }
    static var choosingRelay: String { L10n.tr("Choosing the room relay…") }
    static var joiningRoom: String { L10n.tr("Joining the room…") }
    static var relayOnThisDevice: String { L10n.tr("This device is the relay") }
    static var relayOnAnotherDevice: String { L10n.tr("Connected via another device") }
    /// "Joined X/8" for the Current room capacity row (status.members.count /
    /// room.maxMembers) and the nearby-room rows (active host TXT mem/cap).
    /// Counts are clamped to 0...capacity so a transient status can never show
    /// "9/8".
    static func joinedCountText(memberCount: Int, capacity: Int) -> String {
        let cap = LocalPlayProtocol.normalizedCapacity(capacity)
        let count = max(0, min(memberCount, cap))
        return L10n.format("Joined %ld/%ld", Int(count), Int(cap))
    }
    /// Full-room badge for a nearby row at capacity (join disabled).
    static var fullBadge: String { L10n.tr("Full") }
    /// Status-row text for a live auto room. A single-device self-hosted room
    /// (or a host whose relay won the election) runs the relay on this device
    /// even though the loopback join reports room role guest; only a guest that
    /// joined a peer relay says "Connected via another device".
    static func connectedRelayText(roomRoleIsHost: Bool, targetIsSelf: Bool?) -> String {
        LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: roomRoleIsHost,
                                       targetIsSelf: targetIsSelf)
            ? relayOnThisDevice
            : relayOnAnotherDevice
    }
    static var waitingForHost: String {
        L10n.tr("Waiting for the host to appear. Check that both devices are on the same Wi-Fi or hotspot.")
    }
    static var wrongRoomPassword: String {
        L10n.tr("The password does not match that room, or the room is gone.")
    }
    static var roomLostRejoin: String {
        L10n.tr("The relay left the room. Try again or pick another room.")
    }
    static var joinSelected: String { L10n.tr("Join room") }
    static var cancel: String { L10n.tr("Cancel") }
    static var passwordField: String { L10n.tr("Room password") }
    static var hostNicknameFallback: String { L10n.tr("Another device") }
    static func hostNickname(_ nickname: String) -> String {
        nickname.isEmpty ? hostNicknameFallback : nickname
    }
    static func activeRoomBadge(_ active: Bool) -> String? {
        active ? L10n.tr("Active") : nil
    }
    // task-114: foreground recovery / prominent Current room banner.
    static var currentRoomTitle: String { L10n.tr("Current room") }
    static var roomClosedAfterBackground: String {
        L10n.tr("The previous Local Play room was closed when the app left the foreground. Start again or join a nearby room.")
    }
    static var alreadyInRoomHint: String {
        L10n.tr("You are already in a room. Leave it before starting a new one.")
    }
    /// Localized Leave/Close title for the Current-room and Create-footer
    /// buttons. The title is dynamic, so it must go through L10n.tr explicitly
    /// (a bare String returned to Button is not localized by SwiftUI).
    static func leaveButtonTitle(isHost: Bool) -> String {
        L10n.tr(isHost ? "Close room" : "Leave room")
    }
}
