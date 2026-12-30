//
//  PortableProvenance.swift
//  3ds2apple 0.7.0 v2 - unified GamePack v4 provenance and four-state validation.
//
//  Contract v2.0 final section 4.1 + gpu unified design sections 2.2/2.4.
//  Pure Foundation model; no UIKit, no network, no secrets.
//
import Foundation

enum PortableV4Constants {
    static let format = "3ds2apple-build"
    static let schemaVersion = 4
    static let provenanceSchemaVersion = 1
    static let maxPackBytes: UInt64 = 600 * 1024 * 1024
    static let maxManifestBytes: UInt64 = 1 << 20
    static let maxGameInfoBytes: UInt64 = 1 << 20
    static let maxCoverBytes: UInt64 = 8 * 1024 * 1024
    static let maxROMBytes: UInt64 = 4 * 1024 * 1024 * 1024
    static let zip32Maximum: UInt64 = 0xFFFF_FFFF
}

enum PackV4State: String, Codable, Equatable {
    case signed
    case draft
}

enum ProvenanceOrigin: String, Codable, Equatable {
    case pc
    case device
}

enum ProvenanceSigner: String, Codable, Equatable {
    case pc
    case device
}

enum ProvenanceGameInfoSource: String, Codable, Equatable {
    case pc
    case deviceSMDH = "device-smdh"
    case deviceExisting = "device-existing"
    case deviceMinimal = "device-minimal"
    case fixture
}

enum ProvenanceOptLevel: String, Codable, Equatable {
    case O0, O1, O2, O3, Os
}

enum ProvenanceLinkMode: String, Codable, Equatable {
    case archive
    case directObjects = "direct-objects"
}

struct ProvenanceBuiltBy: Codable, Equatable {
    let name: String
    let version: String
    let revision: String?
}

struct ProvenanceToolchain: Codable, Equatable {
    let recomp3ds: String?
    let llvm: String?
    let linker: String?
    let wrapper: String?
    let abiVersion: Int?
}

struct ProvenanceBuild: Codable, Equatable {
    let optLevel: ProvenanceOptLevel
    let lto: Bool
    let fastMath: Bool
    let threads: Int
    let chunked: Bool
    let resumed: Bool
    let linkMode: ProvenanceLinkMode
    let workerStackMB: Int?
}

struct ProvenanceSourceRom: Codable, Equatable {
    let titleID: String
    let bytes: UInt64
    let sha256: String
}

struct PortableProvenance: Codable, Equatable {
    let schemaVersion: Int
    let origin: ProvenanceOrigin
    let jobId: String?
    let draftId: String?
    let builtBy: ProvenanceBuiltBy
    let toolchain: ProvenanceToolchain?
    let build: ProvenanceBuild
    let sourceRom: ProvenanceSourceRom?
    let deviceClass: String?
    let gameInfoSource: ProvenanceGameInfoSource?
    let durationMs: UInt64?
}

struct V4BuildOptionsView: Equatable {
    let optLevel: String
    let lto: Bool
    let fastMath: Bool
}

struct V4SignatureView: Equatable {
    let signer: String
    let signedAt: String
    let unsignedSHA256: String
}

/// Envelope values supplied by the v4 manifest reader (not stored in provenance).
struct V4ManifestEnvelope: Equatable {
    let state: PackV4State
    let platform: String
    let titleID: String
    let packSHA256: String
    let packFile: String
    let sourceLauncherPresent: Bool
    let topLevelToolchainLLVM: String?
    let topLevelBuildOptions: V4BuildOptionsView?
    let signature: V4SignatureView?
}

enum PortableProvenanceValidator {
    static let launcherBuiltByName = "3ds2apple-launcher"
    static let deviceBuiltByName = "s2a-device-engine"

    /// Full v4 consistency check. Throws canonical SigningError tokens
    /// (invalid-provenance / invalid-build-manifest / draft-invalid).
    static func validate(provenance: PortableProvenance, envelope: V4ManifestEnvelope) throws {
        // --- provenance shape ---
        guard provenance.schemaVersion == PortableV4Constants.provenanceSchemaVersion else {
            throw SigningError.invalidProvenance
        }
        guard isBoundedText(provenance.builtBy.name, 1, 64),
              isBoundedText(provenance.builtBy.version, 1, 64) else {
            throw SigningError.invalidProvenance
        }
        if let revision = provenance.builtBy.revision, !isBoundedText(revision, 1, 64) {
            throw SigningError.invalidProvenance
        }
        if let toolchain = provenance.toolchain {
            for value in [toolchain.recomp3ds, toolchain.llvm, toolchain.linker, toolchain.wrapper] {
                if let value, !isBoundedText(value, 1, 64) { throw SigningError.invalidProvenance }
            }
            if let abi = toolchain.abiVersion, abi < 0 { throw SigningError.invalidProvenance }
        }
        let build = provenance.build
        guard (1...64).contains(build.threads) else { throw SigningError.invalidProvenance }
        if let stack = build.workerStackMB, !(0...256).contains(stack) { throw SigningError.invalidProvenance }
        if let deviceClass = provenance.deviceClass, !isDeviceClass(deviceClass) { throw SigningError.invalidProvenance }
        if let rom = provenance.sourceRom {
            guard isUpperHex(rom.titleID, count: 16), rom.bytes > 0, isLowerHex(rom.sha256, count: 64) else {
                throw SigningError.invalidProvenance
            }
        }
        guard isUpperHex(envelope.titleID, count: 16) else { throw SigningError.invalidBuildManifest }

        // --- origin-specific rules ---
        switch provenance.origin {
        case .device:
            guard envelope.platform == "ios-device" else { throw SigningError.invalidProvenance }
            guard !envelope.sourceLauncherPresent else { throw SigningError.invalidProvenance }
            guard let jobId = provenance.jobId, isLowerHex(jobId, count: nil, range: 16...64) else { throw SigningError.invalidProvenance }
            guard let draftId = provenance.draftId, isLowerHex(draftId, count: 64) else { throw SigningError.invalidProvenance }
            guard let rom = provenance.sourceRom, rom.titleID == envelope.titleID else { throw SigningError.invalidProvenance }
            guard provenance.builtBy.name != launcherBuiltByName else { throw SigningError.invalidProvenance }
        case .pc:
            guard ["windows", "macos", "linux"].contains(envelope.platform) else { throw SigningError.invalidProvenance }
            guard provenance.jobId == nil, provenance.draftId == nil, provenance.sourceRom == nil, provenance.deviceClass == nil else {
                throw SigningError.invalidProvenance
            }
            if let source = provenance.gameInfoSource, source != .pc { throw SigningError.invalidProvenance }
            guard provenance.builtBy.name != deviceBuiltByName else { throw SigningError.invalidProvenance }
        }
        // gameInfoSource is an enum; the enum guarantees valid values.

        // --- cross checks against top-level fields ---
        if let topLLVM = envelope.topLevelToolchainLLVM, let provLLVM = provenance.toolchain?.llvm,
           !topLLVM.isEmpty, !provLLVM.isEmpty, topLLVM != provLLVM {
            throw SigningError.invalidProvenance
        }
        if let top = envelope.topLevelBuildOptions {
            guard top.optLevel == build.optLevel.rawValue, top.lto == build.lto, top.fastMath == build.fastMath else {
                throw SigningError.invalidProvenance
            }
        }

        // --- four-state matrix ---
        switch envelope.state {
        case .draft:
            guard provenance.origin == .device else { throw SigningError.invalidProvenance }
            guard envelope.signature == nil else { throw SigningError.invalidBuildManifest }
            guard let draftId = provenance.draftId, draftId == envelope.packSHA256.lowercased() else {
                throw SigningError.invalidProvenance
            }
        case .signed:
            guard let signature = envelope.signature else { throw SigningError.invalidBuildManifest }
            guard let signer = ProvenanceSigner(rawValue: signature.signer) else { throw SigningError.invalidBuildManifest }
            guard isISO8601UTC20(signature.signedAt) else { throw SigningError.invalidBuildManifest }
            guard isLowerHex(signature.unsignedSHA256, count: 64) else { throw SigningError.invalidBuildManifest }
            switch (provenance.origin, signer) {
            case (.pc, .pc):
                break
            case (.pc, .device):
                throw SigningError.invalidProvenance
            case (.device, .device), (.device, .pc):
                guard let draftId = provenance.draftId, draftId == signature.unsignedSHA256 else {
                    throw SigningError.invalidProvenance
                }
            }
        }
    }

    // MARK: - Primitive checks

    static func isBoundedText(_ value: String, _ minimum: Int, _ maximum: Int) -> Bool {
        let scalars = value.unicodeScalars
        guard scalars.count >= minimum, scalars.count <= maximum else { return false }
        for scalar in scalars {
            if scalar.value == 0 || scalar.value < 0x20 || scalar.value == 0x7F { return false }
            if scalar == "/" || scalar == "\\" { return false }
        }
        return true
    }

    /// deviceClass allows one slash (iPhone10,3/iOS16.7.16) but no backslash/control/UDID hints.
    static func isDeviceClass(_ value: String) -> Bool {
        let scalars = value.unicodeScalars
        guard !scalars.isEmpty, scalars.count <= 64 else { return false }
        var slashes = 0
        for scalar in scalars {
            if scalar.value == 0 || scalar.value < 0x20 || scalar.value == 0x7F || scalar == "\\" { return false }
            if scalar == "/" { slashes += 1; if slashes > 1 { return false } }
            if scalar.value > 0x7E { return false }
        }
        return true
    }

    static func isLowerHex(_ value: String, count: Int?, range: ClosedRange<Int>? = nil) -> Bool {
        let scalars = Array(value.unicodeScalars)
        if let count { if scalars.count != count { return false } }
        if let range { if !range.contains(scalars.count) { return false } }
        for scalar in scalars {
            let v = scalar.value
            let digit = (v >= 0x30 && v <= 0x39) || (v >= 0x61 && v <= 0x66)
            if !digit { return false }
        }
        return true
    }

    static func isUpperHex(_ value: String, count: Int) -> Bool {
        let scalars = Array(value.unicodeScalars)
        guard scalars.count == count else { return false }
        for scalar in scalars {
            let v = scalar.value
            let digit = (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x46)
            if !digit { return false }
        }
        return true
    }

    /// Exact 20-character UTC timestamp YYYY-MM-DDTHH:MM:SSZ.
    static func isISO8601UTC20(_ value: String) -> Bool {
        let scalars = Array(value.unicodeScalars)
        guard scalars.count == 20 else { return false }
        func digit(_ i: Int) -> Bool { scalars[i].value >= 0x30 && scalars[i].value <= 0x39 }
        for i in [0,1,2,3,5,6,8,9,11,12,14,15,17,18] where !digit(i) { return false }
        guard scalars[4] == "-", scalars[7] == "-", scalars[10] == "T", scalars[13] == ":", scalars[16] == ":", scalars[19] == "Z" else { return false }
        func pair(_ i: Int) -> Int { (Int(String(scalars[i])) ?? 0) * 10 + (Int(String(scalars[i + 1])) ?? 0) }
        let month = pair(5)
        let day = pair(8)
        let hour = pair(11)
        let minute = pair(14)
        let second = pair(17)
        return (1...12).contains(month) && (1...31).contains(day) && (0...23).contains(hour) && (0...59).contains(minute) && (0...59).contains(second)
    }
}
