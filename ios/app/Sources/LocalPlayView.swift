//
//  LocalPlayView.swift
//  3ds2apple
//
//  Settings -> Local Play (Experimental) product page (0.6.1 M1b). It turns the
//  diagnostic room page into a user-facing flow:
//
//    - one status card: room state, role, room name and member nicknames only
//      (the protocol version, virtual MAC and raw JSON are diagnostics-only);
//    - this device's LAN IPv4 addresses with copy buttons, so the host can hand
//      an IP:port to the guest;
//    - open a room (room name / port / password; empty port = automatic);
//    - join by typing IP:port (the automatic discovery list comes after the T0
//      Bonjour/permission spike);
//    - a local network permission card (probe state, settings path, retry);
//    - a structured error card with localized copy and a retry/rejoin button;
//    - an explicit experimental footer: same Wi-Fi/hotspot only, foreground
//      only, password is only an entry code and the room is not encrypted.
//
//  Discovery list, host advertising and the in-game menu are not in this round.
//  The diagnostics extras (echo, raw JSON, headless hooks) live behind
//  THREEDS2APPLE_DIAG_LOCAL_PLAY and are linked from this page only in
//  diagnostic builds.
//

import Combine
import SwiftUI
import UIKit

/// The product Local Play page.
struct LocalPlayView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var coordinator = LocalPlayCoordinator.shared

    @State private var nickname = ""
    @State private var roomName = LocalPlayProtocol.defaultRoomName
    @State private var portField = String(LocalPlayPortFallback.defaultPort)
    @State private var hostPassword = ""
    @State private var joinAddress = ""
    @State private var joinPassword = ""
    /// Inline validation for the host/join fields (never a raw runtime error).
    @State private var validationMessage: String?
    /// "Copied" feedback under the address rows.
    @State private var copiedHint: String?
    /// Automatic discovery/relay flow form state (task-48).
    @State private var autoRoomName = LocalPlayProtocol.defaultRoomName
    @State private var autoPassword = ""
    @State private var selectedRoom: LocalPlayNearbyRoom?
    @State private var selectedRoomPassword = ""

    var body: some View {
        SettingsPageScaffold(title: "Local Play (Experimental)") {
            introductionSection
            nicknameSection
            if coordinator.needsPurposeExplanation {
                purposeSection
            } else {
                permissionSection
                if coordinator.hasActiveLocalPlay || coordinator.launchNotice != nil {
                    currentRoomNoticeSection
                }
                nearbyRoomsSection
                startLocalPlaySection
                autoStatusSection
            }
            statusSection
            addressSection
            hostSection.disabled(autoInteractionBlocked)
            joinSection.disabled(autoInteractionBlocked)
            if let message = validationMessage {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-play-validation")
                }
            }
            if let presentation = coordinator.activeErrorPresentation {
                errorSection(presentation)
            }
            #if THREEDS2APPLE_DIAG_LOCAL_PLAY
            diagnosticsSection
            #endif
        }
        .onAppear {
            prepareDefaults()
            coordinator.start()
        }
        .onDisappear {
            coordinator.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Coming back from Settings is how the user grants the local
            // network permission; re-probe, restart Bonjour, re-read the room.
            coordinator.appWillEnterForeground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            coordinator.appDidEnterBackground()
        }
        .accessibilityIdentifier("local-play-view")
    }

    /// The manual host/join controls are disabled while the automatic flow
    /// owns the relay/session (the runtime also refuses the manual host then).
    private var autoInteractionBlocked: Bool {
        coordinator.isAutoActive || coordinator.relayStatus?.running == true
    }

    // MARK: - Purpose explanation / permission

    /// First-use explanation (shown once per install, design 4.5/9.2): the
    /// permission probe and discovery start only after the user continues.
    private var purposeSection: some View {
        Section {
            Text(LocalPlayDiscoveryCopy.purposeMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(LocalPlayDiscoveryCopy.purposeConfirm) {
                coordinator.acknowledgePurpose()
            }
            .accessibilityIdentifier("local-play-purpose-continue")
        } header: {
            Text(LocalPlayDiscoveryCopy.purposeTitle)
        }
    }

    // MARK: - Current room (task-114: always visible, no scrolling to Leave)

    /// Prominent, top-of-page room state and Leave control. Background returns
    /// close a previous room (launchNotice); an intentional live room (e.g.
    /// manual host/join or page re-entry) is visible here with an immediate
    /// Leave button, so Start Local Play no longer looks stuck.
    private var currentRoomNoticeSection: some View {
        Section {
            if let notice = coordinator.launchNotice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("local-play-launch-notice")
            }
            if coordinator.hasActiveLocalPlay {
                SettingsInfoRow(title: "Status", value: coordinator.autoRelayRoleText ?? statusText)
                    .accessibilityIdentifier("local-play-current-room-status")
                if let room = coordinator.status?.room?.name, !room.isEmpty {
                    SettingsInfoRow(title: "Room", value: room)
                        .accessibilityIdentifier("local-play-current-room-name")
                }
                Button(leaveButtonTitle, role: .destructive) {
                    coordinator.leave()
                    validationMessage = nil
                    selectedRoom = nil
                }
                .accessibilityIdentifier("local-play-current-room-leave")
            }
        } header: {
            Text(LocalPlayDiscoveryCopy.currentRoomTitle)
        }
    }

    // MARK: - Nearby rooms / Start Local Play / This device

    private var nearbyRoomsSection: some View {
        Section {
            if coordinator.nearbyRooms.isEmpty {
                Text(LocalPlayDiscoveryCopy.noRooms)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(coordinator.nearbyRooms) { room in
                    // One explicit Button per row: no parent onTapGesture or
                    // nested child Button competing for the hit (build5 QA:
                    // the action never fired). The full row is the hit target.
                    Button {
                        chooseNearbyRoom(room)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(room.roomName)
                                    .font(.body)
                                Text(LocalPlayDiscoveryCopy.hostNickname(room.hostNickname))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if room.isActive {
                                Text("Active")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                            if room.passwordRequired {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.secondary)
                            }
                            Text(LocalPlayDiscoveryCopy.joinSelected)
                                .font(.footnote.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("local-play-nearby-join-\(room.id)")
                }
            }
            if let room = selectedRoom {
                SecureField(LocalPlayDiscoveryCopy.passwordField, text: $selectedRoomPassword)
                    .accessibilityIdentifier("local-play-nearby-password")
                    .contentShape(Rectangle())
                HStack(spacing: 16) {
                    Button(LocalPlayDiscoveryCopy.joinSelected) {
                        coordinator.startAutoGuest(room: room,
                                                   password: selectedRoomPassword,
                                                   nickname: nickname)
                        selectedRoom = nil
                    }
                    .disabled(autoInteractionBlocked)
                    .accessibilityIdentifier("local-play-nearby-join-password")
                    Button(LocalPlayDiscoveryCopy.cancel) {
                        selectedRoom = nil
                        selectedRoomPassword = ""
                    }
                    .accessibilityIdentifier("local-play-nearby-cancel")
                }
                .font(.footnote.weight(.semibold))
            }
            Button(LocalPlayDiscoveryCopy.reload) {
                coordinator.reloadNearbyRooms()
            }
            .accessibilityIdentifier("local-play-nearby-reload")
        } header: {
            Text(LocalPlayDiscoveryCopy.nearbyRooms)
        } footer: {
            Text("Select a room to join it. Rooms on other devices appear after both devices allow the local network permission.")
                .lineLimit(2)
        }
    }

    private var startLocalPlaySection: some View {
        Section {
            TextField(L10n.tr("Room name"), text: $autoRoomName)
                .accessibilityIdentifier("local-play-auto-room-name")
            SecureField(L10n.tr("Password (optional)"), text: $autoPassword)
                .accessibilityIdentifier("local-play-auto-password")
            Button(LocalPlayDiscoveryCopy.startLocalPlay) {
                coordinator.startAutoHost(roomName: autoRoomName,
                                          password: autoPassword,
                                          nickname: nickname)
            }
            // task-114: only an actually live room blocks Start. A stale
            // roomLost/failed auto flow is cleared inside startAutoHost, and
            // the top Current room banner offers Leave for a live manual room.
            .disabled(!coordinator.canStartAuto)
            .accessibilityIdentifier("local-play-auto-start")
        } header: {
            Text(LocalPlayDiscoveryCopy.startLocalPlay)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(LocalPlayDiscoveryCopy.startHint)
                if !coordinator.canStartAuto {
                    Text(LocalPlayDiscoveryCopy.alreadyInRoomHint)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("local-play-auto-start-blocked")
                }
                if let fallback = coordinator.relayPortFallback, fallback.isFallback {
                    Text(LocalPlayDiscoveryCopy.relayPortFallback(requested: fallback.requested,
                                                                  actual: fallback.actual))
                        .foregroundStyle(.orange)
                }
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var autoStatusSection: some View {
        Section {
            if coordinator.isAutoActive {
                if let role = coordinator.autoRelayRoleText {
                    SettingsInfoRow(title: "Status", value: role)
                        .accessibilityIdentifier("local-play-auto-role")
                }
                if let port = coordinator.autoRelayPort {
                    SettingsInfoRow(title: "Relay port", value: String(port))
                        .accessibilityIdentifier("local-play-auto-relay-port")
                }
                if let target = coordinator.autoTargetNickname, !target.isEmpty {
                    SettingsInfoRow(title: "Relay", value: target)
                        .accessibilityIdentifier("local-play-auto-target")
                }
                if let message = coordinator.autoMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-play-auto-message")
                }
                HStack(spacing: 16) {
                    Button(leaveButtonTitle, role: .destructive) {
                        coordinator.leave()
                        validationMessage = nil
                        selectedRoom = nil
                    }
                    .accessibilityIdentifier("local-play-auto-leave")
                    if coordinator.autoPhase == .roomLost || coordinator.activeErrorPresentation != nil {
                        Button("Retry") { coordinator.retry() }
                            .accessibilityIdentifier("local-play-auto-retry")
                    }
                }
                .font(.footnote.weight(.semibold))
            } else {
                Text("Start Local Play on both devices with the same room name, or pick a nearby room above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text(LocalPlayDiscoveryCopy.thisDevice)
        }
    }

    // MARK: - Introduction

    private var introductionSection: some View {
        Section {
            Text("Experimental: Local Play works only between devices on the same Wi-Fi or hotspot, only while this app is in the foreground, and not every game supports it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("local-play-experimental-note")
        } header: {
            Text("Local Play")
        } footer: {
            Text("Rooms are plain TCP on your local network: the password is only an entry code, not encryption. The internet cannot reach a room.")
                .lineLimit(2)
        }
    }

    // MARK: - Nickname

    private var nicknameSection: some View {
        Section {
            TextField(L10n.tr("Nickname"), text: $nickname)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("local-play-nickname")
        } header: {
            Text("Nickname")
        } footer: {
            Text("Shown to other devices in the room. It defaults to the user name from Settings → System.")
                .lineLimit(2)
        }
    }

    // MARK: - Permission

    private var permissionSection: some View {
        let presentation = LocalPlayPermissionMessage.presentation(for: coordinator.permission)
        return Section {
            if coordinator.permission == .checking {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(presentation.title)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("local-play-permission-checking")
            } else if presentation.isConfirmed {
                Label(presentation.title, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("local-play-permission-granted")
            } else {
                permissionCard(presentation)
            }
        } header: {
            Text("Local network permission")
        } footer: {
            Text("The manual IP:port join is always available; iOS asks for the local network permission the first time a local network feature is used.")
                .lineLimit(2)
        }
    }

    /// The attention card for the not-confirmed states. "Unknown" never claims
    /// access is allowed; it points at the always-available manual IP:port path.
    private func permissionCard(_ presentation: LocalPlayPermissionPresentation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(presentation.title)
                .font(.body.weight(.semibold))
            Text(presentation.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let suggestion = presentation.suggestion {
                Text(suggestion)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                if presentation.showsSettingsShortcut {
                    Button(L10n.tr("Open Settings")) { openSystemSettings() }
                        .accessibilityIdentifier("local-play-open-settings")
                }
                if presentation.canRecheck {
                    Button(L10n.tr("Check again")) { coordinator.probePermission(force: true) }
                        .accessibilityIdentifier("local-play-permission-recheck")
                }
            }
            .font(.footnote.weight(.semibold))
        }
        .accessibilityIdentifier(coordinator.permission == .denied
                                 ? "local-play-permission-denied"
                                 : "local-play-permission-unknown")
    }

    // MARK: - Room status

    private var statusSection: some View {
        Section {
            SettingsInfoRow(title: "Status", value: statusText)
                .accessibilityIdentifier("local-play-status")
            if let role = coordinator.status?.role, role != .none {
                SettingsInfoRow(title: "Role", value: roleText(role))
            }
            if let room = coordinator.status?.room, !room.name.isEmpty {
                SettingsInfoRow(title: "Room", value: room.name)
                    .accessibilityIdentifier("local-play-room")
            }
            if let port = coordinator.effectivePort {
                SettingsInfoRow(title: "Port", value: String(port))
                    .accessibilityIdentifier("local-play-port-used")
            }
            if let fallback = coordinator.portFallback, fallback.isFallback {
                Text(LocalPlayPortFallback.fallbackNotice(requested: fallback.requested,
                                                          actual: fallback.actual))
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("local-play-port-fallback")
            }
            memberRows
        } header: {
            Text("Room")
        } footer: {
            if coordinator.status?.isRoomUp != true {
                Text("Open a room below, or type another device's address to join it.")
                    .lineLimit(2)
            }
        }
    }

    private var statusText: String {
        switch coordinator.status?.state ?? .off {
        case .off: return L10n.tr("Not in a room")
        case .hosting: return L10n.tr("Hosting")
        case .joining: return L10n.tr("Joining…")
        case .connected: return L10n.tr("Connected")
        case .failed: return L10n.tr("Failed")
        case .roomLost: return L10n.tr("Room lost")
        }
    }

    private func roleText(_ role: LocalPlayRole) -> String {
        switch role {
        case .none: return L10n.tr("Not in a room")
        case .host: return L10n.tr("Host")
        case .guest: return L10n.tr("Guest")
        }
    }

    @ViewBuilder
    private var memberRows: some View {
        let nicknames = coordinator.status?.memberNicknames ?? []
        if !nicknames.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Members")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                ForEach(nicknames, id: \.self) { nickname in
                    Text(nickname)
                        .font(.body)
                        .accessibilityIdentifier("local-play-member")
                }
            }
            .accessibilityIdentifier("local-play-members")
        } else if coordinator.status?.isRoomUp == true {
            Text("No other device in the room yet.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Address

    private var addressSection: some View {
        Section {
            if coordinator.localIPv4Addresses.isEmpty {
                Text("No Wi-Fi or hotspot IPv4 address yet. Connect this device to the same network as the other device.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(coordinator.localIPv4Addresses, id: \.self) { address in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: address + ":" + addressPortText)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                        Spacer(minLength: 8)
                        Button(L10n.tr("Copy")) {
                            coordinator.copyToPasteboard(address + ":" + addressPortText)
                            showCopiedHint()
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("local-play-address-copy")
                    }
                }
            }
            if let copiedHint {
                Text(copiedHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("local-play-address-copied")
            }
        } header: {
            Text("This device's address")
        } footer: {
            Text("Give this IP:port to the other device for the manual join. While a room is open the shown port is the room's real port.")
                .lineLimit(2)
        }
    }

    /// The port shown next to the addresses: the open room's real port, else the
    /// port the user configured, else the default.
    private var addressPortText: String {
        if let port = coordinator.effectivePort { return String(port) }
        if let parsed = LocalPlayPort.parse(portField), parsed != 0 { return String(parsed) }
        return String(LocalPlayPortFallback.defaultPort)
    }

    // MARK: - Host

    private var hostSection: some View {
        Section {
            TextField(L10n.tr("Room name"), text: $roomName)
                .accessibilityIdentifier("local-play-room-name-field")
            TextField(L10n.tr("Port"), text: $portField)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("local-play-port-field")
            SecureField(L10n.tr("Password (optional)"), text: $hostPassword)
                .accessibilityIdentifier("local-play-host-password")
            Button(L10n.tr("Open room")) { openRoom() }
                .disabled(sessionIsActive)
                .accessibilityIdentifier("local-play-host-button")
        } header: {
            Text("Open a room")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(LocalPlayPortFallback.hint)
                Text("The password is only an entry code for the room; it does not encrypt the connection.")
                if sessionIsActive {
                    Button(L10n.tr(leaveButtonTitle), role: .destructive) {
                        coordinator.leave()
                        validationMessage = nil
                    }
                    .accessibilityIdentifier("local-play-leave-button")
                }
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var leaveButtonTitle: String {
        coordinator.status?.role == .host ? "Close room" : "Leave room"
    }

    // MARK: - Join

    private var joinSection: some View {
        Section {
            TextField(L10n.tr("Address (IP:port)"), text: $joinAddress)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("local-play-join-address")
            SecureField(L10n.tr("Password (optional)"), text: $joinPassword)
                .accessibilityIdentifier("local-play-join-password")
            Button(L10n.tr("Join room")) { joinRoom() }
                .disabled(sessionIsActive)
                .accessibilityIdentifier("local-play-join-button")
        } header: {
            Text("Join a room")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Example: 192.168.1.11:9527. The port defaults to 9527 when omitted.")
                Text("If the devices can see each other but cannot connect, the router may isolate clients. One device can open a personal hotspot and the other can join it.")
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Error card

    private func errorSection(_ presentation: LocalPlayErrorPresentation) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(presentation.title)
                    .font(.body.weight(.semibold))
                    .accessibilityIdentifier("local-play-error-title")
                Text(presentation.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let suggestion = presentation.suggestion {
                    Text(suggestion)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-play-error-suggestion")
                }
                HStack(spacing: 16) {
                    if presentation.canRetry, coordinator.canRetry {
                        Button(L10n.tr("Retry")) { coordinator.retry() }
                            .accessibilityIdentifier("local-play-retry")
                    }
                    if presentation.showsSettingsShortcut {
                        Button(L10n.tr("Open Settings")) { openSystemSettings() }
                            .accessibilityIdentifier("local-play-error-settings")
                    }
                }
                .font(.footnote.weight(.semibold))
            }
        } header: {
            Text("Error")
        }
    }

    // MARK: - Diagnostics (diagnostic builds only)

    #if THREEDS2APPLE_DIAG_LOCAL_PLAY
    private var diagnosticsSection: some View {
        Section {
            SettingsNavigationRow(
                title: "Local Play diagnostics",
                description: "Raw status JSON, echo test and headless launch hooks.",
                identifier: "local-play-diagnostics-row"
            ) {
                LocalPlayDiagnosticsPage()
            }
        } header: {
            Text("Diagnostics")
        } footer: {
            Text("Diagnostic builds only; the product shell has no echo/raw status UI.")
                .lineLimit(2)
        }
    }
    #endif

    // MARK: - Actions

    private func prepareDefaults() {
        if nickname.isEmpty {
            nickname = coordinator.defaultNickname
        }
        if roomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            roomName = LocalPlayProtocol.defaultRoomName
        }
        if portField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            portField = String(LocalPlayPortFallback.defaultPort)
        }
    }

    private func openRoom() {
        validationMessage = nil
        guard let port = LocalPlayPort.parse(portField) else {
            validationMessage = L10n.tr("The port must be a number between 1 and 65535, or empty to pick one automatically.")
            return
        }
        let requestNickname = coordinator.nicknameForRequest(nickname)
        nickname = requestNickname
        coordinator.host(roomName: LocalPlayRoomName.normalized(roomName),
                         port: port,
                         password: hostPassword,
                         nickname: requestNickname)
    }

    private func joinRoom() {
        validationMessage = nil
        guard let endpoint = LocalPlayPortFallback.parseJoinAddress(joinAddress) else {
            validationMessage = L10n.tr("Type the host's IPv4 address and port, for example 192.168.1.11:9527.")
            return
        }
        let requestNickname = coordinator.nicknameForRequest(nickname)
        nickname = requestNickname
        coordinator.join(address: endpoint.text,
                         password: joinPassword,
                         nickname: requestNickname)
    }

    private var sessionIsActive: Bool {
        coordinator.status?.isSessionActive == true
    }

    /// Row tap / per-row Join: a password-protected room opens the inline
    /// password + Join/Cancel controls; a room without a password joins
    /// directly (the build4 T1 room used the default empty password).
    private func chooseNearbyRoom(_ room: LocalPlayNearbyRoom) {
        AppLog.log("[3ds2apple] local play: nearby room chosen %@ passwordRequired=%@",
                   room.roomName,
                   room.passwordRequired ? "1" : "0")
        if room.passwordRequired {
            selectedRoom = room
            selectedRoomPassword = ""
        } else {
            selectedRoom = nil
            selectedRoomPassword = ""
            coordinator.startAutoGuest(room: room, password: "", nickname: nickname)
        }
    }

    private func showCopiedHint() {
        copiedHint = L10n.tr("Address copied to the clipboard.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            copiedHint = nil
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
