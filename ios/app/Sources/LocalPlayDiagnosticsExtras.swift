//
//  LocalPlayDiagnosticsExtras.swift
//  3ds2apple
//
//  Diagnostic-only Local Play page (0.6.1 M1b): raw status JSON schema 2, the
//  100 x 1 KiB echo test, the member MAC/protocol fields and the -autoRoom*
//  headless hooks. The product page (LocalPlayView) never contains these
//  controls and the product shell does not compile this file.
//
//  Compiled only with THREEDS2APPLE_DIAG_LOCAL_PLAY, set by
//  scripts/build-ios-app.sh --diag-local-play (the M1c build task owns the
//  script flag; this file only consumes it). It reuses the product coordinator
//  for host/join/leave/status and adds the echo FFI + JSON readback.
//

#if THREEDS2APPLE_DIAG_LOCAL_PLAY

import Combine
import Darwin
import SwiftUI

/// The diagnostic Local Play page. Since task-34 it has no UI entry in product
/// or diagnostic builds: LocalPlayAutoPresenter presents it automatically only
/// for headless -autoRoom* runs (the shared raw-TCP/P2P hooks keep their own
/// launch arguments).
struct LocalPlayDiagnosticsPage: View {
    @ObservedObject private var coordinator = LocalPlayCoordinator.shared
    @StateObject private var lanRoute = LocalPlayLANRouteCoordinator()

    @State private var hostPort = "24873"
    @State private var hostName = "3ds2apple"
    @State private var hostPassword = ""
    @State private var joinAddress = ""
    @State private var joinPassword = ""
    @State private var nickname = ""
    @State private var errorText: String?
    /// Set once when a -autoRoom* headless run started, so the page cannot run
    /// it twice on later re-appearances.
    @State private var autoStarted = false

    /// Drains the echo mailbox and re-reads the raw status while visible.
    private let poll = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            RawTCPProbeSection()

            Section {
                if coordinator.localIPv4Addresses.isEmpty {
                    Text("No LAN IPv4 address. Connect this device to Wi-Fi or a hotspot.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(coordinator.localIPv4Addresses, id: \.self) { address in
                        Text(verbatim: address + ":" + displayPort)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                    }
                }
            } header: {
                Text("This device")
            }
            .accessibilityIdentifier("room-local-address")

            Section {
                if lanRoute.sources.isEmpty {
                    Text("No Wi-Fi IPv4 source found. Connect this device to the target Wi-Fi/hotspot first.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(lanRoute.sources) { source in
                        Text(verbatim: source.name + "  " + source.address)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    if let preferred = lanRoute.preferredSource {
                        LabeledContent("Preferred source", value: preferred.name + " " + preferred.address)
                            .accessibilityIdentifier("room-bind-source-preferred")
                    }
                }
                Button("Join room bound to Wi-Fi source") { joinBoundRoom() }
                    .accessibilityIdentifier("room-bind-source-join")
                Button("Test TCP connect (Wi-Fi source)") {
                    lanRoute.refreshSources()
                    _ = lanRoute.probeTCPConnect(address: joinAddress)
                }
                .accessibilityIdentifier("room-bind-source-probe")
                if !lanRoute.probeStatus.isEmpty {
                    Text(lanRoute.probeStatus)
                        .font(.caption)
                        .foregroundStyle(lanRoute.probeOK == true ? .green : .orange)
                        .accessibilityIdentifier("room-bind-source-probe-status")
                }
                if lanRoute.status != "idle" {
                    Text(lanRoute.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("room-bind-source-status")
                }
                if let error = lanRoute.error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("room-bind-source-error")
                }
            } header: {
                Text("Wi-Fi source route (diagnostic)")
            } footer: {
                Text("Guest only: the room client is bound to the selected Wi-Fi source address (en0 first). The host listener stays all-interfaces. Use the normal Join button for the hotspot regression.")
            }

            Section {
                NavigationLink {
                    LocalPlayP2PSpikeView()
                } label: {
                    Text("P2P spike (Network.framework peer-to-peer)")
                }
                .accessibilityIdentifier("room-p2p-spike-link")
            } header: {
                Text("P2P spike (diagnostic)")
            } footer: {
                Text("AWDL/peer-to-peer transport + loopback relay spike. Diagnostic builds only; the product shell does not compile it.")
            }

            Section {
                TextField("Room name", text: $hostName)
                TextField("Port", text: $hostPort)
                    .keyboardType(.numberPad)
                SecureField("Password (optional)", text: $hostPassword)
                Button("Open room") { openRoom() }
                    .accessibilityIdentifier("room-host-button")
            } header: {
                Text("Open a room")
            }

            Section {
                TextField("Address (IP:port)", text: $joinAddress)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Password (optional)", text: $joinPassword)
                TextField("Nickname", text: $nickname)
                    .textInputAutocapitalization(.never)
                Button("Join room") { joinRoom() }
                    .accessibilityIdentifier("room-join-button")
            } header: {
                Text("Join a room")
            }

            Section {
                statusRows
            } header: {
                Text("Status")
            }

            Section {
                Button("Send 100 x 1 KiB") { runEcho() }
                    .disabled(!roomIsUp)
                    .accessibilityIdentifier("room-echo-run")
                echoRows
            } header: {
                Text("Echo test")
            } footer: {
                Text("Run it on both devices after they are in the same room; each device sends 100 messages of 1 KiB and verifies what arrives.")
            }

            Section {
                if let raw = coordinator.lastRawStatusJSON, !raw.isEmpty {
                    Text(verbatim: raw)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .accessibilityIdentifier("room-raw-status")
                } else {
                    Text("No status yet.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Raw status JSON")
            }

            if let errorText {
                Section {
                    Text(errorText)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("room-error")
                }
            }

            Section {
                Button("Leave room", role: .destructive) {
                    lanRoute.stop()
                    coordinator.leave()
                    errorText = nil
                    refresh()
                }
                .accessibilityIdentifier("room-leave-button")
            }
        }
        .navigationTitle("Local Play (diagnostic)")
        .onAppear {
            if nickname.isEmpty { nickname = coordinator.defaultNickname }
            coordinator.start()
            lanRoute.refreshSources()
            refresh()
            startAutoRunIfRequested()
        }
        .onDisappear {
            lanRoute.stop()
            coordinator.stop()
        }
        .onReceive(poll) { _ in
            LocalPlayRuntime.pollEcho()
            refresh()
        }
    }

    /// "24873", or the room's real port once it is open.
    private var displayPort: String {
        if let port = coordinator.effectivePort { return String(port) }
        return hostPort
    }

    private var roomIsUp: Bool {
        coordinator.status?.isRoomUp == true
    }

    @ViewBuilder
    private var statusRows: some View {
        if let status = coordinator.status {
            LabeledContent("State", value: status.state.rawValue)
                .accessibilityIdentifier("room-status-state")
            if let role = status.role {
                LabeledContent("Role", value: role.rawValue)
            }
            if let room = status.room {
                LabeledContent("Room", value: room.name)
                LabeledContent("Protocol", value: String(room.protocolVersion ?? 0))
                    .accessibilityIdentifier("room-protocol")
                LabeledContent("Password", value: room.requiresPassword ? "required" : "not required")
            }
            if !status.address.isEmpty {
                LabeledContent("Address", value: status.address)
            } else if let port = status.roomPort {
                LabeledContent("Port", value: String(port))
            }
            if status.elapsedMs > 0 {
                LabeledContent("Elapsed", value: String(status.elapsedMs) + " ms")
            }
            if status.members.isEmpty {
                Text("No one in the room yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(status.members) { member in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.nickname)
                        if let mac = member.mac, !mac.isEmpty {
                            Text(mac)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("room-member-" + (member.mac ?? member.nickname))
                }
            }
            if let message = status.error?.message, !message.isEmpty {
                Text(message)
                    .foregroundStyle(.red)
            }
        } else {
            Text("No status yet.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var echoRows: some View {
        if let echo = coordinator.status?.echo {
            LabeledContent("Sent", value: String(echo.sent ?? 0))
            LabeledContent("Received", value: String(echo.received ?? 0))
            LabeledContent("Verified", value: String(echo.verified ?? 0))
                .accessibilityIdentifier("room-echo-verified")
            LabeledContent("Bytes", value: String(echo.bytes ?? 0))
            if (echo.sent ?? 0) > 0 && (echo.verified ?? 0) >= (echo.sent ?? 0) {
                Label("Echo test passed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("room-echo-passed")
            }
        }
    }

    private func refresh() {
        coordinator.refresh()
        if let status = coordinator.status, status.isFailed {
            let message = status.error?.message ?? ""
            errorText = message.isEmpty ? "Local Play request failed." : message
        } else {
            errorText = nil
        }
    }

    private func openRoom() {
        let port = UInt16(hostPort) ?? 24873
        coordinator.host(roomName: LocalPlayRoomName.normalized(hostName),
                         port: port,
                         password: hostPassword,
                         nickname: nicknameOrDefault())
        refresh()
    }

    private func joinRoom() {
        let address = joinAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            errorText = L10n.tr("Type the other device's address (IP:port).")
            return
        }
        coordinator.join(address: address,
                         password: joinPassword,
                         nickname: nicknameOrDefault())
        refresh()
    }

    private func joinBoundRoom() {
        let address = joinAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            errorText = "Type the other device's IPv4:port first."
            return
        }
        lanRoute.refreshSources()
        lanRoute.joinBound(address: address,
                           password: joinPassword,
                           nickname: nicknameOrDefault())
        refresh()
    }

    private func nicknameOrDefault() -> String {
        coordinator.nicknameForRequest(nickname)
    }

    private func runEcho(count: UInt32 = 100, bytes: UInt32 = 1024) {
        errorText = LocalPlayRuntime.sendEcho(count: count, bytes: bytes)
        refresh()
    }

    // MARK: - Headless auto run (diag builds, task-20 Simulator hooks)

    /// Starts the -autoRoomHost / -autoRoomJoin / -autoRoomEcho run once. The
    /// result goes to Documents/LocalPlayAutoResult-<role>.json for the host
    /// side to read back; the page stays on screen for the screenshot.
    private func startAutoRunIfRequested() {
        guard !autoStarted, let request = LocalPlayAutoLaunch.request else { return }
        autoStarted = true
        print("LocalPlayAuto: starting \(request.roleName) run (echo \(request.echoCount))")
        Task { @MainActor in
            switch request.role {
            case .host(let port):
                hostPort = String(port)
                openRoom()
            case .join(let address):
                joinAddress = address
                if request.bindSource != nil {
                    lanRoute.refreshSources()
                    lanRoute.joinBound(address: address,
                                       password: joinPassword,
                                       nickname: nicknameOrDefault())
                } else {
                    joinRoom()
                }
            }

            let roomUp = await waitForRoomUp(seconds: 8)
            var payload: [String: Any] = [
                "role": request.roleName,
                "roomUp": roomUp,
                "echoCount": Int(request.echoCount),
                "startedAt": ISO8601DateFormatter().string(from: Date()),
            ]
            if let bindSource = request.bindSource {
                payload["bindSource"] = bindSource
                payload["wifiSource"] = lanRoute.preferredSource?.address ?? ""
                payload["tcpProbeOK"] = lanRoute.probeOK ?? false
                payload["tcpProbeStatus"] = lanRoute.probeStatus
                payload["lanRouteStatus"] = lanRoute.status
                payload["lanRouteError"] = lanRoute.error ?? ""
            }
            var echoOK = false
            if roomUp && request.echoCount > 0 {
                // T2 timing fix: the host used to send as soon as its own
                // room was up (members==1), so the guest joined after the run
                // had finished and received nothing. Wait for the guest for a
                // short bounded time, then fall back to sending anyway (and
                // record the member count so the result distinguishes a
                // one-way run from a real echo run).
                var waitedForGuest = false
                var waitedSeconds: TimeInterval = 0
                if case .host = request.role {
                    // T2 build8: a 3 s budget expired before the guest finished
                    // its own join/election path (membersAtSend=1), so the host
                    // echoed into an empty room. Wait for members>=2 for up to
                    // 30 s (bounded by the request timeout), polling every
                    // 200 ms; only send after that or after the deadline.
                    let waitBudget = min(max(request.timeout, 20), 30)
                    print("LocalPlayAuto: host waiting for members>=2 (budget \(waitBudget)s) before echo")
                    let waitStarted = Date()
                    waitedForGuest = await waitForMembers(atLeast: 2, seconds: waitBudget)
                    waitedSeconds = Date().timeIntervalSince(waitStarted)
                    print("LocalPlayAuto: host member wait done members>=2=\(waitedForGuest) waited=\(waitedSeconds)s")
                }
                let membersAtSend = coordinator.status?.members.count ?? 0
                runEcho(count: request.echoCount)
                echoOK = await waitForEcho(verified: request.echoCount, seconds: request.timeout)
                payload["echoOK"] = echoOK
                payload["waitedForGuest"] = waitedForGuest
                payload["waitedSeconds"] = waitedSeconds
                payload["membersAtSend"] = membersAtSend
            } else {
                payload["echoOK"] = request.echoCount == 0
            }
            refresh()
            if let status = coordinator.status {
                payload["state"] = status.state.rawValue
                payload["room"] = status.room?.name ?? ""
                payload["address"] = status.address
                payload["port"] = Int(status.roomPort ?? 0)
                payload["sent"] = Int(status.echo?.sent ?? 0)
                payload["received"] = Int(status.echo?.received ?? 0)
                payload["verified"] = Int(status.echo?.verified ?? 0)
                payload["bytes"] = Int(status.echo?.bytes ?? 0)
                payload["members"] = status.members.count
                let received = Int(status.echo?.received ?? 0)
                let verified = Int(status.echo?.verified ?? 0)
                payload["bidirectional"] = received >= Int(request.echoCount)
                    && verified >= Int(request.echoCount)
                payload["error"] = status.error?.message ?? ""
            }
            payload["endedAt"] = ISO8601DateFormatter().string(from: Date())
            LocalPlayAutoLaunch.writeResult(role: request.role, payload: payload)
            print("LocalPlayAuto: done \(payload)")
        }
    }

    @MainActor
    private func waitForRoomUp(seconds: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            refresh()
            if roomIsUp { return true }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        refresh()
        return roomIsUp
    }

    @MainActor
    private func waitForMembers(atLeast: Int, seconds: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            refresh()
            if (coordinator.status?.members.count ?? 0) >= atLeast {
                return true
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        refresh()
        return (coordinator.status?.members.count ?? 0) >= atLeast
    }

    @MainActor
    private func waitForEcho(verified: UInt32, seconds: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            LocalPlayRuntime.pollEcho()
            refresh()
            if let echo = coordinator.status?.echo, (echo.verified ?? 0) >= verified {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        LocalPlayRuntime.pollEcho()
        refresh()
        guard let echo = coordinator.status?.echo else { return false }
        return (echo.verified ?? 0) >= verified
    }
}


// MARK: - Raw TCP probe (diag-only; task-72)

/// POSIX TCP server/client independent of the room/relay, so the QA matrix can
/// distinguish "network blocks the path" from "our relay/implementation has a
/// bug" (user asked for an independent TCP client). All code is diag-gated.
struct RawTCPProbeResult: Encodable {
    let mode: String
    let target: String
    let bindMode: String
    let boundLocal: String
    let peer: String
    let connected: Bool
    let elapsedMs: Int
    let errno: Int32
    let errnoText: String
    let sentBytes: Int
    let receivedBytes: Int
    let patternMatch: Bool
    let error: String
}

final class RawTCPProbeRuntime: ObservableObject {
    static let shared = RawTCPProbeRuntime()
    @Published private(set) var serverRunning = false
    @Published private(set) var log = ""
    private var listenFD: Int32 = -1
    private var acceptCount = 0
    private var autoStarted = false

    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            let stamp = ISO8601DateFormatter().string(from: Date())
            self.log = self.log + "[" + stamp + "] " + line + "\n"
        }
    }

    static func parseTarget(_ raw: String) -> (String, UInt16)? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 2, let port = UInt16(parts[1]), port > 0 else { return nil }
        let host = String(parts[0])
        guard LocalPlayInterfaceSelection.isValidIPv4(host) else { return nil }
        return (host, port)
    }

    static func sockaddrIPv4(_ host: String, _ port: UInt16) -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, host, &addr.sin_addr)
        return addr
    }

    static func name(for fd: Int32, peer: Bool) -> String {
        var storage = sockaddr_storage()
        var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let result = withUnsafeMutablePointer(to: &storage) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                peer ? getpeername(fd, $0, &length) : getsockname(fd, $0, &length)
            }
        }
        guard result == 0 else { return "errno=\(errno)" }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        var service = [CChar](repeating: 0, count: Int(NI_MAXSERV))
        let info = withUnsafePointer(to: &storage) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, length, &host, socklen_t(host.count), &service, socklen_t(service.count),
                            NI_NUMERICHOST | NI_NUMERICSERV)
            }
        }
        guard info == 0 else { return "errno=\(errno)" }
        return String(cString: host) + ":" + String(cString: service)
    }

    static func chosenLocalAddress(_ bindMode: String) -> String? {
        let interfaces = LocalPlayInterfaceSelection.currentInterfaces()
        let usable = interfaces.filter { LocalPlayInterfaceSelection.isUsable($0) }
        switch bindMode {
        case "en0": return usable.first { $0.name == "en0" }?.address
        case "bridge": return usable.first { $0.name.hasPrefix("bridge") }?.address
        default: return usable.sorted { LocalPlayInterfaceSelection.rank($0) < LocalPlayInterfaceSelection.rank($1) }.first?.address
        }
    }

    func startServer(portText: String) {
        guard let port = UInt16(portText), port > 0 else {
            appendLog("server: invalid port")
            return
        }
        guard !serverRunning else { appendLog("server already running"); return }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { appendLog("server: socket errno=\(errno)"); return }
        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var addr = Self.sockaddrIPv4("0.0.0.0", port)
        let bindResult = withUnsafePointer(to: &addr) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(fd, 4) == 0 else {
            appendLog("server: bind/listen errno=\(errno)")
            close(fd)
            return
        }
        listenFD = fd
        serverRunning = true
        appendLog("server listening local=\(Self.name(for: fd, peer: false))")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            while self.serverRunning {
                var peerAddr = sockaddr_storage()
                var peerLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let client = withUnsafeMutablePointer(to: &peerAddr) { pointer -> Int32 in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { accept(fd, $0, &peerLength) }
                }
                guard client >= 0 else {
                    if self.serverRunning { self.appendLog("server: accept errno=\(errno)") }
                    break
                }
                self.acceptCount += 1
                let peer = Self.name(for: client, peer: true)
                self.appendLog("server: accepted #\(self.acceptCount) peer=\(peer)")
                var total = 0
                var buffer = [UInt8](repeating: 0, count: 1024)
                while true {
                    let count = recv(client, &buffer, buffer.count, 0)
                    if count <= 0 { break }
                    total += count
                    _ = send(client, buffer, count, 0)
                }
                self.appendLog("server: connection closed bytes=\(total)")
                close(client)
            }
            self.appendLog("server: stopped acceptCount=\(self.acceptCount)")
        }
    }

    func stopServer() {
        guard serverRunning else { return }
        serverRunning = false
        if listenFD >= 0 {
            close(listenFD)
            listenFD = -1
        }
        appendLog("server: stop requested")
    }

    func runClient(targetText: String, bindMode: String) {
        guard let (host, port) = Self.parseTarget(targetText) else {
            appendLog("client: invalid target '\(targetText)'")
            return
        }
        appendLog("client: target=\(host):\(port) bind=\(bindMode)")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let started = Date()
            let fd = socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { self.finishClient("socket errno=\(errno)", err: errno, started: started, bound: "", peer: "", connected: false, sent: 0, received: 0, match: false); close(fd); return }
            var bound = ""
            if bindMode != "unbound", let local = Self.chosenLocalAddress(bindMode) {
                var localAddr = Self.sockaddrIPv4(local, 0)
                let result = withUnsafePointer(to: &localAddr) { pointer -> Int32 in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
                if result != 0 {
                    self.finishClient("bind(\(local)) errno=\(errno)", err: errno, started: started, bound: local, peer: "", connected: false, sent: 0, received: 0, match: false)
                    close(fd)
                    return
                }
                bound = local
            }
            let flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
            var addr = Self.sockaddrIPv4(host, port)
            let connectResult = withUnsafePointer(to: &addr) { pointer -> Int32 in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            var err: Int32 = 0
            var connected = false
            if connectResult == 0 {
                connected = true
            } else if errno == EINPROGRESS {
                var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let pollResult = poll(&pfd, 1, 5000)
                var soError: Int32 = 0
                var errorLength = socklen_t(MemoryLayout<Int32>.size)
                getsockopt(fd, SOL_SOCKET, SO_ERROR, &soError, &errorLength)
                connected = pollResult > 0 && soError == 0
                err = pollResult > 0 ? soError : ETIMEDOUT
            } else {
                err = errno
            }
            let peer = Self.name(for: fd, peer: true)
            let localName = Self.name(for: fd, peer: false)
            guard connected else {
                self.finishClient("connect failed errno=\(err) (\(String(cString: strerror(err))))", err: err, started: started, bound: bound, peer: peer, connected: false, sent: 0, received: 0, match: false)
                close(fd)
                return
            }
            let pattern = (0..<64).map { UInt8($0 % 251) }
            let sent = pattern.withUnsafeBytes { send(fd, $0.baseAddress, pattern.count, 0) }
            var received = [UInt8](repeating: 0, count: 64)
            var receivedTotal = 0
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let deadline = Date().addingTimeInterval(5)
            while receivedTotal < 64, Date() < deadline {
                let pollResult = poll(&pfd, 1, 1000)
                if pollResult > 0 {
                    let count = recv(fd, &received, 64, 0)
                    if count > 0 { receivedTotal += count } else { break }
                }
            }
            let match = receivedTotal == sent && Array(received.prefix(64)) == pattern
            close(fd)
            self.finishClient("connect ok local=\(localName) peer=\(peer) bound=\(bound) sent=\(sent) received=\(receivedTotal) match=\(match)",
                              err: 0, started: started, bound: bound, peer: peer, connected: true,
                              sent: sent, received: receivedTotal, match: match)
        }
    }

    private func finishClient(_ message: String, err: Int32, started: Date, bound: String, peer: String,
                              connected: Bool, sent: Int, received: Int, match: Bool) {
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        appendLog("client: \(message) elapsedMs=\(elapsed)")
        let result = RawTCPProbeResult(mode: "client", target: "", bindMode: bound.isEmpty ? "unbound" : "bound",
                                       boundLocal: bound, peer: peer, connected: connected,
                                       elapsedMs: elapsed, errno: err, errnoText: String(cString: strerror(err)),
                                       sentBytes: sent, receivedBytes: received, patternMatch: match, error: connected ? "" : message)
        Self.writeJSON(result, name: "TCPProbeResult-client.json")
    }

    static func writeJSON(_ result: RawTCPProbeResult, name: String) {
        guard let data = try? JSONEncoder().encode(result) else { return }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
        try? data.write(to: url)
    }

    func startAutoRunIfRequested() {
        guard !autoStarted else { return }
        autoStarted = true
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "-tcpProbeServer"), index + 1 < args.count {
            appendLog("auto: tcpProbeServer \(args[index + 1])")
            startServer(portText: args[index + 1])
        }
        if let index = args.firstIndex(of: "-tcpProbeClient"), index + 1 < args.count {
            let bindMode = args.firstIndex(of: "-tcpProbeBind").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "unbound"
            appendLog("auto: tcpProbeClient \(args[index + 1]) bind=\(bindMode)")
            runClient(targetText: args[index + 1], bindMode: bindMode)
        }
    }
}

/// Raw TCP server/client controls for the diagnostic page only (product page
/// and product shell never compile this file).
struct RawTCPProbeSection: View {
    @ObservedObject private var probe = RawTCPProbeRuntime.shared
    @State private var serverPort = "9527"
    @State private var target = ""
    @State private var bindMode = "unbound"

    var body: some View {
        Section {
            TextField("Server port", text: $serverPort)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("rawtcp-server-port")
            HStack(spacing: 16) {
                Button("Start server") { probe.startServer(portText: serverPort) }
                    .disabled(probe.serverRunning)
                    .accessibilityIdentifier("rawtcp-server-start")
                Button("Stop server", role: .destructive) { probe.stopServer() }
                    .disabled(!probe.serverRunning)
                    .accessibilityIdentifier("rawtcp-server-stop")
            }
            TextField("Target IP:port", text: $target)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("rawtcp-client-target")
            Picker("Bind", selection: $bindMode) {
                Text("unbound").tag("unbound")
                Text("auto").tag("auto")
                Text("en0").tag("en0")
                Text("bridge").tag("bridge")
            }
            .accessibilityIdentifier("rawtcp-client-bind")
            Button("Run client") { probe.runClient(targetText: target, bindMode: bindMode) }
                .accessibilityIdentifier("rawtcp-client-run")
            Text(verbatim: probe.log)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .accessibilityIdentifier("rawtcp-log")
        } header: {
            Text("Raw TCP probe (diagnostic)")
        } footer: {
            Text("POSIX TCP echo independent of the room/relay: starts a 0.0.0.0 server or runs an unbound (OS route) / source-bound client, sends 64 B and reads it back. Results in Documents/TCPProbeResult-*.json; auto flags: -tcpProbeServer <port>, -tcpProbeClient <ip:port> [-tcpProbeBind en0|bridge|auto].")
                .lineLimit(3)
        }
        .onAppear { probe.startAutoRunIfRequested() }
    }
}
#endif
