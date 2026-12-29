// 0.7.0 PC-free reference skeleton: App team + Mach-O LC_CODE_SIGNATURE + CMS cert/OU checks.
//
// NOT compiled here; kept in sync with ios/app/Sources/GamePackInspection.swift (ios-ui owns
// the app implementation). Verified against the real 0592-signed MHXX GamePack on the host:
//   fileSize=527277040, LC_CODE_SIGNATURE=(523181040, 4096000), superblob 0xfade0cc0
//   (length 4092836, 4 slots), CMS 4759 bytes, certs [WWDR, Apple Root, leaf], leaf DER
//   sha256=90d9feb6... (OU=Y9G6H5HXCS), CodeDirectory version 0x20400 team=Y9G6H5HXCS.
//
// Never log certificate subjects (they contain personal email/UID/name); log only DER hash,
// serial, OU/team. Never hardcode the team ID in product code.

import Foundation
#if canImport(Security)
import Security
#endif
import CryptoKit

// MARK: - 1. App team (no hardcoding)

enum AppTeamIdentity {
    static func current(bundle: Bundle = .main) -> String? {
        if let appID = entitlementApplicationIdentifier(),
           let team = teamPrefix(appID), isTeamID(team) { return team }
        if let team = profileTeam(bundle: bundle), isTeamID(team) { return team }
        return nil
    }

    static func teamPrefix(_ appID: String) -> String? {
        guard let dot = appID.firstIndex(of: ".") else { return nil }
        return String(appID[..<dot])
    }

    static func isTeamID(_ value: String) -> Bool {
        value.count == 10 && value.allSatisfy { character in
            (character.isASCII && character.isUppercase) || (character.isASCII && character.isNumber)
        }
    }

    /// application-identifier entitlement: "<TEAM>.<bundle id>".
    /// Compile-verify on the target SDK. If SecTaskCreateFromSelf is not available
    /// in the iOS SDK, delete this path and rely on embedded.mobileprovision only.
    static func entitlementApplicationIdentifier() -> String? {
        #if canImport(Security)
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        return SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil) as? String
        #else
        return nil
        #endif
    }

    /// embedded.mobileprovision is a CMS-wrapped XML plist with TeamIdentifier[0].
    static func profileTeam(bundle: Bundle = .main) -> String? {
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
               isTeamID(first) {
                return first
            }
        }
        guard let text = String(data: data, encoding: .isoLatin1),
              let keyRange = text.range(of: "TeamIdentifier") else { return nil }
        let tail = text[keyRange.upperBound...]
        guard let open = tail.range(of: "<string>"),
              let close = tail.range(of: "</string>", range: open.upperBound..<tail.endIndex) else { return nil }
        let team = String(tail[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return isTeamID(team) ? team : nil
    }
}

// MARK: - 2. Mach-O + CS_SuperBlob

enum PackVerifyError: Error {
    case badMachO(String)
    case unsigned
    case adHoc
    case invalidCMS
    case certificateMismatch
    case otherTeam
    case appTeamUnavailable
}

struct CodeSignatureInfo {
    let fileSize: UInt64
    let codeSignatureOffset: UInt64
    let codeSignatureSize: UInt64
    let loadDylibs: [String]
    let codeDirectoryTeamID: String?
    let cmsPresent: Bool
    let certificates: [(derSHA256: String, organizationalUnits: [String])]
}

func u32LE(_ data: Data, _ offset: Int) -> UInt32 {
    let base = data.startIndex + offset
    return UInt32(data[base])
        | (UInt32(data[base + 1]) << 8)
        | (UInt32(data[base + 2]) << 16)
        | (UInt32(data[base + 3]) << 24)
}

func u32BE(_ data: Data, _ offset: Int) -> UInt32 {
    let base = data.startIndex + offset
    return (UInt32(data[base]) << 24)
        | (UInt32(data[base + 1]) << 16)
        | (UInt32(data[base + 2]) << 8)
        | UInt32(data[base + 3])
}

func readExact(_ handle: FileHandle, offset: UInt64, count: Int, fileSize: UInt64) throws -> Data {
    guard count >= 0, offset <= fileSize, UInt64(count) <= fileSize - offset else {
        throw PackVerifyError.badMachO("read outside the file")
    }
    try handle.seek(toOffset: offset)
    guard let data = try handle.read(upToCount: count), data.count == count else {
        throw PackVerifyError.badMachO("truncated file")
    }
    return data
}

func inspectCodeSignature(url: URL) throws -> CodeSignatureInfo {
    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
    guard values?.isRegularFile == true, values?.isSymbolicLink != true else {
        throw PackVerifyError.badMachO("not a regular file")
    }
    let fileSize = UInt64(max(values?.fileSize ?? 0, 0))
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard fileSize >= 32 else { throw PackVerifyError.badMachO("too small") }
    let header = try readExact(handle, offset: 0, count: 32, fileSize: fileSize)
    let magic = u32LE(header, 0)
    if magic == 0xCAFE_BABE || magic == 0xBEBA_FECA { throw PackVerifyError.badMachO("fat Mach-O") }
    if magic == 0xFEED_FACE || magic == 0xCEFA_EDFE { throw PackVerifyError.badMachO("32-bit Mach-O") }
    guard magic == 0xFEED_FACF else { throw PackVerifyError.badMachO("not a 64-bit Mach-O") }
    guard u32LE(header, 4) == 0x0100_000C else { throw PackVerifyError.badMachO("not arm64") }
    guard u32LE(header, 12) == 6 else { throw PackVerifyError.badMachO("not MH_DYLIB") }
    let commandCount = Int(u32LE(header, 16)), commandBytes = UInt64(u32LE(header, 20))
    guard commandCount > 0, commandCount <= 4096, commandBytes > 0, commandBytes <= 4 << 20,
          commandBytes <= fileSize - 32 else { throw PackVerifyError.badMachO("bad load commands") }
    let commands = try readExact(handle, offset: 32, count: Int(commandBytes), fileSize: fileSize)
    var position = 0
    var signatureRange: (offset: UInt64, size: UInt64)?
    var loadDylibs: [String] = []
    for _ in 0..<commandCount {
        guard position + 8 <= commands.count else { throw PackVerifyError.badMachO("truncated load command") }
        let cmd = u32LE(commands, position)
        let cmdSize = Int(u32LE(commands, position + 4))
        guard cmdSize >= 8, cmdSize % 4 == 0, position + cmdSize <= commands.count else {
            throw PackVerifyError.badMachO("bad load command size")
        }
        if cmd == 0x1D {
            guard cmdSize >= 16, signatureRange == nil else {
                throw PackVerifyError.badMachO("invalid LC_CODE_SIGNATURE")
            }
            let dataOffset = UInt64(u32LE(commands, position + 8))
            let dataSize = UInt64(u32LE(commands, position + 12))
            guard dataOffset >= 32, dataSize >= 16, dataSize <= 32 << 20,
                  dataOffset <= fileSize, dataSize <= fileSize - dataOffset else {
                throw PackVerifyError.badMachO("code signature range invalid")
            }
            signatureRange = (dataOffset, dataSize)
        } else if [0x0C, 0x8000_0018, 0x8000_001F, 0x8000_0023, 0x20].contains(cmd) {
            let nameOffset = Int(u32LE(commands, position + 8))
            guard cmdSize >= 24, nameOffset >= 24, nameOffset < cmdSize else {
                throw PackVerifyError.badMachO("bad LC_LOAD_DYLIB")
            }
            let sliceStart = commands.startIndex + position + nameOffset
            let sliceEnd = commands.startIndex + position + cmdSize
            let slice = commands[sliceStart..<sliceEnd]
            let terminator = slice.firstIndex(of: 0) ?? slice.endIndex
            let name = String(data: commands[sliceStart..<terminator], encoding: .utf8) ?? ""
            guard !name.isEmpty, name.hasPrefix("/usr/lib/") || name.hasPrefix("/System/Library/") else {
                throw PackVerifyError.badMachO("non-system LC_LOAD_DYLIB")
            }
            loadDylibs.append(name)
        }
        position += cmdSize
    }
    guard let range = signatureRange else { throw PackVerifyError.unsigned }
    let blob = try readExact(handle, offset: range.offset, count: Int(range.size), fileSize: fileSize)
    let cmsResult = try extractCMS(blob: blob)
    let certs = try cmsResult.cms.map { try cmsCertificates($0) } ?? []
    return CodeSignatureInfo(fileSize: fileSize, codeSignatureOffset: range.offset,
                             codeSignatureSize: range.size, loadDylibs: loadDylibs,
                             codeDirectoryTeamID: cmsResult.codeDirectoryTeam,
                             cmsPresent: cmsResult.cms != nil, certificates: certs)
}

// CS_SuperBlob (big-endian) at LC_CODE_SIGNATURE.dataoff.
func extractCMS(blob: Data) throws -> (cms: Data?, codeDirectoryTeam: String?) {
    guard blob.count >= 12, u32BE(blob, 0) == 0xFADE_0CC0 else { throw PackVerifyError.invalidCMS }
    let superLength = Int(u32BE(blob, 4)), count = Int(u32BE(blob, 8))
    guard superLength >= 12, superLength <= blob.count, count <= 64, 12 + count * 8 <= superLength else {
        throw PackVerifyError.invalidCMS
    }
    var cms: Data?
    var hasCodeDirectory = false
    var team: String?
    for index in 0..<count {
        let type = u32BE(blob, 12 + index * 8)
        let offset = Int(u32BE(blob, 16 + index * 8))
        guard offset >= 12, offset + 8 <= superLength else { throw PackVerifyError.invalidCMS }
        let blobMagic = u32BE(blob, offset), blobLength = Int(u32BE(blob, offset + 4))
        guard blobLength >= 8, offset + blobLength <= superLength else { throw PackVerifyError.invalidCMS }
        if type == 0 {
            guard blobMagic == 0xFADE_0C02, blobLength >= 44 else { throw PackVerifyError.invalidCMS }
            hasCodeDirectory = true
            let version = u32BE(blob, offset + 8)
            if version >= 0x0002_0200, blobLength >= 52 {
                let teamOffset = Int(u32BE(blob, offset + 48))
                if teamOffset > 0, teamOffset < blobLength {
                    let start = blob.startIndex + offset + teamOffset
                    let end = blob.startIndex + offset + blobLength
                    let slice = blob[start..<end]
                    let terminator = slice.firstIndex(of: 0) ?? slice.endIndex
                    team = String(data: blob[start..<terminator], encoding: .utf8)
                }
            }
        } else if type == 0x0001_0000 {
            guard blobMagic == 0xFADE_0B01 else { throw PackVerifyError.invalidCMS }
            let start = blob.startIndex + offset + 8
            let end = blob.startIndex + offset + blobLength
            cms = Data(blob[start..<end])
        }
    }
    if cms == nil { throw hasCodeDirectory ? PackVerifyError.adHoc : PackVerifyError.unsigned }
    return (cms, team)
}

// MARK: - 3. DER: CMS SignedData certificates [0] + subject OU

private struct DERNode {
    let tag: UInt8
    let start: Int
    let contentStart: Int
    let contentEnd: Int
    var end: Int { contentEnd }
}

private func derNode(_ bytes: [UInt8], at offset: Int, limit: Int) throws -> DERNode {
    guard offset + 2 <= limit else { throw PackVerifyError.invalidCMS }
    let tag = bytes[offset]
    guard tag & 0x1F != 0x1F else { throw PackVerifyError.invalidCMS }
    var position = offset + 1
    let first = Int(bytes[position]); position += 1
    var length = 0
    if first & 0x80 == 0 {
        length = first
    } else {
        let count = first & 0x7F
        guard count >= 1, count <= 4, position + count <= limit else { throw PackVerifyError.invalidCMS }
        for _ in 0..<count { length = (length << 8) | Int(bytes[position]); position += 1 }
    }
    guard position + length <= limit else { throw PackVerifyError.invalidCMS }
    return DERNode(tag: tag, start: offset, contentStart: position, contentEnd: position + length)
}

private func derChildren(_ bytes: [UInt8], _ node: DERNode) throws -> [DERNode] {
    var result: [DERNode] = []
    var position = node.contentStart
    while position < node.contentEnd {
        let child = try derNode(bytes, at: position, limit: node.contentEnd)
        result.append(child)
        position = child.end
    }
    guard position == node.contentEnd else { throw PackVerifyError.invalidCMS }
    return result
}

func cmsCertificates(_ cms: Data) throws -> [(derSHA256: String, organizationalUnits: [String])] {
    let bytes = [UInt8](cms)
    let root = try derNode(bytes, at: 0, limit: bytes.count)
    guard root.tag == 0x30 else { throw PackVerifyError.invalidCMS }
    let contentInfo = try derChildren(bytes, root)
    guard contentInfo.count >= 2, contentInfo[0].tag == 0x06,
          Array(bytes[contentInfo[0].contentStart..<contentInfo[0].contentEnd])
            == [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02],
          contentInfo[1].tag == 0xA0 else { throw PackVerifyError.invalidCMS }
    let wrapped = try derChildren(bytes, contentInfo[1])
    guard let signedData = wrapped.first, signedData.tag == 0x30 else { throw PackVerifyError.invalidCMS }
    let fields = try derChildren(bytes, signedData)
    guard fields.count >= 4 else { throw PackVerifyError.invalidCMS }
    var certificates: [(derSHA256: String, organizationalUnits: [String])] = []
    for field in fields.dropFirst(3) {
        if field.tag == 0xA0 {
            for certificate in try derChildren(bytes, field) where certificate.tag == 0x30 {
                let der = Data(bytes[certificate.start..<certificate.end]) // full DER TLV
                let digest = SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
                let ous = (try? subjectOrganizationalUnits(certificate, bytes)) ?? []
                certificates.append((digest, ous))
            }
        } else if field.tag == 0xA1 {
            continue
        } else {
            break
        }
    }
    guard !certificates.isEmpty else { throw PackVerifyError.invalidCMS }
    return certificates
}

private func subjectOrganizationalUnits(_ certificate: DERNode, _ bytes: [UInt8]) throws -> [String] {
    let certFields = try derChildren(bytes, certificate)
    guard let tbs = certFields.first, tbs.tag == 0x30 else { throw PackVerifyError.invalidCMS }
    let tbsFields = try derChildren(bytes, tbs)
    var index = 0
    if tbsFields.first?.tag == 0xA0 { index = 1 }
    guard index + 5 <= tbsFields.count else { throw PackVerifyError.invalidCMS }
    let subject = tbsFields[index + 4] // serial, signature, issuer, validity, subject
    guard subject.tag == 0x30 else { throw PackVerifyError.invalidCMS }
    var units: [String] = []
    for rdn in try derChildren(bytes, subject) where rdn.tag == 0x31 {
        for attribute in try derChildren(bytes, rdn) where attribute.tag == 0x30 {
            let parts = try derChildren(bytes, attribute)
            guard parts.count >= 2, parts[0].tag == 0x06 else { continue }
            guard Array(bytes[parts[0].contentStart..<parts[0].contentEnd]) == [0x55, 0x04, 0x0B] else { continue }
            let value = parts[1]
            if [0x0C, 0x13, 0x16, 0x14].contains(value.tag),
               let string = String(data: Data(bytes[value.contentStart..<value.contentEnd]), encoding: .utf8) {
                units.append(string)
            }
        }
    }
    return units
}

// MARK: - 4. Full check before install / dlopen

func verifySignedPack(url: URL, expectedBytes: UInt64, expectedSHA256: String,
                      signatureTeamID: String, certificateSHA256: String,
                      appTeamID: String?) throws -> CodeSignatureInfo {
    guard let appTeamID, AppTeamIdentity.isTeamID(appTeamID) else {
        throw PackVerifyError.appTeamUnavailable
    }
    guard AppTeamIdentity.isTeamID(signatureTeamID), signatureTeamID == appTeamID else {
        throw PackVerifyError.otherTeam
    }
    let inspection = try inspectCodeSignature(url: url)
    guard inspection.fileSize == expectedBytes else { throw PackVerifyError.badMachO("size mismatch") }
    guard inspection.cmsPresent else { throw PackVerifyError.unsigned }
    if let codeDirectoryTeam = inspection.codeDirectoryTeamID {
        guard codeDirectoryTeam == appTeamID, codeDirectoryTeam == signatureTeamID else {
            throw PackVerifyError.otherTeam
        }
    }
    let wanted = certificateSHA256.lowercased()
    guard let matched = inspection.certificates.first(where: { $0.derSHA256 == wanted }) else {
        throw PackVerifyError.certificateMismatch
    }
    if !matched.organizationalUnits.isEmpty, !matched.organizationalUnits.contains(appTeamID) {
        throw PackVerifyError.otherTeam
    }
    // The caller has already checked the pack SHA-256 (streaming) before this function.
    // The system (amfid/dyld) still enforces the Apple signature at dlopen time.
    return inspection
}
