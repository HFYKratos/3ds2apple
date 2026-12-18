//
//  LocalPlayView.swift
//  3ds2apple
//
//  Settings -> Local Play (Experimental) product page (0.6.1; redesigned in
//  task-34, simplified in task-44). The page uses the automatic discovery/relay
//  flow only — there is no manual IP:port entry, no port field, no nickname row
//  and no Notes section (the page title keeps "Experimental"):
//
//    1. Current room (always at the top): a neutral "Not in a room" row, or the
//       live status (relay role), room name, members with the Joined X/8
//       capacity row and the Leave control; the error card with Retry sits
//       right below it.
//    2. Create a room: room name, optional password and Start Local Play. The
//       nickname is always the System user name internally (no UI row); the
//       footer only says the room starts on this device. 0.6.2-beta2 (task-101):
//       the whole section is hidden while any live room/auto flow/relay is
//       active; the Current room card keeps Close/Leave and the section returns
//       after leaving. Nearby rooms and permission stay visible.
//    3. Nearby rooms: host candidates discovered over Bonjour; each row shows
//       the active host's member count Joined X/8 (TXT mem/cap). A full room
//       (X == capacity) is marked Full and cannot be tapped; Refresh reloads.
//    4. Local network permission: checking / granted / denied / unknown with
//       the settings shortcut and re-check.
//
//  The room port (9527 with the busy fallback) and the duplicate-nickname
//  4-hex suffix are internal automatic behaviour: the page never shows ports or
//  copies addresses. Local Play diagnostics exist only in diagnostic builds and
//  are presented automatically for headless -autoRoom* runs; they have no UI
//  entry from this page.
//

import Combine
import SwiftUI
import UIKit

/// The product Local Play page.
struct LocalPlayView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var coordinator = LocalPlayCoordinator.shared

    /// Automatic discovery/relay flow form state (task-48).
    @State private var autoRoomName = LocalPlayProtocol.defaultRoomName
    @State private var autoPassword = ""
    @State private var selectedRoom: LocalPlayNearbyRoom?
    @State private var selectedRoomPassword = ""

    var body: some View {
        // task-101: in a live room (auto flow/relay/manual session) the whole
        // Create a room section is hidden; the Current room card keeps the
        // Close/Leave action, and leaving makes the section reappear.
        let showsCreateRoom = LocalPlayPageVisibility.showsCreateRoom(
            isAutoActive: coordinator.isAutoActive,
            relayRunning: coordinator.relayStatus?.running == true,
            sessionActive: coordinator.status?.isSessionActive == true
        )
        SettingsPageScaffold(title: "Local Play (Experimental)") {
            if coordinator.needsPurposeExplanation {
                purposeSection
            } else {
                currentRoomSection
                if let presentation = coordinator.activeErrorPresentation {
                    errorSection(presentation)
                }
                if showsCreateRoom {
                    createRoomSection
                }
                nearbyRoomsSection
                permissionSection
            }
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

    // MARK: - Current room (top of the page)

    /// Prominent, top-of-page room state and Leave control. Without a room it
    /// stays as a compact "Not in a room" row so the status is always the first
    /// thing the user sees; a background return shows its launch notice here.
    private var currentRoomSection: some View {
        Section {
            if let notice = coordinator.launchNotice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("local-play-launch-notice")
            }
            SettingsInfoRow(title: "Status", value: currentStatusText)
                .accessibilityIdentifier("local-play-current-room-status")
            if coordinator.hasActiveLocalPlay {
                if let room = coordinator.status?.room?.name, !room.isEmpty {
                    SettingsInfoRow(title: "Room", value: room)
                        .accessibilityIdentifier("local-play-current-room-name")
                }
                if let message = coordinator.autoMessage,
                   !message.isEmpty,
                   message != currentStatusText {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("local-play-auto-message")
                }
                memberRows
                Button(leaveButtonTitle, role: .destructive) {
                    leaveRoom()
                }
                .accessibilityIdentifier("local-play-current-room-leave")
            }
        } header: {
            Text(LocalPlayDiscoveryCopy.currentRoomTitle)
        } footer: {
            if !coordinator.hasActiveLocalPlay {
                Text(LocalPlayDiscoveryCopy.currentRoomEmptyHint)
                    .lineLimit(2)
            }
        }
    }

    /// One status line for the Current room card: the automatic relay phase
    /// while the auto flow owns the session, else the diagnostic manual room
    /// state, else "Not in a room".
    private var currentStatusText: String {
        if let role = coordinator.autoRelayRoleText { return role }
        if coordinator.hasActiveLocalPlay { return statusText }
        return L10n.tr("Not in a room")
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

    @ViewBuilder
    private var memberRows: some View {
        if let roomStatus = coordinator.status, roomStatus.isRoomUp {
            let nicknames = roomStatus.memberNicknames
            let memberCount = roomStatus.members.count
            let capacity = roomStatus.memberCapacity
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Members")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(LocalPlayDiscoveryCopy.joinedCountText(memberCount: memberCount,
                                                               capacity: capacity))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("local-play-capacity")
                }
                if nicknames.isEmpty {
                    Text("No other device in the room yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(nicknames, id: \.self) { nickname in
                        Text(nickname)
                            .font(.body)
                            .accessibilityIdentifier("local-play-member")
                    }
                }
            }
            // QA task-47 O-1: without an accessibility container SwiftUI
            // propagates local-play-members to each child Text and hides
            // local-play-capacity/local-play-member in the WDA tree. Expose
            // the children while keeping the container identifier.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("local-play-members")
        }
    }

    // MARK: - Create a room

    /// Hidden while a room/auto flow/relay is live (task-101); only the Current
    /// room card's Close/Leave is shown then. The defensive blocked hint/leave
    /// below therefore only matters if a live state arrives between render and
    /// tap; the normal in-room path never renders this section's IDs.
    private var createRoomSection: some View {
        Section {
            TextField(L10n.tr("Room name"), text: $autoRoomName)
                .accessibilityIdentifier("local-play-auto-room-name")
            SecureField(L10n.tr("Password (optional)"), text: $autoPassword)
                .accessibilityIdentifier("local-play-auto-password")
            Button(LocalPlayDiscoveryCopy.startLocalPlay) {
                coordinator.startAutoHost(roomName: autoRoomName, password: autoPassword)
            }
            // task-114: only an actually live room blocks Start. A stale
            // roomLost/failed auto flow is cleared inside startAutoHost, and
            // the Current room card offers Leave for a live room.
            .disabled(!coordinator.canStartAuto)
            .accessibilityIdentifier("local-play-auto-start")
        } header: {
            // task-101: stable marker for QA to assert the whole section is
            // hidden in-room / present after leaving; child field IDs stay
            // local-play-auto-* so existing idle-flow selectors keep working.
            Text("Create a room")
                .accessibilityIdentifier("local-play-create-room")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(LocalPlayDiscoveryCopy.startHint)
                if !coordinator.canStartAuto {
                    Text(LocalPlayDiscoveryCopy.alreadyInRoomHint)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("local-play-auto-start-blocked")
                    // Keep the legacy auto-flow Leave id on the contextual
                    // Leave action (QA scripts detect it as a room marker).
                    Button(leaveButtonTitle) {
                        leaveRoom()
                    }
                    .font(.footnote.weight(.semibold))
                    .accessibilityIdentifier("local-play-auto-leave")
                }
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Nearby rooms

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
                                HStack(spacing: 6) {
                                    Text(LocalPlayDiscoveryCopy.hostNickname(room.hostNickname))
                                    Text("·")
                                    Text(LocalPlayDiscoveryCopy.joinedCountText(memberCount: room.memberCount,
                                                                               capacity: room.capacity))
                                        .accessibilityIdentifier("local-play-nearby-capacity-\(room.id)")
                                }
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if room.passwordRequired {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.secondary)
                            }
                            if room.isFull {
                                Text(LocalPlayDiscoveryCopy.fullBadge)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                                    .accessibilityIdentifier("local-play-nearby-full-\(room.id)")
                            } else {
                                if room.isActive {
                                    Text("Active")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                                Text(LocalPlayDiscoveryCopy.joinSelected)
                                    .font(.footnote.weight(.semibold))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(!coordinator.canStartAuto || room.isFull)
                    .accessibilityIdentifier("local-play-nearby-join-\(room.id)")
                }
            }
            if let room = selectedRoom {
                SecureField(LocalPlayDiscoveryCopy.passwordField, text: $selectedRoomPassword)
                    .accessibilityIdentifier("local-play-nearby-password")
                    .contentShape(Rectangle())
                HStack(spacing: 16) {
                    Button(LocalPlayDiscoveryCopy.joinSelected) {
                        guard !room.isFull else { return }
                        coordinator.startAutoGuest(room: room, password: selectedRoomPassword)
                        selectedRoom = nil
                        selectedRoomPassword = ""
                    }
                    .disabled(!coordinator.canStartAuto || room.isFull)
                    .accessibilityIdentifier("local-play-nearby-join-password")
                    Button(LocalPlayDiscoveryCopy.cancel) {
                        selectedRoom = nil
                        selectedRoomPassword = ""
                        coordinator.dismissClientError()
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

    // MARK: - Local network permission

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
            Text(LocalPlayDiscoveryCopy.permissionFooter)
                .lineLimit(2)
        }
    }

    /// The attention card for the not-confirmed states. "Unknown" never claims
    /// access is allowed; it still lets the user try a room and points at the
    /// system permission path.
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

    // MARK: - Actions

    private func prepareDefaults() {
        if autoRoomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            autoRoomName = LocalPlayProtocol.defaultRoomName
        }
    }

    private var leaveButtonTitle: String {
        LocalPlayDiscoveryCopy.leaveButtonTitle(isHost: coordinator.isRoomHost)
    }

    private func leaveRoom() {
        coordinator.leave()
        selectedRoom = nil
        selectedRoomPassword = ""
    }

    /// Row tap / per-row Join: a password-protected room opens the inline
    /// password + Join/Cancel controls; a room without a password joins
    /// directly (the build4 T1 room used the default empty password).
    private func chooseNearbyRoom(_ room: LocalPlayNearbyRoom) {
        AppLog.log("[3ds2apple] local play: nearby room chosen %@ passwordRequired=%@ joined=%ld/%ld full=%@",
                   room.roomName,
                   room.passwordRequired ? "1" : "0",
                   Int(room.memberCount),
                   Int(room.capacity),
                   room.isFull ? "1" : "0")
        guard !room.isFull else { return }
        coordinator.dismissClientError()
        if room.passwordRequired {
            selectedRoom = room
            selectedRoomPassword = ""
        } else {
            selectedRoom = nil
            selectedRoomPassword = ""
            coordinator.startAutoGuest(room: room, password: "")
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
