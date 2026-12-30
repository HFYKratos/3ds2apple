//
//  SigningError.swift
//  3ds2apple 0.7.0 v2 - canonical signing/identity error tokens.
//
//  Tokens follow contract v2.0 final section 3.4 + gpu unified design section 7.1.
//  No secret (password, p12 bytes, private key, certificate subject) may ever
//  appear in a token, log line or result file.
//
import Foundation

enum SigningError: Error, Equatable, CustomStringConvertible {
    // identity / import (contract final 3.4)
    case invalidP12
    case wrongPassword
    case certNotInProfile
    case teamMismatch
    case profileMismatch
    case expired
    case ambiguous
    case keyUnusable
    case storageFailed
    case inboxInvalid
    case inboxMissing
    case missing
    case invalid
    case cancelled
    // v4 / signing / F4a / F4b
    case draftNotSigned
    case draftInvalid
    case draftUnsignedRequired
    case invalidProvenance
    case invalidBuildManifest
    case signatureMismatch
    case signerUnavailable
    case signFailed
    case draftExportFailed
    case f4bNotEligible
    case wrongApp
    case signingNoIdentity
    case signingIdentityMismatch
    case signingInputInvalid
    case signingCancelled
    case signingNoSpace
    case signingIOError
    case signingFailed

    var token: String {
        switch self {
        case .invalidP12: return "identity-invalid-p12"
        case .wrongPassword: return "identity-wrong-password"
        case .certNotInProfile: return "identity-cert-not-in-profile"
        case .teamMismatch: return "identity-team-mismatch"
        case .profileMismatch: return "identity-profile-mismatch"
        case .expired: return "identity-expired"
        case .ambiguous: return "identity-ambiguous"
        case .keyUnusable: return "identity-key-unusable"
        case .storageFailed: return "identity-storage-failed"
        case .inboxInvalid: return "identity-inbox-invalid"
        case .inboxMissing: return "identity-inbox-missing"
        case .missing: return "identity-missing"
        case .invalid: return "identity-invalid"
        case .cancelled: return "identity-cancelled"
        case .draftNotSigned: return "draft-not-signed"
        case .draftInvalid: return "draft-invalid"
        case .draftUnsignedRequired: return "draft-unsigned-required"
        case .invalidProvenance: return "invalid-provenance"
        case .invalidBuildManifest: return "invalid-build-manifest"
        case .signatureMismatch: return "signature-mismatch"
        case .signerUnavailable: return "signer-unavailable"
        case .signFailed: return "sign-failed"
        case .draftExportFailed: return "draft-export-failed"
        case .f4bNotEligible: return "f4b-not-eligible"
        case .wrongApp: return "wrong-app"
        case .signingNoIdentity: return "signing-no-identity"
        case .signingIdentityMismatch: return "signing-identity-mismatch"
        case .signingInputInvalid: return "signing-input-invalid"
        case .signingCancelled: return "signing-cancelled"
        case .signingNoSpace: return "signing-no-space"
        case .signingIOError: return "signing-io-error"
        case .signingFailed: return "signing-failed"
        }
    }

    /// Localization key suffix under other.signing.error / build.error.
    var l10nKey: String { "other.signing.error." + token.replacingOccurrences(of: "-", with: "_") }

    var description: String { token }

    /// Maps low-level signer/profile/p12 errors to canonical tokens.
    static func map(_ error: Error) -> SigningError {
        if let error = error as? SigningError { return error }
        if let error = error as? OnDeviceSelfSignError {
            switch error {
            case .identity(let message):
                if message.contains("-25293") { return .wrongPassword }
                if message.contains("no identity") || message.contains("-26275") { return .invalidP12 }
                if message.contains("no private key") || message.contains("not RSA") { return .keyUnusable }
                return .invalidP12
            case .profile(let message):
                if message.contains("not in this app") { return .certNotInProfile }
                if message.contains("team") { return .teamMismatch }
                if message.contains("application-identifier") || message.contains("bundle") { return .profileMismatch }
                return .profileMismatch
            case .input(let message):
                if message.contains("LC_CODE_SIGNATURE") || message.contains("__LINKEDIT") { return .draftUnsignedRequired }
                return .draftInvalid
            case .crypto: return .signFailed
            }
        }
        if let error = error as? GameImportError {
            switch error {
            case .unsupportedSchema, .badManifest: return .invalidBuildManifest
            default: return .signingFailed
            }
        }
        return .signingFailed
    }
}

/// Read-only view of the identity summary shown in the Signing page.
struct SigningIdentitySummary: Equatable {
    let teamID: String
    let certificateSHA256: String
    let certificateSerial: String
    let certificateExpiresAt: Date?
    let profileExpiresAt: Date?
    let source: String   // "file" or "launcher-inbox"
    let importedAt: Date
    let state: String    // "none", "active", "expired", "invalid", "profile-mismatch"

    var certificateShort: String { String(certificateSHA256.prefix(12)).uppercased() }

    /// Stable accessibility value for QA (no subject/CN/email/UID).
    var accessibilityValue: String {
        if state == "none" { return "state=none" }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let expiry = certificateExpiresAt.map { iso.string(from: $0) } ?? ""
        return "state=\(state);team=\(teamID);cert=\(certificateShort);expires=\(expiry);source=\(source)"
    }
}
