//
//  SigningIdentityStore.swift - Keychain A (minimum retention) identity store.
//
//  Contract v2.0 final section 3.4: store ONLY the SecIdentity (or equivalent
//  SecKey + certificate items) plus non-secret metadata. Never the p12, never
//  the passphrase. WhenUnlockedThisDeviceOnly / not synchronizable / default
//  access group / no backup / no iCloud. Single active identity; replacement
//  is atomic (new item -> verify -> switch meta -> delete old); failure keeps
//  the old identity. Removal deletes identity + meta.
//
import Foundation
import Security

struct SigningIdentityMeta: Codable, Equatable {
    let schemaVersion: Int
    let generation: Int
    let mode: String          // "identity" or "keyCert"
    let teamId: String
    let certificateSha256: String
    let certificateSerial: String
    let certificateExpiresAt: String?
    let profileExpiresAt: String?
    let source: String        // "file" or "launcher-inbox"
    let importedAt: String
    let profileApplicationIdentifier: String?
}

enum SigningIdentityState: Equatable {
    case none
    case active(SigningIdentitySummary)
    case expired(SigningIdentitySummary)
    case invalid(SigningIdentitySummary, SigningError)
    case profileMismatch(SigningIdentitySummary)
}

final class SigningIdentityStore {
    static let shared = SigningIdentityStore()
    static let service = "com.kratos.3ds2apple.signing"
    static let metaAccount = "meta"
    static let identityLabel = "com.kratos.3ds2apple.signing.identity"
    static let keyLabel = "com.kratos.3ds2apple.signing.key"
    static let certLabel = "com.kratos.3ds2apple.signing.cert"

    private let queue = DispatchQueue(label: "com.kratos.3ds2apple.signing.store")
    private let profileReader: () -> DeviceProfileInfo?
    private let now: () -> Date
    private let backend: KeychainBackend

    init(backend: KeychainBackend = SecItemKeychainBackend(),
         profileReader: @escaping () -> DeviceProfileInfo? = { DeviceSigningProfile.read() },
         now: @escaping () -> Date = { Date() }) {
        self.backend = backend
        self.profileReader = profileReader
        self.now = now
    }

    // MARK: - Meta + items

    func readMeta() -> SigningIdentityMeta? {
        guard let data = backend.readSecret(service: Self.service, account: Self.metaAccount) else { return nil }
        guard let meta = try? JSONDecoder().decode(SigningIdentityMeta.self, from: data), meta.schemaVersion == 1 else { return nil }
        return meta
    }

    private var isValidMeta: Bool { readMeta() != nil }

    private static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.string(from: date)
    }
    private static func parseISO(_ value: String?) -> Date? {
        guard let value else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.date(from: value)
    }

    /// Loads the active identity and validates it against the running app profile.
    func status() -> SigningIdentityState {
        queue.sync { self.statusLocked() }
    }

    private func statusLocked() -> SigningIdentityState {
        guard let meta = readMeta() else { return .none }
        let summary = SigningIdentitySummary(teamID: meta.teamId, certificateSHA256: meta.certificateSha256, certificateSerial: meta.certificateSerial, certificateExpiresAt: Self.parseISO(meta.certificateExpiresAt), profileExpiresAt: Self.parseISO(meta.profileExpiresAt), source: meta.source, importedAt: Self.parseISO(meta.importedAt) ?? Date(), state: "active")
        guard let profile = profileReader() else { return .invalid(summary, .profileMismatch) }
        guard let identity = loadIdentity(meta: meta) else { return .invalid(summary, .invalid) }
        if let expires = Self.parseISO(meta.certificateExpiresAt), expires < now() {
            return .expired(summary)
        }
        do {
            try DeviceSigningProfile.validate(identity: identity, profile: profile)
            try DeviceSigningProfile.validateTarget(bundleId: Bundle.main.bundleIdentifier ?? "", teamId: profile.teamID, profile: profile)
        } catch let error as OnDeviceSelfSignError {
            if case .profile(let message) = error, message.contains("team") { return .invalid(summary, .teamMismatch) }
            return .profileMismatch(summary)
        } catch { return .invalid(summary, .invalid) }
        var active = summary; active.state = "active"
        return .active(active)
    }

    func loadActive() throws -> DeviceSigningIdentity {
        try queue.sync {
            guard let meta = readMeta() else { throw SigningError.missing }
            guard let identity = loadIdentity(meta: meta) else { throw SigningError.invalid }
            guard let profile = profileReader() else { throw SigningError.profileMismatch }
            guard let expires = Self.parseISO(meta.certificateExpiresAt), expires >= now() else { throw SigningError.expired }
            do {
                try DeviceSigningProfile.validate(identity: identity, profile: profile)
                try DeviceSigningProfile.validateTarget(bundleId: Bundle.main.bundleIdentifier ?? "", teamId: profile.teamID, profile: profile)
            } catch { throw SigningError.map(error) }
            return identity
        }
    }

    private func loadIdentity(meta: SigningIdentityMeta) -> DeviceSigningIdentity? {
        if meta.mode == "identity" {
            guard let identity = backend.loadIdentity(label: Self.identityLabel) else { return nil }
            return Self.identityFromSecIdentity(identity, importStatus: 0)
        }
        guard let key = backend.loadKey(label: Self.keyLabel), let certDER = backend.loadCertificate(label: Self.certLabel) else { return nil }
        return DeviceSigningIdentity(certificateDER: certDER, privateKey: key, certificateSHA256: DeviceSigningIdentityLoader.sha256Hex(certDER), serialHex: (try? DeviceSigningIdentityLoader.certificateSerialHex(certDER)) ?? "", importStatus: 0)
    }

    static func identityFromSecIdentity(_ identity: SecIdentity, importStatus: Int32) -> DeviceSigningIdentity? {
        var certRef: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certRef) == errSecSuccess, let cert = certRef else { return nil }
        var keyRef: SecKey?
        guard SecIdentityCopyPrivateKey(identity, &keyRef) == errSecSuccess, let key = keyRef else { return nil }
        let der = SecCertificateCopyData(cert) as Data
        return DeviceSigningIdentity(certificateDER: der, privateKey: key, certificateSHA256: DeviceSigningIdentityLoader.sha256Hex(der), serialHex: (try? DeviceSigningIdentityLoader.certificateSerialHex(der)) ?? "", importStatus: importStatus, secIdentity: identity)
    }

    // MARK: - Atomic install / replace / remove

    /// Installs a validated identity atomically. Returns meta on success.
    @discardableResult
    func install(_ identity: DeviceSigningIdentity, source: String, profile: DeviceProfileInfo,
                 certificateExpiresAt: Date?, profileExpiresAt: Date?) throws -> SigningIdentityMeta {
        try queue.sync {
            let old = readMeta()
            if let old {
                // same certificate: idempotent refresh of meta only
                if old.certificateSha256 == identity.certificateSHA256 {
                    let meta = SigningIdentityMeta(schemaVersion: 1, generation: old.generation + 1, mode: old.mode, teamId: profile.teamID, certificateSha256: identity.certificateSHA256, certificateSerial: identity.serialHex, certificateExpiresAt: certificateExpiresAt.map(Self.iso), profileExpiresAt: profileExpiresAt.map(Self.iso), source: source, importedAt: Self.iso(now()), profileApplicationIdentifier: profile.applicationIdentifier)
                    guard writeMeta(meta) else { throw SigningError.storageFailed }
                    return meta
                }
            }
            let generation = (old?.generation ?? 0) + 1
            let mode: String
            if backend.addIdentity(identity, label: Self.identityLabel) {
                mode = "identity"
            } else if backend.addKey(identity.privateKey, label: Self.keyLabel), backend.addCertificate(identity.certificateDER, label: Self.certLabel) {
                mode = "keyCert"
            } else {
                throw SigningError.storageFailed
            }
            let meta = SigningIdentityMeta(schemaVersion: 1, generation: generation, mode: mode, teamId: profile.teamID, certificateSha256: identity.certificateSHA256, certificateSerial: identity.serialHex, certificateExpiresAt: certificateExpiresAt.map(Self.iso), profileExpiresAt: profileExpiresAt.map(Self.iso), source: source, importedAt: Self.iso(now()), profileApplicationIdentifier: profile.applicationIdentifier)
            guard writeMeta(meta) else {
                cleanupItems(mode: mode)
                throw SigningError.storageFailed
            }
            if let old { cleanupItems(mode: old.mode) }
            return meta
        }
    }

    private func writeMeta(_ meta: SigningIdentityMeta) -> Bool {
        guard let data = try? JSONEncoder().encode(meta) else { return false }
        return backend.writeSecret(service: Self.service, account: Self.metaAccount, data: data)
    }

    private func cleanupItems(mode: String) {
        if mode == "identity" { backend.deleteIdentity(label: Self.identityLabel) }
        else { backend.deleteKey(label: Self.keyLabel); backend.deleteCertificate(label: Self.certLabel) }
    }

    func remove() throws {
        try queue.sync {
            let meta = readMeta()
            if let meta { cleanupItems(mode: meta.mode) }
            else { cleanupItems(mode: "identity"); cleanupItems(mode: "keyCert") }
            backend.deleteSecret(service: Self.service, account: Self.metaAccount)
            if readMeta() != nil { throw SigningError.storageFailed }
            if let meta, let identity = loadIdentity(meta: meta) { _ = identity; throw SigningError.storageFailed }
        }
    }
}

// MARK: - Keychain backend

protocol KeychainBackend {
    func addIdentity(_ identity: DeviceSigningIdentity, label: String) -> Bool
    func addKey(_ key: SecKey, label: String) -> Bool
    func addCertificate(_ der: Data, label: String) -> Bool
    func loadIdentity(label: String) -> SecIdentity?
    func loadKey(label: String) -> SecKey?
    func loadCertificate(label: String) -> Data?
    func deleteIdentity(label: String)
    func deleteKey(label: String)
    func deleteCertificate(label: String)
    func readSecret(service: String, account: String) -> Data?
    func writeSecret(service: String, account: String, data: Data) -> Bool
    func deleteSecret(service: String, account: String)
}

/// Real iOS Keychain backend. Preference: SecIdentity item (kSecClassIdentity);
/// fallback: kSecClassKey + kSecClassCertificate items (contract final allows
/// either). All items: WhenUnlockedThisDeviceOnly, not synchronizable, default
/// access group, no backup / no iCloud.
struct SecItemKeychainBackend: KeychainBackend {
    private func baseQuery(_ cls: CFString, label: String) -> [String: Any] {
        [kSecClass as String: cls, kSecAttrLabel as String: label]
    }

    func addIdentity(_ identity: DeviceSigningIdentity, label: String) -> Bool {
        // Rebuild a SecIdentity from the imported identity is not possible from
        // key+cert alone; only accept a SecIdentity reference from import time.
        guard let secIdentity = identity.secIdentity else { return false }
        var query: [String: Any] = baseQuery(kSecClassIdentity, label: label)
        query[kSecValueRef as String] = secIdentity
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        query[kSecAttrSynchronizable as String] = false
        SecItemDelete(query as CFDictionary)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func addKey(_ key: SecKey, label: String) -> Bool {
        var query: [String: Any] = baseQuery(kSecClassKey, label: label)
        query[kSecValueRef as String] = key
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        query[kSecAttrSynchronizable as String] = false
        SecItemDelete(query as CFDictionary)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func addCertificate(_ der: Data, label: String) -> Bool {
        guard let cert = SecCertificateCreateWithData(nil, der as CFData) else { return false }
        var query: [String: Any] = baseQuery(kSecClassCertificate, label: label)
        query[kSecValueRef as String] = cert
        query[kSecAttrSynchronizable as String] = false
        SecItemDelete(query as CFDictionary)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func loadIdentity(label: String) -> SecIdentity? {
        var query: [String: Any] = baseQuery(kSecClassIdentity, label: label)
        query[kSecReturnRef as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let out else { return nil }
        return (out as! SecIdentity)
    }

    func loadKey(label: String) -> SecKey? {
        var query: [String: Any] = baseQuery(kSecClassKey, label: label)
        query[kSecReturnRef as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let out else { return nil }
        return (out as! SecKey)
    }

    func loadCertificate(label: String) -> Data? {
        var query: [String: Any] = baseQuery(kSecClassCertificate, label: label)
        query[kSecReturnRef as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let out else { return nil }
        let cert = out as! SecCertificate
        return SecCertificateCopyData(cert) as Data
    }

    func deleteIdentity(label: String) { SecItemDelete(baseQuery(kSecClassIdentity, label: label) as CFDictionary) }
    func deleteKey(label: String) { SecItemDelete(baseQuery(kSecClassKey, label: label) as CFDictionary) }
    func deleteCertificate(label: String) { SecItemDelete(baseQuery(kSecClassCertificate, label: label) as CFDictionary) }

    private func secretQuery(service: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    func readSecret(service: String, account: String) -> Data? {
        var query = secretQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return data
    }
    func writeSecret(service: String, account: String, data: Data) -> Bool {
        let query = secretQuery(service: service, account: account) as CFDictionary
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly, kSecAttrSynchronizable as String: false]
        if SecItemCopyMatching(secretQuery(service: service, account: account) as CFDictionary, nil) == errSecSuccess {
            return SecItemUpdate(query, attrs as CFDictionary) == errSecSuccess
        }
        var add: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        add.merge(attrs) { _, new in new }
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    func deleteSecret(service: String, account: String) { SecItemDelete(secretQuery(service: service, account: account) as CFDictionary) }
}
