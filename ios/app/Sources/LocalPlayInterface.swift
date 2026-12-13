//
//  LocalPlayInterface.swift
//  3ds2apple
//
//  Pure IPv4 interface selection for the S2Arm-style Local Play discovery
//  (0.6.1 task-47, design section 8).
//
//  The discovery engine advertises a reachable LAN address and prefers the
//  peer address that shares our subnet. Loopback, link-local, tunnel/VPN
//  (utun*/ipsec*/tun*/tap*), cellular (pdp_ip*), peer-to-peer (awdl*/llw*)
//  and bridge plumbing interfaces are not room addresses: another device
//  cannot reach them as a normal LAN address (T0 task-32 evidence: the page
//  showed the cellular 10.92.5.49 next to the real Wi-Fi address).
//
//  Foundation only: the data and the selection rules are pure so
//  ios/app/Tests/LocalPlayTests can feed synthetic interface lists. The
//  getifaddrs collector is iOS-only (the app compiles it; host tests do not).
//

import Foundation

/// One IPv4 interface/address pair as collected from getifaddrs.
struct LocalPlayIPv4Interface: Equatable {
    /// BSD interface name, e.g. "en0", "bridge100", "pdp_ip0".
    let name: String
    /// Dotted-quad IPv4 address, e.g. "192.168.1.4".
    let address: String
    /// IFF_UP at collection time.
    let isUp: Bool
    /// IFF_LOOPBACK at collection time.
    let isLoopback: Bool
    /// The address is in 169.254.0.0/16.
    let isLinkLocal: Bool

    init(name: String,
         address: String,
         isUp: Bool = true,
         isLoopback: Bool = false,
         isLinkLocal: Bool = false) {
        self.name = name
        self.address = address
        self.isUp = isUp
        self.isLoopback = isLoopback
        self.isLinkLocal = isLinkLocal
    }
}

/// The rules for picking the LAN IPv4 addresses of this device and of a
/// discovered peer. All functions are deterministic and order-independent
/// unless documented otherwise.
enum LocalPlayInterfaceSelection {
    /// Interface-name prefixes that can carry a room address: Wi-Fi/Ethernet
    /// (en*) and the personal-hotspot host bridge (bridge100 on iOS, e.g.
    /// 172.20.10.1, which a guest must be able to reach).
    static let allowedPrefixes = ["en", "bridge"]

    /// Interface families that are never a room address, even when their
    /// address happens to be private (defensive documentation of design 8.2).
    static let rejectedPrefixes = [
        "lo", "awdl", "llw", "utun", "ipsec", "ppp", "pdp_ip",
        "tun", "tap", "anpi", "gif", "stf",
    ]

    /// Whether a name starts with an allowed prefix.
    static func isAllowedInterfaceName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return allowedPrefixes.contains { name.hasPrefix($0) }
    }

    /// Whether a name starts with a rejected prefix. This is checked first so
    /// a hypothetical "lo..."-style name can never pass the allow-list.
    static func isRejectedInterfaceName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return rejectedPrefixes.contains { name.hasPrefix($0) }
    }

    /// Strict dotted-quad IPv4 validation (no hostnames, no IPv6). Mirrors
    /// LocalPlayAddress.isValidIPv4 for callers that only have a string.
    static func isValidIPv4(_ text: String) -> Bool {
        let octets = text.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        for octet in octets {
            guard !octet.isEmpty,
                  octet.count <= 3,
                  octet.allSatisfy({ $0.isNumber }),
                  let value = Int(octet),
                  (0...255).contains(value) else { return false }
        }
        return true
    }

    /// Whether an address is a usable room address: valid dotted quad, not
    /// 0.0.0.0/8, not loopback, not link-local. Private/public both pass; the
    /// interface name decides reachability.
    static func isUsableAddress(_ address: String) -> Bool {
        guard isValidIPv4(address) else { return false }
        let octets = address.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else { return false }
        if octets[0] == 0 { return false }
        if octets[0] == 127 { return false }
        if octets[0] == 169 && octets[1] == 254 { return false }
        return true
    }

    /// Whether the interface/address pair can be advertised or joined.
    static func isUsable(_ interface: LocalPlayIPv4Interface) -> Bool {
        guard interface.isUp, !interface.isLoopback, !interface.isLinkLocal else { return false }
        guard !isRejectedInterfaceName(interface.name), isAllowedInterfaceName(interface.name) else { return false }
        return isUsableAddress(interface.address)
    }

    /// Preference rank of an interface: en0 first, the hotspot host bridge
    /// next, other Wi-Fi/Ethernet interfaces after that (lower is better).
    static func rank(_ interface: LocalPlayIPv4Interface) -> Int {
        if interface.name == "en0" { return 0 }
        if interface.name.hasPrefix("bridge") { return 1 }
        if interface.name.hasPrefix("en") { return 2 }
        return 3
    }

    /// All usable addresses, deduplicated, sorted by rank then address.
    static func usableAddresses(from interfaces: [LocalPlayIPv4Interface]) -> [String] {
        var seen = Set<String>()
        var ranked: [(rank: Int, address: String)] = []
        for interface in interfaces where isUsable(interface) {
            guard !seen.contains(interface.address) else { continue }
            seen.insert(interface.address)
            ranked.append((rank(interface), interface.address))
        }
        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return utf8Less(lhs.address, rhs.address)
        }
        return ranked.map(\.address)
    }

    /// The address to advertise: the best usable address, nil when the device
    /// is not on a usable Wi-Fi/hotspot LAN.
    static func preferredAddress(from interfaces: [LocalPlayIPv4Interface]) -> String? {
        usableAddresses(from: interfaces).first
    }

    /// Byte-wise UTF-8 comparison (no locale, no case folding; design 5.2).
    static func utf8Less(_ lhs: String, _ rhs: String) -> Bool {
        Array(lhs.utf8).lexicographicallyPrecedes(Array(rhs.utf8))
    }

    /// Whether two dotted-quad addresses share the same /24 subnet. The
    /// personal-hotspot hosts and home Wi-Fi networks in the supported
    /// environments are all /24; this is a preference, never a hard filter.
    static func sameSubnet(_ lhs: String, _ rhs: String) -> Bool {
        guard isValidIPv4(lhs), isValidIPv4(rhs) else { return false }
        let left = lhs.split(separator: ".").compactMap { Int($0) }
        let right = rhs.split(separator: ".").compactMap { Int($0) }
        guard left.count == 4, right.count == 4 else { return false }
        return left[0] == right[0] && left[1] == right[1] && left[2] == right[2]
    }
    /// Picks the peer address to join from the resolved service addresses:
    /// the first address sharing a /24 with one of our LAN addresses, else the
    /// first usable address in the resolved order. Nil when the peer has no
    /// usable IPv4 address (design 4.4: mark the candidate unavailable).
    static func targetAddress(from addresses: [String], localAddresses: [String]) -> String? {
        let usable = addresses.filter { isUsableAddress($0) }
        guard !usable.isEmpty else { return nil }
        let local = localAddresses.filter { isUsableAddress($0) }
        if !local.isEmpty {
            for address in usable where local.contains(where: { sameSubnet($0, address) }) {
                return address
            }
        }
        return usable.first
    }
}

#if os(iOS)
import Darwin

extension LocalPlayInterfaceSelection {
    /// Reads the current IPv4 interfaces with getifaddrs. iOS-only: the app
    /// uses this to advertise a reachable LAN address; host tests are pure.
    static func currentInterfaces() -> [LocalPlayIPv4Interface] {
        var interfaces: [LocalPlayIPv4Interface] = []
        var rawInterfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&rawInterfaces) == 0, let first = rawInterfaces else { return [] }
        defer { freeifaddrs(first) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let entryPointer = pointer {
            let entry = entryPointer.pointee
            if let address = entry.ifa_addr,
               let name = entry.ifa_name,
               entry.ifa_flags & UInt32(IFF_UP) != 0,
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
                    let text = String(cString: host)
                    interfaces.append(LocalPlayIPv4Interface(
                        name: String(cString: name),
                        address: text,
                        isUp: true,
                        isLoopback: entry.ifa_flags & UInt32(IFF_LOOPBACK) != 0,
                        isLinkLocal: text.hasPrefix("169.254.")
                    ))
                }
            }
            pointer = entry.ifa_next
        }
        return interfaces
    }

    /// The usable LAN addresses of this device, best first (product page/logs).
    static func currentAddresses() -> [String] {
        usableAddresses(from: currentInterfaces())
    }

    /// The best address to advertise, nil when no Wi-Fi/hotspot LAN is up.
    static func currentPreferredAddress() -> String? {
        preferredAddress(from: currentInterfaces())
    }

    /// One-line diagnostics for every AF_INET interface, prepared vs ignored.
    /// The T1 hotspot-host case needs to show en0 (home Wi-Fi) next to
    /// bridge100 (hotspot) to debug Bonjour interface selection (task-54).
    static func currentInterfaceDescriptions() -> [String] {
        currentInterfaces().map { interface in
            let state = isUsable(interface) ? "usable" : "ignored"
            let loopback = interface.isLoopback ? " loopback" : ""
            let linkLocal = interface.isLinkLocal ? " linkLocal" : ""
            return "\(interface.name)=\(interface.address) \(state)\(loopback)\(linkLocal)"
        }
    }
}
#endif
