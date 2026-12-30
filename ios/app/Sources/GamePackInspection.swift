//
//  GamePackInspection.swift
//  3ds2apple
//
//  0.7.0 PC-free trust checks for a signed GamePack dylib before dlopen():
//
//  1. App team: the app reads its own Apple Developer Team ID at run time from
//     the bundle's embedded.mobileprovision (TeamIdentifier[0]). The value is
//     never hardcoded. (The SecTask entitlement APIs are not exposed by the
//     iOS SDK, so the embedded profile is the runtime source; a build without
//     an embedded profile cannot determine its team and refuses every
//     package, fail-closed.)
//
//  2. Mach-O: thin 64-bit little-endian arm64 MH_DYLIB with LC_CODE_SIGNATURE.
//     Fat/universal binaries, MH_EXECUTE, other CPU types and non-system
//     LC_LOAD_DYLIB entries (only /usr/lib or /System/Library are allowed) are
//     refused.
//
//  3. Code signature: the LC_CODE_SIGNATURE SuperBlob must carry a CMS
//     signature (slot 0x10000) and a CodeDirectory (slot 0). A missing
//     LC_CODE_SIGNATURE is unsigned; a CodeDirectory without a CMS blob is
//     ad-hoc. The CMS SignedData certificates are parsed with a small DER
//     reader: one certificate's DER SHA-256 must equal the manifest's
//     certificateSha256, and (when the certificate carries organizational
//     units) one OU must equal the app team. The CodeDirectory team ID, when
//     present (version >= 0x20200), must equal the app team too.
//
//  This is the app-side Tier-1 check. The platform (amfid/dyld) still enforces
//  the Apple signature at dlopen time; the app never loads an unsigned or
//  other-team dylib. A parser failure is a rejection, never a silent pass.
//

import CryptoKit
import Foundation

// MARK: - App signing identity

/// Reads the app's own Apple Developer Team ID at run time (never hardcoded).
/// The iOS SDK does not expose the SecTask entitlement APIs, so the bundle's
/// embedded.mobileprovision is the runtime source; no profile/team means every
/// signed package is refused (fail-closed), never a hardcoded fallback.
enum AppSigningIdentity {
    static func currentTeamID(bundle: Bundle = .main) -> String? {
        if let team = teamIDFromProfile(bundle: bundle), PortablePackageRules.isTeamID(team) {
            return team
        }
        return nil
    }

    /// embedded.mobileprovision: a CMS blob embedding an XML plist whose
    /// TeamIdentifier array names the team(s).
    static func teamIDFromProfile(bundle: Bundle = .main) -> String? {
        let url = bundle.bundleURL.appendingPathComponent("embedded.mobileprovision", isDirectory: false)
        guard let data = try? Data(contentsOf: url), data.count <= 4 << 20 else { return nil }
        let xmlStart = Data("<?xml".utf8)
        let xmlEnd = Data("</plist>".utf8)
        if let start = data.range(of: xmlStart),
           let end = data.range(of: xmlEnd, options: [], in: start.lowerBound..<data.endIndex) {
            let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
            if let object = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
               let plist = object as? [String: Any],
               let teams = plist["TeamIdentifier"] as? [Any],
               let first = teams.first as? String,
               PortablePackageRules.isTeamID(first) {
                return first
            }
        }
        // Fallback: scan the ASCII text for TeamIdentifier followed by <string>TEAM</string>.
        guard let text = String(data: data, encoding: .isoLatin1),
              let keyRange = text.range(of: "TeamIdentifier") else { return nil }
        let tail = text[keyRange.upperBound...]
        guard let open = tail.range(of: "<string>"),
              let close = tail.range(of: "</string>", range: open.upperBound..<tail.endIndex) else {
            return nil
        }
        let team = String(tail[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return PortablePackageRules.isTeamID(team) ? team : nil
    }
}

// MARK: - Inspection results

struct InspectedCertificate: Hashable {
    /// Lower-case hex SHA-256 of the certificate's DER bytes.
    let derSHA256: String
    /// Organizational Unit (OID 2.5.4.11) values from the certificate subject.
    let organizationalUnits: [String]
}

struct MachOInspection: Hashable {
    let fileSize: UInt64
    let codeSignatureOffset: UInt64
    let codeSignatureSize: UInt64
    let loadDylibs: [String]
    let codeDirectoryTeamID: String?
    let codeDirectoryIdentifier: String?
    let certificates: [InspectedCertificate]
    let cmsPresent: Bool

    var certificateSHA256s: [String] { certificates.map(\.derSHA256) }
}

// MARK: - GamePack verifier

enum GamePackVerifier {
    private static let machMagic64: UInt32 = 0xFEED_FACF
    private static let cpuTypeARM64: UInt32 = 0x0100_000C
    private static let fileTypeDylib: UInt32 = 6
    private static let lcCodeSignature: UInt32 = 0x1D
    private static let lcLoadDylib: UInt32 = 0x0C
    private static let lcLoadWeakDylib: UInt32 = 0x8000_0018
    private static let lcReexportDylib: UInt32 = 0x8000_001F
    private static let lcLoadUpwardDylib: UInt32 = 0x8000_0023
    private static let lcLazyLoadDylib: UInt32 = 0x20
    private static let superBlobMagic: UInt32 = 0xFADE_0CC0
    private static let codeDirectoryMagic: UInt32 = 0xFADE_0C02
    private static let cmsWrapperMagic: UInt32 = 0xFADE_0B01
    private static let cmsSlotType: UInt32 = 0x0001_0000
    private static let maximumSignatureBytes: UInt64 = 32 * 1024 * 1024
    private static let maximumLoadCommandsBytes: UInt64 = 4 * 1024 * 1024

    /// Full trust check used by the importer and by AOTPackageLoader before
    /// dlopen(). Throws GameImportError on the first problem.
    @discardableResult
    static func verify(url: URL,
                       expectedSignedBytes: UInt64? = nil,
                       signature: PortableSignature,
                       appTeamID: String?,
                       expectedIdentifier: String? = nil) throws -> MachOInspection {
        guard signature.format == PortablePackageConstants.signatureFormat else {
            throw GameImportError.badManifest("signature.format is not apple-codesign-cms")
        }
        guard signature.kind == PortablePackageConstants.signatureKind else {
            throw GameImportError.untrustedSignature(.adHoc)
        }
        guard let appTeamID, PortablePackageRules.isTeamID(appTeamID) else {
            throw GameImportError.untrustedSignature(.appTeamUnavailable)
        }
        guard signature.teamId == appTeamID else {
            throw GameImportError.untrustedSignature(.otherTeam)
        }
        let inspection = try inspect(url: url)
        if let expectedIdentifier {
            guard let cdIdentifier = inspection.codeDirectoryIdentifier else {
                throw GameImportError.wrongApp("wrong-app-identifier")
            }
            guard cdIdentifier == expectedIdentifier else {
                throw GameImportError.wrongApp("wrong-app-identifier")
            }
        }
        if let expectedSignedBytes {
            guard inspection.fileSize == expectedSignedBytes else {
                throw GameImportError.hashMismatch("the signed GamePack size does not match the manifest")
            }
        }
        if let codeDirectoryTeam = inspection.codeDirectoryTeamID {
            guard codeDirectoryTeam == appTeamID, codeDirectoryTeam == signature.teamId else {
                throw GameImportError.untrustedSignature(.otherTeam)
            }
        }
        guard !inspection.certificates.isEmpty else {
            throw GameImportError.untrustedSignature(.unsigned)
        }
        let expectedCert = signature.certificateSha256.lowercased()
        guard let matched = inspection.certificates.first(where: { $0.derSHA256 == expectedCert }) else {
            throw GameImportError.untrustedSignature(.certificateMismatch)
        }
        // Certificates without an OU are tolerated (hash matched); a
        // certificate that names another team is rejected outright.
        if !matched.organizationalUnits.isEmpty {
            guard matched.organizationalUnits.contains(appTeamID),
                  matched.organizationalUnits.contains(signature.teamId) else {
                throw GameImportError.untrustedSignature(.otherTeam)
            }
        }
        AppLog.log(
            "[3ds2apple] pcfree: pack signature verified: team=%@ cert=%@ codeDirectoryTeam=%@ certs=%ld",
            appTeamID,
            String(expectedCert.prefix(12)),
            inspection.codeDirectoryTeamID ?? "-",
            inspection.certificates.count
        )
        return inspection
    }

    /// Parses the Mach-O header, load commands, CodeDirectory team and CMS
    /// certificates. Does not compare against a manifest.
    static func inspect(url: URL) throws -> MachOInspection {
        let fileManager = FileManager.default
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values?.isRegularFile == true, values?.isSymbolicLink != true else {
            throw GameImportError.missingEntry("the GamePack is not a regular file")
        }
        let fileSize = UInt64(max(values?.fileSize ?? 0, 0))
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw GameImportError.ioError("the GamePack could not be opened")
        }
        defer { try? handle.close() }
        guard fileSize >= 32 else {
            throw GameImportError.unsupportedBinary("the GamePack is too small to be a Mach-O dylib")
        }
        let header: Data
        do {
            header = try readExact(handle: handle, offset: 0, count: 32, fileSize: fileSize)
        } catch {
            throw GameImportError.unsupportedBinary("the GamePack header could not be read")
        }
        let magic = u32LE(header, 0)
        if magic == 0xCAFE_BABE || magic == 0xBEBA_FECA {
            throw GameImportError.unsupportedBinary("universal (fat) Mach-O binaries are not accepted")
        }
        if magic == 0xFEED_FACE || magic == 0xCEFA_EDFE {
            throw GameImportError.unsupportedBinary("32-bit Mach-O binaries are not accepted")
        }
        guard magic == machMagic64 else {
            throw GameImportError.unsupportedBinary("the GamePack is not a 64-bit Mach-O binary")
        }
        let cpuType = u32LE(header, 4)
        guard cpuType == cpuTypeARM64 else {
            throw GameImportError.unsupportedBinary("the GamePack is not an arm64 binary")
        }
        let fileType = u32LE(header, 12)
        guard fileType == fileTypeDylib else {
            throw GameImportError.unsupportedBinary("the GamePack is not a dynamic library (MH_DYLIB)")
        }
        let commandCount = Int(u32LE(header, 16))
        let commandBytes = UInt64(u32LE(header, 20))
        guard commandCount > 0, commandCount <= 4096 else {
            throw GameImportError.unsupportedBinary("the GamePack load command count is invalid")
        }
        guard commandBytes > 0, commandBytes <= maximumLoadCommandsBytes,
              commandBytes <= fileSize - 32 else {
            throw GameImportError.unsupportedBinary("the GamePack load commands are invalid")
        }
        let commands: Data
        do {
            commands = try readExact(handle: handle, offset: 32, count: Int(commandBytes), fileSize: fileSize)
        } catch {
            throw GameImportError.unsupportedBinary("the GamePack load commands could not be read")
        }
        var codeSignature: (offset: UInt64, size: UInt64)?
        var loadDylibs: [String] = []
        var position = 0
        for _ in 0..<commandCount {
            guard position + 8 <= commands.count else {
                throw GameImportError.unsupportedBinary("the GamePack load commands are truncated")
            }
            let cmd = u32LE(commands, position)
            let cmdSize = Int(u32LE(commands, position + 4))
            guard cmdSize >= 8, cmdSize % 4 == 0, position + cmdSize <= commands.count else {
                throw GameImportError.unsupportedBinary("the GamePack load command size is invalid")
            }
            if cmd == lcCodeSignature {
                guard cmdSize >= 16, codeSignature == nil else {
                    throw GameImportError.unsupportedBinary("the GamePack has an invalid code signature command")
                }
                let dataOffset = UInt64(u32LE(commands, position + 8))
                let dataSize = UInt64(u32LE(commands, position + 12))
                guard dataOffset >= 32, dataSize >= 16, dataSize <= maximumSignatureBytes,
                      dataOffset <= fileSize, dataSize <= fileSize - dataOffset else {
                    throw GameImportError.unsupportedBinary("the GamePack code signature range is invalid")
                }
                codeSignature = (dataOffset, dataSize)
            } else if cmd == lcLoadDylib || cmd == lcLoadWeakDylib || cmd == lcReexportDylib
                        || cmd == lcLoadUpwardDylib || cmd == lcLazyLoadDylib {
                let nameOffset = Int(u32LE(commands, position + 8))
                guard cmdSize >= 24, nameOffset >= 24, nameOffset < cmdSize else {
                    throw GameImportError.unsupportedBinary("the GamePack has an invalid LC_LOAD_DYLIB command")
                }
                let nameStart = commands.startIndex + position + nameOffset
                let nameEnd = commands.startIndex + position + cmdSize
                let slice = commands[nameStart..<nameEnd]
                let terminator = slice.firstIndex(of: 0) ?? slice.endIndex
                let nameData = commands[nameStart..<terminator]
                let name = String(data: nameData, encoding: .utf8) ?? ""
                guard !name.isEmpty else {
                    throw GameImportError.unsupportedBinary("the GamePack has an empty LC_LOAD_DYLIB name")
                }
                guard name.hasPrefix("/usr/lib/") || name.hasPrefix("/System/Library/") else {
                    throw GameImportError.unsupportedBinary("the GamePack links a non-system library")
                }
                loadDylibs.append(name)
            }
            position += cmdSize
        }
        guard let signatureRange = codeSignature else {
            throw GameImportError.untrustedSignature(.unsigned)
        }
        let blob: Data
        do {
            blob = try readExact(handle: handle,
                                 offset: signatureRange.offset,
                                 count: Int(signatureRange.size),
                                 fileSize: fileSize)
        } catch {
            throw GameImportError.invalidArchive("the GamePack code signature could not be read")
        }
        var codeDirectoryTeam: String?
        var codeDirectoryIdentifier: String?
        var cmsCertificates: [InspectedCertificate] = []
        var cmsPresent = false
        var hasCodeDirectory = false
        guard blob.count >= 12 else {
            throw GameImportError.untrustedSignature(.invalidCMS)
        }
        guard u32BE(blob, 0) == superBlobMagic else {
            throw GameImportError.untrustedSignature(.invalidCMS)
        }
        let superLength = Int(u32BE(blob, 4))
        let slotCount = Int(u32BE(blob, 8))
        guard superLength >= 12, superLength <= blob.count, slotCount >= 0, slotCount <= 64,
              12 + slotCount * 8 <= superLength else {
            throw GameImportError.untrustedSignature(.invalidCMS)
        }
        for index in 0..<slotCount {
            let slotType = u32BE(blob, 12 + index * 8)
            let slotOffset = Int(u32BE(blob, 16 + index * 8))
            guard slotOffset >= 12, slotOffset + 8 <= superLength else {
                throw GameImportError.untrustedSignature(.invalidCMS)
            }
            let blobMagic = u32BE(blob, slotOffset)
            let blobLength = Int(u32BE(blob, slotOffset + 4))
            guard blobLength >= 8, slotOffset + blobLength <= superLength else {
                throw GameImportError.untrustedSignature(.invalidCMS)
            }
            if slotType == 0 {
                guard blobMagic == codeDirectoryMagic, blobLength >= 44 else {
                    throw GameImportError.untrustedSignature(.invalidCMS)
                }
                hasCodeDirectory = true
                let version = u32BE(blob, slotOffset + 8)
                if blobLength >= 44 {
                    let headerSize = Int(u32BE(blob, slotOffset + 20))
                    let hashOffset = Int(u32BE(blob, slotOffset + 16))
                    if headerSize >= 44, hashOffset > headerSize, slotOffset + hashOffset <= superLength {
                        let start = blob.startIndex + slotOffset + headerSize
                        let end = blob.startIndex + slotOffset + hashOffset
                        let slice = blob[start..<end]
                        if let terminator = slice.firstIndex(of: 0) {
                            let identifier = String(data: blob[start..<terminator], encoding: .utf8) ?? ""
                            codeDirectoryIdentifier = identifier.isEmpty ? nil : identifier
                        }
                    }
                }
                if version >= 0x0002_0200, blobLength >= 52 {
                    let teamOffset = Int(u32BE(blob, slotOffset + 48))
                    if teamOffset > 0, teamOffset < blobLength {
                        let start = blob.startIndex + slotOffset + teamOffset
                        let end = blob.startIndex + slotOffset + blobLength
                        let slice = blob[start..<end]
                        let terminator = slice.firstIndex(of: 0) ?? slice.endIndex
                        let team = String(data: blob[start..<terminator], encoding: .utf8) ?? ""
                        codeDirectoryTeam = team.isEmpty ? nil : team
                    }
                }
            } else if slotType == cmsSlotType {
                guard blobMagic == cmsWrapperMagic else {
                    throw GameImportError.untrustedSignature(.invalidCMS)
                }
                cmsPresent = true
                let cmsStart = blob.startIndex + slotOffset + 8
                let cmsEnd = blob.startIndex + slotOffset + blobLength
                let cmsData = Data(blob[cmsStart..<cmsEnd])
                cmsCertificates = try parseCMSCertificates(cmsData)
            }
        }
        if !cmsPresent {
            throw GameImportError.untrustedSignature(hasCodeDirectory ? .adHoc : .unsigned)
        }
        return MachOInspection(
            fileSize: fileSize,
            codeSignatureOffset: signatureRange.offset,
            codeSignatureSize: signatureRange.size,
            loadDylibs: loadDylibs,
            codeDirectoryTeamID: codeDirectoryTeam,
            codeDirectoryIdentifier: codeDirectoryIdentifier,
            certificates: cmsCertificates,
            cmsPresent: cmsPresent
        )
    }

    // MARK: - Byte helpers

    private static func readExact(handle: FileHandle, offset: UInt64, count: Int, fileSize: UInt64) throws -> Data {
        guard count >= 0, offset <= fileSize, UInt64(count) <= fileSize - offset else {
            throw GameImportError.unsupportedBinary("read outside the GamePack")
        }
        try handle.seek(toOffset: offset)
        guard let data = try handle.read(upToCount: count), data.count == count else {
            throw GameImportError.unsupportedBinary("the GamePack is truncated")
        }
        return data
    }

    private static func u32LE(_ data: Data, _ offset: Int) -> UInt32 {
        let base = data.startIndex + offset
        return UInt32(data[base])
            | (UInt32(data[base + 1]) << 8)
            | (UInt32(data[base + 2]) << 16)
            | (UInt32(data[base + 3]) << 24)
    }

    private static func u32BE(_ data: Data, _ offset: Int) -> UInt32 {
        let base = data.startIndex + offset
        return (UInt32(data[base]) << 24)
            | (UInt32(data[base + 1]) << 16)
            | (UInt32(data[base + 2]) << 8)
            | UInt32(data[base + 3])
    }
}

// MARK: - CMS / DER parsing

/// Minimal DER reader for the CMS SignedData structure of an Apple code
/// signature. Definite lengths only; single-byte tags only (all tags in a CMS
/// SignedData / X.509 certificate path are single-byte).
private struct DERNode {
    let tag: UInt8
    let start: Int
    let contentStart: Int
    let contentEnd: Int
    let end: Int
}

private struct DERReader {
    let bytes: [UInt8]

    init(_ data: Data) {
        bytes = [UInt8](data)
    }

    func node(at offset: Int, limit: Int? = nil) throws -> DERNode {
        let bound = limit ?? bytes.count
        guard offset >= 0, offset + 2 <= bound else {
            throw DERError.malformed
        }
        let tag = bytes[offset]
        if tag & 0x1F == 0x1F {
            throw DERError.malformed
        }
        var position = offset + 1
        let first = Int(bytes[position])
        position += 1
        var length = 0
        if first & 0x80 == 0 {
            length = first
        } else {
            let count = first & 0x7F
            guard count >= 1, count <= 4, position + count <= bound else {
                throw DERError.malformed
            }
            for _ in 0..<count {
                length = (length << 8) | Int(bytes[position])
                position += 1
            }
        }
        guard length >= 0, position + length <= bound else {
            throw DERError.malformed
        }
        return DERNode(tag: tag, start: offset, contentStart: position,
                       contentEnd: position + length, end: position + length)
    }

    func children(of node: DERNode) throws -> [DERNode] {
        var result: [DERNode] = []
        var position = node.contentStart
        while position < node.contentEnd {
            let child = try self.node(at: position, limit: node.contentEnd)
            result.append(child)
            position = child.end
        }
        guard position == node.contentEnd else {
            throw DERError.malformed
        }
        return result
    }
}

private enum DERError: Error {
    case malformed
}

extension GamePackVerifier {
    /// Extracts the certificates of a CMS SignedData blob (the bytes inside the
    /// CS_BlobWrapper, slot 0x10000). Certificates whose subject cannot be
    /// parsed still count for their DER hash; their OU list stays empty.
    static func parseCMSCertificates(_ cmsData: Data) throws -> [InspectedCertificate] {
        let reader = DERReader(cmsData)
        do {
            // ContentInfo ::= SEQUENCE { contentType OID, [0] EXPLICIT content }
            let root = try reader.node(at: 0)
            guard root.tag == 0x30 else { throw DERError.malformed }
            let rootChildren = try reader.children(of: root)
            guard rootChildren.count >= 2, rootChildren[0].tag == 0x06 else { throw DERError.malformed }
            let contentType = Array(reader.bytes[rootChildren[0].contentStart..<rootChildren[0].contentEnd])
            // 1.2.840.113549.1.7.2 = id-signedData
            guard contentType == [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02] else {
                throw DERError.malformed
            }
            let wrapper = rootChildren[1]
            guard wrapper.tag == 0xA0 else { throw DERError.malformed }
            let wrapperChildren = try reader.children(of: wrapper)
            guard let signedData = wrapperChildren.first, signedData.tag == 0x30 else {
                throw DERError.malformed
            }
            // SignedData ::= SEQUENCE { version INTEGER, digestAlgorithms SET,
            //   encapContentInfo SEQUENCE, [0] IMPLICIT certificates OPTIONAL,
            //   [1] IMPLICIT crls OPTIONAL, signerInfos SET }
            let fields = try reader.children(of: signedData)
            guard fields.count >= 4 else { throw DERError.malformed }
            var certificates: [InspectedCertificate] = []
            var index = 3
            while index < fields.count {
                let field = fields[index]
                if field.tag == 0xA0 {
                    for cert in try reader.children(of: field) where cert.tag == 0x30 {
                        let der = Data(reader.bytes[cert.start..<cert.end])
                        let sha = PortableHashing.sha256Hex(der)
                        let ous = (try? certificateOrganizationalUnits(cert, reader: reader)) ?? []
                        certificates.append(InspectedCertificate(derSHA256: sha, organizationalUnits: ous))
                    }
                    index += 1
                } else if field.tag == 0xA1 {
                    index += 1
                } else {
                    break
                }
            }
            guard !certificates.isEmpty else { throw DERError.malformed }
            return certificates
        } catch {
            throw GameImportError.untrustedSignature(.invalidCMS)
        }
    }

    /// Reads the subject Name's Organizational Unit (2.5.4.11) values from an
    /// X.509 certificate (SEQUENCE { tbsCertificate, signatureAlgorithm, ... }).
    private static func certificateOrganizationalUnits(_ certificate: DERNode,
                                                       reader: DERReader) throws -> [String] {
        guard certificate.tag == 0x30 else { throw DERError.malformed }
        let certFields = try reader.children(of: certificate)
        guard let tbs = certFields.first, tbs.tag == 0x30 else { throw DERError.malformed }
        let tbsFields = try reader.children(of: tbs)
        var index = 0
        if let first = tbsFields.first, first.tag == 0xA0 {
            index = 1 // explicit version
        }
        // serialNumber, signature, issuer, validity, subject
        guard index + 5 <= tbsFields.count else { throw DERError.malformed }
        let subject = tbsFields[index + 4]
        guard subject.tag == 0x30 else { throw DERError.malformed }
        var organizationalUnits: [String] = []
        for rdn in try reader.children(of: subject) where rdn.tag == 0x31 {
            for attribute in try reader.children(of: rdn) where attribute.tag == 0x30 {
                let parts = try reader.children(of: attribute)
                guard parts.count >= 2, parts[0].tag == 0x06 else { continue }
                let oid = Array(reader.bytes[parts[0].contentStart..<parts[0].contentEnd])
                guard oid == [0x55, 0x04, 0x0B] else { continue } // 2.5.4.11 organizationalUnitName
                if let value = asn1String(parts[1], reader: reader) {
                    organizationalUnits.append(value)
                }
            }
        }
        return organizationalUnits
    }

    private static func asn1String(_ node: DERNode, reader: DERReader) -> String? {
        let data = Data(reader.bytes[node.contentStart..<node.contentEnd])
        switch node.tag {
        case 0x0C, 0x13, 0x16, 0x1A, 0x14:
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        case 0x1E: // BMPString (UTF-16BE)
            var units: [UInt16] = []
            var index = 0
            while index + 1 < data.count {
                let base = data.startIndex + index
                units.append((UInt16(data[base]) << 8) | UInt16(data[base + 1]))
                index += 2
            }
            return String(decoding: units, as: UTF16.self)
        default:
            return nil
        }
    }
}
