//
//  SigningImportService.swift - one-shot p12 import + identity validation (M1b).
//
//  SecPKCS12Import runs once at import time with the user-entered password;
//  neither the p12 bytes nor the password are stored. Validation reuses M1
//  (leaf in profile DeveloperCertificates, OU/team, application-identifier,
//  expiry, RSA key probe). Tokens follow contract final section 3.4.
//
import Foundation
import Security

struct SigningImportOutcome {
    let identity: DeviceSigningIdentity
    let certificateExpiresAt: Date?
    let profileExpiresAt: Date?
}

enum SigningImportService {
    static func importP12(data: Data, password: String, profile: DeviceProfileInfo,
                           profileExpiresAt: Date? = nil, now: Date = Date()) throws -> SigningImportOutcome {
        guard !data.isEmpty, data.count <= 1024 * 1024 else { throw data.isEmpty ? SigningError.invalidP12 : SigningError.invalidP12 }
        let options = [kSecImportExportPassphrase as String: password] as CFDictionary
        var rawItems: CFArray?
        let status = SecPKCS12Import(data as CFData, options, &rawItems)
        let items = (rawItems as? [[String: Any]]) ?? []
        if items.isEmpty {
            // -25293 = wrong passphrase; damaged/unsupported p12 otherwise.
            if status == -25293 { throw SigningError.wrongPassword }
            throw SigningError.invalidP12
        }
        // Collect all identities (an identity item may appear more than once for
        // legacy/chain variants; dedupe by leaf DER hash).
        var candidates: [(SecIdentity, DeviceSigningIdentity)] = []
        var seen: Set<String> = []
        for item in items {
            guard let identityAny = item[kSecImportItemIdentity as String] else { continue }
            let secIdentity = identityAny as! SecIdentity
            guard let loaded = SigningIdentityStore.identityFromSecIdentity(secIdentity, importStatus: status) else { continue }
            guard !seen.contains(loaded.certificateSHA256) else { continue }
            seen.insert(loaded.certificateSHA256)
            candidates.append((secIdentity, loaded))
        }
        guard !candidates.isEmpty else { throw SigningError.invalidP12 }
        // Multi-identity selection: filter by leaf DER in the app profile.
        let profileHashes = Set(profile.developerCertificates.map { DeviceSigningIdentityLoader.sha256Hex($0) })
        let matching = candidates.filter { profileHashes.contains($0.1.certificateSHA256) }
        let chosen: DeviceSigningIdentity
        if matching.count == 1 {
            chosen = matching[0].1
        } else if matching.isEmpty {
            if candidates.count == 1 { throw SigningError.certNotInProfile }
            throw SigningError.ambiguous
        } else {
            throw SigningError.ambiguous
        }
        // Key shape + usability probe.
        if let attrs = SecKeyCopyAttributes(chosen.privateKey) as? [String: Any],
           let keyType = attrs[kSecAttrKeyType as String] as? String,
           keyType != (kSecAttrKeyTypeRSA as String) {
            throw SigningError.keyUnusable
        }
        guard SecKeyGetBlockSize(chosen.privateKey) == 256 else { throw SigningError.keyUnusable }
        let probe = Data("s2a-probe".utf8)
        var probeError: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(chosen.privateKey, .rsaSignatureMessagePKCS1v15SHA256, probe as CFData, &probeError) as Data?,
              let publicKey = SecKeyCopyPublicKey(chosen.privateKey),
              SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256, probe as CFData, signature as CFData, &probeError) else {
            throw SigningError.keyUnusable
        }
        // Team / profile / target checks (M1).
        do {
            try DeviceSigningProfile.validate(identity: chosen, profile: profile)
            let bundleId = Bundle.main.bundleIdentifier ?? ""
            try DeviceSigningProfile.validateTarget(bundleId: bundleId, teamId: profile.teamID, profile: profile)
        } catch { throw SigningError.map(error) }
        // Certificate validity.
        let certExpiry = certificateExpiryDate(chosen.certificateDER)
        if let certExpiry {
            if certExpiry < now { throw SigningError.expired }
        }
        if let profileExpiresAt, profileExpiresAt < now { throw SigningError.expired }
        return SigningImportOutcome(identity: chosen, certificateExpiresAt: certExpiry, profileExpiresAt: profileExpiresAt)
    }

    /// Reads the embedded.mobileprovision ExpirationDate (fallback nil).
    static func profileExpirationDate(bundle: Bundle = .main) -> Date? {
        let url = bundle.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: url), data.count <= 4 << 20 else { return nil }
        let startMarker = Data("<?xml".utf8), endMarker = Data("</plist>".utf8)
        guard let start = data.range(of: startMarker),
              let end = data.range(of: endMarker, options: [], in: start.lowerBound..<data.endIndex),
              let object = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil),
              let plist = object as? [String: Any] else { return nil }
        return plist["ExpirationDate"] as? Date
    }

    // MARK: - Minimal DER validity reader

    static func certificateExpiryDate(_ der: Data) -> Date? {
        let bytes = [UInt8](der)
        guard let cert = DeviceSelfSignTLV.read(bytes, at: 0), cert.tag == 0x30 else { return nil }
        // Certificate ::= SEQUENCE { tbsCertificate, signatureAlgorithm, signatureValue }
        guard let tbs = DeviceSelfSignTLV.read(bytes, at: cert.contentStart), tbs.tag == 0x30 else { return nil }
        var pos = tbs.contentStart
        guard let first = DeviceSelfSignTLV.read(bytes, at: pos) else { return nil }
        if first.tag == 0xA0 { pos = first.end } // optional [0] version
        // serialNumber, signature, issuer, validity
        guard let serial = DeviceSelfSignTLV.read(bytes, at: pos) else { return nil }
        pos = serial.end
        guard let sigAlg = DeviceSelfSignTLV.read(bytes, at: pos) else { return nil }
        pos = sigAlg.end
        guard let issuer = DeviceSelfSignTLV.read(bytes, at: pos) else { return nil }
        pos = issuer.end
        guard let validity = DeviceSelfSignTLV.read(bytes, at: pos), validity.tag == 0x30 else { return nil }
        guard let notBefore = DeviceSelfSignTLV.read(bytes, at: validity.contentStart) else { return nil }
        guard let notAfter = DeviceSelfSignTLV.read(bytes, at: notBefore.end) else { return nil }
        return parseASN1Time(bytes, notAfter)
    }

    static func parseASN1Time(_ bytes: [UInt8], _ tlv: DeviceSelfSignTLV) -> Date? {
        let raw = bytes[tlv.contentStart..<tlv.contentEnd]
        let text = String(decoding: raw, as: UTF8.self)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        if tlv.tag == 0x17 { // UTCTime YYMMDDHHMMSSZ
            formatter.dateFormat = "yyMMddHHmmss'Z'"
            return formatter.date(from: text)
        }
        if tlv.tag == 0x18 { // GeneralizedTime YYYYMMDDHHMMSSZ
            formatter.dateFormat = "yyyyMMddHHmmss'Z'"
            return formatter.date(from: text)
        }
        return nil
    }
}
