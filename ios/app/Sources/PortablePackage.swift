//
//  PortablePackage.swift
//  3ds2apple
//
//  0.7.0 PC-free portable packages (.32a schema v3): the pure data model,
//  limits, error classification and validation rules shared by the importer,
//  the game-pack loader and the pure tests. Foundation (+ CryptoKit for the
//  SHA-256 helpers) only.
//
//  A 0.7.0 portable package is a ZIP32 container with these root entries:
//
//      manifest.json                  schemaVersion 3, first entry (source of truth)
//      GamePack-<TITLEID>.dylib       signed arm64 Mach-O GamePack (same team as the app)
//      GameInfo.json                  builder package manifest (schema 1, package format)
//      cover.png                      optional SMDH/user cover
//      GameRom.<ext>                  optional user ROM (cci|3ds|ncch|cxi|cia)
//      update.cia                     optional decrypted update CIA (v2 payload, bound to pack)
//      dlc/<DLC_TITLEID>.cia          optional decrypted DLC CIA (v2 payload, data only)
//
//  schema v3 adds the top-level "signature" block:
//
//      { "format": "apple-codesign-cms", "kind": "apple-development",
//        "teamId": "Y9G6H5HXCS", "certificateSha256": "<leaf cert DER sha256>",
//        "certificateSerial": "<optional>", "unsignedBytes": 123,
//        "unsignedSha256": "<unsigned dylib sha256>" }
//
//  A v3 manifest's pack.bytes/pack.sha256 describe the SIGNED dylib, the
//  packaged GameInfo.json is normalized to the same signed pack record and
//  update.aotPackSha256 equals pack.sha256. v1/v2 packages stay valid for the
//  desktop launcher; the device importer rejects them with a clear message
//  (they carry no signed GamePack).
//
//  On the device the importer writes TWO places:
//
//      Documents/GamePacks/<TITLEID>/GamePack-<TITLEID>.dylib  signed pack
//      Documents/GamePacks/<TITLEID>/pack.json                 app-normalized metadata
//      Documents/Games/<TITLEID>/GameInfo.json                 pushed-format manifest (app generated)
//      Documents/Games/<TITLEID>/GameRom.<ext> ...             game data (only when the package carries it)
//
//  The game data, saves, save states, cheats, diagnostics and the library
//  records are never touched by the pack-only update path.
//

import CryptoKit
import Foundation

/// Fixed names, limits and schema constants of a 0.7.0 portable package.
enum PortablePackageConstants {
    static let format = "3ds2apple-build"
    static let schemaVersion = 3
    static let schemaVersionV4 = 4
    static let legacySchemas: Set<Int> = [1, 2]
    static let signatureFormat = "apple-codesign-cms"
    static let signatureKind = "apple-development"
    static let packFormat = "gamepack-macho"
    static let packABIVersion = 1

    // Entry names inside the .32a.
    static let manifestEntry = "manifest.json"
    static let gameInfoEntry = "GameInfo.json"
    static let coverEntry = "cover.png"
    static let updateEntry = "update.cia"
    static let dlcDirectory = "dlc"
    static let packPrefix = "GamePack-"
    static let packSuffix = ".dylib"
    static let romPrefix = "GameRom."
    static let romExtensions = ["cci", "3ds", "ncch", "cxi", "cia"]

    // Device layout (Documents/).
    static let gamePacksDirectory = "GamePacks"
    static let importHereDirectory = "Import Here"
    static let failedDirectory = "failed"
    static let stagingPrefix = ".staging-"
    static let packMetadataFileName = "pack.json"
    static let packMetadataSchemaVersion = 1
    static let readmeFileName = "README.txt"

    // Size limits (bytes). ZIP32: no entry or archive may reach 4 GiB.
    static let zip32Maximum: UInt64 = 0xFFFF_FFFF
    static let maxArchiveBytes: UInt64 = zip32Maximum
    static let maxManifestBytes: UInt64 = 1 << 20
    static let maxGameInfoBytes: UInt64 = 1 << 20
    static let maxPackBytes: UInt64 = 600 * 1024 * 1024
    static let maxROMBytes: UInt64 = 4 * 1024 * 1024 * 1024
    static let maxCoverBytes: UInt64 = 8 * 1024 * 1024
    static let maxUpdateBytes: UInt64 = zip32Maximum
    static let maxDLCBytes: UInt64 = zip32Maximum
    static let maxTotalUncompressedBytes: UInt64 = zip32Maximum
    static let maxEntries = 128
    static let maxDLCFiles = 64
    /// Keep at least this much free space after extracting the package.
    static let freeSpaceReserveBytes: UInt64 = 64 * 1024 * 1024
    /// Deflate entries that expand beyond this size and ratio are treated as a
    /// zip bomb (real payloads are already compressed and barely expand).
    static let bombRatioThreshold: UInt64 = 250
    static let bombRatioMinimumUncompressed: UInt64 = 64 * 1024 * 1024
    /// ROMs at/above this size omit the optional rom.sha256 from the generated
    /// pushed GameInfo.json (launcher convention: avoids re-hashing a multi-GB
    /// ROM at every launch; pack.json still records the verified hash).
    static let streamingROMHashThreshold: UInt64 = 1 << 30

    /// Registration hook exported by every GamePack (GamePack C ABI v1).
    static let defaultRegistrationSymbol = "zk_gamepack_register"
    static let titleIDSymbol = "zk_gamepack_title_id"
    static let abiVersionSymbol = "zk_gamepack_abi_version"

    static let updateTitlePrefix: UInt64 = 0x0004_000E
    static let dlcTitlePrefix: UInt64 = 0x0004_008C
    static let baseTitlePrefix: UInt64 = 0x0004_0000
}

// MARK: - Hashing

enum PortableHashing {
    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Streams a file through SHA-256 in 4 MiB blocks (bounded memory).
    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 << 20) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Manifest schema v3

struct PortableToolchain: Codable, Hashable {
    let clang: String?
    let llvm: String?
}

struct PortableBuildOptions: Codable, Hashable {
    let optLevel: String?
    let lto: Bool?
    let fastMath: Bool?
}

struct PortablePackRef: Codable, Hashable {
    let file: String
    let bytes: UInt64
    let sha256: String
    let format: String
    let abiVersion: Int
}

struct PortableSignature: Codable, Hashable {
    let format: String
    let kind: String
    let teamId: String
    let certificateSha256: String
    let certificateSerial: String?
    let unsignedBytes: UInt64
    let unsignedSha256: String
    var signer: String? = nil
    var signedAt: String? = nil
}

struct PortableRomRef: Codable, Hashable {
    let included: Bool
    let file: String?
    let bytes: UInt64?
    let sha256: String?

    static let absent = PortableRomRef(included: false, file: nil, bytes: nil, sha256: nil)
}

struct PortableUpdateRef: Codable, Hashable {
    let included: Bool?
    let file: String
    let titleID: String
    let version: Int
    let contentCount: Int?
    let contentZeroBytes: UInt64?
    let bytes: UInt64
    let sha256: String
    let aotPackSha256: String
}

struct PortableDLCRef: Codable, Hashable {
    let file: String
    let titleID: String
    let version: Int
    let contentCount: Int?
    let bytes: UInt64
    let sha256: String
}

struct PortableSourceLauncher: Codable, Hashable {
    let os: String?
    let version: String?
}

/// A .32a manifest, schema v3 (the only schema the device importer accepts).
struct PortableBuildManifest: Codable, Hashable {
    let format: String
    let schemaVersion: Int
    let titleID: String
    let displayName: String
    let productCode: String?
    let aotVersion: Int
    let appVersion: String?
    let builtAt: String?
    let platform: String?
    let toolchain: PortableToolchain?
    let buildOptions: PortableBuildOptions?
    let pack: PortablePackRef
    let signature: PortableSignature?
    let gameInfoSha256: String
    let coverSha256: String?
    let rom: PortableRomRef?
    let update: PortableUpdateRef?
    let dlc: [PortableDLCRef]?
    let sourceLauncher: PortableSourceLauncher?
    var state: String? = nil
    var provenance: PortableProvenance? = nil
}

/// The schema probe read before decoding a full manifest, so v1/v2 packages
/// get the dedicated "older desktop package" error instead of a generic one.
struct PortableManifestProbe: Codable {
    let format: String?
    let schemaVersion: Int?
}

/// The builder package GameInfo.json carried inside a .32a (builder schema 1,
/// package format). It is validated against the manifest; the device does NOT
/// copy it into Documents/Games (the importer generates the launcher-pushed
/// format instead so the library can show names/covers and verify hashes).
struct PackageGameInfoPack: Codable, Hashable {
    let sha256: String?
    let bytes: UInt64?
    let format: String?
}

struct PackageGameInfoRom: Codable, Hashable {
    let path: String?
    let fileName: String?
    let bytes: UInt64?
}

struct PackageGameInfo: Codable, Hashable {
    let schemaVersion: Int?
    let titleID: String?
    let displayName: String?
    let productCode: String?
    let displayNames: [String: String]?
    let publisher: String?
    let region: String?
    let aotVersion: Int?
    let saveNamespace: String?
    let packFile: String?
    let pack: PackageGameInfoPack?
    let romFile: String?
    let romSha256: String?
    let romBytes: UInt64?
    let rom: PackageGameInfoRom?
    let coverPath: String?
    let coverSource: String?
    let notes: String?

    /// Title for this app's language: SMDH map first (zh-Hans/en as the app
    /// does), then the launcher's displayName.
    func preferredDisplayName(languageTag: String? = L10n.currentLanguage.rawValue) -> String? {
        let tag = (languageTag ?? "en").lowercased()
        let preferred = tag.hasPrefix("zh") ? ["zh-Hans", "en"] : ["en"]
        for key in preferred {
            if let value = Self.trimmed(displayNames?[key]) { return value }
        }
        return Self.trimmed(displayName)
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - pack.json (Documents/GamePacks/<TID>/pack.json)

struct InstalledPackRef: Codable, Hashable {
    let file: String
    let bytes: UInt64
    let sha256: String
    let abiVersion: Int
}

struct InstalledPackOrigin: Codable, Hashable {
    let fileName: String
    let importedAt: String
}

/// App-normalized metadata stored next to the imported GamePack. It records the
/// signed pack's identity, the signature block, the hashed builder GameInfo and
/// the payload references, plus where the package came from. No absolute paths,
/// Apple ID, profile or signing key is ever stored.
struct InstalledPackMetadata: Codable, Hashable {
    let schemaVersion: Int
    let titleID: String
    let displayName: String?
    let aotVersion: Int?
    let pack: InstalledPackRef
    let signature: PortableSignature
    let gameInfoSha256: String
    let rom: PortableRomRef?
    let update: PortableUpdateRef?
    let dlc: [PortableDLCRef]?
    let origin: InstalledPackOrigin
    var state: String? = nil
    var provenance: PortableProvenance? = nil
}

// MARK: - Errors

/// Why a signature check failed; the importer rejects every case.
enum SignatureFailure: String, Equatable {
    case unsigned
    case adHoc = "adhoc"
    case otherTeam = "other-team"
    case certificateMismatch = "certificate-mismatch"
    case certificateMissing = "certificate-missing"
    case invalidCMS = "invalid-cms"
    case appTeamUnavailable = "app-team-unavailable"
}

/// Every portable-package import failure. The token is the log/diagnostic token
/// (pcfree: <token>) and userMessage is the localized copy shown in the app.
/// Technical details stay in logs and never include absolute paths or
/// credentials.
enum GameImportError: Error, Equatable {
    /// Not a ZIP / damaged archive / encrypted / ZIP64 / unsupported method.
    case invalidArchive(String)
    /// Unsafe archive: traversal, absolute path, symlink, duplicate/unknown
    /// entry, size limit or zip-bomb guard.
    case unsafeArchive(String)
    /// manifest.json or the packaged GameInfo.json is invalid.
    case badManifest(String)
    /// schemaVersion 1/2 (older desktop package) or a newer unsupported schema.
    case unsupportedSchema(Int)
    /// A required entry is missing from the archive.
    case missingEntry(String)
    /// The archive content does not match the manifest hashes/sizes.
    case hashMismatch(String)
    /// Title IDs disagree (manifest / GameInfo / folder / GamePack).
    case titleMismatch(String)
    /// The GamePack ABI version is not the host ABI (1).
    case abiMismatch(String)
    /// Not a thin arm64 MH_DYLIB / disallowed load command.
    case unsupportedBinary(String)
    /// Missing, ad-hoc, other-team or invalid signature.
    case untrustedSignature(SignatureFailure)
    /// Pack-only package and no valid existing game data for the title.
    case missingROM(String)
    /// Not enough free storage space.
    case noSpace(String)
    /// Filesystem failure while extracting or installing.
    case ioError(String)
    /// The game is running (or its GamePack is loaded) and cannot be replaced/removed.
    case inUse(String)
    /// The user cancelled the confirmation.
    case cancelled
    /// v4 draft passed to Import Here / loader.
    case draftNotSigned
    /// v4 signature signed for a different app bundle (CD identifier mismatch).
    case wrongApp(String)
    /// v4 provenance object/consistency invalid.
    case invalidProvenance(String)
    /// v4 manifest structure / state / signature combination invalid.
    case invalidBuildManifest(String)

    /// Log/diagnostic token; matched by QA (pcfree: <token>).
    var token: String {
        switch self {
        case .invalidArchive: return "invalid-archive"
        case .unsafeArchive: return "unsafe-archive"
        case .badManifest: return "bad-manifest"
        case .unsupportedSchema: return "unsupported-schema"
        case .missingEntry: return "missing-entry"
        case .hashMismatch: return "hash-mismatch"
        case .titleMismatch: return "title-mismatch"
        case .abiMismatch: return "abi-mismatch"
        case .unsupportedBinary: return "unsupported-binary"
        case .untrustedSignature(let failure):
            switch failure {
            case .otherTeam: return "other-team"
            case .adHoc: return "adhoc"
            default: return "untrusted-signature"
            }
        case .missingROM: return "missing-rom"
        case .noSpace: return "no-space"
        case .ioError: return "io-error"
        case .inUse: return "in-use"
        case .cancelled: return "cancelled"
        case .draftNotSigned: return "draft-not-signed"
        case .wrongApp: return "wrong-app"
        case .invalidProvenance: return "invalid-provenance"
        case .invalidBuildManifest: return "invalid-build-manifest"
        }
    }

    /// Technical detail kept in logs only (never shown as-is to the user).
    var logDetail: String {
        switch self {
        case .invalidArchive(let d), .unsafeArchive(let d), .badManifest(let d),
             .missingEntry(let d), .hashMismatch(let d), .titleMismatch(let d),
             .abiMismatch(let d), .unsupportedBinary(let d), .missingROM(let d),
             .noSpace(let d), .ioError(let d), .inUse(let d):
            return d
        case .unsupportedSchema(let v):
            return "unsupported schemaVersion \(v)"
        case .untrustedSignature(let failure):
            return failure.rawValue
        case .cancelled:
            return "cancelled"
        case .draftNotSigned:
            return "draft-not-signed"
        case .wrongApp(let d), .invalidProvenance(let d), .invalidBuildManifest(let d):
            return d
        }
    }

    /// Short localized title for the error card.
    var userTitle: String {
        switch self {
        case .invalidArchive, .unsafeArchive:
            return L10n.tr("Invalid package")
        case .badManifest:
            return L10n.tr("Unsupported package")
        case .unsupportedSchema:
            return L10n.tr("Older package format")
        case .missingEntry, .hashMismatch:
            return L10n.tr("Package contents do not match")
        case .titleMismatch, .abiMismatch:
            return L10n.tr("Incompatible package")
        case .unsupportedBinary:
            return L10n.tr("Unsupported game pack")
        case .untrustedSignature:
            return L10n.tr("Untrusted signature")
        case .missingROM:
            return L10n.tr("Game data required")
        case .noSpace:
            return L10n.tr("Not enough storage")
        case .ioError:
            return L10n.tr("Import failed")
        case .inUse:
            return L10n.tr("Game is running")
        case .cancelled:
            return L10n.tr("Import cancelled")
        case .draftNotSigned:
            return L10n.tr("Draft package")
        case .wrongApp:
            return L10n.tr("Signed for another app")
        case .invalidProvenance, .invalidBuildManifest:
            return L10n.tr("Unsupported package")
        }
    }

    /// Localized user-facing reason. The file name is prefixed by the UI,
    /// never an absolute path.
    var userMessage: String {
        switch self {
        case .invalidArchive:
            return L10n.tr("This file is not a valid 3ds2apple portable package, or it is damaged.")
        case .unsafeArchive:
            return L10n.tr("The package contains unsafe paths or exceeds the size limits, so it was rejected.")
        case .badManifest:
            return L10n.tr("The package manifest is invalid or unsupported.")
        case .unsupportedSchema(let version):
            if PortablePackageConstants.legacySchemas.contains(version) {
                return L10n.tr("This is an older desktop .32a package. Export the game from the desktop launcher as a PC-free signed package (0.7.0 or later), then import it again.")
            }
            return L10n.tr("This package uses a format this app version does not support.")
        case .missingEntry:
            return L10n.tr("The package is incomplete: a required file is missing.")
        case .hashMismatch:
            return L10n.tr("The package contents do not match its manifest (a file is missing or was modified), so it was rejected.")
        case .titleMismatch:
            return L10n.tr("The package's title does not match its manifest or GameInfo.")
        case .abiMismatch:
            return L10n.tr("This game package is not compatible with this app version (ABI mismatch).")
        case .unsupportedBinary:
            return L10n.tr("This game pack cannot run on this device (unsupported architecture or format).")
        case .untrustedSignature(let failure):
            switch failure {
            case .otherTeam:
                return L10n.tr("This package was signed by a different developer team than this app, so it was rejected.")
            case .adHoc:
                return L10n.tr("The game pack is only ad-hoc signed. It must be signed for the same developer team as this app.")
            case .certificateMismatch, .certificateMissing:
                return L10n.tr("The game pack's signing certificate does not match the package manifest, so it was rejected.")
            case .invalidCMS:
                return L10n.tr("The game pack's code signature could not be read, so it was rejected.")
            case .appTeamUnavailable:
                return L10n.tr("This app cannot determine its own signing team, so it cannot verify signed packages.")
            case .unsigned:
                return L10n.tr("The game pack is not signed. It must be signed for the same developer team as this app.")
            }
        case .missingROM:
            return L10n.tr("This package has no game data (ROM), and no valid existing data was found for this game. Export the package with the ROM included, or import it on a device that already has the game data.")
        case .noSpace:
            return L10n.tr("Not enough storage space to import this package. Nothing was imported.")
        case .ioError:
            return L10n.tr("The package could not be written. Nothing was imported.")
        case .inUse:
            return L10n.tr("Quit the running game before importing, replacing or removing a game pack.")
        case .cancelled:
            return L10n.tr("Import cancelled. Nothing was changed.")
        case .draftNotSigned:
            return L10n.tr("This package is an unsigned draft. Sign it on the device or with the PC launcher before importing.")
        case .wrongApp:
            return L10n.tr("This game pack was signed for a different app, so it was rejected.")
        case .invalidProvenance, .invalidBuildManifest:
            return L10n.tr("This package manifest is not a valid 0.7.0 v4 package.")
        }
    }

    /// Import cancelled is not an error state; the UI shows it as a notice.
    var isCancellation: Bool {
        if case .cancelled = self { return true }
        return false
    }
}

/// LocalizedError wrapper for GameImportError (so error.localizedDescription is
/// the user-facing copy instead of a generic Cocoa error description).
struct GameImportFailure: LocalizedError {
    let error: GameImportError
    var errorDescription: String? { error.userMessage }
}

// MARK: - Pure validation helpers

enum PortablePackageRules {
    /// Canonical 16 upper-case hex digits of a base-game title ID (00040000...).
    static func isBaseTitleID(_ value: String) -> Bool {
        guard value.count == 16,
              value == value.uppercased(),
              value.allSatisfy({ $0.isHexDigit }),
              let numeric = UInt64(value, radix: 16) else { return false }
        return (numeric >> 32) == PortablePackageConstants.baseTitlePrefix
    }

    static func isUpdateTitleID(_ value: String) -> Bool {
        guard value.count == 16,
              value == value.uppercased(),
              value.allSatisfy({ $0.isHexDigit }),
              let numeric = UInt64(value, radix: 16) else { return false }
        return (numeric >> 32) == PortablePackageConstants.updateTitlePrefix
    }

    static func isDLCTitleID(_ value: String) -> Bool {
        guard value.count == 16,
              value == value.uppercased(),
              value.allSatisfy({ $0.isHexDigit }),
              let numeric = UInt64(value, radix: 16) else { return false }
        return (numeric >> 32) == PortablePackageConstants.dlcTitlePrefix
    }

    /// True when the update/DLC title's low 32 bits belong to the base game.
    static func sharesBaseGame(_ child: String, baseTitleID: String) -> Bool {
        guard let childValue = UInt64(child, radix: 16),
              let baseValue = UInt64(baseTitleID, radix: 16) else { return false }
        return UInt32(truncatingIfNeeded: childValue) == UInt32(truncatingIfNeeded: baseValue)
    }

    static func isSHA256Hex(_ value: String) -> Bool {
        guard value.count == 64 else { return false }
        return value.allSatisfy { character in
            character.isASCII && character.isHexDigit && !character.isUppercase
        }
    }

    static func isLowerHex(_ value: String) -> Bool {
        !value.isEmpty && value.allSatisfy { $0.isASCII && $0.isHexDigit && !$0.isUppercase }
    }

    static func isCertificateSerial(_ value: String) -> Bool {
        (1...64).contains(value.count) && value.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    static func isTeamID(_ value: String) -> Bool {
        value.count == 10 && value.allSatisfy { character in
            character.isASCII && (character.isUppercase || character.isNumber)
        }
    }

    static func isGameRomFileName(_ file: String) -> Bool {
        guard file.hasPrefix(PortablePackageConstants.romPrefix), !file.contains("/") else { return false }
        let ext = String(file.dropFirst(PortablePackageConstants.romPrefix.count)).lowercased()
        return PortablePackageConstants.romExtensions.contains(ext)
    }

    static func packFileName(titleID: String) -> String {
        "GamePack-\(titleID).dylib"
    }

    static func dlcEntryName(titleID: String) -> String {
        "dlc/\(titleID).cia"
    }

    /// Safe relative entry name inside the ZIP: ASCII, no backslash, no empty
    /// component, no "."/"..", no leading/trailing slash, no control chars.
    static func isSafeArchiveEntryName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 256,
              !name.hasPrefix("/"), !name.hasSuffix("/"),
              !name.contains("\\"), !name.contains("\0") else { return false }
        for scalar in name.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F || scalar.value > 0x7E { return false }
        }
        let components = name.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty else { return false }
        for component in components {
            if component.isEmpty || component == "." || component == ".." { return false }
        }
        return true
    }

    /// Validates manifest shape (schema v3 and the signing block) before any
    /// file is extracted. Throws a GameImportError on the first problem.
    static func validateManifestShape(_ manifest: PortableBuildManifest,
                                      appTeamID: String?) throws {
        guard manifest.format == PortablePackageConstants.format else {
            throw GameImportError.badManifest("manifest format must be \(PortablePackageConstants.format)")
        }
        guard manifest.schemaVersion == PortablePackageConstants.schemaVersion || manifest.schemaVersion == PortablePackageConstants.schemaVersionV4 else {
            throw GameImportError.unsupportedSchema(manifest.schemaVersion)
        }
        guard isBaseTitleID(manifest.titleID) else {
            throw GameImportError.titleMismatch("manifest titleID is not a canonical base title ID")
        }
        guard manifest.aotVersion >= 1 else {
            throw GameImportError.badManifest("manifest aotVersion must be >= 1")
        }
        guard manifest.displayName.count <= 120 else {
            throw GameImportError.badManifest("manifest displayName is too long")
        }
        // Signature block (required in v3).
        guard let signature = manifest.signature else {
            throw GameImportError.untrustedSignature(.unsigned)
        }
        guard signature.format == PortablePackageConstants.signatureFormat else {
            throw GameImportError.badManifest("signature.format must be \(PortablePackageConstants.signatureFormat)")
        }
        if signature.kind != PortablePackageConstants.signatureKind {
            if signature.kind.lowercased().contains("adhoc") || signature.kind.lowercased().contains("ad-hoc") {
                throw GameImportError.untrustedSignature(.adHoc)
            }
            throw GameImportError.badManifest("signature.kind must be \(PortablePackageConstants.signatureKind)")
        }
        guard isTeamID(signature.teamId) else {
            throw GameImportError.untrustedSignature(.otherTeam)
        }
        guard isSHA256Hex(signature.certificateSha256) else {
            throw GameImportError.badManifest("signature.certificateSha256 must be 64 lower-case hex digits")
        }
        if let serial = signature.certificateSerial, !isCertificateSerial(serial) {
            throw GameImportError.badManifest("signature.certificateSerial must be 1..64 hex digits")
        }
        guard signature.unsignedBytes > 0 else {
            throw GameImportError.badManifest("signature.unsignedBytes must be > 0")
        }
        guard isSHA256Hex(signature.unsignedSha256) else {
            throw GameImportError.badManifest("signature.unsignedSha256 must be 64 lower-case hex digits")
        }
        guard let appTeamID, isTeamID(appTeamID) else {
            throw GameImportError.untrustedSignature(.appTeamUnavailable)
        }
        guard signature.teamId == appTeamID else {
            throw GameImportError.untrustedSignature(.otherTeam)
        }
        // Pack block: signed dylib.
        let expectedPack = packFileName(titleID: manifest.titleID)
        guard manifest.pack.file == expectedPack else {
            throw GameImportError.titleMismatch("manifest pack.file must be \(expectedPack)")
        }
        guard manifest.pack.bytes > 0, manifest.pack.bytes <= PortablePackageConstants.maxPackBytes else {
            throw GameImportError.unsafeArchive("manifest pack.bytes is outside the allowed range")
        }
        guard isSHA256Hex(manifest.pack.sha256) else {
            throw GameImportError.badManifest("manifest pack.sha256 must be 64 lower-case hex digits")
        }
        guard manifest.pack.format == PortablePackageConstants.packFormat else {
            throw GameImportError.badManifest("manifest pack.format must be \(PortablePackageConstants.packFormat)")
        }
        guard manifest.pack.abiVersion == PortablePackageConstants.packABIVersion else {
            throw GameImportError.abiMismatch("manifest pack.abiVersion \(manifest.pack.abiVersion) is not supported")
        }
        guard isSHA256Hex(manifest.gameInfoSha256) else {
            throw GameImportError.badManifest("manifest gameInfoSha256 must be 64 lower-case hex digits")
        }
        if let cover = manifest.coverSha256, !isSHA256Hex(cover) {
            throw GameImportError.badManifest("manifest coverSha256 must be 64 lower-case hex digits")
        }
        // ROM block.
        if let rom = manifest.rom, rom.included {
            guard let file = rom.file, isGameRomFileName(file) else {
                throw GameImportError.badManifest("manifest rom.file must be GameRom.<ext>")
            }
            guard let bytes = rom.bytes, bytes > 0, bytes <= PortablePackageConstants.maxROMBytes else {
                throw GameImportError.unsafeArchive("manifest rom.bytes is outside the allowed range")
            }
            guard let sha = rom.sha256, isSHA256Hex(sha) else {
                throw GameImportError.badManifest("manifest rom.sha256 must be 64 lower-case hex digits")
            }
        } else if let rom = manifest.rom, rom.file != nil || rom.bytes != nil || rom.sha256 != nil {
            throw GameImportError.badManifest("manifest rom.included is false but rom fields are present")
        }
        // Update block (v2 payload allowed in v3).
        if let update = manifest.update {
            guard update.file == PortablePackageConstants.updateEntry else {
                throw GameImportError.badManifest("manifest update.file must be \(PortablePackageConstants.updateEntry)")
            }
            guard isUpdateTitleID(update.titleID),
                  sharesBaseGame(update.titleID, baseTitleID: manifest.titleID) else {
                throw GameImportError.titleMismatch("manifest update.titleID does not belong to the game")
            }
            guard update.version >= 1, update.version <= 0xFFFF else {
                throw GameImportError.badManifest("manifest update.version is invalid")
            }
            if let count = update.contentCount, count < 1 {
                throw GameImportError.badManifest("manifest update.contentCount must be >= 1")
            }
            if let zero = update.contentZeroBytes, zero == 0 {
                throw GameImportError.badManifest("manifest update.contentZeroBytes must be > 0")
            }
            guard update.bytes > 0, update.bytes <= PortablePackageConstants.maxUpdateBytes else {
                throw GameImportError.unsafeArchive("manifest update.bytes is outside the allowed range")
            }
            guard isSHA256Hex(update.sha256) else {
                throw GameImportError.badManifest("manifest update.sha256 must be 64 lower-case hex digits")
            }
            guard isSHA256Hex(update.aotPackSha256) else {
                throw GameImportError.badManifest("manifest update.aotPackSha256 must be 64 lower-case hex digits")
            }
            guard update.aotPackSha256 == manifest.pack.sha256 else {
                throw GameImportError.hashMismatch("manifest update.aotPackSha256 does not match pack.sha256")
            }
        }
        // DLC list.
        if let dlc = manifest.dlc {
            guard dlc.count <= PortablePackageConstants.maxDLCFiles else {
                throw GameImportError.unsafeArchive("manifest lists too many DLC files")
            }
            var previous: String?
            for entry in dlc {
                guard isDLCTitleID(entry.titleID),
                      sharesBaseGame(entry.titleID, baseTitleID: manifest.titleID) else {
                    throw GameImportError.titleMismatch("manifest dlc.titleID does not belong to the game")
                }
                guard entry.file == dlcEntryName(titleID: entry.titleID) else {
                    throw GameImportError.badManifest("manifest dlc.file must be dlc/<titleID>.cia")
                }
                guard entry.version >= 0, entry.version <= 0xFFFF else {
                    throw GameImportError.badManifest("manifest dlc.version is invalid")
                }
                if let count = entry.contentCount, count < 1 {
                    throw GameImportError.badManifest("manifest dlc.contentCount must be >= 1")
                }
                guard entry.bytes > 0, entry.bytes <= PortablePackageConstants.maxDLCBytes else {
                    throw GameImportError.unsafeArchive("manifest dlc.bytes is outside the allowed range")
                }
                guard isSHA256Hex(entry.sha256) else {
                    throw GameImportError.badManifest("manifest dlc.sha256 must be 64 lower-case hex digits")
                }
                if let previous, previous >= entry.titleID {
                    throw GameImportError.badManifest("manifest dlc entries must be unique and sorted by titleID")
                }
                previous = entry.titleID
            }
        }
    }

    /// Every entry name the manifest says the archive must have. The archive's
    /// actual entry set must equal this set exactly.
    static func expectedEntryNames(for manifest: PortableBuildManifest) -> Set<String> {
        var names: Set<String> = [PortablePackageConstants.manifestEntry, PortablePackageConstants.gameInfoEntry, packFileName(titleID: manifest.titleID)]
        if manifest.coverSha256 != nil { names.insert(PortablePackageConstants.coverEntry) }
        if let rom = manifest.rom, rom.included, let file = rom.file { names.insert(file) }
        if manifest.update != nil { names.insert(PortablePackageConstants.updateEntry) }
        if let dlc = manifest.dlc {
            for entry in dlc { names.insert(dlcEntryName(titleID: entry.titleID)) }
        }
        return names
    }

    /// Maximum uncompressed size of one allowed archive entry (0 = not allowed).
    static func maximumBytes(forEntry name: String, manifest: PortableBuildManifest) -> UInt64 {
        if name == PortablePackageConstants.manifestEntry { return PortablePackageConstants.maxManifestBytes }
        if name == PortablePackageConstants.gameInfoEntry { return PortablePackageConstants.maxGameInfoBytes }
        if name == PortablePackageConstants.coverEntry { return PortablePackageConstants.maxCoverBytes }
        if name == packFileName(titleID: manifest.titleID) { return PortablePackageConstants.maxPackBytes }
        if let rom = manifest.rom, rom.included, rom.file == name { return PortablePackageConstants.maxROMBytes }
        if name == PortablePackageConstants.updateEntry { return PortablePackageConstants.maxUpdateBytes }
        if name.hasPrefix(PortablePackageConstants.dlcDirectory + "/") { return PortablePackageConstants.maxDLCBytes }
        return 0
    }

    /// Validates the builder GameInfo.json carried inside the .32a against the
    /// manifest (title, signed pack record, ROM/cover records).
    static func validatePackagedGameInfo(_ info: PackageGameInfo,
                                         manifest: PortableBuildManifest) throws {
        guard info.schemaVersion == 1 else {
            throw GameImportError.badManifest("packaged GameInfo.json schemaVersion must be 1")
        }
        guard info.titleID == manifest.titleID else {
            throw GameImportError.titleMismatch("packaged GameInfo.json titleID does not match manifest.titleID")
        }
        if let namespace = info.saveNamespace, !namespace.isEmpty, namespace != manifest.titleID {
            throw GameImportError.titleMismatch("packaged GameInfo.json saveNamespace must equal the title ID")
        }
        if let packFile = info.packFile, !packFile.isEmpty {
            let expected = PortablePackageConstants.packPrefix + manifest.titleID + PortablePackageConstants.packSuffix
            guard packFile == "GamePack.dylib" || packFile == expected else {
                throw GameImportError.titleMismatch("packaged GameInfo.json packFile is not the GamePack name")
            }
        }
        guard let pack = info.pack else {
            throw GameImportError.hashMismatch("packaged GameInfo.json has no pack record")
        }
        guard pack.sha256?.lowercased() == manifest.pack.sha256,
              pack.bytes == manifest.pack.bytes else {
            throw GameImportError.hashMismatch("packaged GameInfo.json pack record does not match the signed pack")
        }
        if let format = pack.format, format.lowercased() != "macho" {
            throw GameImportError.unsupportedBinary("packaged GameInfo.json pack format is not macho")
        }
        // ROM record: must agree with the manifest in both directions.
        if let rom = manifest.rom, rom.included {
            guard info.romFile == rom.file,
                  info.romBytes == rom.bytes,
                  info.romSha256?.lowercased() == rom.sha256 else {
                throw GameImportError.hashMismatch("packaged GameInfo.json ROM record does not match manifest.rom")
            }
        } else {
            if info.romFile != nil || info.romBytes != nil || info.romSha256 != nil {
                throw GameImportError.hashMismatch("packaged GameInfo.json records a ROM but manifest.rom.included is false")
            }
        }
        // Cover record: must agree with the manifest in both directions.
        if manifest.coverSha256 != nil {
            guard info.coverPath == PortablePackageConstants.coverEntry else {
                throw GameImportError.hashMismatch("packaged GameInfo.json does not record cover.png")
            }
        } else if let cover = info.coverPath, !cover.isEmpty {
            throw GameImportError.hashMismatch("packaged GameInfo.json records a cover but manifest has no coverSha256")
        }
    }
}

// MARK: - Documents/GamePacks scanning

/// One imported GamePack folder under Documents/GamePacks/<TID>/.
struct ImportedPackInfo: Hashable {
    /// 16 upper-case hex digits (the folder name).
    let titleID: String
    /// Documents/GamePacks/<TITLEID>/.
    let directoryURL: URL
    /// Documents/GamePacks/<TITLEID>/GamePack-<TITLEID>.dylib.
    let dylibURL: URL
    /// The decoded pack.json, nil when it could not be read.
    let metadata: InstalledPackMetadata?
    /// Cheap scan problem (bad/missing pack.json, dylib missing, title/size
    /// mismatch); nil when the folder is structurally valid.
    let problem: String?

    var isValid: Bool { metadata != nil && problem == nil }
    /// Relative label used in logs/diagnostics (never an absolute path).
    var relativeDisplayPath: String {
        "GamePacks/\(titleID)/\(metadata?.pack.file ?? PortablePackageRules.packFileName(titleID: titleID))"
    }
    var displayName: String? { metadata?.displayName }
    var packSHA256: String? { metadata?.pack.sha256 }
}

/// Scans Documents/GamePacks/<TITLEID>/. The only code that reads that folder
/// besides the importer.
enum DocumentsGamePacks {
    static let folderName = PortablePackageConstants.gamePacksDirectory

    static var rootURL: URL {
        StorageInspector.documentsURL.appendingPathComponent(folderName, isDirectory: true)
    }

    static func directoryURL(forTitleID titleID: String) -> URL {
        rootURL.appendingPathComponent(titleID.uppercased(), isDirectory: true)
    }

    static func metadataURL(forTitleID titleID: String) -> URL {
        directoryURL(forTitleID: titleID)
            .appendingPathComponent(PortablePackageConstants.packMetadataFileName, isDirectory: false)
    }

    static func dylibURL(forTitleID titleID: String) -> URL {
        directoryURL(forTitleID: titleID)
            .appendingPathComponent(PortablePackageRules.packFileName(titleID: titleID), isDirectory: false)
    }

    /// Scans every title folder. Never throws: an unreadable or inconsistent
    /// imported pack becomes an entry with problem set so the library can show
    /// the explicit error and offer to remove it (no silent fallback).
    static func scan() -> [ImportedPackInfo] {
        let fileManager = FileManager.default
        let root = rootURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return [] }
        guard let names = try? fileManager.contentsOfDirectory(atPath: root.path) else { return [] }
        var packs: [ImportedPackInfo] = []
        for name in names.sorted() {
            if name.hasPrefix(".") { continue }
            let directory = root.appendingPathComponent(name, isDirectory: true)
            var childIsDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: directory.path, isDirectory: &childIsDirectory),
                  childIsDirectory.boolValue else { continue }
            guard PortablePackageRules.isBaseTitleID(name) else {
                AppLog.log("[3ds2apple] pcfree: ignoring GamePacks/%@ (folder is not a title id)", name)
                continue
            }
            packs.append(inspect(directory: directory, titleID: name))
        }
        return packs
    }

    /// Cheap inspection of one imported pack folder (no hashing / no dlopen).
    static func inspect(directory: URL, titleID: String) -> ImportedPackInfo {
        let dylib = directory.appendingPathComponent(PortablePackageRules.packFileName(titleID: titleID), isDirectory: false)
        let metaURL = directory.appendingPathComponent(PortablePackageConstants.packMetadataFileName, isDirectory: false)
        let fileManager = FileManager.default
        var metadata: InstalledPackMetadata?
        var problem: String?
        do {
            let data = try Data(contentsOf: metaURL)
            let decoded = try JSONDecoder().decode(InstalledPackMetadata.self, from: data)
            guard decoded.schemaVersion == PortablePackageConstants.packMetadataSchemaVersion else {
                throw GameImportError.badManifest("pack.json schemaVersion is unsupported")
            }
            guard decoded.titleID == titleID else {
                throw GameImportError.titleMismatch("pack.json titleID does not match its folder")
            }
            guard decoded.pack.file == PortablePackageRules.packFileName(titleID: titleID) else {
                throw GameImportError.titleMismatch("pack.json pack.file is not the GamePack name")
            }
            guard decoded.pack.abiVersion == PortablePackageConstants.packABIVersion else {
                throw GameImportError.abiMismatch("pack.json pack.abiVersion is not supported")
            }
            guard decoded.signature.format == PortablePackageConstants.signatureFormat,
                  decoded.signature.kind == PortablePackageConstants.signatureKind else {
                throw GameImportError.untrustedSignature(.unsigned)
            }
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: dylib.path, isDirectory: &isDir), !isDir.boolValue else {
                throw GameImportError.missingEntry("the imported GamePack dylib is missing")
            }
            let values = try dylib.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw GameImportError.missingEntry("the imported GamePack is not a regular file")
            }
            guard UInt64(max(values.fileSize ?? 0, 0)) == decoded.pack.bytes else {
                throw GameImportError.hashMismatch("the imported GamePack size does not match pack.json")
            }
            metadata = decoded
        } catch let error as GameImportError {
            problem = error.logDetail
        } catch {
            problem = "pack.json is missing or unreadable"
        }
        return ImportedPackInfo(titleID: titleID, directoryURL: directory, dylibURL: dylib,
                                metadata: metadata, problem: problem)
    }

    /// Full pre-launch validation used by AOTPackageLoader.resolve(): re-reads
    /// pack.json, checks the app team, the dylib size and its SHA-256. Signature
    /// and Mach-O verification is done by GamePackVerifier before dlopen.
    static func verifyForLaunch(_ info: ImportedPackInfo,
                                appTeamID: String?) throws -> InstalledPackMetadata {
        let fresh = inspect(directory: info.directoryURL, titleID: info.titleID)
        guard let metadata = fresh.metadata, fresh.problem == nil else {
            throw GameImportError.badManifest(fresh.problem ?? "pack.json is unreadable")
        }
        guard let appTeamID, PortablePackageRules.isTeamID(appTeamID) else {
            throw GameImportError.untrustedSignature(.appTeamUnavailable)
        }
        guard metadata.signature.teamId == appTeamID else {
            throw GameImportError.untrustedSignature(.otherTeam)
        }
        let actual = try PortableHashing.sha256Hex(ofFileAt: info.dylibURL)
        guard actual == metadata.pack.sha256 else {
            throw GameImportError.hashMismatch("the imported GamePack no longer matches pack.json")
        }
        return metadata
    }
}
