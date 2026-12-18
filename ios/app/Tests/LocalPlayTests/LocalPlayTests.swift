//
//  LocalPlayTests.swift
//  Local Play model/error-message unit tests (Foundation-only, host runnable).
//
//  Covers the frozen schema-2 status contract (design section 5.2), the input
//  parsing the product page relies on (room name, System-user-name nickname and
//  4-hex duplicate suffix, automatic port fallback, IPv4 syntax for diagnostics)
//  and the error/permission/discovery copy mapping. The coordinator
//  (Network/UIKit/FFI) and the SwiftUI pages are validated by the 0.6.1 shell
//  build on the macOS VM, not by these tests.
//

import Foundation

// MARK: - Status decoding

func runStatusDecodingTests() {
    tests.test("a complete schema-2 status document decodes") {
        let status = LocalPlayStatus.decode(json: LocalPlayFixtures.statusJSON())
        let value = tests.expectNotNil(status)
        guard let value else { return }
        tests.expectEqual(value.schema, 2)
        tests.expectEqual(value.state, .connected)
        tests.expectEqual(value.role, .guest)
        tests.expectEqual(value.room?.name ?? "", "3ds2apple")
        tests.expectEqual(value.room?.port ?? -1, 24873)
        tests.expectEqual(value.room?.protocolVersion ?? -1, 1)
        tests.expectEqual(value.room?.requiresPassword ?? true, false)
        tests.expectEqual(value.roomPort ?? 0, 24873)
        tests.expectEqual(value.address, "192.168.1.11:24873")
        tests.expectEqual(value.memberNicknames, ["host"])
        tests.expectEqual(value.members.count, 1)
        tests.expectEqual(value.members.first?.mac ?? "", "02:5A:4B:00:00:01")
        tests.expect(!value.isFailed, "a connected room is not a failure")
        tests.expectEqual(value.elapsedMs, 0)
    }

    tests.test("a hosting document with a password requirement decodes") {
        let json = LocalPlayFixtures.statusJSON(state: "hosting",
                                                role: "host",
                                                roomName: "My Room",
                                                port: 25000,
                                                passwordRequired: true,
                                                members: "[]")
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.state ?? .off, .hosting)
        tests.expectEqual(value?.role ?? .host, .host)
        tests.expectEqual(value?.room?.name ?? "", "My Room")
        tests.expectEqual(value?.roomPort ?? 0, 25000)
        tests.expect(value?.room?.requiresPassword == true, "password required")
        tests.expect(value?.isRoomUp == true, "hosting counts as a room being up")
        tests.expectEqual(value?.memberNicknames ?? [], [])
    }

    tests.test("every structured error kind decodes on a failed document") {
        let kinds: [LocalPlayErrorKind] = [
            .permissionDenied, .unreachable, .timeout, .refusedVersion,
            .refusedPassword, .refusedFull, .refusedNickname, .badAddress,
            .portInUse, .roomLost, .internalError,
        ]
        for kind in kinds {
            let json = LocalPlayFixtures.statusJSON(state: "failed",
                                                    errorKind: kind.rawValue,
                                                    errorMessage: "raw runtime text")
            let value = tests.expectNotNil(LocalPlayStatus.decode(json: json), kind.rawValue)
            tests.expectEqual(value?.failureKind ?? LocalPlayErrorKind.none, kind, "failed kind \(kind.rawValue)")
            tests.expect(value?.isFailed == true, "failed state is a failure")
            tests.expect(value?.isRoomUp == false, "failed state is not a room")
            tests.expectEqual(value?.error?.message ?? "", "raw runtime text")
        }
    }

    tests.test("roomLost decodes as its own state and kind") {
        let json = LocalPlayFixtures.statusJSON(state: "roomLost",
                                                errorKind: "roomLost",
                                                errorMessage: "host left")
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.state ?? .off, .roomLost)
        tests.expectEqual(value?.failureKind ?? LocalPlayErrorKind.none, .roomLost)
        tests.expect(value?.isFailed == true, "roomLost is a failure card")
    }

    tests.test("the neutral off document decodes") {
        let json = """
        {"schema":2,"state":"off"}
        """
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.state ?? .off, .off)
        tests.expectNil(value?.role)
        tests.expectNil(value?.room)
        tests.expectEqual(value?.address ?? "", "")
        tests.expectEqual(value?.members ?? [], [])
        tests.expectNil(value?.error)
        tests.expectNil(value?.echo)
        tests.expect(value?.isRoomUp == false, "off is not a room")
        tests.expect(value?.isFailed == false, "off is not a failure")
    }

    tests.test("a null room, error and members decode to nil/empty") {
        let json = """
        {"schema":2,"state":"off","role":null,"room":null,"address":"","members":null,"error":null,"elapsedMs":0,"echo":null}
        """
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectNil(value?.room)
        tests.expectNil(value?.error)
        tests.expectEqual(value?.members ?? [], [])
        tests.expectNil(value?.echo)
    }

    tests.test("an unknown state decodes as off") {
        let json = LocalPlayFixtures.statusJSON(state: "somethingNew")
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.state ?? .off, .off)
    }

    tests.test("an unknown error kind decodes as the internal fallback") {
        let json = LocalPlayFixtures.statusJSON(state: "failed", errorKind: "futureKind")
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.state ?? .off, .failed)
        tests.expectEqual(value?.failureKind ?? LocalPlayErrorKind.none, .internalError)
    }

    tests.test("the schema's none role decodes while no room exists") {
        let json = """
        {"schema":2,"state":"off","role":"none","room":{"name":"","port":0,"protocol":1,"passwordRequired":false},"address":"","members":[],"error":{"kind":"none","message":""},"elapsedMs":0,"echo":{"sent":0,"received":0,"verified":0,"bytes":0}}
        """
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(value?.role ?? LocalPlayRole.host, LocalPlayRole.none)
        tests.expectEqual(value?.state ?? .failed, .off)
        tests.expectNil(value?.roomPort)
        tests.expectEqual(value?.address ?? "x", "")
    }

    tests.test("an error.kind of none is not a failure kind") {
        let json = LocalPlayFixtures.statusJSON(state: "connected", errorKind: "none")
        let value = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectNil(value?.failureKind)
        tests.expectNil(value?.error?.failureKind)
    }

    tests.test("malformed documents are nil, not a crash") {
        tests.expectNil(LocalPlayStatus.decode(json: "not json"))
        tests.expectNil(LocalPlayStatus.decode(json: "[]"))
        tests.expectNil(LocalPlayStatus.decode(pointer: nil))
        // A JSON object with no known keys is tolerated (lenient decode: off).
        tests.expectEqual(LocalPlayStatus.decode(json: "{}")?.state ?? .failed, .off)
    }

    tests.test("the C-string decode path works for the FFI pointer") {
        let json = LocalPlayFixtures.statusJSON(state: "hosting", role: "host", members: "[]")
        let value = json.withCString { LocalPlayStatus.decode(pointer: $0) }
        tests.expectNotNil(value)
        tests.expectEqual(value?.state ?? .off, .hosting)
    }

    tests.test("the static off document is neutral") {
        let value = LocalPlayStatus.off
        tests.expectEqual(value.state, .off)
        tests.expectEqual(value.schema, 2)
        tests.expect(value.memberNicknames.isEmpty, "off has no members")
        tests.expect(value.failureKind == nil, "off has no failure kind")
    }
}

// MARK: - State helpers

func runStateHelperTests() {
    tests.test("isRoomUp covers hosting and connected; joining is only a session") {
        for (state, roomUp, session) in [(LocalPlayState.hosting, true, true),
                                         (.joining, false, true),
                                         (.connected, true, true),
                                         (.off, false, false),
                                         (.failed, false, false),
                                         (.roomLost, false, false)] {
            let value = LocalPlayStatus(state: state)
            tests.expectEqual(value.isRoomUp, roomUp, state.rawValue + " roomUp")
            tests.expectEqual(value.isSessionActive, session, state.rawValue + " session")
        }
    }

    tests.test("roomPort is only a usable UInt16") {
        tests.expectEqual(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 24873)).roomPort ?? 0, 24873)
        tests.expectNil(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 0)).roomPort)
        tests.expectNil(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 70000)).roomPort)
        tests.expectNil(LocalPlayStatus().roomPort)
    }

    tests.test("member nicknames hide the MAC for the product page") {
        let members = [
            LocalPlayMember(nickname: "host", game: "", mac: "02:00:00:00:00:01"),
            LocalPlayMember(nickname: "player", game: "game", mac: "02:00:00:00:00:02"),
        ]
        let value = LocalPlayStatus(state: .connected, members: members)
        tests.expectEqual(value.memberNicknames, ["host", "player"])
    }

    tests.test("memberCapacity decodes maxMembers from room/relay with default 8") {
        let modern = """
        {"schema":2,"state":"connected","role":"guest","room":{"name":"3ds2apple","port":24873,"protocol":1,"passwordRequired":false,"maxMembers":8},"address":"192.168.1.11:24873","members":[{"nickname":"host","game":"","mac":"02:00:00:00:00:01"}],"error":{"kind":"none","message":""},"relay":{"running":true,"port":9527,"name":"3ds2apple","passwordRequired":false,"hasMembers":true,"members":1,"maxMembers":8,"owned":false,"hostFlag":false},"elapsedMs":0}
        """
        let status = tests.expectNotNil(LocalPlayStatus.decode(json: modern))
        tests.expectEqual(status?.room?.maxMembers ?? 0, 8)
        tests.expectEqual(status?.relay?.maxMembers ?? 0, 8)
        tests.expectEqual(status?.memberCapacity ?? 0, 8)
        tests.expectEqual(status?.members.count ?? 0, 1)

        // Older runtime documents omit maxMembers: both blocks still decode and
        // the capacity falls back to the fixed 8.
        let legacy = tests.expectNotNil(LocalPlayStatus.decode(json: LocalPlayFixtures.statusJSON()))
        tests.expectEqual(legacy?.room?.maxMembers ?? 0, 8)
        tests.expectEqual(legacy?.memberCapacity ?? 0, 8)

        // Relay fallback when there is no room block (e.g. relay-only status).
        tests.expectEqual(LocalPlayStatus(relay: LocalPlayRelay(running: true, maxMembers: 8)).memberCapacity, 8)
        tests.expectEqual(LocalPlayStatus(relay: LocalPlayRelay(running: true, maxMembers: 16)).memberCapacity, 16)
        // Invalid values (0, negative, absurdly high) fall back to 8.
        tests.expectEqual(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 1, maxMembers: 0)).memberCapacity, 8)
        tests.expectEqual(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 1, maxMembers: -3)).memberCapacity, 8)
        tests.expectEqual(LocalPlayStatus(room: LocalPlayRoom(name: "r", port: 1, maxMembers: 999)).memberCapacity, 8)
        tests.expectEqual(LocalPlayProtocol.normalizedCapacity(nil), 8)
        tests.expectEqual(LocalPlayProtocol.maxMembers, 8)
        tests.expectEqual(LocalPlayProtocol.normalizedCapacity(16), 16)
        tests.expectEqual(LocalPlayProtocol.normalizedCapacity(-1), 8)
    }
}

// MARK: - Input parsing

func runInputParsingTests() {
    tests.test("IPv4 syntax validation accepts dotted quads and rejects malformed values") {
        tests.expect(LocalPlayInterfaceSelection.isValidIPv4("192.168.1.11"), "private IPv4")
        tests.expect(LocalPlayInterfaceSelection.isValidIPv4("127.0.0.1"), "loopback IPv4")
        tests.expect(LocalPlayInterfaceSelection.isValidIPv4("0.0.0.0"), "0.0.0.0 is a valid IPv4 shape")
        for raw in ["", "   ", "192.168.1", "192.168.1.256", "1.2.3.4.5",
                    "abc", "192.168.1.11:", "::1", "fe80::1", "1.2.3.-1"] {
            tests.expect(!LocalPlayInterfaceSelection.isValidIPv4(raw), "should reject \(raw)")
        }
    }

    tests.test("room names default, trim and stay within 32 UTF-8 bytes") {
        tests.expectEqual(LocalPlayRoomName.normalized(""), "3ds2apple")
        tests.expectEqual(LocalPlayRoomName.normalized("   "), "3ds2apple")
        tests.expectEqual(LocalPlayRoomName.normalized("  My Room  "), "My Room")
        let long = String(repeating: "a", count: 40)
        let truncated = LocalPlayRoomName.normalized(long)
        tests.expectEqual(truncated, String(repeating: "a", count: 32))
        tests.expect(truncated.utf8.count <= 32, "byte limit")
        let multibyte = String(repeating: "\u{e9}", count: 20)
        let multibyteTruncated = LocalPlayRoomName.normalized(multibyte)
        tests.expect(multibyteTruncated.utf8.count <= 32,
                     "multibyte truncation stays within bytes")
        tests.expectEqual(multibyteTruncated, String(repeating: "\u{e9}", count: 16))
        tests.expectEqual(LocalPlayRoomName.truncatedToUTF8Bytes("abc", maximum: 0), "")
    }

    tests.test("nicknames default to the System user name, else player") {
        tests.expectEqual(LocalPlayNickname.defaultNickname(consoleUsername: nil), "player")
        tests.expectEqual(LocalPlayNickname.defaultNickname(consoleUsername: "  "), "player")
        tests.expectEqual(LocalPlayNickname.defaultNickname(consoleUsername: "Zakuro"), "Zakuro")
        tests.expectEqual(LocalPlayNickname.defaultNickname(consoleUsername: "  Marie  "), "Marie")
        tests.expectEqual(LocalPlayNickname.defaultNickname(consoleUsername: "Zakuro-0F04"), "Zakuro-0F04")
        tests.expectEqual(LocalPlayNickname.normalized("  Marie  "), "Marie")
        tests.expectNil(LocalPlayNickname.normalized("   "))
        tests.expectNil(LocalPlayNickname.normalized(""))
    }

    tests.test("the default nickname never adds a per-device suffix") {
        let first = LocalPlayNickname.defaultNickname(consoleUsername: "Zakuro")
        let second = LocalPlayNickname.defaultNickname(consoleUsername: "Zakuro")
        tests.expectEqual(first, "Zakuro")
        tests.expectEqual(first, second)
        tests.expect(!first.contains("-"), "no per-device suffix")
        let long = String(repeating: "A", count: 70)
        let capped = LocalPlayNickname.defaultNickname(consoleUsername: long)
        tests.expect(capped.utf8.count <= LocalPlayProtocol.discoveryNicknameMaximumBytes,
                     "stays within the 64-byte TXT limit")
        tests.expect(!capped.hasSuffix("-0F04"), "no device suffix is appended")
    }

    tests.test("the duplicate nickname suffix is a 4-digit hex") {
        tests.expectEqual(LocalPlayNickname.suffixed("player", suffix: "A1B2"), "player-A1B2")
        let generated = LocalPlayNickname.suffixed("host")
        tests.expect(generated.hasPrefix("host-"), "prefix kept")
        let suffix = String(generated.dropFirst("host-".count))
        tests.expectEqual(suffix.count, 4, "four hex digits")
        tests.expect(suffix.allSatisfy { $0.isHexDigit }, "hex characters only")
        tests.expectEqual(suffix, suffix.uppercased(), "upper-case hex")
    }

    tests.test("a duplicate of the System user name gets a unique 4-hex name") {
        let base = LocalPlayNickname.defaultNickname(consoleUsername: "Zakuro")
        let retry = LocalPlayNickname.suffixed(base, suffix: "A1B2")
        tests.expectEqual(retry, "Zakuro-A1B2")
        tests.expect(retry != base, "the retry name differs from the taken name")
        tests.expect(retry.hasPrefix(base + "-"), "the user name is kept")
        tests.expect(retry.utf8.count <= LocalPlayProtocol.discoveryNicknameMaximumBytes,
                     "the retry name stays within the 64-byte TXT limit")
    }

    tests.test("a duplicate nickname is retried once with a 4-hex name") {
        let first = LocalPlayNicknameRetry.retryName(attempted: "Zakuro", alreadyRetried: false)
        let retry = tests.expectNotNil(first, "first refusal retries")
        tests.expect(retry?.hasPrefix("Zakuro-") == true, "the user name is kept")
        let suffix = String((retry ?? "").dropFirst("Zakuro-".count))
        tests.expectEqual(suffix.count, 4, "four hex digits")
        tests.expect(suffix.allSatisfy { $0.isHexDigit }, "hex characters only")
        tests.expectEqual(suffix, suffix.uppercased(), "upper-case hex")
        tests.expect(retry != "Zakuro", "the retry name differs from the taken name")
        tests.expectNil(LocalPlayNicknameRetry.retryName(attempted: "Zakuro", alreadyRetried: true),
                        "a second refusal is not retried again")
    }
}

// MARK: - Error copy

func runErrorMessageTests() {
    tests.test("every failure kind has localized copy") {
        for kind in LocalPlayErrorKind.allCases where kind != .none {
            let presentation = tests.expectNotNil(LocalPlayErrorMessage.presentation(for: kind),
                                                  kind.rawValue)
            guard let presentation else { continue }
            tests.expect(!presentation.title.isEmpty, "\(kind.rawValue) title")
            tests.expect(!presentation.message.isEmpty, "\(kind.rawValue) message")
            tests.expect(presentation.canRetry, "\(kind.rawValue) stays retryable")
        }
        tests.expectNil(LocalPlayErrorMessage.presentation(for: LocalPlayErrorKind.none),
                        "none has no card")
        tests.expectNil(LocalPlayErrorMessage.presentation(for: LocalPlayError(kind: LocalPlayErrorKind.none)),
                        "none error has no card")
    }

    tests.test("the permission and version failures carry actionable advice") {
        let permission = LocalPlayErrorMessage.presentation(for: .permissionDenied)
        tests.expect(permission?.showsSettingsShortcut == true, "settings shortcut")
        tests.expect((permission?.suggestion ?? "").contains("Local Network"), "settings path")
        let unreachable = LocalPlayErrorMessage.presentation(for: .unreachable)
        tests.expect(unreachable?.showsSettingsShortcut == true, "permission shortcut too")
        tests.expect((unreachable?.suggestion ?? "").contains("Local Network"), "permission advice")
        tests.expect((unreachable?.suggestion ?? "").contains("hotspot"), "hotspot advice")
        tests.expect((unreachable?.message ?? "").contains("isolate"), "AP isolation advice")
        let version = LocalPlayErrorMessage.presentation(for: .refusedVersion)
        tests.expect((version?.suggestion ?? "").contains("version"), "version advice")
        let roomLost = LocalPlayErrorMessage.presentation(for: .roomLost)
        tests.expect((roomLost?.message ?? "").contains("no longer exists"), "stale-room copy")
        tests.expect((roomLost?.message ?? "").contains("host"), "host-left copy")
        let internalFailure = LocalPlayErrorMessage.presentation(for: .internalError)
        tests.expect(internalFailure != nil, "internal has generic copy")
        tests.expect(internalFailure?.canRetry == true, "internal retries")
        tests.expect(!(internalFailure?.suggestion ?? "").contains("export the logs"),
                     "internal no longer points at the removed export entry")
    }

    tests.test("the refused-nickname card explains the automatic number and System user name") {
        let nickname = LocalPlayErrorMessage.presentation(for: .refusedNickname)
        tests.expect(nickname != nil, "card exists")
        tests.expect((nickname?.message ?? "").contains("user name"), "message names the System user name")
        let suggestion = nickname?.suggestion ?? ""
        tests.expect(suggestion.contains("short number"), "suggestion explains the automatic number")
        tests.expect(suggestion.contains("Settings → System"), "suggestion points at Settings → System")
        tests.expect(!suggestion.contains("Edit your nickname"), "no removed nickname editor advice")
    }

    tests.test("the bad-address and port failures no longer refer to manual entry or ports") {
        let badAddress = LocalPlayErrorMessage.presentation(for: .badAddress)
        tests.expect(badAddress != nil, "badAddress card exists")
        let badCopy = [badAddress?.title ?? "", badAddress?.message ?? "", badAddress?.suggestion ?? ""]
            .joined(separator: " ")
        tests.expect(!badCopy.contains("IP:port"), "no manual address example")
        tests.expect(!badCopy.contains("Type the host"), "no manual typing advice")
        tests.expect(!badCopy.contains("address"), "no address wording in the card")
        tests.expect((badAddress?.suggestion ?? "").contains("Wi-Fi"), "network advice")
        let port = LocalPlayErrorMessage.presentation(for: .portInUse)
        tests.expect(port != nil, "portInUse card exists")
        let portCopy = [port?.title ?? "", port?.message ?? "", port?.suggestion ?? ""]
            .joined(separator: " ")
        tests.expect(!portCopy.lowercased().contains("port"), "no port wording in the card")
        tests.expect(port?.title == "Could not open the room", "generic room-opening title")
        tests.expect((port?.suggestion ?? "").contains("rooms"), "advice about other rooms")
    }

    tests.test("no Local Play copy mentions manual entry, nickname editing or log export") {
        var copy: [String] = []
        for kind in LocalPlayErrorKind.allCases where kind != .none {
            if let presentation = LocalPlayErrorMessage.presentation(for: kind) {
                copy += [presentation.title, presentation.message, presentation.suggestion ?? ""]
            }
        }
        copy += [LocalPlayErrorMessage.genericFailure.title,
                 LocalPlayErrorMessage.genericFailure.message,
                 LocalPlayErrorMessage.genericFailure.suggestion ?? ""]
        for state in [LocalPlayPermissionState.unknown, .checking, .granted, .denied] {
            let presentation = LocalPlayPermissionMessage.presentation(for: state)
            copy += [presentation.title, presentation.message, presentation.suggestion ?? ""]
        }
        copy += [LocalPlayDiscoveryCopy.purposeTitle,
                 LocalPlayDiscoveryCopy.purposeMessage,
                 LocalPlayDiscoveryCopy.purposeConfirm,
                 LocalPlayDiscoveryCopy.nearbyRooms,
                 LocalPlayDiscoveryCopy.noRooms,
                 LocalPlayDiscoveryCopy.reload,
                 LocalPlayDiscoveryCopy.startLocalPlay,
                 LocalPlayDiscoveryCopy.startHint,
                 LocalPlayDiscoveryCopy.currentRoomTitle,
                 LocalPlayDiscoveryCopy.currentRoomEmptyHint,
                 LocalPlayDiscoveryCopy.permissionFooter,
                 LocalPlayDiscoveryCopy.roomClosedAfterBackground,
                 LocalPlayDiscoveryCopy.alreadyInRoomHint,
                 LocalPlayDiscoveryCopy.wrongRoomPassword,
                 LocalPlayDiscoveryCopy.roomLostRejoin,
                 LocalPlayDiscoveryCopy.joinedCountText(memberCount: 1, capacity: 8),
                 LocalPlayDiscoveryCopy.fullBadge]
        let joined = copy.joined(separator: "\n")
        for needle in ["IP:port", "manual", "Manual", "always available",
                       "Edit your nickname", "export the logs", "Settings → Debug",
                       "port field", "Port field", "Leave the port", "9527"] {
            tests.expect(!joined.contains(needle), "copy must not mention \(needle)")
        }
        for value in [LocalPlayDiscoveryCopy.startHint,
                      LocalPlayDiscoveryCopy.currentRoomEmptyHint,
                      LocalPlayDiscoveryCopy.permissionFooter,
                      LocalPlayDiscoveryCopy.fullBadge,
                      LocalPlayDiscoveryCopy.joinedCountText(memberCount: 8, capacity: 8)] {
            tests.expect(!value.isEmpty, "new page copy is present")
        }
    }

    tests.test("raw runtime text is never shown to the user") {
        let error = LocalPlayError(kind: .unreachable, message: "could not reach 192.168.1.11:24873")
        let presentation = LocalPlayErrorMessage.presentation(for: error)
        tests.expect(presentation != nil, "a card exists")
        tests.expect((presentation?.message ?? "").contains("could not reach") == false,
                     "the raw Rust text must not leak into the card")
    }

    tests.test("the generic fallback card exists") {
        let fallback = LocalPlayErrorMessage.genericFailure
        tests.expect(!fallback.title.isEmpty, "generic title")
        tests.expect(!fallback.message.isEmpty, "generic message")
        tests.expect(fallback.canRetry, "generic card retries")
    }
}

// MARK: - Protocol constants

func runProtocolConstantTests() {
    tests.test("the frozen protocol constants match the design contract") {
        tests.expectEqual(LocalPlayProtocol.version, 1)
        tests.expectEqual(LocalPlayProtocol.defaultPort, 24873)
        tests.expectEqual(LocalPlayProtocol.defaultRoomName, "3ds2apple")
        tests.expectEqual(LocalPlayProtocol.maximumRoomNameBytes, 32)
        tests.expectEqual(LocalPlayProtocol.fallbackNickname, "player")
        tests.expectEqual(LocalPlayProtocol.joinTimeout, 5)
        tests.expectEqual(LocalPlayProtocol.pollInterval, 0.5)
        tests.expectEqual(LocalPlayProtocol.bonjourServiceType, "_3ds2apple-ldn._tcp")
        tests.expectEqual(LocalPlayProtocol.legacyBonjourServiceType, "_3ds2apple._tcp")
        tests.expect(LocalPlayProtocol.bonjourServiceType != LocalPlayProtocol.legacyBonjourServiceType,
                     "the product must advertise only the new LDN type")
    }

    tests.test("the error kind raw values are the schema-2 spellings") {
        let expected = ["none", "permissionDenied", "unreachable", "timeout",
                        "refusedVersion", "refusedPassword", "refusedFull",
                        "refusedNickname", "badAddress", "portInUse", "roomLost",
                        "internal"]
        tests.expectEqual(LocalPlayErrorKind.allCases.map(\.rawValue), expected)
    }

    tests.test("the role raw values match the schema (none/host/guest)") {
        tests.expectEqual(LocalPlayRole.none.rawValue, "none")
        tests.expectEqual(LocalPlayRole.host.rawValue, "host")
        tests.expectEqual(LocalPlayRole.guest.rawValue, "guest")
    }
}

// MARK: - Local network permission copy (task-31)

func runPermissionCopyTests() {
    tests.test("the permission states all have copy and the default is not granted") {
        let states: [LocalPlayPermissionState] = [.unknown, .checking, .granted, .denied]
        for state in states {
            let presentation = LocalPlayPermissionMessage.presentation(for: state)
            tests.expect(!presentation.title.isEmpty, "\(state) title")
            tests.expect(!presentation.message.isEmpty, "\(state) message")
        }
        tests.expectEqual(LocalPlayPermissionState.unknown, LocalPlayPermissionState.unknown)
    }

    tests.test("granted copy is the only confirmed state") {
        let granted = LocalPlayPermissionMessage.presentation(for: .granted)
        tests.expect(granted.isConfirmed, "granted is confirmed")
        tests.expect(granted.title.contains("allowed"), "granted says allowed")
        tests.expect(!granted.showsSettingsShortcut, "granted needs no settings shortcut")
        for state in [LocalPlayPermissionState.unknown, .checking, .denied] {
            tests.expect(!LocalPlayPermissionMessage.presentation(for: state).isConfirmed,
                         "\(state) must not look confirmed")
        }
    }

    tests.test("unknown copy says not confirmed and still lets the user try a room") {
        let unknown = LocalPlayPermissionMessage.presentation(for: .unknown)
        tests.expect(unknown.title.contains("not confirmed"), "unknown title")
        tests.expect(unknown.message.contains("could not prove"), "unknown message names the limitation")
        tests.expect(unknown.message.contains("try joining"), "unknown still allows trying a room")
        let suggestion = unknown.suggestion ?? ""
        tests.expect(!suggestion.contains("always available"), "no manual path promise")
        tests.expect(!suggestion.contains("manual"), "no manual path mention")
        tests.expect(suggestion.contains("Settings"), "settings path mentioned")
        tests.expect(unknown.showsSettingsShortcut, "unknown offers settings shortcut")
        tests.expect(unknown.canRecheck, "unknown can be rechecked")
        tests.expect(!unknown.isConfirmed, "unknown is not confirmed")
    }

    tests.test("denied copy points at the settings path") {
        let denied = LocalPlayPermissionMessage.presentation(for: .denied)
        tests.expect(denied.title.contains("off"), "denied title")
        tests.expect(denied.showsSettingsShortcut, "denied offers settings shortcut")
        tests.expect(denied.canRecheck, "denied can be rechecked")
        tests.expect(!denied.isConfirmed, "denied is not confirmed")
        tests.expect((denied.suggestion ?? "").contains("Local Network"), "settings path")
        tests.expect(!(denied.suggestion ?? "").contains("manual"), "no manual path mention")
    }

    tests.test("checking copy does not claim access is allowed") {
        let checking = LocalPlayPermissionMessage.presentation(for: .checking)
        tests.expect(checking.title.contains("Checking"), "checking title")
        tests.expect(!checking.isConfirmed, "checking is not confirmed")
        tests.expect(!checking.canRecheck, "no recheck while checking")
    }
}

// MARK: - LAN interface filtering (task-32)

func runLANAddressFilterTests() {
    tests.test("T0 regression: the cellular address is not offered as a LAN address") {
        let interfaces = [
            LocalPlayLANInterface(name: "en0", address: "192.168.1.4"),
            LocalPlayLANInterface(name: "pdp_ip0", address: "10.92.5.49"),
        ]
        let addresses = LocalPlayLANAddresses.addresses(from: interfaces)
        tests.expectEqual(addresses, ["192.168.1.4"])
        tests.expect(!addresses.contains("10.92.5.49"), "cellular address must not be shown")
    }

    tests.test("personal-hotspot bridge100 is a LAN address (host side of a hotspot)") {
        let interfaces = [
            LocalPlayLANInterface(name: "bridge100", address: "172.20.10.1"),
            LocalPlayLANInterface(name: "en0", address: "192.168.1.4"),
        ]
        let addresses = LocalPlayLANAddresses.addresses(from: interfaces)
        tests.expectEqual(addresses, ["172.20.10.1", "192.168.1.4"])
        tests.expect(addresses.contains("172.20.10.1"), "bridge100 address must be kept")
    }

    tests.test("cellular, tunnel, VPN, loopback and peer-to-peer interfaces are filtered out") {
        let interfaces = [
            LocalPlayLANInterface(name: "pdp_ip0", address: "10.92.5.49"),
            LocalPlayLANInterface(name: "utun0", address: "10.0.0.2"),
            LocalPlayLANInterface(name: "utun3", address: "10.0.0.3"),
            LocalPlayLANInterface(name: "ipsec0", address: "10.0.0.4"),
            LocalPlayLANInterface(name: "lo0", address: "127.0.0.1"),
            LocalPlayLANInterface(name: "awdl0", address: "169.254.1.1"),
            LocalPlayLANInterface(name: "llw0", address: "169.254.1.2"),
            LocalPlayLANInterface(name: "gif0", address: "10.0.0.5"),
            LocalPlayLANInterface(name: "en0", address: "192.168.1.4"),
        ]
        let addresses = LocalPlayLANAddresses.addresses(from: interfaces)
        tests.expectEqual(addresses, ["192.168.1.4"])
    }

    tests.test("the interface whitelist is en* plus bridge*, nothing else") {
        for name in ["en0", "en1", "en", "bridge100", "bridge0"] {
            tests.expect(LocalPlayLANAddresses.isLANInterface(name), "\(name) is a LAN interface")
        }
        for name in ["pdp_ip0", "utun0", "ipsec0", "lo0", "awdl0", "llw0",
                     "gif0", "stf0", "anpi0", "br0", "", "bridge"] {
            if name == "bridge" {
                tests.expect(LocalPlayLANAddresses.isLANInterface(name), "bare bridge prefix stays allowed")
            } else {
                tests.expect(!LocalPlayLANAddresses.isLANInterface(name), "\(name) is not a LAN interface")
            }
        }
    }

    tests.test("addresses are unique, trimmed and sorted; no LAN interface means empty") {
        let interfaces = [
            LocalPlayLANInterface(name: "en1", address: " 10.0.0.2 "),
            LocalPlayLANInterface(name: "en0", address: "10.0.0.1"),
            LocalPlayLANInterface(name: "bridge100", address: "10.0.0.2"),
        ]
        tests.expectEqual(LocalPlayLANAddresses.addresses(from: interfaces), ["10.0.0.1", "10.0.0.2"])
        tests.expectEqual(LocalPlayLANAddresses.addresses(from: []), [])
        tests.expectEqual(
            LocalPlayLANAddresses.addresses(from: [
                LocalPlayLANInterface(name: "pdp_ip0", address: "10.92.5.49"),
            ]),
            []
        )
    }

    tests.test("empty interface addresses are dropped") {
        let interfaces = [
            LocalPlayLANInterface(name: "en0", address: ""),
            LocalPlayLANInterface(name: "en0", address: "   "),
            LocalPlayLANInterface(name: "bridge100", address: "172.20.10.1"),
        ]
        tests.expectEqual(LocalPlayLANAddresses.addresses(from: interfaces), ["172.20.10.1"])
    }
}

// MARK: - Host port default + busy fallback (0.6.1 task-37; internal automatic)

func runPortFallbackTests() {
    tests.test("the default room port is 9527 and falls back in +10000 steps") {
        tests.expectEqual(LocalPlayPortFallback.defaultPort, 9527)
        tests.expectEqual(LocalPlayPortFallback.step, 10_000)
        let sequence = LocalPlayPortFallback.candidates(requestedPort: LocalPlayPortFallback.defaultPort)
        tests.expectEqual(sequence, [9527, 19527, 29527, 39527, 49527, 59527])
        tests.expect(sequence.count <= LocalPlayPortFallback.maximumAttempts, "attempt cap")
        for index in 1..<sequence.count {
            tests.expectEqual(Int(sequence[index]) - Int(sequence[index - 1]), 10_000, "step")
        }
        tests.expect(sequence.first == 9527, "default first")
    }

    tests.test("a custom port is tried once and never shifted") {
        tests.expectEqual(LocalPlayPortFallback.candidates(requestedPort: 25000), [25000])
        tests.expectEqual(LocalPlayPortFallback.candidates(requestedPort: 19527), [19527])
        tests.expectEqual(LocalPlayPortFallback.candidates(requestedPort: 65535), [65535])
    }

    tests.test("port 0 asks the system for a free port, single attempt") {
        tests.expectEqual(LocalPlayPortFallback.candidates(requestedPort: 0), [0])
    }

    tests.test("the AddrInUse error detection only matches an occupied default port") {
        let rustText = "zk_room_host: could not open the room on port 9527 (AddrInUse): Address already in use (os error 98)"
        tests.expect(LocalPlayPortFallback.isAddressInUseError(rustText), "Rust (AddrInUse) text")
        tests.expect(LocalPlayPortFallback.isAddressInUseError("Address already in use"), "std text")
        tests.expect(LocalPlayPortFallback.isAddressInUseError("address in use (os error 98)"), "lower-case text")
        tests.expect(!LocalPlayPortFallback.isAddressInUseError("operation not permitted"), "other error")
        tests.expect(!LocalPlayPortFallback.isAddressInUseError("could not open the room"), "generic error")
        tests.expect(!LocalPlayPortFallback.isAddressInUseError(""), "empty text")
    }

}

// MARK: - Discovery: election (U1)

func runDiscoveryElectionTests() {
    tests.test("U1: the byte-wise smallest candidate wins and the local entry is included") {
        let entries = [
            LocalPlayElectionEntry(name: "3ds2apple-ldn-1a2b3c4d", isSelf: true),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-0f0f0f0f"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-ffffffff"),
        ]
        let winner = tests.expectNotNil(LocalPlayElection.electEntry(entries))
        tests.expectEqual(winner?.name ?? "", "3ds2apple-ldn-0f0f0f0f")
        tests.expect(!(winner?.isSelf ?? true), "the local candidate only wins on ties")
    }

    tests.test("U1: an active ! relay wins over idle relays") {
        let entries = [
            LocalPlayElectionEntry(name: "3ds2apple-ldn-00000001"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-!ffffffff"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-00000002"),
        ]
        let winner = tests.expectNotNil(LocalPlayElection.electEntry(entries))
        tests.expectEqual(winner?.name ?? "", "3ds2apple-ldn-!ffffffff")
    }

    tests.test("U1: prefix filtering ignores other services and empty names") {
        let entries = [
            LocalPlayElectionEntry(name: "other-3ds2apple-ldn-00000001"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-"),
            LocalPlayElectionEntry(name: ""),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-00000002"),
        ]
        let winner = tests.expectNotNil(LocalPlayElection.electEntry(entries))
        tests.expectEqual(winner?.name ?? "", "3ds2apple-ldn-00000002")
        tests.expectNil(LocalPlayElection.electEntry([]), "no entries must elect nil")
        tests.expectNil(LocalPlayElection.electEntry([LocalPlayElectionEntry(name: "nope")]),
                        "a non-prefixed name must elect nil")
    }

    tests.test("U1: UTF-8 bytes decide, not locale or case folding") {
        let entries = [
            LocalPlayElectionEntry(name: "3ds2apple-ldn-é0000000"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-f0000000"),
        ]
        let winner = tests.expectNotNil(LocalPlayElection.electEntry(entries))
        tests.expectEqual(winner?.name ?? "", "3ds2apple-ldn-f0000000")
        tests.expectEqual(LocalPlayElection.electEntry([
            LocalPlayElectionEntry(name: "3ds2apple-ldn-A0000000"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-a0000000"),
        ])?.name ?? "", "3ds2apple-ldn-A0000000")
    }

    tests.test("U1: the local entry wins an exact duplicate tie; first wins otherwise") {
        let tie = [
            LocalPlayElectionEntry(name: "3ds2apple-ldn-12345678"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-12345678", isSelf: true),
        ]
        tests.expect((LocalPlayElection.electEntry(tie)?.isSelf ?? false), "self wins the tie")
        let duplicates = [
            LocalPlayElectionEntry(name: "3ds2apple-ldn-12345678"),
            LocalPlayElectionEntry(name: "3ds2apple-ldn-12345678"),
        ]
        tests.expect(!(LocalPlayElection.electEntry(duplicates)?.isSelf ?? true), "first keeps a non-self tie")
    }

    tests.test("U1: service-name helpers build and identify candidate names") {
        let deviceID = "1a2b3c4d"
        tests.expectEqual(LocalPlayElection.fullServiceName(deviceID: deviceID, isActive: false),
                          "3ds2apple-ldn-1a2b3c4d")
        tests.expectEqual(LocalPlayElection.fullServiceName(deviceID: deviceID, isActive: true),
                          "3ds2apple-ldn-!1a2b3c4d")
        tests.expect(LocalPlayElection.isSelfServiceName("3ds2apple-ldn-1a2b3c4d", deviceID: deviceID), "self idle")
        tests.expect(LocalPlayElection.isSelfServiceName("3ds2apple-ldn-!1a2b3c4d", deviceID: deviceID), "self active")
        tests.expect(!LocalPlayElection.isSelfServiceName("3ds2apple-ldn-ffffffff", deviceID: deviceID), "peer")
        tests.expect(LocalPlayElection.isActiveServiceName("3ds2apple-ldn-!1a2b3c4d"), "active marker")
        tests.expect(!LocalPlayElection.isActiveServiceName("3ds2apple-ldn-1a2b3c4d"), "no marker")
        tests.expectEqual(LocalPlayElection.parseDeviceID(from: "3ds2apple-ldn-!1a2b3c4d") ?? "", deviceID)
        tests.expectNil(LocalPlayElection.parseDeviceID(from: "3ds2apple-ldn-" as String), "empty id")
        tests.expectNil(LocalPlayElection.parseDeviceID(from: "3ds2apple-ldn-!1A2B3C4D"), "uppercase id")
        tests.expect(LocalPlayElection.isValidDeviceID(deviceID), "lowercase 8-hex")
        tests.expect(!LocalPlayElection.isValidDeviceID("1a2b3c4"), "too short")
        tests.expect(!LocalPlayElection.isValidDeviceID("1a2b3c4d0"), "too long")
        tests.expect(!LocalPlayElection.isValidDeviceID("1a2b3c4g"), "non-hex")
    }
}

// MARK: - Discovery: TXT record (U2)

func runDiscoveryTXTRecordTests() {
    tests.test("U2: the TXT record round-trips every discovery field") {
        let record = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                             nickname: "player",
                                             roomName: "3ds2apple",
                                             password: "secret",
                                             isHostCandidate: true,
                                             port: 9527,
                                             state: "connected")
        let decoded = tests.expectNotNil(LocalPlayTXTRecord.decode(record.encodedFields()))
        tests.expect(decoded == record, "TXT round-trip")
        tests.expectEqual(decoded?.protocolVersion ?? 0, 1)
        tests.expectEqual(decoded?.appIdentifier ?? "", "com.kratos.3ds2apple")
        tests.expectEqual(decoded?.passwordRequired ?? false, true)
        tests.expectEqual(decoded?.isHostCandidate ?? false, true)
        tests.expectEqual(decoded?.port ?? 0, 9527)
        tests.expectEqual(decoded?.state ?? "", "connected")
        tests.expectEqual(decoded?.nickname ?? "", "player")
        tests.expectEqual(decoded?.roomName ?? "", "3ds2apple")
    }

    tests.test("U2: no password means pw=0 and no pwh field") {
        let record = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                             nickname: "player",
                                             roomName: "3ds2apple",
                                             password: "",
                                             isHostCandidate: false,
                                             port: 9527)
        let fields = record.encodedFields()
        tests.expectEqual(fields["pw"] ?? "", "0")
        tests.expectNil(fields["pwh"], "no fingerprint without a password")
        tests.expectEqual(LocalPlayTXTRecord.decode(fields)?.passwordRequired ?? true, false)
    }

    tests.test("U2: malformed TXT fields are rejected") {
        var fields = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                             nickname: "player",
                                             roomName: "3ds2apple",
                                             password: "",
                                             isHostCandidate: true,
                                             port: 9527).encodedFields()
        tests.expectNotNil(LocalPlayTXTRecord.decode(fields))
        var missingDevice = fields
        missingDevice.removeValue(forKey: "dev")
        tests.expectNil(LocalPlayTXTRecord.decode(missingDevice), "missing dev")
        var badPort = fields
        badPort["port"] = "0"
        tests.expectNil(LocalPlayTXTRecord.decode(badPort), "port 0")
        var badHost = fields
        badHost["host"] = "2"
        tests.expectNil(LocalPlayTXTRecord.decode(badHost), "bad host flag")
        var badFingerprint = fields
        badFingerprint["pw"] = "1"
        badFingerprint["pwh"] = "zz"
        tests.expectNil(LocalPlayTXTRecord.decode(badFingerprint), "bad pwh")
        var badState = fields
        badState["state"] = "bogus"
        tests.expectNil(LocalPlayTXTRecord.decode(badState), "bad state")
        var tooLongRoom = fields
        tooLongRoom["room"] = String(repeating: "a", count: 33)
        tests.expectNil(LocalPlayTXTRecord.decode(tooLongRoom), "room too long")
        var badDevice = fields
        badDevice["dev"] = "1A2B3C4D"
        tests.expectNil(LocalPlayTXTRecord.decode(badDevice), "uppercase dev")
        fields["proto"] = "2"
        tests.expectNotNil(LocalPlayTXTRecord.decode(fields), "unknown proto decodes for compatibility check")
    }

    tests.test("U2: protocol and app mismatches are not compatible") {
        let record = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                             nickname: "player",
                                             roomName: "3ds2apple",
                                             password: "",
                                             isHostCandidate: true,
                                             port: 9527)
        let configuration = LocalPlayDiscoveryConfiguration(deviceID: "ffffffff")
        tests.expect(record.isCompatible(with: configuration), "standard record")
        var otherProtocol = record
        otherProtocol.protocolVersion = 2
        tests.expect(!otherProtocol.isCompatible(with: configuration), "protocol version differs")
        var otherApp = record
        otherApp.appIdentifier = "com.example.other"
        tests.expect(!otherApp.isCompatible(with: configuration), "another app differs")
    }

    tests.test("U2: TXT mem/cap advertise joined count and capacity with 0/8 compatibility defaults") {
        let record = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                             nickname: "player",
                                             roomName: "3ds2apple",
                                             password: "",
                                             isHostCandidate: true,
                                             port: 9527,
                                             state: "connected",
                                             memberCount: 3,
                                             capacity: 8)
        let fields = record.encodedFields()
        tests.expectEqual(fields["mem"] ?? "", "3")
        tests.expectEqual(fields["cap"] ?? "", "8")
        let decoded = tests.expectNotNil(LocalPlayTXTRecord.decode(fields))
        tests.expectEqual(decoded?.memberCount ?? -1, 3)
        tests.expectEqual(decoded?.capacity ?? -1, 8)

        // An older peer omits mem/cap: decode as 0/8 and stay compatible.
        var legacy = fields
        legacy.removeValue(forKey: "mem")
        legacy.removeValue(forKey: "cap")
        let old = tests.expectNotNil(LocalPlayTXTRecord.decode(legacy))
        tests.expectEqual(old?.memberCount ?? -1, 0)
        tests.expectEqual(old?.capacity ?? -1, 8)

        // Malformed/invalid fields fall back (cap 8, mem 0) and mem is clamped
        // to capacity so the UI can never show 9/8.
        var badCap = fields
        badCap["cap"] = "0"
        tests.expectEqual(LocalPlayTXTRecord.decode(badCap)?.capacity ?? -1, 8)
        badCap["cap"] = "nope"
        tests.expectEqual(LocalPlayTXTRecord.decode(badCap)?.capacity ?? -1, 8)
        var clamped = fields
        clamped["mem"] = "99"
        tests.expectEqual(LocalPlayTXTRecord.decode(clamped)?.memberCount ?? -1, 8)
        clamped["mem"] = "-3"
        tests.expectEqual(LocalPlayTXTRecord.decode(clamped)?.memberCount ?? -1, 0)
        var full = fields
        full["mem"] = "8"
        tests.expectEqual(LocalPlayTXTRecord.decode(full)?.memberCount ?? -1, 8)
        var cap16 = fields
        cap16["cap"] = "16"
        cap16["mem"] = "10"
        tests.expectEqual(LocalPlayTXTRecord.decode(cap16)?.capacity ?? -1, 16)
        tests.expectEqual(LocalPlayTXTRecord.decode(cap16)?.memberCount ?? -1, 10)
    }

    tests.test("U2: resolved candidates carry TXT member count and capacity") {
        func candidate(_ members: Int) -> LocalPlayCandidate? {
            let record = LocalPlayTXTRecord.make(deviceID: "1a2b3c4d",
                                                 nickname: "player",
                                                 roomName: "3ds2apple",
                                                 password: "",
                                                 isHostCandidate: true,
                                                 port: 9527,
                                                 state: "connected",
                                                 memberCount: members,
                                                 capacity: 8)
            return record.candidate(name: "3ds2apple-ldn-00000001",
                                    addresses: ["192.168.1.4"],
                                    isSelf: false,
                                    isActive: true)
        }
        let five = tests.expectNotNil(candidate(5))
        let six = tests.expectNotNil(candidate(6))
        tests.expectEqual(five?.memberCount ?? -1, 5)
        tests.expectEqual(five?.capacity ?? -1, 8)
        tests.expectEqual(six?.memberCount ?? -1, 6)
        tests.expect(six != five, "a member-count change is a candidate change (republish trigger)")
        tests.expectEqual(six?.name ?? "", five?.name ?? "", "the service name is unchanged")
        tests.expectEqual(six?.isActive == true, true, "active marker is unchanged")
    }

    tests.test("U2: password fingerprints are short, deterministic and grouped") {
        #if canImport(CryptoKit)
        let first = LocalPlayPasswordFingerprint.fingerprint(room: "3ds2apple", password: "secret")
        let second = LocalPlayPasswordFingerprint.fingerprint(room: "3ds2apple", password: "secret")
        let otherPassword = LocalPlayPasswordFingerprint.fingerprint(room: "3ds2apple", password: "other")
        let otherRoom = LocalPlayPasswordFingerprint.fingerprint(room: "other", password: "secret")
        let fingerprint = tests.expectNotNil(first) ?? ""
        tests.expectEqual(fingerprint.count, 16)
        tests.expect(LocalPlayPasswordFingerprint.isValid(fingerprint), "lowercase hex")
        tests.expectEqual(first, second, "deterministic")
        tests.expect(first != otherPassword, "password changes the fingerprint")
        tests.expect(first != otherRoom, "room changes the fingerprint")
        #else
        tests.expectNil(LocalPlayPasswordFingerprint.fingerprint(room: "3ds2apple", password: "secret"),
                        "CryptoKit missing on this host; the product computes it on iOS")
        #endif
        tests.expectNil(LocalPlayPasswordFingerprint.fingerprint(room: "3ds2apple", password: ""),
                        "empty password has no fingerprint")
        tests.expect(LocalPlayPasswordFingerprint.isValid("0123456789abcdef"), "16 lowercase hex")
        tests.expect(!LocalPlayPasswordFingerprint.isValid("0123456789ABCDEF"), "uppercase rejected")
        tests.expect(!LocalPlayPasswordFingerprint.isValid("0123"), "short rejected")
    }

    tests.test("U2: our current and stale renamed service names are identified as self") {
        let deviceID = "1a2b3c4d"
        tests.expect(LocalPlayElection.isSelfServiceName("3ds2apple-ldn-1a2b3c4d", deviceID: deviceID),
                     "self idle name")
        tests.expect(LocalPlayElection.isSelfServiceName("3ds2apple-ldn-!1a2b3c4d", deviceID: deviceID),
                     "self active name")
        tests.expect(!LocalPlayElection.isSelfServiceName("3ds2apple-ldn-ffffffff", deviceID: deviceID),
                     "a peer is not self")
        tests.expectNil(LocalPlayElection.parseDeviceID(from: "3ds2apple-ldn-!1a2b3c4"),
                        "short ids are rejected for self identification")
    }

    tests.test("U2: the old probe service type is kept only for migration") {
        tests.expectEqual(LocalPlayProtocol.bonjourServiceType, "_3ds2apple-ldn._tcp")
        tests.expectEqual(LocalPlayProtocol.legacyBonjourServiceType, "_3ds2apple._tcp")
        tests.expect(LocalPlayProtocol.bonjourServiceType != LocalPlayProtocol.legacyBonjourServiceType,
                     "the product only advertises the new type")
        tests.expectEqual(LocalPlayProtocol.bonjourServiceDomain, "local.")
        tests.expectEqual(LocalPlayProtocol.discoveryServicePrefix, "3ds2apple-ldn-")
    }
}

// MARK: - Discovery: target election + settle/generation (U3)

func runDiscoveryElectionTargetTests() {
    func makeCandidate(_ deviceID: String,
                       active: Bool = false,
                       host: Bool = true,
                       isSelf: Bool = false,
                       room: String = "3ds2apple",
                       passwordRequired: Bool = false,
                       fingerprint: String? = nil,
                       members: Int = 0,
                       capacity: Int = LocalPlayProtocol.maxMembers,
                       state: String = "idle") -> LocalPlayCandidate {
        LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: deviceID, isActive: active),
                           deviceID: deviceID,
                           nickname: "nick-" + deviceID,
                           roomName: room,
                           passwordRequired: passwordRequired,
                           passwordFingerprint: fingerprint,
                           isHostCandidate: host,
                           port: 9527,
                           addresses: ["192.168.1.4"],
                           isSelf: isSelf,
                           isActive: active,
                           state: state,
                           memberCount: members,
                           capacity: capacity)
    }

    tests.test("U3: host mode can target its own relay; join mode only peer hosts") {
        let own = makeCandidate("1a2b3c4d", isSelf: true)
        let ownTarget = LocalPlayElection.electTarget([own],
                                                     mode: .host,
                                                     localDeviceID: "1a2b3c4d",
                                                     roomName: "3ds2apple",
                                                     passwordRequired: false,
                                                     passwordFingerprint: nil)
        tests.expectEqual(ownTarget?.name ?? "", own.name)
        tests.expectNil(LocalPlayElection.electTarget([own],
                                                      mode: .join,
                                                      localDeviceID: "1a2b3c4d",
                                                      roomName: "3ds2apple",
                                                      passwordRequired: false,
                                                      passwordFingerprint: nil),
                        "join mode must not target our own standby/host")
    }

    tests.test("U3: standby candidates and other rooms are never join targets") {
        let peerHost = makeCandidate("00000001")
        let peerStandby = makeCandidate("00000002", host: false)
        let otherRoom = makeCandidate("00000003", room: "other-room")
        let target = LocalPlayElection.electTarget([peerStandby, otherRoom, peerHost],
                                                   mode: .join,
                                                   localDeviceID: "1a2b3c4d",
                                                   roomName: "3ds2apple",
                                                   passwordRequired: false,
                                                   passwordFingerprint: nil)
        tests.expectEqual(target?.deviceID ?? "", "00000001")
    }

    tests.test("U3: active ! candidates win over idle ones in candidate election") {
        let idle = makeCandidate("00000001")
        let active = makeCandidate("ffffffff", active: true)
        let target = LocalPlayElection.electTarget([idle, active],
                                                   mode: .join,
                                                   localDeviceID: "1a2b3c4d",
                                                   roomName: "3ds2apple",
                                                   passwordRequired: false,
                                                   passwordFingerprint: nil)
        tests.expectEqual(target?.name ?? "", active.name)
    }

    tests.test("U3: password fingerprints group candidates; missing fingerprints never match") {
        let fingerprint = "0123456789abcdef"
        let protected = makeCandidate("00000001", passwordRequired: true, fingerprint: fingerprint)
        tests.expect(LocalPlayElection.passwordGroupMatches(localPasswordRequired: true,
                                                            localFingerprint: fingerprint,
                                                            candidate: protected),
                     "same fingerprint groups")
        tests.expect(!LocalPlayElection.passwordGroupMatches(localPasswordRequired: true,
                                                             localFingerprint: "ffffffffffffffff",
                                                             candidate: protected),
                     "different password is excluded")
        tests.expect(!LocalPlayElection.passwordGroupMatches(localPasswordRequired: true,
                                                             localFingerprint: nil,
                                                             candidate: protected),
                     "empty local password cannot join a protected room")
        let open = makeCandidate("00000002")
        tests.expect(LocalPlayElection.passwordGroupMatches(localPasswordRequired: false,
                                                            localFingerprint: nil,
                                                            candidate: open),
                     "a room without a password matches")
        let noFingerprint = makeCandidate("00000003", passwordRequired: true, fingerprint: nil)
        tests.expect(!LocalPlayElection.passwordGroupMatches(localPasswordRequired: true,
                                                             localFingerprint: fingerprint,
                                                             candidate: noFingerprint),
                     "a protected candidate without pwh is not trusted")
    }

    tests.test("task-64: a stale idle residual is excluded; a live idle peer still joins the host election") {
        let own = makeCandidate("be7abaa8", isSelf: true)
        let ghost = makeCandidate("6077f779") // host=1, idle, mem=0 residual
        // Pre-task-64 election behavior (no liveness gate): the byte-min idle
        // ghost wins, which is exactly the W1 auto-start failure.
        let legacy = LocalPlayElection.electTarget([own, ghost],
                                                   mode: .host,
                                                   localDeviceID: "be7abaa8",
                                                   roomName: "3ds2apple",
                                                   passwordRequired: false,
                                                   passwordFingerprint: nil)
        tests.expectEqual(legacy?.deviceID ?? "", "6077f779", "legacy election would pick the idle ghost")
        let stale = LocalPlayAutoTargetPolicy.autoEligibleCandidates(
            own: own, peers: [ghost], reachability: ["6077f779": false], excludedDeviceIDs: [])
        tests.expectEqual(stale.count, 1, "only our own candidate survives an unreachable ghost")
        tests.expectEqual(stale.first?.deviceID ?? "", "be7abaa8")
        let staleTarget = LocalPlayElection.electTarget(stale,
                                                        mode: .host,
                                                        localDeviceID: "be7abaa8",
                                                        roomName: "3ds2apple",
                                                        passwordRequired: false,
                                                        passwordFingerprint: nil)
        tests.expectEqual(staleTarget?.isSelf ?? false, true, "A in LP + B in library -> A self-hosts")

        // A live idle host relay is reachable, so simultaneous double-Start
        // still converges on the deterministic byte-min target.
        let live = LocalPlayAutoTargetPolicy.autoEligibleCandidates(
            own: own, peers: [ghost], reachability: ["6077f779": true], excludedDeviceIDs: [])
        tests.expectEqual(live.count, 2, "a live idle host stays eligible")
        let liveTarget = LocalPlayElection.electTarget(live,
                                                       mode: .host,
                                                       localDeviceID: "be7abaa8",
                                                       roomName: "3ds2apple",
                                                       passwordRequired: false,
                                                       passwordFingerprint: nil)
        tests.expectEqual(liveTarget?.deviceID ?? "", "6077f779")
        tests.expect(!(liveTarget?.isSelf ?? true), "the live idle host wins the same-name election")

        // Unknown (probe pending) is not eligible yet; the election waits.
        let pending = LocalPlayAutoTargetPolicy.autoEligibleCandidates(
            own: own, peers: [ghost], reachability: [:], excludedDeviceIDs: [])
        tests.expectEqual(pending.count, 1)
        tests.expect(LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: [ghost], localDeviceID: "be7abaa8", roomName: "3ds2apple",
            passwordRequired: false, passwordFingerprint: nil,
            reachability: [:], inFlightDeviceIDs: [], excludedDeviceIDs: []),
                     "no probe result yet -> wait instead of self-electing")
        tests.expect(!LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: [ghost], localDeviceID: "be7abaa8", roomName: "3ds2apple",
            passwordRequired: false, passwordFingerprint: nil,
            reachability: ["6077f779": false], inFlightDeviceIDs: [], excludedDeviceIDs: []),
                     "probe finished unreachable -> no wait")
        tests.expect(LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: [ghost], localDeviceID: "be7abaa8", roomName: "3ds2apple",
            passwordRequired: false, passwordFingerprint: nil,
            reachability: ["6077f779": true], inFlightDeviceIDs: ["6077f779"], excludedDeviceIDs: []),
                     "forced re-probe of a cached-live peer is awaited before the join")
        tests.expect(!LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: [ghost], localDeviceID: "be7abaa8", roomName: "3ds2apple",
            passwordRequired: false, passwordFingerprint: nil,
            reachability: ["6077f779": true], inFlightDeviceIDs: [], excludedDeviceIDs: []),
                     "cached live peer without a running probe does not block")
    }

    tests.test("task-64: full peers are not auto-joinable, and stale ghosts are hidden from Nearby") {
        let own = makeCandidate("be7abaa8", isSelf: true)
        let liveIdle = makeCandidate("6077f779", room: "healthy")
        let liveActive = makeCandidate("11111111", active: true, room: "healthy", members: 2)
        let fullActive = makeCandidate("22222222", active: true, room: "full", members: 8, capacity: 8)
        let ghost = makeCandidate("6077f779", room: "ghost")
        tests.expect(LocalPlayAutoTargetPolicy.isJoinablePeer(liveIdle, reachability: true),
                     "live idle host relay is joinable")
        tests.expect(!LocalPlayAutoTargetPolicy.isJoinablePeer(ghost, reachability: false),
                     "stale ghost is not joinable")
        tests.expect(!LocalPlayAutoTargetPolicy.isJoinablePeer(ghost, reachability: nil),
                     "unknown probe is not joinable yet")
        tests.expect(!LocalPlayAutoTargetPolicy.isJoinablePeer(fullActive, reachability: true),
                     "a full room is never an auto-join target")
        tests.expect(!LocalPlayAutoTargetPolicy.isJoinablePeer(own, reachability: true),
                     "own candidate is handled as host-intent, not a peer")
        tests.expect(!LocalPlayAutoTargetPolicy.hasPendingPeerProbe(
            peers: [fullActive], localDeviceID: "be7abaa8", roomName: "full",
            passwordRequired: false, passwordFingerprint: nil,
            reachability: [:], inFlightDeviceIDs: ["22222222"], excludedDeviceIDs: []),
                     "a full peer never blocks the election while its probe runs")
        let eligible = LocalPlayAutoTargetPolicy.autoEligibleCandidates(
            own: own, peers: [liveIdle, fullActive],
            reachability: ["6077f779": true, "22222222": true], excludedDeviceIDs: [])
        tests.expect(!eligible.contains { $0.deviceID == "22222222" }, "full peer not in auto election")
        tests.expect(eligible.contains { $0.deviceID == "6077f779" }, "live idle peer in auto election")

        // Nearby visibility: active healthy + active full rows stay; idle ghost
        // and probe-proven unreachable active hosts are hidden.
        let candidates = [ghost, liveActive, fullActive,
                          makeCandidate("33333333", active: true, room: "unreachable", members: 1)]
        let groups = LocalPlayNearbyRooms.groups(from: candidates)
        let visible = LocalPlayAutoTargetPolicy.visibleNearbyRooms(
            groups,
            reachability: ["6077f779": true, "11111111": true, "22222222": true, "33333333": false])
        tests.expect(!visible.contains { $0.hosts.contains { $0.deviceID == "6077f779" } },
                     "idle 0/8 ghost row is hidden even when its probe succeeds")
        let fullRow = visible.first { $0.hosts.contains { $0.deviceID == "22222222" } }
        tests.expectNotNil(fullRow, "active full row stays visible")
        tests.expect(fullRow?.isFull ?? false, "active full row still renders Full/disabled")
        tests.expect(!visible.contains { $0.hosts.contains { $0.deviceID == "33333333" } },
                     "probe-proven unreachable active host is hidden")
        tests.expect(visible.contains { $0.hosts.contains { $0.deviceID == "11111111" } },
                     "healthy active host remains")
    }

    tests.test("task-64: dead-target failure policy falls back to self-host; real room answers do not") {
        tests.expectEqual(LocalPlayAutoTargetPolicy.probeAttempts, 2, "one retry for Wi-Fi jitter")
        tests.expect(LocalPlayAutoTargetPolicy.probeTimeout >= 0.6
                        && LocalPlayAutoTargetPolicy.probeTimeout <= 1.0,
                     "probe timeout stays in the 0.6-1.0 s range")
        tests.expectEqual(LocalPlayAutoTargetPolicy.maxJoinFallbacks, 3)
        for kind in [LocalPlayErrorKind.unreachable, .timeout, .roomLost, .badAddress] {
            tests.expect(LocalPlayAutoTargetPolicy.shouldExcludeOnFailure(kind),
                         "\(kind) excludes the dead target")
            tests.expect(LocalPlayAutoTargetPolicy.shouldFallbackToSelfHost(isHostIntent: true, failureKind: kind),
                         "host-intent falls back to self-host on \(kind)")
            tests.expect(!LocalPlayAutoTargetPolicy.shouldFallbackToSelfHost(isHostIntent: false, failureKind: kind),
                         "guest re-elects instead of self-hosting on \(kind)")
        }
        for kind in [LocalPlayErrorKind.refusedFull, .refusedPassword, .refusedNickname,
                     .permissionDenied, .portInUse, .internalError, LocalPlayErrorKind.none] {
            tests.expect(!LocalPlayAutoTargetPolicy.shouldExcludeOnFailure(kind),
                         "\(kind) keeps its existing error/retry UI")
            tests.expect(!LocalPlayAutoTargetPolicy.shouldFallbackToSelfHost(isHostIntent: true, failureKind: kind),
                         "host-intent does not silently self-host on \(kind)")
        }
        tests.expect(LocalPlayAutoTargetPolicy.isUnreachableErrorText(
            "could not reach 192.168.3.14:9527, Connection refused (os error 61)"),
                     "runtime connection-refused text is classified as dead target")
        tests.expect(LocalPlayAutoTargetPolicy.isUnreachableErrorText("the room is full") == false,
                     "refusedFull text is not a dead target")
        tests.expect(LocalPlayAutoTargetPolicy.isUnreachableErrorText("RoomLost: relay closed"))
        tests.expect(!LocalPlayAutoTargetPolicy.shouldExcludeOnFailure(nil),
                     "unknown failure kind keeps the normal error card")
    }

    tests.test("task-64: election exclusion drops a failed target and keeps guest fallback options") {
        let own = makeCandidate("be7abaa8", isSelf: true)
        let ghost = makeCandidate("6077f779")
        let other = makeCandidate("11111111", active: true, members: 1)
        let hostTarget = LocalPlayElection.electTarget([own, ghost],
                                                       mode: .host,
                                                       localDeviceID: "be7abaa8",
                                                       roomName: "3ds2apple",
                                                       passwordRequired: false,
                                                       passwordFingerprint: nil,
                                                       excludingDeviceIDs: ["6077f779"])
        tests.expectEqual(hostTarget?.deviceID ?? "", "be7abaa8", "host fallback elects self")
        let guestTarget = LocalPlayElection.electTarget([ghost, other],
                                                        mode: .join,
                                                        localDeviceID: "be7abaa8",
                                                        roomName: "3ds2apple",
                                                        passwordRequired: false,
                                                        passwordFingerprint: nil,
                                                        excludingDeviceIDs: ["6077f779"])
        tests.expectEqual(guestTarget?.deviceID ?? "", "11111111", "guest re-elects the remaining live host")
        tests.expectNil(LocalPlayElection.electTarget([ghost],
                                                      mode: .join,
                                                      localDeviceID: "be7abaa8",
                                                      roomName: "3ds2apple",
                                                      passwordRequired: false,
                                                      passwordFingerprint: nil,
                                                      excludingDeviceIDs: ["6077f779"]),
                        "guest with only a dead target has no candidate -> wait/Retry")
    }

    tests.test("U3: settle requires the window plus two identical results") {
        var tracker = LocalPlaySettleTracker(settleInterval: 1.0, requiredStableResults: 2)
        let target = makeCandidate("00000001")
        tracker.discoveryChanged()
        tests.expectEqual(tracker.generation, 1)

        let first = tracker.observe(target: target, now: 0)
        guard case .waiting(let firstGeneration, let deadline) = first else {
            tests.fail("first observation must wait")
            return
        }
        tests.expectEqual(firstGeneration, 1)
        tests.expectEqual(deadline, 1.0)

        let inWindow = tracker.observe(target: target, now: 0.5)
        if case .waiting = inWindow {} else { tests.fail("no join inside the settle window") }

        let oneResult = tracker.observe(target: target, now: 1.01)
        if case .waiting = oneResult {} else { tests.fail("one stable result is not enough") }

        let ready = tracker.observe(target: target, now: 1.2)
        guard case .ready(let readyTarget, let readyGeneration) = ready else {
            tests.fail("two stable results after the window must be ready")
            return
        }
        tests.expectEqual(readyTarget.name, target.name)
        tests.expectEqual(readyGeneration, 1)
    }

    tests.test("U3: discovery changes bump the generation and stale results are dropped") {
        var tracker = LocalPlaySettleTracker(settleInterval: 1.0, requiredStableResults: 2)
        let target = makeCandidate("00000001")
        tracker.discoveryChanged()
        _ = tracker.observe(target: target, now: 0)
        _ = tracker.observe(target: target, now: 1.1)
        let ready = tracker.observe(target: target, now: 1.2)
        guard case .ready(_, let oldGeneration) = ready else {
            tests.fail("expected a ready decision")
            return
        }
        tracker.discoveryChanged()
        tests.expectEqual(tracker.generation, oldGeneration + 1)
        tests.expect(!tracker.isCurrent(generation: oldGeneration),
                     "the pre-change decision must be stale")
        let afterChange = tracker.observe(target: target, now: 1.3)
        guard case .waiting(let newGeneration, _) = afterChange else {
            tests.fail("a discovery change must restart settle")
            return
        }
        tests.expectEqual(newGeneration, oldGeneration + 1)
    }

    tests.test("U3: a changed target resets the settle window") {
        var tracker = LocalPlaySettleTracker(settleInterval: 1.0, requiredStableResults: 2)
        let first = makeCandidate("00000001")
        let second = makeCandidate("00000002")
        tracker.discoveryChanged()
        _ = tracker.observe(target: first, now: 0)
        _ = tracker.observe(target: first, now: 1.1)
        let changed = tracker.observe(target: second, now: 1.2)
        if case .waiting = changed {} else { tests.fail("a changed target must wait again") }
    }

    tests.test("U3: a live room freezes the target; leave unfreezes and re-elects") {
        var tracker = LocalPlaySettleTracker(settleInterval: 1.0, requiredStableResults: 2)
        let target = makeCandidate("00000001")
        let other = makeCandidate("00000002")
        tracker.discoveryChanged()
        tracker.freeze(on: target)
        guard case .frozen(let frozen) = tracker.observe(target: other, now: 100) else {
            tests.fail("a live room must keep the frozen target")
            return
        }
        tests.expectEqual(frozen.name, target.name)
        tracker.discoveryChanged()
        tests.expect(tracker.isFrozen, "discovery changes do not switch a live room")
        if case .frozen = tracker.observe(target: other, now: 101) {} else {
            tests.fail("still frozen after a discovery change")
        }
        tracker.unfreeze()
        guard case .noCandidate = tracker.observe(target: nil, now: 102) else {
            tests.fail("unfreeze allows noCandidate")
            return
        }
        tests.expect(!tracker.isFrozen)
    }

    tests.test("U3: no eligible candidate never produces a ready target") {
        var tracker = LocalPlaySettleTracker(settleInterval: 1.0, requiredStableResults: 2)
        tracker.discoveryChanged()
        guard case .noCandidate(let generation) = tracker.observe(target: nil, now: 0) else {
            tests.fail("empty candidate set must be noCandidate")
            return
        }
        tests.expectEqual(generation, 1)
        tests.expectNil(LocalPlayElection.electTarget([], mode: .join,
                                                      localDeviceID: "1a2b3c4d",
                                                      roomName: "3ds2apple",
                                                      passwordRequired: false,
                                                      passwordFingerprint: nil),
                        "no peer must not auto-join an empty room")
    }
}

// MARK: - Discovery: interface selection (U6)

func runDiscoveryInterfaceTests() {
    tests.test("U6: only en/bridge interfaces with usable IPv4 are advertised") {
        let interfaces = [
            LocalPlayIPv4Interface(name: "en0", address: "192.168.1.4"),
            LocalPlayIPv4Interface(name: "bridge100", address: "172.20.10.1"),
            LocalPlayIPv4Interface(name: "pdp_ip0", address: "10.92.5.49"),
            LocalPlayIPv4Interface(name: "utun0", address: "10.0.0.2"),
            LocalPlayIPv4Interface(name: "ipsec0", address: "10.0.0.3"),
            LocalPlayIPv4Interface(name: "lo0", address: "127.0.0.1", isLoopback: true),
            LocalPlayIPv4Interface(name: "awdl0", address: "169.254.1.1", isLinkLocal: true),
            LocalPlayIPv4Interface(name: "llw0", address: "169.254.1.2", isLinkLocal: true),
            LocalPlayIPv4Interface(name: "en1", address: "169.254.10.20", isLinkLocal: true),
            LocalPlayIPv4Interface(name: "en2", address: "192.168.1.4"),
            LocalPlayIPv4Interface(name: "en3", address: "127.0.0.2"),
        ]
        tests.expectEqual(LocalPlayInterfaceSelection.usableAddresses(from: interfaces),
                          ["192.168.1.4", "172.20.10.1"])
        tests.expectEqual(LocalPlayInterfaceSelection.preferredAddress(from: interfaces) ?? "", "192.168.1.4")
        tests.expectNil(LocalPlayInterfaceSelection.preferredAddress(from: [
            LocalPlayIPv4Interface(name: "pdp_ip0", address: "10.92.5.49"),
        ]), "cellular only means no LAN address")
    }

    tests.test("U6: en0 ranks before bridge, then other Wi-Fi interfaces") {
        let interfaces = [
            LocalPlayIPv4Interface(name: "en1", address: "192.168.1.20"),
            LocalPlayIPv4Interface(name: "bridge100", address: "172.20.10.1"),
            LocalPlayIPv4Interface(name: "en0", address: "192.168.1.4"),
        ]
        tests.expectEqual(LocalPlayInterfaceSelection.usableAddresses(from: interfaces),
                          ["192.168.1.4", "172.20.10.1", "192.168.1.20"])
        tests.expect(LocalPlayInterfaceSelection.rank(interfaces[2]) < LocalPlayInterfaceSelection.rank(interfaces[1]),
                     "en0 before bridge")
        tests.expect(LocalPlayInterfaceSelection.rank(interfaces[1]) < LocalPlayInterfaceSelection.rank(interfaces[0]),
                     "bridge before other en")
    }

    tests.test("U6: the peer address sharing our subnet is preferred") {
        tests.expectEqual(LocalPlayInterfaceSelection.targetAddress(from: ["192.168.9.4", "192.168.1.4"],
                                                                    localAddresses: ["192.168.1.11"]) ?? "",
                          "192.168.1.4")
        tests.expectEqual(LocalPlayInterfaceSelection.targetAddress(from: ["10.0.0.5"],
                                                                    localAddresses: ["192.168.1.11"]) ?? "",
                          "10.0.0.5")
        tests.expectNil(LocalPlayInterfaceSelection.targetAddress(from: ["127.0.0.1", "169.254.1.1"],
                                                                  localAddresses: ["192.168.1.11"]),
                        "no usable peer address")
        tests.expect(LocalPlayInterfaceSelection.sameSubnet("192.168.1.4", "192.168.1.11"), "/24 same subnet")
        tests.expect(!LocalPlayInterfaceSelection.sameSubnet("192.168.2.4", "192.168.1.11"), "different /24")
    }

    tests.test("U6: invalid, loopback, link-local and rejected interfaces are filtered") {
        tests.expect(!LocalPlayInterfaceSelection.isUsableAddress("0.0.0.0"), "zero address")
        tests.expect(!LocalPlayInterfaceSelection.isUsableAddress("127.0.0.1"), "loopback")
        tests.expect(!LocalPlayInterfaceSelection.isUsableAddress("169.254.1.1"), "link-local")
        tests.expect(!LocalPlayInterfaceSelection.isUsableAddress("192.168.1"), "not a dotted quad")
        tests.expect(!LocalPlayInterfaceSelection.isAllowedInterfaceName("pdp_ip0"), "cellular name")
        tests.expect(LocalPlayInterfaceSelection.isRejectedInterfaceName("utun0"), "tunnel name")
        tests.expect(LocalPlayInterfaceSelection.isAllowedInterfaceName("bridge100"), "hotspot bridge")
        tests.expect(!LocalPlayInterfaceSelection.isUsable(LocalPlayIPv4Interface(name: "en0",
                                                                                   address: "192.168.1.4",
                                                                                   isUp: false)),
                     "down interface")
        tests.expect(!LocalPlayInterfaceSelection.isUsable(LocalPlayIPv4Interface(name: "pdp_ip0",
                                                                                   address: "10.92.5.49")),
                     "cellular interface")
    }
}

// MARK: - Discovery: permission/background state machine (U7)

final class LocalPlayMockDiscoveryTransport: LocalPlayDiscoveryTransport {
    struct TXTUpdate {
        let name: String
        let txt: [String: String]
    }
    var onEvent: ((LocalPlayDiscoveryEvent) -> Void)?
    private(set) var publishedSpecs: [LocalPlayDiscoveryServiceSpec] = []
    private(set) var unpublishedNames: [String] = []
    private(set) var browseStartCount = 0
    private(set) var browseStopCount = 0
    private(set) var resolvedNames: [String] = []
    private(set) var updatedTXTRecords: [TXTUpdate] = []
    /// Simulates a failed in-place TXT update (engine must fall back to republish).
    var updateTXTSucceeds = true

    func publish(_ spec: LocalPlayDiscoveryServiceSpec) {
        publishedSpecs.append(spec)
    }

    func unpublish(name: String) {
        unpublishedNames.append(name)
    }

    func startBrowsing(type: String, domain: String) {
        browseStartCount += 1
    }

    func stopBrowsing() {
        browseStopCount += 1
    }

    func resolve(name: String) {
        resolvedNames.append(name)
    }

    @discardableResult
    func updateTXTRecord(name: String, txt: [String: String]) -> Bool {
        updatedTXTRecords.append(TXTUpdate(name: name, txt: txt))
        return updateTXTSucceeds
    }

    func emit(_ event: LocalPlayDiscoveryEvent) {
        onEvent?(event)
    }
}

func runDiscoveryStateMachineTests() {
    let ownDeviceID = "1a2b3c4d"
    func configuration() -> LocalPlayDiscoveryConfiguration {
        LocalPlayDiscoveryConfiguration(deviceID: ownDeviceID)
    }
    func ownCandidate(active: Bool = false) -> LocalPlayCandidate {
        LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: ownDeviceID, isActive: active),
                           deviceID: ownDeviceID,
                           nickname: "me",
                           roomName: "3ds2apple",
                           passwordRequired: false,
                           passwordFingerprint: nil,
                           isHostCandidate: true,
                           port: 9527,
                           addresses: ["192.168.1.4"],
                           isSelf: true,
                           isActive: active,
                           state: "idle")
    }
    func peerTXT(_ deviceID: String, host: Bool,
                 members: Int = 0,
                 capacity: Int = LocalPlayProtocol.maxMembers) -> [String: String] {
        LocalPlayTXTRecord.make(deviceID: deviceID,
                                nickname: "peer",
                                roomName: "3ds2apple",
                                password: "",
                                isHostCandidate: host,
                                port: 9527,
                                memberCount: members,
                                capacity: capacity).encodedFields()
    }

    tests.test("U7: a ready browser is never permission evidence") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: false)
        engine.start(ownCandidate: ownCandidate())
        engine.handle(.browserReady)
        tests.expect(!engine.permissionGranted, "ready must not grant the permission")
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.waitingForPermission)
        tests.expectEqual(transport.publishedSpecs.count, 0)
        tests.expectEqual(transport.browseStartCount, 0)
    }

    tests.test("U7: a confirmed permission starts publishing and browsing") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: false)
        let own = ownCandidate()
        engine.start(ownCandidate: own)
        engine.setPermissionGranted(true)
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.browsing)
        tests.expectEqual(transport.publishedSpecs.count, 1)
        tests.expectEqual(transport.publishedSpecs.first?.name ?? "", own.name)
        tests.expectEqual(transport.browseStartCount, 1)
        engine.handle(.published(name: own.name))
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.browsing)
    }

    tests.test("U7: the background -72000 is not a denial and foreground restarts") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        let own = ownCandidate()
        engine.start(ownCandidate: own)
        engine.enterBackground()
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.background)
        tests.expectEqual(transport.publishedSpecs.count, 1)
        tests.expectEqual(transport.browseStopCount, 1)
        engine.handle(.publishFailed(name: own.name,
                                     code: LocalPlayDiscoveryFailure.backgroundServiceErrorCode,
                                     message: "NSNetServicesErrorDomain -72000"))
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.background)
        tests.expect(engine.lastFailure == .backgroundSuspended, "background suspension, not denied")
        tests.expect(engine.permissionGranted, "background suspension is not a denial")
        engine.enterForeground()
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.browsing)
        tests.expectEqual(transport.publishedSpecs.count, 2)
        tests.expectEqual(transport.browseStartCount, 2)
    }

    tests.test("U7: a foreground policy failure is a permission denial") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        let own = ownCandidate()
        engine.start(ownCandidate: own)
        engine.handle(.publishFailed(name: own.name,
                                     code: -72000,
                                     message: "The operation is not permitted (policy)."))
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.denied)
        tests.expect(engine.lastFailure == .permissionDenied, "foreground policy failure is denied")
        engine.handle(.browserFailed(code: -72000, message: "policy denied"))
        tests.expect(engine.lastFailure == .permissionDenied, "foreground policy failure is denied")
        engine.handle(.browserReady)
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.denied,
                          "ready must not clear a denial")
        // A re-confirmed permission restarts publishing/browsing.
        engine.setPermissionGranted(true)
        tests.expectEqual(engine.state, LocalPlayDiscoveryEngine.State.browsing)
        tests.expectEqual(transport.publishedSpecs.count, 2)
        tests.expectEqual(transport.browseStartCount, 2)
    }

    tests.test("U7: resolving, deduplicating and removing peer candidates") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        engine.start(ownCandidate: ownCandidate())
        let peerID = "00000001"
        let peerName = LocalPlayElection.fullServiceName(deviceID: peerID, isActive: false)
        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.4"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true)))
        tests.expectEqual(engine.candidates.count, 1)
        tests.expectEqual(engine.candidates.first?.deviceID ?? "", peerID)
        tests.expectEqual(engine.candidates.first?.addresses.first ?? "", "192.168.1.4")
        tests.expect(!(engine.candidates.first?.isActive ?? true), "idle service")
        tests.expect(engine.electionCandidates().count == 2, "own candidate plus peer")

        // A rename to the active ! name replaces the entry (old name cleanup).
        let activeName = LocalPlayElection.fullServiceName(deviceID: peerID, isActive: true)
        engine.handle(.resolved(name: activeName,
                                addresses: ["192.168.1.4"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true)))
        tests.expectEqual(engine.candidates.count, 1, "one device keeps one candidate")
        tests.expectEqual(engine.candidates.first?.name ?? "", activeName)
        tests.expect(engine.candidates.first?.isActive ?? false, "active marker")
        engine.handle(.removed(name: activeName))
        tests.expectEqual(engine.candidates.count, 0)

        // Self services (current and stale renamed) are never peers.
        engine.handle(.resolved(name: ownCandidate(active: true).name,
                                addresses: ["192.168.1.4"],
                                port: 9527,
                                txt: LocalPlayTXTRecord.make(deviceID: ownDeviceID,
                                                             nickname: "me",
                                                             roomName: "3ds2apple",
                                                             password: "",
                                                             isHostCandidate: true,
                                                             port: 9527).encodedFields()))
        tests.expectEqual(engine.candidates.count, 0)
    }

    tests.test("U7: invalid peer TXT and unusable addresses are ignored") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        engine.start(ownCandidate: ownCandidate())
        let peerID = "00000002"
        let peerName = LocalPlayElection.fullServiceName(deviceID: peerID, isActive: false)
        var badTXT = peerTXT(peerID, host: true)
        badTXT["proto"] = "2"
        engine.handle(.resolved(name: peerName, addresses: ["192.168.1.5"], port: 9527, txt: badTXT))
        tests.expectEqual(engine.candidates.count, 0, "protocol mismatch")
        engine.handle(.resolved(name: peerName, addresses: [], port: 9527, txt: peerTXT(peerID, host: true)))
        tests.expectEqual(engine.candidates.count, 0, "no address")
        engine.handle(.resolved(name: peerName, addresses: ["127.0.0.1"], port: 9527, txt: peerTXT(peerID, host: true)))
        tests.expectEqual(engine.candidates.count, 0, "loopback address")
        engine.handle(.resolved(name: "3ds2apple-ldn-!0000000",
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT("00000003", host: true)))
        tests.expectEqual(engine.candidates.count, 0, "malformed service name")
    }

    tests.test("task-61: refreshCandidates re-resolves peers and updates Nearby capacity/full state") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        engine.start(ownCandidate: ownCandidate())
        let peerID = "00000004"
        let peerName = LocalPlayElection.fullServiceName(deviceID: peerID, isActive: true)
        var notifications = 0
        engine.onCandidatesChanged = { _ in notifications += 1 }
        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true, members: 1, capacity: 8)))
        tests.expectEqual(notifications, 1)
        let before = LocalPlayNearbyRooms.groups(from: engine.candidates)
        tests.expectEqual(before.first?.memberCount ?? -1, 1)
        tests.expect(!(before.first?.isFull ?? true), "1/8 is not full")

        // Periodic refresh asks the transport to re-resolve the known peers.
        engine.refreshCandidates()
        tests.expectEqual(transport.resolvedNames.last ?? "", peerName)
        tests.expectEqual(transport.browseStartCount, 1, "lightweight refresh does not restart browsing")

        // Host republished TXT mem=8 cap=8; the fresh resolve updates the row.
        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true, members: 8, capacity: 8)))
        let after = LocalPlayNearbyRooms.groups(from: engine.candidates)
        tests.expectEqual(after.first?.memberCount ?? -1, 8)
        tests.expectEqual(after.first?.capacity ?? -1, 8)
        tests.expect(after.first?.isFull ?? false, "8/8 is full -> Join disabled in UI")
        tests.expectEqual(notifications, 2)

        // An unchanged re-resolve must not notify (would reset election settle).
        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true, members: 8, capacity: 8)))
        tests.expectEqual(notifications, 2, "unchanged TXT is silent")
    }

    tests.test("task-61: forceRebrowse restarts browsing and keeps rows until fresh TXT") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        engine.start(ownCandidate: ownCandidate())
        let peerID = "00000005"
        let peerName = LocalPlayElection.fullServiceName(deviceID: peerID, isActive: true)
        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true, members: 1, capacity: 8)))
        let cached = engine.candidates

        engine.refreshCandidates(forceRebrowse: true)
        tests.expectEqual(transport.browseStopCount, 1, "browser restarted")
        tests.expectEqual(transport.browseStartCount, 2)
        tests.expect(transport.resolvedNames.isEmpty, "rebrowse resolves via the new browse/found flow")
        tests.expectEqual(engine.candidates, cached, "row kept while the new browse resolves (no flicker)")

        engine.handle(.resolved(name: peerName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(peerID, host: true, members: 8, capacity: 8)))
        let groups = LocalPlayNearbyRooms.groups(from: engine.candidates)
        tests.expectEqual(groups.first?.memberCount ?? -1, 8)
        tests.expect(groups.first?.isFull ?? false, "fresh resolve marks the room full")
    }

    tests.test("task-61: refreshCandidates respects permission and background state") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: false)
        engine.start(ownCandidate: ownCandidate())
        engine.refreshCandidates(forceRebrowse: true)
        tests.expect(transport.resolvedNames.isEmpty, "no permission: no resolve")
        tests.expectEqual(transport.browseStartCount, 0, "no permission: no browse")

        engine.setPermissionGranted(true)
        engine.handle(.resolved(name: LocalPlayElection.fullServiceName(deviceID: "00000006", isActive: true),
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT("00000006", host: true, members: 1, capacity: 8)))
        let resolvedBefore = transport.resolvedNames.count
        let startedBefore = transport.browseStartCount
        engine.enterBackground()
        engine.refreshCandidates(forceRebrowse: true)
        tests.expectEqual(transport.resolvedNames.count, resolvedBefore, "background: no resolve")
        tests.expectEqual(transport.browseStartCount, startedBefore, "background: no browse")
    }

    tests.test("task-61: rebrowse stale sweep drops vanished rows and keeps re-resolved ones") {
        let transport = LocalPlayMockDiscoveryTransport()
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration(),
                                              permissionGranted: true)
        engine.start(ownCandidate: ownCandidate())
        let keepID = "00000007"
        let goneID = "00000008"
        let keepName = LocalPlayElection.fullServiceName(deviceID: keepID, isActive: true)
        let goneName = LocalPlayElection.fullServiceName(deviceID: goneID, isActive: true)
        engine.handle(.resolved(name: keepName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(keepID, host: true, members: 1, capacity: 8)))
        var goneTXT = peerTXT(goneID, host: true, members: 1, capacity: 8)
        goneTXT["room"] = "other-room"
        engine.handle(.resolved(name: goneName,
                                addresses: ["192.168.1.6"],
                                port: 9527,
                                txt: goneTXT))
        tests.expectEqual(engine.candidates.count, 2)

        engine.refreshCandidates(forceRebrowse: true)
        // The kept host re-resolves with its new mem/cap; the other room vanished.
        engine.handle(.resolved(name: keepName,
                                addresses: ["192.168.1.5"],
                                port: 9527,
                                txt: peerTXT(keepID, host: true, members: 8, capacity: 8)))
        engine.sweepStaleCandidatesAfterRebrowse()
        tests.expectEqual(engine.candidates.count, 1, "unresolved row swept after the grace period")
        tests.expectEqual(engine.candidates.first?.deviceID ?? "", keepID)
        tests.expectEqual(engine.candidates.first?.memberCount ?? -1, 8)
        let groups = LocalPlayNearbyRooms.groups(from: engine.candidates)
        tests.expectEqual(groups.count, 1)
        tests.expect(groups.first?.isFull ?? false, "kept room shows Full after the fresh resolve")
        engine.sweepStaleCandidatesAfterRebrowse()
        tests.expectEqual(engine.candidates.count, 1, "sweep is one-shot per rebrowse")
    }
}

// MARK: - Relay status + nearby rooms (task-48)

func runRelayModelTests() {
    tests.test("the schema-2 relay block decodes and drives the ! marker") {
        let json = """
        {"schema":2,"state":"off","role":"none","address":"","members":[],"relay":{"running":true,"port":9527,"name":"3ds2apple","passwordRequired":false,"hasMembers":true,"members":2,"owned":true,"hostFlag":false},"error":{"kind":"none","message":""},"elapsedMs":0}
        """
        let status = tests.expectNotNil(LocalPlayStatus.decode(json: json))
        tests.expectEqual(status?.relay?.running ?? false, true)
        tests.expectEqual(status?.relayPort ?? 0, 9527)
        tests.expectEqual(status?.relayHasMembers ?? false, true)
        tests.expectEqual(status?.relay?.members ?? -1, 2)
        tests.expectEqual(status?.relay?.owned ?? false, true)
        tests.expectEqual(status?.relay?.hostFlag ?? true, false)
        tests.expectEqual(status?.state ?? .failed, .off)
        tests.expect(!(status?.isRoomUp ?? true), "a relay-only document has no room")
    }

    tests.test("older documents without the relay block still decode") {
        let status = tests.expectNotNil(LocalPlayStatus.decode(json: LocalPlayFixtures.statusJSON()))
        tests.expectNil(status?.relay, "missing relay block")
        tests.expectEqual(status?.state ?? .off, .connected)
    }

    tests.test("nearby rooms group host candidates by room and password group") {
        func candidate(_ id: String, room: String, active: Bool = false,
                       password: String? = nil, host: Bool = true, self isSelf: Bool = false,
                       members: Int = 0, capacity: Int = LocalPlayProtocol.maxMembers) -> LocalPlayCandidate {
            LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: id, isActive: active),
                               deviceID: id,
                               nickname: "nick-" + id,
                               roomName: room,
                               passwordRequired: password != nil,
                               passwordFingerprint: password,
                               isHostCandidate: host,
                               port: 9527,
                               addresses: ["192.168.1.4"],
                               isSelf: isSelf,
                               isActive: active,
                               memberCount: members,
                               capacity: capacity)
        }
        let fingerprint = "0123456789abcdef"
        let candidates = [
            candidate("00000001", room: "3ds2apple"),
            candidate("00000002", room: "3ds2apple"),
            candidate("00000003", room: "3ds2apple", active: true),
            candidate("00000004", room: "other"),
            candidate("00000005", room: "3ds2apple", password: fingerprint),
            candidate("00000006", room: "3ds2apple", host: false),
            candidate("00000007", room: "3ds2apple", self: true),
        ]
        let groups = LocalPlayNearbyRooms.groups(from: candidates)
        tests.expectEqual(groups.count, 3)
        tests.expectEqual(groups.first?.roomName ?? "", "3ds2apple")
        tests.expect(groups.first?.isActive ?? false, "active group sorts first")
        let openGroup = groups.first { $0.roomName == "3ds2apple" && $0.passwordFingerprint == nil }
        tests.expectEqual(openGroup?.hosts.count ?? 0, 3)
        // The active relay's service name carries "!" (0x21), which sorts
        // before digits in the byte-wise order, so the active host is the
        // group's first host and the row's displayed nickname.
        tests.expectEqual(openGroup?.hosts.first?.deviceID ?? "", "00000003")
        tests.expectEqual(openGroup?.hostNickname ?? "", "nick-00000003")
        tests.expectEqual(openGroup?.memberCount ?? -1, 0)
        tests.expectEqual(openGroup?.capacity ?? -1, 8)
        tests.expect(!(openGroup?.isFull ?? true), "0/8 is not full")
        let protectedGroup = groups.first { $0.passwordFingerprint == fingerprint }
        tests.expectEqual(protectedGroup?.hosts.count ?? 0, 1)
        tests.expectEqual(protectedGroup?.passwordRequired ?? false, true)
        tests.expect(!groups.contains { $0.hosts.contains { $0.isSelf } }, "own candidate is not a nearby room")
        tests.expect(!groups.contains { $0.hosts.contains { !$0.isHostCandidate } }, "standby is not a room row")
    }

    tests.test("nearby groups take the active host's mem/cap and mark full rooms") {
        func candidate(_ id: String, room: String, active: Bool = false,
                       members: Int = 0,
                       capacity: Int = LocalPlayProtocol.maxMembers) -> LocalPlayCandidate {
            LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: id, isActive: active),
                               deviceID: id,
                               nickname: "nick-" + id,
                               roomName: room,
                               passwordRequired: false,
                               passwordFingerprint: nil,
                               isHostCandidate: true,
                               port: 9527,
                               addresses: ["192.168.1.4"],
                               isActive: active,
                               memberCount: members,
                               capacity: capacity)
        }
        let candidates = [
            candidate("00000010", room: "open", members: 0, capacity: 8),          // idle host
            candidate("00000011", room: "open", active: true, members: 3, capacity: 8), // active host wins
            candidate("00000012", room: "full", active: true, members: 8, capacity: 8),
            candidate("00000013", room: "full", members: 0, capacity: 8),
            candidate("00000014", room: "idleonly", members: 2, capacity: 8),
            candidate("00000015", room: "cap16", active: true, members: 10, capacity: 16),
            candidate("00000016", room: "capbad", active: true, members: 4, capacity: 0),
        ]
        let groups = LocalPlayNearbyRooms.groups(from: candidates)
        let open = groups.first { $0.roomName == "open" }
        tests.expectEqual(open?.memberCount ?? -1, 3, "active host's mem")
        tests.expectEqual(open?.capacity ?? -1, 8)
        tests.expect(!(open?.isFull ?? true), "3/8 is not full")

        let full = groups.first { $0.roomName == "full" }
        tests.expectEqual(full?.memberCount ?? -1, 8)
        tests.expectEqual(full?.capacity ?? -1, 8)
        tests.expect(full?.isFull ?? false, "8/8 is full")

        let idleOnly = groups.first { $0.roomName == "idleonly" }
        tests.expectEqual(idleOnly?.memberCount ?? -1, 2, "no active host -> first host's mem")
        tests.expectEqual(idleOnly?.capacity ?? -1, 8)

        let cap16 = groups.first { $0.roomName == "cap16" }
        tests.expectEqual(cap16?.memberCount ?? -1, 10)
        tests.expectEqual(cap16?.capacity ?? -1, 16)
        tests.expect(!(cap16?.isFull ?? true), "10/16 is not full")

        let capBad = groups.first { $0.roomName == "capbad" }
        tests.expectEqual(capBad?.capacity ?? -1, 8, "invalid capacity falls back to 8")
        tests.expectEqual(capBad?.memberCount ?? -1, 4)
    }

    tests.test("task-61: nearby refresh policy (2s re-resolve; 5.5s sweep grace after explicit rebrowse)") {
        tests.expectEqual(LocalPlayNearbyRefreshPolicy.resolveInterval, 2.0)
        tests.expectEqual(LocalPlayNearbyRefreshPolicy.rebrowseSweepDelay, 5.5)
        tests.expect(LocalPlayNearbyRefreshPolicy.rebrowseSweepDelay > LocalPlayNearbyRefreshPolicy.resolveInterval,
                     "sweep grace is longer than one resolve interval")
    }
}

// MARK: - Host-vs-host lifecycle (task-52)

func runHostElectionLifecycleTests() {
    func host(_ id: String, self isSelf: Bool = false, active: Bool = false) -> LocalPlayCandidate {
        LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: id, isActive: active),
                           deviceID: id,
                           nickname: "nick-" + id,
                           roomName: "3ds2apple",
                           passwordRequired: false,
                           passwordFingerprint: nil,
                           isHostCandidate: true,
                           port: 9527,
                           addresses: ["192.168.1.4"],
                           isSelf: isSelf,
                           isActive: active)
    }
    tests.test("only a losing host-intent device downgrades its own relay") {
        tests.expect(LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: false,
                                                                         hostIntent: true),
                     "losing host stops its relay")
        tests.expect(!LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: true,
                                                                          hostIntent: true),
                     "the winning host keeps its relay")
        tests.expect(!LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: false,
                                                                          hostIntent: false),
                     "a guest never owns a relay to downgrade")
    }
    tests.test("two hosts converge on the same relay and only the loser downgrades") {
        // Perspective A (local id 1a2b3c4d).
        let selfA = host("1a2b3c4d", self: true)
        let peerB = host("00000001")
        let targetA = LocalPlayElection.electTarget([selfA, peerB],
                                                    mode: .host,
                                                    localDeviceID: "1a2b3c4d",
                                                    roomName: "3ds2apple",
                                                    passwordRequired: false,
                                                    passwordFingerprint: nil)
        // Perspective B (local id 00000001).
        let selfB = host("00000001", self: true)
        let peerA = host("1a2b3c4d")
        let targetB = LocalPlayElection.electTarget([selfB, peerA],
                                                    mode: .host,
                                                    localDeviceID: "00000001",
                                                    roomName: "3ds2apple",
                                                    passwordRequired: false,
                                                    passwordFingerprint: nil)
        tests.expectEqual(targetA?.deviceID ?? "", "00000001")
        tests.expectEqual(targetB?.deviceID ?? "", "00000001")
        tests.expectEqual(targetA?.name ?? "", targetB?.name ?? "", "both elect the same relay")
        tests.expect(LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: targetA?.isSelf == true,
                                                                         hostIntent: true),
                     "A lost and must stop its relay")
        tests.expect(!LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: targetB?.isSelf == true,
                                                                          hostIntent: true),
                     "B won and keeps its relay")
    }
    tests.test("an active ! peer wins the host election and the idle host downgrades") {
        let idleSelf = host("1a2b3c4d", self: true)
        let activePeer = host("ffffffff", active: true)
        let target = LocalPlayElection.electTarget([idleSelf, activePeer],
                                                   mode: .host,
                                                   localDeviceID: "1a2b3c4d",
                                                   roomName: "3ds2apple",
                                                   passwordRequired: false,
                                                   passwordFingerprint: nil)
        tests.expectEqual(target?.deviceID ?? "", "ffffffff")
        tests.expect(LocalPlayHostElectionPolicy.shouldDowngradeOwnRelay(targetIsSelf: target?.isSelf == true,
                                                                         hostIntent: true),
                     "the idle host stops its relay before joining the active one")
    }
}

// MARK: - Publish churn (task-54 stage 2)

func runDiscoveryPublishChurnTests() {
    tests.test("task-61: unchanged own candidate is a no-op; ! change republishes; mem/cap update TXT in place") {
        let transport = LocalPlayMockDiscoveryTransport()
        let configuration = LocalPlayDiscoveryConfiguration(deviceID: "1a2b3c4d")
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration,
                                              permissionGranted: true)
        let idle = LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: "1a2b3c4d", isActive: false),
                                      deviceID: "1a2b3c4d",
                                      nickname: "me",
                                      roomName: "3ds2apple",
                                      passwordRequired: false,
                                      passwordFingerprint: nil,
                                      isHostCandidate: true,
                                      port: 9527,
                                      addresses: ["192.168.1.4"],
                                      isSelf: true,
                                      isActive: false)
        engine.start(ownCandidate: idle)
        tests.expectEqual(transport.publishedSpecs.count, 1)
        for _ in 0..<5 {
            engine.updateOwnCandidate(idle)
        }
        tests.expectEqual(transport.publishedSpecs.count, 1, "unchanged polls are a no-op")
        let active = LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: "1a2b3c4d", isActive: true),
                                        deviceID: "1a2b3c4d",
                                        nickname: "me",
                                        roomName: "3ds2apple",
                                        passwordRequired: false,
                                        passwordFingerprint: nil,
                                        isHostCandidate: true,
                                        port: 9527,
                                        addresses: ["192.168.1.4"],
                                        isSelf: true,
                                        isActive: true)
        engine.updateOwnCandidate(active)
        tests.expectEqual(transport.publishedSpecs.count, 2, "the ! change republishes once")
        tests.expectEqual(transport.updatedTXTRecords.count, 0, "name change uses unpublish/publish, not TXT update")
        engine.updateOwnCandidate(active)
        tests.expectEqual(transport.publishedSpecs.count, 2, "the new state is stable")

        // A member-count change without a name change must update the TXT
        // mem/cap in place so peers' resolved records get an mDNS TXT update
        // (a same-name unpublish/publish left them cached at 1/8 in W1).
        let twoMembers = LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: "1a2b3c4d", isActive: true),
                                            deviceID: "1a2b3c4d",
                                            nickname: "me",
                                            roomName: "3ds2apple",
                                            passwordRequired: false,
                                            passwordFingerprint: nil,
                                            isHostCandidate: true,
                                            port: 9527,
                                            addresses: ["192.168.1.4"],
                                            isSelf: true,
                                            isActive: true,
                                            state: "connected",
                                            memberCount: 2,
                                            capacity: 8)
        engine.updateOwnCandidate(twoMembers)
        tests.expectEqual(transport.publishedSpecs.count, 2, "no same-name unpublish/publish")
        tests.expectEqual(transport.unpublishedNames.count, 1, "only the ! rename unpublished")
        tests.expectEqual(transport.updatedTXTRecords.count, 1, "member-count change updates TXT once")
        tests.expectEqual(transport.updatedTXTRecords.last?.name ?? "", twoMembers.name)
        tests.expectEqual(transport.updatedTXTRecords.last?.txt["mem"] ?? "", "2")
        tests.expectEqual(transport.updatedTXTRecords.last?.txt["cap"] ?? "", "8")
        engine.updateOwnCandidate(twoMembers)
        tests.expectEqual(transport.updatedTXTRecords.count, 1, "the new member count is stable")
        tests.expectEqual(transport.publishedSpecs.count, 2)
    }

    tests.test("task-61: a failed in-place TXT update falls back to unpublish/publish") {
        let transport = LocalPlayMockDiscoveryTransport()
        let configuration = LocalPlayDiscoveryConfiguration(deviceID: "1a2b3c4d")
        let engine = LocalPlayDiscoveryEngine(transport: transport,
                                              configuration: configuration,
                                              permissionGranted: true)
        func candidate(members: Int) -> LocalPlayCandidate {
            LocalPlayCandidate(name: LocalPlayElection.fullServiceName(deviceID: "1a2b3c4d", isActive: true),
                               deviceID: "1a2b3c4d",
                               nickname: "me",
                               roomName: "3ds2apple",
                               passwordRequired: false,
                               passwordFingerprint: nil,
                               isHostCandidate: true,
                               port: 9527,
                               addresses: ["192.168.1.4"],
                               isSelf: true,
                               isActive: true,
                               state: "connected",
                               memberCount: members,
                               capacity: 8)
        }
        engine.start(ownCandidate: candidate(members: 1))
        tests.expectEqual(transport.publishedSpecs.count, 1)
        transport.updateTXTSucceeds = false
        engine.updateOwnCandidate(candidate(members: 8))
        tests.expectEqual(transport.updatedTXTRecords.count, 1, "attempted in-place update")
        tests.expectEqual(transport.unpublishedNames.count, 1, "fallback unpublished the old record")
        tests.expectEqual(transport.publishedSpecs.count, 2, "fallback republished")
        tests.expectEqual(transport.publishedSpecs.last?.name ?? "", candidate(members: 8).name)
        tests.expectEqual(transport.publishedSpecs.last?.txt["mem"] ?? "", "8")
    }
}

// MARK: - Current-room UI copy (task-38 follow-up: UI-1 / UI-2)

func runCurrentRoomCopyTests() {
    tests.test("the Leave button title is localized for guest and host") {
        tests.expectEqual(LocalPlayDiscoveryCopy.leaveButtonTitle(isHost: false), "Leave room")
        tests.expectEqual(LocalPlayDiscoveryCopy.leaveButtonTitle(isHost: true), "Close room")
    }

    tests.test("connected status names the elected relay location") {
        // A single-device self-hosted room joins its own loopback relay and the
        // room status reports role guest; target.isSelf must select "this device".
        tests.expect(LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: false, targetIsSelf: true),
                     "self-elected relay is local")
        tests.expect(LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: true, targetIsSelf: nil),
                     "room role host is local")
        tests.expect(LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: true, targetIsSelf: false),
                     "room role host wins")
        tests.expect(!LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: false, targetIsSelf: false),
                     "guest of a peer relay is remote")
        tests.expect(!LocalPlayRelayRole.isLocalRelay(roomRoleIsHost: false, targetIsSelf: nil),
                     "no local evidence is remote")
        tests.expectEqual(LocalPlayDiscoveryCopy.connectedRelayText(roomRoleIsHost: false, targetIsSelf: true),
                          "This device is the relay")
        tests.expectEqual(LocalPlayDiscoveryCopy.connectedRelayText(roomRoleIsHost: false, targetIsSelf: false),
                          "Connected via another device")
        tests.expectEqual(LocalPlayDiscoveryCopy.connectedRelayText(roomRoleIsHost: false, targetIsSelf: nil),
                          "Connected via another device")
        tests.expectEqual(LocalPlayDiscoveryCopy.connectedRelayText(roomRoleIsHost: true, targetIsSelf: nil),
                          "This device is the relay")
    }

    tests.test("capacity and full copy format joined counts and clamp") {
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 1, capacity: 8), "Joined 1/8")
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 8, capacity: 8), "Joined 8/8")
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 0, capacity: 8), "Joined 0/8")
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 9, capacity: 8), "Joined 8/8")
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 3, capacity: 0), "Joined 3/8")
        tests.expectEqual(LocalPlayDiscoveryCopy.fullBadge, "Full")
    }

    tests.test("task-61: refusedFull card is localized and offers Retry (race when the row is stale)") {
        let presentation = tests.expectNotNil(LocalPlayErrorMessage.presentation(for: .refusedFull))
        tests.expectEqual(presentation?.title ?? "", "The room is full")
        tests.expect(presentation?.canRetry == true, "Retry offered for the auto flow's remembered intent")
        tests.expect(presentation?.showsSettingsShortcut == false, "no Settings shortcut")
        tests.expect(!(presentation?.suggestion ?? "").isEmpty, "suggestion present")
        tests.expectEqual(LocalPlayDiscoveryCopy.fullBadge, "Full")
        tests.expectEqual(LocalPlayDiscoveryCopy.joinedCountText(memberCount: 8, capacity: 8), "Joined 8/8")
    }
}

// MARK: - Foreground session recovery (task-114)

func runSessionPolicyTests() {
    tests.test("a previous room/relay/auto flow is closed on foreground return") {
        tests.expect(LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: true,
                                                                  relayRunning: false,
                                                                  sessionActive: false,
                                                                  state: .hosting),
                     "auto flow is closed")
        tests.expect(LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                  relayRunning: true,
                                                                  sessionActive: false,
                                                                  state: .off),
                     "relay-only leftover is closed")
        tests.expect(LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                  relayRunning: false,
                                                                  sessionActive: true,
                                                                  state: .connected),
                     "manual session is closed")
        tests.expect(LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                  relayRunning: false,
                                                                  sessionActive: false,
                                                                  state: .roomLost),
                     "roomLost leftover is closed")
        tests.expect(LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                  relayRunning: false,
                                                                  sessionActive: false,
                                                                  state: .failed),
                     "failed leftover is closed")
    }

    tests.test("a clean page with no room/relay/auto flow does not show the close notice") {
        tests.expect(!LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                   relayRunning: false,
                                                                   sessionActive: false,
                                                                   state: .off),
                     "off")
        tests.expect(!LocalPlaySessionPolicy.shouldClosePreviousRoom(isAutoActive: false,
                                                                   relayRunning: false,
                                                                   sessionActive: false,
                                                                   state: nil),
                     "no status yet")
    }
}

// MARK: - Page visibility (task-101, 0.6.2-beta2)

func runPageVisibilityTests() {
    tests.test("page visibility: create room is shown when there is no live room") {
        tests.expect(LocalPlayPageVisibility.showsCreateRoom(isAutoActive: false,
                                                              relayRunning: false,
                                                              sessionActive: false),
                     "idle page shows the Create a room section")
    }

    tests.test("page visibility: an active auto flow hides the create room section") {
        tests.expect(!LocalPlayPageVisibility.showsCreateRoom(isAutoActive: true,
                                                               relayRunning: false,
                                                               sessionActive: false),
                     "auto starting/electing/joining/hosting/connected hides create")
    }

    tests.test("page visibility: a running relay alone hides the create room section") {
        tests.expect(!LocalPlayPageVisibility.showsCreateRoom(isAutoActive: false,
                                                               relayRunning: true,
                                                               sessionActive: false),
                     "relay running hides create")
    }

    tests.test("page visibility: a manual/diagnostic session hides the create room section") {
        tests.expect(!LocalPlayPageVisibility.showsCreateRoom(isAutoActive: false,
                                                               relayRunning: false,
                                                               sessionActive: true),
                     "joining/hosting/connected session hides create")
    }

    tests.test("page visibility: after leaving (all live flags cleared) create room returns") {
        tests.expect(LocalPlayPageVisibility.showsCreateRoom(isAutoActive: false,
                                                              relayRunning: false,
                                                              sessionActive: false),
                     "leave clears auto/relay/session, so the section reappears")
        tests.expect(!LocalPlayPageVisibility.showsCreateRoom(isAutoActive: true,
                                                               relayRunning: true,
                                                               sessionActive: true),
                     "any live flag keeps it hidden")
    }
}
