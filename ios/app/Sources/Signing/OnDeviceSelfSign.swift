//
//  OnDeviceSelfSign.swift
//  3ds2apple — 0.7.0 on-device build prototype (task-31, NOT yet in the app).
//
//  Production-side Swift port of the proven S2Arm self-sign algorithm
//  (launcher BuildPipeline/PcFreeSelfSign.cs + gpu s2a-selfsign-gpu). It turns a
//  draft arm64 MH_DYLIB that already carries LC_CODE_SIGNATURE + __LINKEDIT
//  (e.g. a plumesign draft, or anything with an existing signature) into the
//  shape iOS 16 amfid accepts for Documents dlopen:
//
//    CodeDirectory 0x20400 / SHA-256 / 16 KiB pages / 7 special slots
//    identifier = target app bundle id, team = Team ID
//    Requirements empty; XML (slot 5) + DER (slot 7) entitlements carrying
//    only application-identifier and com.apple.developer.team-identifier
//    detached CMS: contentType / signingTime / messageDigest / Apple
//    cdhashes2 (1.2.840.113635.100.9.2, SEQ) / cdhashes (…9.1, plist),
//    chain leaf + WWDR G3 + Apple Root, RSA PKCS#1 v1.5 SHA-256
//    rewritten LC_CODE_SIGNATURE / __LINKEDIT (with ~1 KiB alignment slack)
//
//  The signer is offline and credential-local: it never contacts the network,
//  never logs the p12/password/private key, and only signs the given dylib.
//  The calling UI decides where the user's own .p12 comes from (Files picker)
//  and how the identity is stored (Keychain, WhenUnlockedThisDeviceOnly).
//  WWDR G3 / Apple Root are public certificates shipped as bundle resources.
//
//  Status: prototype source for review / VM compile; not wired into the app.
//  Behaviour is pinned to the host reference used by the A PoC: a tiny
//  arm64 dylib signed with the 0592 identity for bundle id
//  com.kratos.wda.xctrunner / Y9G6H5HXCS yields CD SHA-256
//  705d313b2db49ce84ea43676034606b58760d9be2aa3fca79a8993dafa875e51 and a
//  39,728-byte file (CD byte-identical to the host s2a-selfsign-gpu output).
//

import CryptoKit
import Foundation
import Security

enum OnDeviceSelfSignError: Error, CustomStringConvertible {
    case identity(String)
    case profile(String)
    case input(String)
    case crypto(String)

    var description: String {
        switch self {
        case .identity(let m): return "signing identity: \(m)"
        case .profile(let m): return "signing profile: \(m)"
        case .input(let m): return "input: \(m)"
        case .crypto(let m): return "signing: \(m)"
        }
    }
}

// MARK: - Identity (user-supplied .p12 -> transient SecIdentity)

struct DeviceSigningIdentity {
    let certificateDER: Data
    let privateKey: SecKey
    let certificateSHA256: String
    let serialHex: String
    /// Raw SecPKCS12Import status. iOS 16 returns 0 for a valid PKCS#12; macOS 26
    /// (verified 26.7.3) returns -26276 even for a valid import while still
    /// returning the identity. The import is therefore accepted when an identity
    /// is present; a missing identity (wrong password -25293, corrupt data) is
    /// still an error.
    let importStatus: Int32
    /// Optional SecIdentity handle while the imported identity is being
    /// installed into the Keychain (nil when loaded from Key+Cert items).
    let secIdentity: SecIdentity?

    init(certificateDER: Data, privateKey: SecKey, certificateSHA256: String, serialHex: String, importStatus: Int32, secIdentity: SecIdentity? = nil) {
        self.certificateDER = certificateDER
        self.privateKey = privateKey
        self.certificateSHA256 = certificateSHA256
        self.serialHex = serialHex
        self.importStatus = importStatus
        self.secIdentity = secIdentity
    }
    // NOTE: the Dev cert subject carries the account e-mail/UID. Never log or
    // persist SecCertificateCopySubjectSummary()/subject/UID; the UI shows
    // team + certificate SHA-256 + serial only (see assessment §6.1).
}

enum DeviceSigningIdentityLoader {
    /// Imports a user-supplied PKCS#12 for this session only. The p12 data and
    /// password are not stored, logged or sent anywhere. A production UI should
    /// persist the identity in the Keychain (or re-import the p12 from a
    /// Keychain-protected item) with kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    /// that storage step is deliberately outside this pure signer.
    static func load(p12: Data, password: String) throws -> DeviceSigningIdentity {
        let options = [kSecImportExportPassphrase as String: password] as CFDictionary
        var rawItems: CFArray?
        let status = SecPKCS12Import(p12 as CFData, options, &rawItems)
        guard status == errSecSuccess || rawItems != nil else {
            throw OnDeviceSelfSignError.identity("SecPKCS12Import failed (OSStatus \(status))")
        }
        guard let items = rawItems as? [[String: Any]], let first = items.first,
              let identityAny = first[kSecImportItemIdentity as String] else {
            throw OnDeviceSelfSignError.identity("the PKCS#12 has no identity")
        }
        let identity = identityAny as! SecIdentity
        var certRef: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certRef) == errSecSuccess, let cert = certRef else {
            throw OnDeviceSelfSignError.identity("the identity has no certificate")
        }
        var keyRef: SecKey?
        guard SecIdentityCopyPrivateKey(identity, &keyRef) == errSecSuccess, let key = keyRef else {
            throw OnDeviceSelfSignError.identity("the identity has no private key")
        }
        if let attrs = SecKeyCopyAttributes(key) as? [String: Any],
           let keyType = attrs[kSecAttrKeyType as String] as? String,
           keyType != (kSecAttrKeyTypeRSA as String) {
            throw OnDeviceSelfSignError.identity("the private key is not RSA")
        }
        let certDER = SecCertificateCopyData(cert) as Data
        let serial = (try? DeviceSigningIdentityLoader.certificateSerialHex(certDER)) ?? ""
        return DeviceSigningIdentity(
            certificateDER: certDER,
            privateKey: key,
            certificateSHA256: DeviceSigningIdentityLoader.sha256Hex(certDER),
            serialHex: serial,
            importStatus: status,
            secIdentity: identity
        )
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Subject organizational units (OID 2.5.4.11) of a DER certificate. The
    /// Apple developer certificate carries the Team ID as an OU; the profile
    /// validator uses it as a defense-in-depth team check.
    static func certificateOrganizationalUnits(_ certDER: Data) -> [String] {
        let bytes = [UInt8](certDER)
        guard let outer = DeviceSelfSignTLV.read(bytes, at: 0), outer.tag == 0x30,
              let tbs = DeviceSelfSignTLV.read(bytes, at: outer.contentStart), tbs.tag == 0x30 else { return [] }
        var cursor = tbs.contentStart
        if cursor < tbs.contentEnd, bytes[cursor] == 0xA0 {
            guard let version = DeviceSelfSignTLV.read(bytes, at: cursor) else { return [] }
            cursor = version.end
        }
        for _ in 0..<4 { // serial, signatureAlgorithm, issuer, validity
            guard let field = DeviceSelfSignTLV.read(bytes, at: cursor) else { return [] }
            cursor = field.end
        }
        guard let subject = DeviceSelfSignTLV.read(bytes, at: cursor), subject.tag == 0x30 else { return [] }
        var ous: [String] = []
        var pos = subject.contentStart
        while pos < subject.contentEnd {
            guard let set = DeviceSelfSignTLV.read(bytes, at: pos) else { break }
            pos = set.end
            guard set.tag == 0x31 else { continue }
            var inner = set.contentStart
            while inner < set.contentEnd {
                guard let seq = DeviceSelfSignTLV.read(bytes, at: inner) else { break }
                inner = seq.end
                guard seq.tag == 0x30, let oid = DeviceSelfSignTLV.read(bytes, at: seq.contentStart) else { continue }
                guard Array(bytes[oid.contentStart..<oid.contentEnd]) == [0x55, 0x04, 0x0B],
                      let value = DeviceSelfSignTLV.read(bytes, at: oid.end) else { continue }
                let raw = bytes[value.contentStart..<value.contentEnd]
                if let s = String(bytes: raw, encoding: .utf8) ?? String(bytes: raw, encoding: .ascii) { ous.append(s) }
            }
        }
        return ous
    }

    /// Serial number (integer content) as upper-case hex.
    static func certificateSerialHex(_ certDER: Data) throws -> String {
        let bytes = [UInt8](certDER)
        guard let outer = DeviceSelfSignTLV.read(bytes, at: 0), outer.tag == 0x30,
              let tbs = DeviceSelfSignTLV.read(bytes, at: outer.contentStart), tbs.tag == 0x30 else {
            throw OnDeviceSelfSignError.identity("the certificate is not a DER sequence")
        }
        var pos = tbs.contentStart
        if pos < tbs.contentEnd, bytes[pos] == 0xA0 {
            guard let version = DeviceSelfSignTLV.read(bytes, at: pos) else {
                throw OnDeviceSelfSignError.identity("the certificate version field is invalid")
            }
            pos = version.end
        }
        guard let serial = DeviceSelfSignTLV.read(bytes, at: pos), serial.tag == 0x02 else {
            throw OnDeviceSelfSignError.identity("the certificate serial number is invalid")
        }
        return bytes[serial.contentStart..<serial.contentEnd].map { String(format: "%02X", $0) }.joined()
    }
}

// MARK: - Embedded profile (embedded.mobileprovision)

struct DeviceProfileInfo {
    let teamID: String
    let applicationIdentifier: String
    let developerCertificates: [Data]
    let hasGetTaskAllow: Bool
    let hasIncreasedMemoryLimit: Bool
    let hasDynamicCodesigning: Bool
    let name: String?
}

enum DeviceSigningProfile {
    /// Reads the app's own embedded.mobileprovision (the same runtime source the
    /// 0.7.0 PC-free Tier-1 check uses for the Team ID). Returns nil without a
    /// profile: callers must fail closed.
    static func read(bundle: Bundle = .main) -> DeviceProfileInfo? {
        let url = bundle.bundleURL.appendingPathComponent("embedded.mobileprovision", isDirectory: false)
        guard let data = try? Data(contentsOf: url), data.count <= 4 << 20 else { return nil }
        let xmlStart = Data("<?xml".utf8)
        let xmlEnd = Data("</plist>".utf8)
        guard let start = data.range(of: xmlStart),
              let end = data.range(of: xmlEnd, options: [], in: start.lowerBound..<data.endIndex),
              let object = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil),
              let plist = object as? [String: Any] else { return nil }
        guard let teams = plist["TeamIdentifier"] as? [String], let team = teams.first, !team.isEmpty else { return nil }
        let entitlements = plist["Entitlements"] as? [String: Any] ?? [:]
        let appId = entitlements["application-identifier"] as? String ?? ""
        let certs = (plist["DeveloperCertificates"] as? [Data]) ?? []
        return DeviceProfileInfo(
            teamID: team,
            applicationIdentifier: appId,
            developerCertificates: certs,
            hasGetTaskAllow: (entitlements["get-task-allow"] as? Bool) ?? false,
            hasIncreasedMemoryLimit: entitlements["com.apple.developer.kernel.increased-memory-limit"] != nil,
            hasDynamicCodesigning: entitlements["com.apple.developer.cs.allow-jit"] != nil || entitlements["dynamic-codesigning"] != nil,
            name: plist["Name"] as? String
        )
    }

    /// The on-device signer may only use a certificate that is already trusted
    /// by the running app's profile. A p12 for another certificate/team must be
    /// rejected before signing (the resulting dylib would be refused by AMFI).
    static func validate(identity: DeviceSigningIdentity, bundle: Bundle = .main) throws -> DeviceProfileInfo {
        guard let profile = read(bundle: bundle) else {
            throw OnDeviceSelfSignError.profile("the app has no readable embedded.mobileprovision")
        }
        try validate(identity: identity, profile: profile)
        let expectedAppId = "\(profile.teamID).\(bundle.bundleIdentifier ?? "")"
        if !profile.applicationIdentifier.isEmpty, profile.applicationIdentifier != expectedAppId {
            throw OnDeviceSelfSignError.profile("the profile application-identifier does not match this bundle")
        }
        return profile
    }

    /// Identity-only check (usable with an already-parsed profile): the leaf
    /// certificate must be one of the profile's DeveloperCertificates and its
    /// subject OU must equal the profile Team ID (defense in depth against a
    /// mismatched or hand-edited profile).
    static func validate(identity: DeviceSigningIdentity, profile: DeviceProfileInfo) throws {
        let leaf = identity.certificateSHA256
        let match = profile.developerCertificates.contains { DeviceSigningIdentityLoader.sha256Hex($0) == leaf }
        guard match else {
            throw OnDeviceSelfSignError.profile("the certificate is not in this app's provisioning profile")
        }
        let ous = DeviceSigningIdentityLoader.certificateOrganizationalUnits(identity.certificateDER)
        guard ous.contains(profile.teamID) else {
            throw OnDeviceSelfSignError.profile("the certificate team does not match this app's provisioning profile team")
        }
    }

    /// The signing target must be this app: same team and the profile's
    /// application-identifier must be <team>.<bundle id>.
    static func validateTarget(bundleId: String, teamId: String, profile: DeviceProfileInfo) throws {
        guard !bundleId.isEmpty else { throw OnDeviceSelfSignError.profile("the target bundle id is empty") }
        guard profile.teamID == teamId else {
            throw OnDeviceSelfSignError.profile("the signer team does not match this app's provisioning profile team")
        }
        let expectedAppId = teamId + "." + bundleId
        guard profile.applicationIdentifier == expectedAppId else {
            throw OnDeviceSelfSignError.profile("the target bundle id does not match this app's provisioning profile application-identifier")
        }
    }
}

// MARK: - DER helpers

struct DeviceSelfSignTLV {
    let tag: UInt8
    let start: Int
    let contentStart: Int
    let contentEnd: Int
    var end: Int { contentEnd }

    static func read(_ bytes: [UInt8], at position: Int) -> DeviceSelfSignTLV? {
        guard position >= 0, position + 2 <= bytes.count else { return nil }
        let tag = bytes[position]
        let lengthByte = bytes[position + 1]
        var header = 2
        var length = Int(lengthByte)
        if lengthByte & 0x80 != 0 {
            let count = Int(lengthByte & 0x7F)
            guard count >= 1, count <= 3, position + 2 + count <= bytes.count else { return nil }
            length = 0
            for i in 0..<count { length = (length << 8) | Int(bytes[position + 2 + i]) }
            header += count
        }
        let contentStart = position + header
        let contentEnd = contentStart + length
        guard contentEnd <= bytes.count else { return nil }
        return DeviceSelfSignTLV(tag: tag, start: position, contentStart: contentStart, contentEnd: contentEnd)
    }
}

// MARK: - Signer

struct DeviceSignedPackInfo {
    let signedBytes: Data
    let unsignedBytes: Int
    let unsignedSHA256: String
    let signedSHA256: String
    let codeDirectorySHA256: String
    let certificateSHA256: String
    let certificateSerial: String
    let teamID: String
    let appBundleID: String
    let applicationIdentifier: String
    let signingTime: Date
    let signatureSize: Int
}

enum OnDeviceSelfSigner {
    static let codeDirectoryMagic: UInt32 = 0xFADE_0C02
    static let codeDirectoryVersion: UInt32 = 0x20400
    static let codeDirectoryHeaderSize = 88
    static let specialSlots = 7
    static let pageShift = 14
    static let pageSize = 1 << 14

    // OIDs (content bytes of the DER OBJECT IDENTIFIER).
    static let oidData: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01]
    static let oidSignedData: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02]
    static let oidSha256: [UInt8] = [0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01]
    static let oidRsa: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01]
    static let oidContentType: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x03]
    static let oidMessageDigest: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x04]
    static let oidSigningTime: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x05]
    /// Apple cdhashes plist (OID 1.2.840.113635.100.9.1) — OCTET STRING with plist.
    static let oidAppleCdHashes: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x09, 0x01]
    /// Apple cdhashes2 (OID 1.2.840.113635.100.9.2) — SEQUENCE { sha256 OID, OCTET STRING hash }.
    static let oidAppleCdHashes2: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x09, 0x02]

    /// XML (0xfade7171) + DER (0xfade7172) entitlements with the minimal pair
    /// AMFI accepts for a non-main-binary dylib loaded from Documents.
    static func entitlementsBlobs(appId: String, teamId: String) -> (xml: [UInt8], der: [UInt8]) {
        let head = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n"
        let body = "\t<key>application-identifier</key>\n\t<string>\(appId)</string>\n"
            + "\t<key>com.apple.developer.team-identifier</key>\n\t<string>\(teamId)</string>\n</dict>\n</plist>\n"
        let xml = Array((head + body).utf8)
        var xmlBlob = [UInt8](); xmlBlob.reserveCapacity(8 + xml.count)
        xmlBlob.append(contentsOf: be32(0xFADE_7171)); xmlBlob.append(contentsOf: be32(UInt32(8 + xml.count))); xmlBlob.append(contentsOf: xml)
        let pair = tlv(0x30, tlv(0x0C, Array("application-identifier".utf8)) + tlv(0x0C, Array(appId.utf8)))
            + tlv(0x30, tlv(0x0C, Array("com.apple.developer.team-identifier".utf8)) + tlv(0x0C, Array(teamId.utf8)))
        let derBody = tlv(0x70, tlv(0x02, [1]) + tlv(0xB0, pair))
        var derBlob = [UInt8](); derBlob.reserveCapacity(8 + derBody.count)
        derBlob.append(contentsOf: be32(0xFADE_7172)); derBlob.append(contentsOf: be32(UInt32(8 + derBody.count))); derBlob.append(contentsOf: derBody)
        return (xmlBlob, derBlob)
    }

    /// Re-signs a draft arm64 dylib (input must already have LC_CODE_SIGNATURE
    /// and a __LINKEDIT segment, e.g. an ad-hoc or plumesign draft). The code
    /// pages are not changed; the old signature is truncated and a new
    /// SuperBlob is appended with ~1 KiB-aligned slack.
    static func sign(input: Data,
                     bundleId: String,
                     teamId: String,
                     identity: DeviceSigningIdentity,
                     wwdrG3DER: Data,
                     appleRootDER: Data,
                     signingTime: Date = Date()) throws -> DeviceSignedPackInfo {
        let bytes = [UInt8](input)
        guard bytes.count >= 32, le32(bytes, 0) == 0xFEED_FACF, le32(bytes, 4) == 0x0100_000C else {
            throw OnDeviceSelfSignError.input("not a thin arm64 Mach-O")
        }
        guard !bundleId.isEmpty, !teamId.isEmpty, !identity.certificateDER.isEmpty else {
            throw OnDeviceSelfSignError.input("bundle id, team id and leaf certificate are required")
        }
        let fileType = le32(bytes, 12)
        guard fileType == 6 else {
            throw OnDeviceSelfSignError.input("the draft is not an MH_DYLIB Mach-O (filetype \(fileType))")
        }
        let ncmds = le32(bytes, 16)
        var signatureCmd = -1, linkeditCmd = -1
        var textFileOffset: UInt64 = 0, textFileSize: UInt64 = 0
        var position = 32
        for _ in 0..<ncmds {
            guard position + 8 <= bytes.count else { throw OnDeviceSelfSignError.input("Mach-O load commands are truncated") }
            let command = le32(bytes, position)
            let commandSize = Int(le32(bytes, position + 4))
            guard commandSize >= 8, position + commandSize <= bytes.count else {
                throw OnDeviceSelfSignError.input("Mach-O load command size is invalid")
            }
            if command == 0x1D {
                signatureCmd = position
            } else if command == 0x19, commandSize >= 72 {
                let nameBytes = Array(bytes[(position + 8)..<(position + 24)]).filter { $0 != 0 }
                let name = String(decoding: nameBytes, as: UTF8.self)
                if name == "__LINKEDIT" { linkeditCmd = position }
                if name == "__TEXT" {
                    textFileOffset = le64(bytes, position + 40)
                    textFileSize = le64(bytes, position + 48)
                }
            }
            position += commandSize
        }
        guard signatureCmd >= 0, linkeditCmd >= 0 else {
            throw OnDeviceSelfSignError.input("the draft has no LC_CODE_SIGNATURE / __LINKEDIT segment")
        }
        let limit = Int(le32(bytes, signatureCmd + 8))
        let linkeditFileOffset = le64(bytes, linkeditCmd + 40)
        guard limit <= bytes.count, linkeditFileOffset <= UInt64(limit) else {
            throw OnDeviceSelfSignError.input("the draft signature range is invalid")
        }
        let appId = teamId + "." + bundleId
        let requirements: [UInt8] = [0xFA, 0xDE, 0x0C, 0x01, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00]
        let reqHash = sha256(requirements)
        let (xmlBlob, derBlob) = entitlementsBlobs(appId: appId, teamId: teamId)
        let entHash = sha256(xmlBlob)
        let derEntHash = sha256(derBlob)
        let timestamp = utcTimestamp(signingTime)
        let leaf = [UInt8](identity.certificateDER)
        let chain = leaf + [UInt8](wwdrG3DER) + [UInt8](appleRootDER)
        var code = Array(bytes[0..<limit])
        var estimate = 0
        var codeDirectory: [UInt8] = []
        var cms: [UInt8] = []
        for pass in 0..<2 {
            if pass == 1 {
                // Mach-O fields are little-endian (only CodeDirectory is big-endian).
                writeLE32(&code, signatureCmd + 12, UInt32(estimate))
                let filesize = UInt64(limit) + UInt64(estimate) - linkeditFileOffset
                writeLE64(&code, linkeditCmd + 48, filesize)
                let vmsize = (filesize + UInt64(pageSize) - 1) & ~UInt64(pageSize - 1)
                writeLE64(&code, linkeditCmd + 32, vmsize)
            }
            codeDirectory = buildCodeDirectory(code: code, limit: limit, identifier: bundleId, team: teamId,
                                               requirementsHash: reqHash, entitlementsHash: entHash, derEntitlementsHash: derEntHash,
                                               execBase: textFileOffset, execLimit: textFileSize,
                                               execFlags: fileType == 0x2 ? 1 : 0)
            let cdHash = sha256(codeDirectory)
            cms = try buildCMS(codeDirectoryHash: cdHash, identity: identity, leaf: leaf, chain: chain, timestamp: timestamp)
            let need = 12 + 5 * 8 + codeDirectory.count + requirements.count + xmlBlob.count + derBlob.count + cms.count + 8
            if pass == 0 {
                estimate = (need + 1024 + 15) & ~15
            } else if need > estimate {
                throw OnDeviceSelfSignError.crypto("the signature is larger than its reservation")
            }
        }
        let offset0 = 12 + 5 * 8
        let offset1 = offset0 + codeDirectory.count
        let offsetXml = offset1 + requirements.count
        let offsetDer = offsetXml + xmlBlob.count
        let offsetCms = offsetDer + derBlob.count
        var superBlob: [UInt8] = []
        superBlob.append(contentsOf: be32(0xFADE_0CC0))
        superBlob.append(contentsOf: be32(0)) // patched below with the actual length
        superBlob.append(contentsOf: be32(5))
        for (type, offset) in [(UInt32(0), UInt32(offset0)), (2, UInt32(offset1)), (5, UInt32(offsetXml)), (7, UInt32(offsetDer)), (0x1_0000, UInt32(offsetCms))] {
            superBlob.append(contentsOf: be32(type)); superBlob.append(contentsOf: be32(offset))
        }
        superBlob.append(contentsOf: codeDirectory)
        superBlob.append(contentsOf: requirements)
        superBlob.append(contentsOf: xmlBlob)
        superBlob.append(contentsOf: derBlob)
        superBlob.append(contentsOf: be32(0xFADE_0B01))
        superBlob.append(contentsOf: be32(UInt32(cms.count + 8)))
        superBlob.append(contentsOf: cms)
        guard superBlob.count <= estimate else { throw OnDeviceSelfSignError.crypto("the SuperBlob is larger than its reservation") }
        writeBE32(&superBlob, 4, UInt32(superBlob.count))
        var output = Array(code[0..<limit])
        output.append(contentsOf: superBlob)
        output.append(contentsOf: [UInt8](repeating: 0, count: estimate - superBlob.count))
        let signedData = Data(output)
        return DeviceSignedPackInfo(
            signedBytes: signedData,
            unsignedBytes: limit,
            unsignedSHA256: DeviceSigningIdentityLoader.sha256Hex(Data(bytes[0..<limit])),
            signedSHA256: DeviceSigningIdentityLoader.sha256Hex(signedData),
            codeDirectorySHA256: DeviceSigningIdentityLoader.sha256Hex(Data(codeDirectory)),
            certificateSHA256: identity.certificateSHA256,
            certificateSerial: identity.serialHex,
            teamID: teamId,
            appBundleID: bundleId,
            applicationIdentifier: appId,
            signingTime: signingTime,
            signatureSize: estimate
        )
    }

    /// Profile-aware entry point: validates the identity against the app's
    /// profile, checks that the target is this app (team + bundle id match the
    /// profile application-identifier) and then signs. Production callers must
    /// use this overload (or validateTarget/validate(identity:profile:) first).
    static func sign(input: Data,
                     identity: DeviceSigningIdentity,
                     profile: DeviceProfileInfo,
                     bundleId: String,
                     wwdrG3DER: Data,
                     appleRootDER: Data,
                     signingTime: Date = Date()) throws -> DeviceSignedPackInfo {
        try DeviceSigningProfile.validate(identity: identity, profile: profile)
        try DeviceSigningProfile.validateTarget(bundleId: bundleId, teamId: profile.teamID, profile: profile)
        return try sign(input: input, bundleId: bundleId, teamId: profile.teamID, identity: identity,
                        wwdrG3DER: wwdrG3DER, appleRootDER: appleRootDER, signingTime: signingTime)
    }

    // MARK: CodeDirectory

    static func buildCodeDirectory(code: [UInt8], limit: Int, identifier: String, team: String,
                                   requirementsHash: [UInt8], entitlementsHash: [UInt8], derEntitlementsHash: [UInt8],
                                   execBase: UInt64, execLimit: UInt64, execFlags: UInt64) -> [UInt8] {
        let pageCount = (limit + pageSize - 1) / pageSize
        let identifierBytes = Array(identifier.utf8)
        let teamBytes = Array(team.utf8)
        let identifierLength = identifierBytes.count + 1
        let teamLength = teamBytes.count + 1
        let hashOffset = codeDirectoryHeaderSize + identifierLength + teamLength + specialSlots * 32
        let total = hashOffset + pageCount * 32
        var directory = [UInt8](repeating: 0, count: total)
        writeBE32(&directory, 0, codeDirectoryMagic)
        writeBE32(&directory, 4, UInt32(total))
        writeBE32(&directory, 8, codeDirectoryVersion)
        writeBE32(&directory, 12, 0)
        writeBE32(&directory, 16, UInt32(hashOffset))
        writeBE32(&directory, 20, UInt32(codeDirectoryHeaderSize))
        writeBE32(&directory, 24, UInt32(specialSlots))
        writeBE32(&directory, 28, UInt32(pageCount))
        writeBE32(&directory, 32, UInt32(limit))
        directory[36] = 32          // hashSize
        directory[37] = 2           // hashType SHA-256
        directory[38] = 0           // platform
        directory[39] = UInt8(pageShift)
        writeBE32(&directory, 48, UInt32(codeDirectoryHeaderSize + identifierLength)) // teamOffset
        writeBE64(&directory, 64, execBase)
        writeBE64(&directory, 72, execLimit)
        writeBE64(&directory, 80, execFlags)
        for (i, b) in identifierBytes.enumerated() { directory[codeDirectoryHeaderSize + i] = b }
        for (i, b) in teamBytes.enumerated() { directory[codeDirectoryHeaderSize + identifierLength + i] = b }
        for i in 0..<32 {
            directory[hashOffset - 2 * 32 + i] = requirementsHash[i]
            directory[hashOffset - 5 * 32 + i] = entitlementsHash[i]
            directory[hashOffset - 7 * 32 + i] = derEntitlementsHash[i]
        }
        for page in 0..<pageCount {
            let start = page * pageSize
            let length = min(pageSize, limit - start)
            let digest = sha256(Array(code[start..<(start + length)]))
            for i in 0..<32 { directory[hashOffset + page * 32 + i] = digest[i] }
        }
        return directory
    }

    // MARK: CMS

    static func buildCMS(codeDirectoryHash: [UInt8], identity: DeviceSigningIdentity, leaf: [UInt8], chain: [UInt8], timestamp: String) throws -> [UInt8] {
        let signedAttributes = buildSignedAttributes(codeDirectoryHash: codeDirectoryHash, timestamp: timestamp)
        var cfError: Unmanaged<CFError>?
        guard let signatureData = SecKeyCreateSignature(identity.privateKey,
                                                       .rsaSignatureMessagePKCS1v15SHA256,
                                                       Data(signedAttributes) as CFData,
                                                       &cfError) as Data? else {
            let message = cfError.map { String(describing: $0.takeRetainedValue()) } ?? "unknown error"
            throw OnDeviceSelfSignError.crypto("SecKeyCreateSignature failed: \(message)")
        }
        let signature = [UInt8](signatureData)
        guard let issuerSerial = certificateIssuerSerial(leaf) else {
            throw OnDeviceSelfSignError.input("the leaf certificate cannot be parsed")
        }
        var signedAttrs = signedAttributes
        signedAttrs[0] = 0xA0 // [0] IMPLICIT SignedAttributes in SignerInfo
        let signerInfo = tlv(0x30, tlv(0x02, [1]) + issuerSerial + algorithmSha256() + signedAttrs
            + tlv(0x30, oid(oidRsa) + tlv(0x05, [])) + tlv(0x04, signature))
        let signedData = tlv(0x02, [1])
            + tlv(0x31, algorithmSha256())
            + tlv(0x30, oid(oidData))
            + tlv(0xA0, chain)
            + tlv(0x31, signerInfo)
        return tlv(0x30, oid(oidSignedData) + tlv(0xA0, tlv(0x30, signedData)))
    }

    static func buildSignedAttributes(codeDirectoryHash: [UInt8], timestamp: String) -> [UInt8] {
        func attribute(_ oidBytes: [UInt8], _ value: [UInt8]) -> [UInt8] {
            tlv(0x30, oid(oidBytes) + tlv(0x31, value))
        }
        var all: [UInt8] = []
        all += attribute(oidContentType, oid(oidData))
        all += attribute(oidSigningTime, tlv(0x17, Array(timestamp.utf8)))
        all += attribute(oidMessageDigest, tlv(0x04, codeDirectoryHash))
        all += attribute(oidAppleCdHashes2, tlv(0x30, oid(oidSha256) + tlv(0x04, codeDirectoryHash)))
        let head = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n\t<key>cdhashes</key>\n\t<array>\n\t\t<data>\n\t\t"
        let tail = "\n\t\t</data>\n\t</array>\n</dict>\n</plist>\n"
        let plist = head + Data(codeDirectoryHash.prefix(20)).base64EncodedString() + tail
        all += attribute(oidAppleCdHashes, tlv(0x04, Array(plist.utf8)))
        return tlv(0x31, all)
    }

    static func certificateIssuerSerial(_ certDER: [UInt8]) -> [UInt8]? {
        guard let outer = DeviceSelfSignTLV.read(certDER, at: 0), outer.tag == 0x30,
              let tbs = DeviceSelfSignTLV.read(certDER, at: outer.contentStart), tbs.tag == 0x30 else { return nil }
        var cursor = tbs.contentStart
        if cursor < tbs.contentEnd, certDER[cursor] == 0xA0 {
            guard let version = DeviceSelfSignTLV.read(certDER, at: cursor) else { return nil }
            cursor = version.end
        }
        guard let serial = DeviceSelfSignTLV.read(certDER, at: cursor), serial.tag == 0x02 else { return nil }
        cursor = serial.end
        guard let sigAlg = DeviceSelfSignTLV.read(certDER, at: cursor), sigAlg.tag == 0x30 else { return nil }
        cursor = sigAlg.end
        guard let issuer = DeviceSelfSignTLV.read(certDER, at: cursor), issuer.tag == 0x30 else { return nil }
        return tlv(0x30, Array(certDER[issuer.start..<issuer.end]) + Array(certDER[serial.start..<serial.end]))
    }

    // MARK: Primitives

    static func sha256(_ bytes: [UInt8]) -> [UInt8] { Array(SHA256.hash(data: Data(bytes))) }

    static func utcTimestamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        // UTCTime uses a two-digit year (yyMMddHHmmssZ); a four-digit year
        // would make the attribute 15 bytes and invalid DER UTCTime.
        return String(format: "%02d%02d%02d%02d%02d%02dZ", (c.year ?? 0) % 100, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    static func oid(_ bytes: [UInt8]) -> [UInt8] { tlv(0x06, bytes) }
    static func algorithmSha256() -> [UInt8] { tlv(0x30, oid(oidSha256) + tlv(0x05, [])) }

    static func tlv(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        var result: [UInt8] = [tag]
        let n = content.count
        if n < 0x80 { result.append(UInt8(n)) }
        else if n < 0x100 { result.append(0x81); result.append(UInt8(n)) }
        else if n < 0x10000 { result.append(0x82); result.append(UInt8((n >> 8) & 0xFF)); result.append(UInt8(n & 0xFF)) }
        else { result.append(0x83); result.append(UInt8((n >> 16) & 0xFF)); result.append(UInt8((n >> 8) & 0xFF)); result.append(UInt8(n & 0xFF)) }
        result.append(contentsOf: content)
        return result
    }

    static func be32(_ v: UInt32) -> [UInt8] { [UInt8((v >> 24) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }
    static func be64(_ v: UInt64) -> [UInt8] { (0..<8).map { UInt8((v >> (8 * (7 - UInt64($0)))) & 0xFF) } }

    static func le32(_ d: [UInt8], _ o: Int) -> UInt32 {
        UInt32(d[o]) | (UInt32(d[o + 1]) << 8) | (UInt32(d[o + 2]) << 16) | (UInt32(d[o + 3]) << 24)
    }
    static func le64(_ d: [UInt8], _ o: Int) -> UInt64 { UInt64(le32(d, o)) | (UInt64(le32(d, o + 4)) << 32) }

    static func writeLE32(_ d: inout [UInt8], _ o: Int, _ v: UInt32) {
        d[o] = UInt8(v & 0xFF); d[o + 1] = UInt8((v >> 8) & 0xFF); d[o + 2] = UInt8((v >> 16) & 0xFF); d[o + 3] = UInt8((v >> 24) & 0xFF)
    }
    static func writeBE32(_ d: inout [UInt8], _ o: Int, _ v: UInt32) {
        d[o] = UInt8((v >> 24) & 0xFF); d[o + 1] = UInt8((v >> 16) & 0xFF); d[o + 2] = UInt8((v >> 8) & 0xFF); d[o + 3] = UInt8(v & 0xFF)
    }
    static func writeBE64(_ d: inout [UInt8], _ o: Int, _ v: UInt64) {
        for i in 0..<8 { d[o + i] = UInt8((v >> (8 * (7 - UInt64(i)))) & 0xFF) }
    }
    static func writeLE64(_ d: inout [UInt8], _ o: Int, _ v: UInt64) {
        for i in 0..<8 { d[o + i] = UInt8((v >> (8 * UInt64(i))) & 0xFF) }
    }
}
