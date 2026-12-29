//
//  PortablePackageTests.swift
//  0.7.0 PC-free host tests: manifest/GameInfo rules, the strict ZIP32 reader
//  (synthetic archives), and the Mach-O + CMS + certificate trust checks
//  (synthetic signed dylibs). Real signed samples are exercised only through
//  the optional PCFREE_SMOKE_* environment variables in run.sh; no binary
//  sample, ROM or key is stored in git.
//

import Foundation

private let testTeam = "Y9G6H5HXCS"
private let otherTeam = "AAAAAAAAAA"
private let testCertSHA = String(repeating: "a", count: 64)
private let testPackSHA = String(repeating: "b", count: 64)
private let testGameInfoSHA = String(repeating: "c", count: 64)
private let testRomSHA = String(repeating: "d", count: 64)
private let testUnsignedSHA = String(repeating: "e", count: 64)
private let testTitleID = "0004000000197100"

// MARK: - Fixtures

private func makeSignature(teamId: String = testTeam,
                           cert: String = testCertSHA,
                           kind: String = "apple-development",
                           format: String = "apple-codesign-cms",
                           unsignedBytes: UInt64 = 100,
                           unsignedSha: String = testUnsignedSHA) -> PortableSignature {
    PortableSignature(format: format, kind: kind, teamId: teamId,
                      certificateSha256: cert, certificateSerial: "0592F58D",
                      unsignedBytes: unsignedBytes, unsignedSha256: unsignedSha)
}

private func makePackRef(file: String = "GamePack-\(testTitleID).dylib",
                         bytes: UInt64 = 1000,
                         sha: String = testPackSHA,
                         format: String = "gamepack-macho",
                         abi: Int = 1) -> PortablePackRef {
    PortablePackRef(file: file, bytes: bytes, sha256: sha, format: format, abiVersion: abi)
}

private func makeManifest(schema: Int = 3,
                          format: String = "3ds2apple-build",
                          titleID: String = testTitleID,
                          displayName: String = "Example Game",
                          pack: PortablePackRef = makePackRef(),
                          signature: PortableSignature? = makeSignature(),
                          gameInfoSha: String = testGameInfoSHA,
                          coverSha: String? = nil,
                          rom: PortableRomRef = .absent,
                          update: PortableUpdateRef? = nil,
                          dlc: [PortableDLCRef]? = nil) -> PortableBuildManifest {
    PortableBuildManifest(format: format, schemaVersion: schema, titleID: titleID,
                          displayName: displayName, productCode: "CTR-P-TEST",
                          aotVersion: 1, appVersion: "0.7.0", builtAt: "2026-12-29T09:00:00Z",
                          platform: "linux", toolchain: PortableToolchain(clang: "", llvm: ""),
                          buildOptions: PortableBuildOptions(optLevel: "O2", lto: false, fastMath: false),
                          pack: pack, signature: signature, gameInfoSha256: gameInfoSha,
                          coverSha256: coverSha, rom: rom, update: update, dlc: dlc,
                          sourceLauncher: PortableSourceLauncher(os: "linux", version: "0.7.0"))
}

private func makeUpdate(titleID: String = "0004000E00197100",
                        aotPackSha: String = testPackSHA,
                        bytes: UInt64 = 500,
                        sha: String = String(repeating: "f", count: 64)) -> PortableUpdateRef {
    PortableUpdateRef(included: true, file: "update.cia", titleID: titleID, version: 4224,
                      contentCount: 1, contentZeroBytes: 100, bytes: bytes, sha256: sha,
                      aotPackSha256: aotPackSha)
}

private func makeDLC(titleID: String = "0004008C00197100",
                     bytes: UInt64 = 300,
                     sha: String = String(repeating: "1", count: 64)) -> PortableDLCRef {
    PortableDLCRef(file: "dlc/\(titleID).cia", titleID: titleID, version: 1056,
                   contentCount: 1, bytes: bytes, sha256: sha)
}

private func makePackagedGameInfo(titleID: String = testTitleID,
                                  packSHA: String = testPackSHA,
                                  packBytes: UInt64 = 1000,
                                  romFile: String? = nil,
                                  romBytes: UInt64? = nil,
                                  romSHA: String? = nil,
                                  coverPath: String? = nil) -> PackageGameInfo {
    PackageGameInfo(schemaVersion: 1, titleID: titleID, displayName: "Example Game",
                    productCode: "CTR-P-TEST",
                    displayNames: ["en": "Example Game", "zh-Hans": "示例游戏"],
                    publisher: "Example Publisher", region: "US", aotVersion: 1,
                    saveNamespace: titleID, packFile: "GamePack.dylib",
                    pack: PackageGameInfoPack(sha256: packSHA, bytes: packBytes, format: "macho"),
                    romFile: romFile, romSha256: romSHA, romBytes: romBytes,
                    rom: nil, coverPath: coverPath, coverSource: nil, notes: "")
}

private func expectImportError(_ expectedToken: String,
                               _ body: () throws -> Void) {
    do {
        try body()
        tests.fail("expected an import error (\(expectedToken)); nothing was thrown")
    } catch let error as GameImportError {
        tests.expectEqual(error.token, expectedToken, "error token")
    } catch {
        tests.fail("unexpected error type: \(error)")
    }
}

// MARK: - Manifest / GameInfo rules

func runPortablePackageRulesTests() {
    tests.test("manifest shape: valid v3 signed manifest passes with the app team") {
        let manifest = makeManifest()
        try PortablePackageRules.validateManifestShape(manifest, appTeamID: testTeam)
    }

    tests.test("manifest shape: missing signature is an unsigned package") {
        let manifest = makeManifest(signature: nil)
        expectImportError("untrusted-signature") {
            try PortablePackageRules.validateManifestShape(manifest, appTeamID: testTeam)
        }
    }

    tests.test("manifest shape: ad-hoc kind is rejected as adhoc") {
        let manifest = makeManifest(signature: makeSignature(kind: "ad-hoc"))
        expectImportError("adhoc") {
            try PortablePackageRules.validateManifestShape(manifest, appTeamID: testTeam)
        }
    }

    tests.test("manifest shape: other team and unavailable app team are rejected") {
        let other = makeManifest(signature: makeSignature(teamId: otherTeam))
        expectImportError("other-team") {
            try PortablePackageRules.validateManifestShape(other, appTeamID: testTeam)
        }
        let manifest = makeManifest()
        expectImportError("untrusted-signature") {
            try PortablePackageRules.validateManifestShape(manifest, appTeamID: nil)
        }
    }

    tests.test("manifest shape: legacy schema 2 is reported as unsupportedSchema(2)") {
        let manifest = makeManifest(schema: 2)
        do {
            try PortablePackageRules.validateManifestShape(manifest, appTeamID: testTeam)
            tests.fail("expected unsupportedSchema")
        } catch let error as GameImportError {
            tests.expectEqual(error.token, "unsupported-schema")
            if case .unsupportedSchema(let version) = error {
                tests.expectEqual(version, 2)
            } else {
                tests.fail("expected .unsupportedSchema, got \(error)")
            }
        } catch {
            tests.fail("unexpected error \(error)")
        }
    }

    tests.test("manifest shape: ABI mismatch, wrong pack name and oversized pack") {
        expectImportError("abi-mismatch") {
            try PortablePackageRules.validateManifestShape(makeManifest(pack: makePackRef(abi: 2)), appTeamID: testTeam)
        }
        expectImportError("title-mismatch") {
            try PortablePackageRules.validateManifestShape(makeManifest(pack: makePackRef(file: "GamePack-0004000000000000.dylib")), appTeamID: testTeam)
        }
        expectImportError("unsafe-archive") {
            try PortablePackageRules.validateManifestShape(makeManifest(pack: makePackRef(bytes: 601 * 1024 * 1024)), appTeamID: testTeam)
        }
    }

    tests.test("manifest shape: update must bind aotPackSha256 to pack.sha256") {
        let valid = makeManifest(update: makeUpdate())
        try PortablePackageRules.validateManifestShape(valid, appTeamID: testTeam)
        let bad = makeManifest(update: makeUpdate(aotPackSha: String(repeating: "9", count: 64)))
        expectImportError("hash-mismatch") {
            try PortablePackageRules.validateManifestShape(bad, appTeamID: testTeam)
        }
        let otherGame = makeManifest(update: makeUpdate(titleID: "0004000E00197200"))
        expectImportError("title-mismatch") {
            try PortablePackageRules.validateManifestShape(otherGame, appTeamID: testTeam)
        }
    }

    tests.test("manifest shape: DLC must belong to the base game, be sorted and consistent") {
        let valid = makeManifest(dlc: [makeDLC()])
        try PortablePackageRules.validateManifestShape(valid, appTeamID: testTeam)
        // An unsorted/duplicate DLC list: two entries with the same DLC title ID
        // (a different low 32 bits would already be rejected as another game).
        let unsorted = makeManifest(dlc: [makeDLC(), makeDLC()])
        expectImportError("bad-manifest") {
            try PortablePackageRules.validateManifestShape(unsorted, appTeamID: testTeam)
        }
        let otherGame = makeManifest(dlc: [makeDLC(titleID: "0004008C00197200")])
        expectImportError("title-mismatch") {
            try PortablePackageRules.validateManifestShape(otherGame, appTeamID: testTeam)
        }
    }

    tests.test("entry set and size limits follow the manifest") {
        let packOnly = makeManifest()
        tests.expectEqual(PortablePackageRules.expectedEntryNames(for: packOnly),
                          ["manifest.json", "GameInfo.json", "GamePack-\(testTitleID).dylib"])
        tests.expectEqual(PortablePackageRules.maximumBytes(forEntry: "GamePack-\(testTitleID).dylib", manifest: packOnly),
                          600 * 1024 * 1024)
        tests.expectEqual(PortablePackageRules.maximumBytes(forEntry: "cover.png", manifest: packOnly), 8 * 1024 * 1024)
        tests.expectEqual(PortablePackageRules.maximumBytes(forEntry: "unknown.bin", manifest: packOnly), 0)

        let rom = PortableRomRef(included: true, file: "GameRom.cci", bytes: 1234, sha256: testRomSHA)
        let full = makeManifest(coverSha: String(repeating: "2", count: 64),
                                rom: rom,
                                update: makeUpdate(),
                                dlc: [makeDLC()])
        let names = PortablePackageRules.expectedEntryNames(for: full)
        tests.expect(names.contains("cover.png"))
        tests.expect(names.contains("GameRom.cci"))
        tests.expect(names.contains("update.cia"))
        tests.expect(names.contains("dlc/0004008C00197100.cia"))
        tests.expectEqual(PortablePackageRules.maximumBytes(forEntry: "GameRom.cci", manifest: full),
                          4 * 1024 * 1024 * 1024)
    }

    tests.test("packaged builder GameInfo.json must agree with the manifest") {
        let manifest = makeManifest()
        try PortablePackageRules.validatePackagedGameInfo(makePackagedGameInfo(), manifest: manifest)

        expectImportError("hash-mismatch") {
            try PortablePackageRules.validatePackagedGameInfo(
                makePackagedGameInfo(packSHA: String(repeating: "9", count: 64)), manifest: manifest)
        }
        expectImportError("title-mismatch") {
            try PortablePackageRules.validatePackagedGameInfo(
                makePackagedGameInfo(titleID: "0004000000197200"), manifest: manifest)
        }
        expectImportError("hash-mismatch") {
            try PortablePackageRules.validatePackagedGameInfo(makePackagedGameInfo(romFile: "GameRom.cci"), manifest: manifest)
        }
        let rom = PortableRomRef(included: true, file: "GameRom.cci", bytes: 1234, sha256: testRomSHA)
        let full = makeManifest(rom: rom)
        try PortablePackageRules.validatePackagedGameInfo(
            makePackagedGameInfo(romFile: "GameRom.cci", romBytes: 1234, romSHA: testRomSHA), manifest: full)
        expectImportError("hash-mismatch") {
            try PortablePackageRules.validatePackagedGameInfo(
                makePackagedGameInfo(romFile: "GameRom.cci", romBytes: 999, romSHA: testRomSHA), manifest: full)
        }
        expectImportError("hash-mismatch") {
            try PortablePackageRules.validatePackagedGameInfo(makePackagedGameInfo(coverPath: "cover.png"), manifest: manifest)
        }
    }

    tests.test("locale display names and title-id helpers") {
        let info = makePackagedGameInfo()
        tests.expectEqual(info.preferredDisplayName(languageTag: "zh-Hans"), "示例游戏")
        tests.expectEqual(info.preferredDisplayName(languageTag: "en"), "Example Game")
        tests.expect(PortablePackageRules.isBaseTitleID(testTitleID))
        tests.expect(!PortablePackageRules.isBaseTitleID("0004000E00197100"))
        tests.expect(PortablePackageRules.isUpdateTitleID("0004000E00197100"))
        tests.expect(PortablePackageRules.isDLCTitleID("0004008C00197100"))
        tests.expect(PortablePackageRules.sharesBaseGame("0004000E00197100", baseTitleID: testTitleID))
        tests.expect(!PortablePackageRules.sharesBaseGame("0004000E00197200", baseTitleID: testTitleID))
        tests.expect(PortablePackageRules.isTeamID("Y9G6H5HXCS"))
        tests.expect(!PortablePackageRules.isTeamID("Y9G6H5HXC"))
        tests.expect(!PortablePackageRules.isTeamID("y9g6h5hxcs"))
        tests.expect(PortablePackageRules.isGameRomFileName("GameRom.cci"))
        tests.expect(!PortablePackageRules.isGameRomFileName("GameRom.exe"))
        tests.expect(PortablePackageRules.isSafeArchiveEntryName("dlc/0004008C00197100.cia"))
        tests.expect(!PortablePackageRules.isSafeArchiveEntryName("../evil"))
        tests.expect(!PortablePackageRules.isSafeArchiveEntryName("a\\b"))
        tests.expect(!PortablePackageRules.isSafeArchiveEntryName("/abs"))
        tests.expect(!PortablePackageRules.isSafeArchiveEntryName("a//b"))
    }
}

// MARK: - Synthetic ZIP32

private struct ZipTestEntry {
    let name: String
    let data: [UInt8]
    var externalAttributes: UInt32 = 0
    var flags: UInt16 = 0
    var method: UInt16 = 0
    var crcOverride: UInt32? = nil
    var sizeOverride: UInt32? = nil
}

private func le16(_ value: UInt16) -> [UInt8] {
    [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]
}

private func le32(_ value: UInt32) -> [UInt8] {
    [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)]
}

private func makeTestZip(_ entries: [ZipTestEntry]) -> Data {
    var out: [UInt8] = []
    var central: [UInt8] = []
    for entry in entries {
        let nameBytes = Array(entry.name.utf8)
        let offset = UInt32(out.count)
        var crc = PortableCRC32()
        crc.update(Data(entry.data))
        let checksum = entry.crcOverride ?? crc.finalize()
        let size = entry.sizeOverride ?? UInt32(entry.data.count)
        let local: [UInt8] = le32(0x0403_4B50) + le16(20) + le16(entry.flags) + le16(entry.method)
            + le16(0) + le16(0) + le32(checksum) + le32(size) + le32(size)
            + le16(UInt16(nameBytes.count)) + le16(0)
        out += local + nameBytes + entry.data
        let centralHeader: [UInt8] = le32(0x0201_4B50) + le16(20) + le16(20) + le16(entry.flags)
            + le16(entry.method) + le16(0) + le16(0) + le32(checksum) + le32(size) + le32(size)
            + le16(UInt16(nameBytes.count)) + le16(0) + le16(0) + le16(0) + le16(0)
            + le32(entry.externalAttributes) + le32(offset)
        central += centralHeader + nameBytes
    }
    let cdOffset = UInt32(out.count)
    out += central
    let eocd: [UInt8] = le32(0x0605_4B50) + le16(0) + le16(0) + le16(UInt16(entries.count))
        + le16(UInt16(entries.count)) + le32(UInt32(central.count)) + le32(cdOffset) + le16(0)
    out += eocd
    return Data(out)
}

private func tempFile(_ data: Data, name: String) -> URL {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        .appendingPathComponent("pcfree-unit-" + UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent(name)
    try! data.write(to: url)
    return url
}

func runPortablePackageArchiveTests() {
    tests.test("zip: safe stored entries read and extract with hashes") {
        let manifestData = Data("{\"format\":\"3ds2apple-build\"}".utf8)
        let payload = Data((0..<4096).map { UInt8($0 & 0xFF) })
        let zip = makeTestZip([
            ZipTestEntry(name: "manifest.json", data: Array(manifestData)),
            ZipTestEntry(name: "GamePack-0004000000197100.dylib", data: Array(payload), flags: 0x08)
        ])
        let url = tempFile(zip, name: "ok.32a")
        let reader = try PortableArchiveReader(url: url)
        tests.expectEqual(reader.entries.map { $0.name },
                          ["manifest.json", "GamePack-0004000000197100.dylib"])
        tests.expectEqual(try reader.readEntryData(reader.entries[0], maxBytes: 1 << 20), manifestData)
        let target = url.deletingLastPathComponent().appendingPathComponent("out/pack.dylib")
        let extracted = try reader.extractEntry(reader.entries[1], to: target, maxBytes: 1 << 20)
        tests.expectEqual(extracted.bytes, UInt64(payload.count))
        tests.expectEqual(extracted.sha256, PortableHashing.sha256Hex(payload))
        tests.expectEqual(try Data(contentsOf: target), payload)
    }

    tests.test("zip: traversal, absolute, backslash, duplicate, __MACOSX and symlink names are unsafe") {
        for name in ["../evil", "/abs", "a\\b", "a//b", "__MACOSX/manifest.json", "./a"] {
            let url = tempFile(makeTestZip([ZipTestEntry(name: name, data: [1])]), name: "bad.32a")
            expectImportError("unsafe-archive") {
                _ = try PortableArchiveReader(url: url)
            }
        }
        let duplicate = makeTestZip([
            ZipTestEntry(name: "manifest.json", data: [1]),
            ZipTestEntry(name: "manifest.json", data: [2])
        ])
        expectImportError("unsafe-archive") {
            _ = try PortableArchiveReader(url: tempFile(duplicate, name: "dup.32a"))
        }
        let symlink = makeTestZip([
            ZipTestEntry(name: "manifest.json", data: [1], externalAttributes: 0xA1FF_0000)
        ])
        expectImportError("unsafe-archive") {
            _ = try PortableArchiveReader(url: tempFile(symlink, name: "link.32a"))
        }
    }

    tests.test("zip: CRC mismatch, encryption, ZIP64 sentinels and non-ZIP files are invalid") {
        let badCRC = makeTestZip([ZipTestEntry(name: "manifest.json", data: [1, 2, 3], crcOverride: 0)])
        let crcURL = tempFile(badCRC, name: "crc.32a")
        let reader = try PortableArchiveReader(url: crcURL)
        expectImportError("invalid-archive") {
            _ = try reader.readEntryData(reader.entries[0], maxBytes: 100)
        }
        let encrypted = makeTestZip([ZipTestEntry(name: "manifest.json", data: [1], flags: 0x0001)])
        expectImportError("invalid-archive") {
            _ = try PortableArchiveReader(url: tempFile(encrypted, name: "enc.32a"))
        }
        let zip64 = makeTestZip([ZipTestEntry(name: "manifest.json", data: [1], sizeOverride: 0xFFFF_FFFF)])
        expectImportError("invalid-archive") {
            _ = try PortableArchiveReader(url: tempFile(zip64, name: "zip64.32a"))
        }
        expectImportError("invalid-archive") {
            _ = try PortableArchiveReader(url: tempFile(Data("not a zip".utf8), name: "plain.32a"))
        }
    }

    tests.test("zip: per-entry maxBytes limit is enforced") {
        let zip = makeTestZip([ZipTestEntry(name: "manifest.json", data: Array(repeating: 7, count: 100))])
        let url = tempFile(zip, name: "limit.32a")
        let reader = try PortableArchiveReader(url: url)
        expectImportError("unsafe-archive") {
            _ = try reader.readEntryData(reader.entries[0], maxBytes: 10)
        }
    }
}

// MARK: - Synthetic DER / CMS / Mach-O

private func be32(_ value: UInt32) -> [UInt8] {
    [UInt8((value >> 24) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
}

private func concatBytes(_ arrays: [[UInt8]]) -> [UInt8] {
    arrays.flatMap { $0 }
}

private func derLength(_ count: Int) -> [UInt8] {
    if count < 0x80 { return [UInt8(count)] }
    if count < 0x100 { return [0x81, UInt8(count)] }
    if count < 0x10000 { return [0x82, UInt8((count >> 8) & 0xFF), UInt8(count & 0xFF)] }
    return [0x83, UInt8((count >> 16) & 0xFF), UInt8((count >> 8) & 0xFF), UInt8(count & 0xFF)]
}

private func der(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
    [tag] + derLength(content.count) + content
}

private func derSeq(_ content: [UInt8]) -> [UInt8] { der(0x30, content) }
private func derSet(_ content: [UInt8]) -> [UInt8] { der(0x31, content) }
private func derInt(_ value: Int) -> [UInt8] { der(0x02, [UInt8(value & 0xFF)]) }
private func derUTF8(_ text: String) -> [UInt8] { der(0x0C, Array(text.utf8)) }
private func derOID(_ bytes: [UInt8]) -> [UInt8] { der(0x06, bytes) }

private func makeSyntheticCertificate(ou: String, serial: UInt8 = 1) -> [UInt8] {
    let ouOID: [UInt8] = [0x55, 0x04, 0x0B]
    let attribute = derSeq(derOID(ouOID) + derUTF8(ou))
    let subject = derSeq(derSet(attribute))
    let empty = derSeq([])
    let version = der(0xA0, derInt(2))
    let tbs = derSeq(concatBytes([version, derInt(Int(serial)), empty, empty, empty, subject]))
    return derSeq(concatBytes([tbs, empty]))
}

private func makeSyntheticCMS(certificates: [[UInt8]]) -> [UInt8] {
    let certs = der(0xA0, concatBytes(certificates))
    let signedData = derSeq(concatBytes([
        derInt(1), derSet([]), derSeq([]), certs, derSet([])
    ]))
    let signedDataOID: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02]
    return derSeq(concatBytes([derOID(signedDataOID), der(0xA0, signedData)]))
}

private func makeCodeDirectory(team: String) -> [UInt8] {
    let teamBytes = Array(team.utf8) + [0]
    let headerLength = 52
    let total = headerLength + teamBytes.count
    var bytes: [UInt8] = []
    bytes += be32(0xFADE_0C02)
    bytes += be32(UInt32(total))
    bytes += be32(0x0002_0400)
    bytes += be32(0)
    bytes += be32(0)
    bytes += be32(0)
    bytes += be32(0)
    bytes += be32(0)
    bytes += be32(0)
    bytes += [32, 2, 0, 12]
    bytes += be32(0)
    bytes += be32(0)
    bytes += be32(UInt32(headerLength))
    bytes += teamBytes
    return bytes
}

private func makeSuperBlob(codeDirectory: [UInt8], cms: [UInt8]?) -> [UInt8] {
    var blobs: [(UInt32, [UInt8])] = [(0, codeDirectory)]
    if let cms {
        let wrapper = concatBytes([be32(0xFADE_0B01), be32(UInt32(8 + cms.count)), cms])
        blobs.append((0x0001_0000, wrapper))
    }
    let headerLength = 12 + blobs.count * 8
    var body: [UInt8] = []
    var offsets: [UInt32] = []
    for (_, blob) in blobs {
        offsets.append(UInt32(headerLength + body.count))
        body += blob
    }
    var out: [UInt8] = []
    out += be32(0xFADE_0CC0)
    out += be32(UInt32(headerLength + body.count))
    out += be32(UInt32(blobs.count))
    for (index, item) in blobs.enumerated() {
        out += be32(item.0) + be32(offsets[index])
    }
    out += body
    return out
}

private func makeSyntheticDylib(superBlob: [UInt8]?,
                                loadDylibs: [String] = [],
                                magic: UInt32 = 0xFEED_FACF,
                                cpuType: UInt32 = 0x0100_000C,
                                fileType: UInt32 = 6) -> Data {
    var commands: [UInt8] = []
    var count: UInt32 = 0
    for name in loadDylibs {
        let nameBytes = Array(name.utf8) + [0]
        var size = 24 + nameBytes.count
        size = (size + 7) & ~7
        // dylib_command: cmd, cmdsize, name.offset, timestamp, current_version,
        // compatibility_version (24 bytes), then the NUL-terminated name.
        var command = le32(0x0C) + le32(UInt32(size)) + le32(24) + le32(0) + le32(0) + le32(0) + nameBytes
        while command.count < size { command.append(0) }
        commands += command
        count += 1
    }
    if superBlob == nil && loadDylibs.isEmpty {
        // An unsigned-but-valid dylib header still has a load command (LC_UUID);
        // without it the fixture would fail the ncmds > 0 check instead of the
        // missing-LC_CODE_SIGNATURE check under test.
        commands += le32(0x1B) + le32(24) + Array(repeating: 0, count: 16)
        count += 1
    }
    if let superBlob {
        let dataOffset = UInt32(32 + commands.count + 16)
        commands += le32(0x1D) + le32(16) + le32(dataOffset) + le32(UInt32(superBlob.count))
        count += 1
        var out: [UInt8] = []
        out += le32(magic) + le32(cpuType) + le32(0) + le32(fileType)
        out += le32(count) + le32(UInt32(commands.count)) + le32(0) + le32(0)
        out += commands
        out += superBlob
        return Data(out)
    }
    var out: [UInt8] = []
    out += le32(magic) + le32(cpuType) + le32(0) + le32(fileType)
    out += le32(count) + le32(UInt32(commands.count)) + le32(0) + le32(0)
    out += commands
    return Data(out)
}

private func writeDylib(_ data: Data, name: String = "pack.dylib") -> URL {
    tempFile(data, name: name)
}

func runGamePackInspectionTests() {
    let leafCert = makeSyntheticCertificate(ou: testTeam)
    let decoyCert = makeSyntheticCertificate(ou: "DECOYTEAM1", serial: 2)
    let cms = makeSyntheticCMS(certificates: [decoyCert, leafCert])
    let leafSHA = PortableHashing.sha256Hex(Data(leafCert))
    let signature = makeSignature(cert: leafSHA)

    tests.test("cms/der: certificates are extracted in order with DER hash and OU") {
        let certs = try GamePackVerifier.parseCMSCertificates(Data(cms))
        tests.expectEqual(certs.count, 2)
        tests.expectEqual(certs[0].derSHA256, PortableHashing.sha256Hex(Data(decoyCert)))
        tests.expectEqual(certs[0].organizationalUnits, ["DECOYTEAM1"])
        tests.expectEqual(certs[1].derSHA256, leafSHA)
        tests.expectEqual(certs[1].organizationalUnits, [testTeam])
    }

    tests.test("macho+cms: signed synthetic dylib verifies for the matching team and certificate") {
        let superBlob = makeSuperBlob(codeDirectory: makeCodeDirectory(team: testTeam), cms: cms)
        let url = writeDylib(makeSyntheticDylib(superBlob: superBlob))
        let inspection = try GamePackVerifier.verify(url: url, expectedSignedBytes: nil,
                                                     signature: signature, appTeamID: testTeam)
        tests.expectEqual(inspection.codeDirectoryTeamID, testTeam)
        tests.expectEqual(inspection.certificates.count, 2)
        tests.expect(inspection.certificateSHA256s.contains(leafSHA), "leaf certificate hash must be present")
        tests.expectEqual(inspection.loadDylibs, [])
    }

    tests.test("macho+cms: wrong team, wrong certificate and ad-hoc/unsigned are rejected") {
        let superBlob = makeSuperBlob(codeDirectory: makeCodeDirectory(team: testTeam), cms: cms)
        let url = writeDylib(makeSyntheticDylib(superBlob: superBlob))
        expectImportError("other-team") {
            try GamePackVerifier.verify(url: url, expectedSignedBytes: nil, signature: signature, appTeamID: otherTeam)
        }
        expectImportError("untrusted-signature") {
            try GamePackVerifier.verify(url: url, expectedSignedBytes: nil,
                                        signature: makeSignature(cert: String(repeating: "9", count: 64)),
                                        appTeamID: testTeam)
        }
        let otherCD = makeSuperBlob(codeDirectory: makeCodeDirectory(team: otherTeam), cms: cms)
        expectImportError("other-team") {
            try GamePackVerifier.verify(url: writeDylib(makeSyntheticDylib(superBlob: otherCD)),
                                        expectedSignedBytes: nil, signature: signature, appTeamID: testTeam)
        }
        expectImportError("untrusted-signature") {
            try GamePackVerifier.verify(url: writeDylib(makeSyntheticDylib(superBlob: nil)),
                                        expectedSignedBytes: nil, signature: signature, appTeamID: testTeam)
        }
        let adHoc = makeSuperBlob(codeDirectory: makeCodeDirectory(team: testTeam), cms: nil)
        expectImportError("adhoc") {
            try GamePackVerifier.verify(url: writeDylib(makeSyntheticDylib(superBlob: adHoc)),
                                        expectedSignedBytes: nil, signature: signature, appTeamID: testTeam)
        }
        expectImportError("adhoc") {
            try GamePackVerifier.verify(url: url, expectedSignedBytes: nil,
                                        signature: makeSignature(kind: "ad-hoc"), appTeamID: testTeam)
        }
    }

    tests.test("macho: fat, 32-bit, wrong CPU, non-dylib and non-system load dylibs are refused") {
        let superBlob = makeSuperBlob(codeDirectory: makeCodeDirectory(team: testTeam), cms: cms)
        expectImportError("unsupported-binary") {
            _ = try GamePackVerifier.inspect(url: writeDylib(makeSyntheticDylib(superBlob: nil, magic: 0xCAFE_BABE)))
        }
        expectImportError("unsupported-binary") {
            _ = try GamePackVerifier.inspect(url: writeDylib(makeSyntheticDylib(superBlob: nil, magic: 0xFEED_FACE)))
        }
        expectImportError("unsupported-binary") {
            _ = try GamePackVerifier.inspect(url: writeDylib(makeSyntheticDylib(superBlob: superBlob, fileType: 2)))
        }
        expectImportError("unsupported-binary") {
            _ = try GamePackVerifier.inspect(url: writeDylib(makeSyntheticDylib(superBlob: superBlob, cpuType: 0x0100_0007)))
        }
        expectImportError("unsupported-binary") {
            _ = try GamePackVerifier.inspect(url: writeDylib(makeSyntheticDylib(superBlob: superBlob,
                                                                                loadDylibs: ["@rpath/Evil.framework/Evil"])))
        }
        let system = writeDylib(makeSyntheticDylib(superBlob: superBlob,
                                                   loadDylibs: ["/usr/lib/libSystem.B.dylib"]))
        let inspection = try GamePackVerifier.inspect(url: system)
        tests.expectEqual(inspection.loadDylibs, ["/usr/lib/libSystem.B.dylib"])
    }
}

// MARK: - Real-sample smoke (environment only; samples never enter git)

func runPortablePackageSmokeTests() {
    let env = ProcessInfo.processInfo.environment
    guard let packagePath = env["PCFREE_SMOKE_PACKAGE"] else { return }
    let teamID = env["PCFREE_SMOKE_TEAM"] ?? testTeam
    var smokeManifest: PortableBuildManifest?

    tests.test("smoke: real .32a reader + schema v3 manifest + packaged GameInfo") {
        let reader = try PortableArchiveReader(url: URL(fileURLWithPath: packagePath))
        let names = reader.entryNames
        print("  entries: \(names)")
        guard let manifestEntry = reader.entries.first, manifestEntry.name == "manifest.json" else {
            tests.fail("manifest.json is not the first entry")
            return
        }
        let manifestData = try reader.readEntryData(manifestEntry, maxBytes: 1 << 20)
        let manifest = try JSONDecoder().decode(PortableBuildManifest.self, from: manifestData)
        try PortablePackageRules.validateManifestShape(manifest, appTeamID: teamID)
        tests.expectEqual(Set(names), PortablePackageRules.expectedEntryNames(for: manifest))
        tests.expectEqual(manifest.signature?.teamId, teamID)
        smokeManifest = manifest
        if let expectedCert = env["PCFREE_SMOKE_EXPECT_CERT"] {
            tests.expectEqual(manifest.signature?.certificateSha256, expectedCert)
        }
        guard let gameInfoEntry = reader.entry(named: "GameInfo.json") else {
            tests.fail("GameInfo.json is missing")
            return
        }
        let gameInfoData = try reader.readEntryData(gameInfoEntry, maxBytes: 1 << 20)
        tests.expectEqual(PortableHashing.sha256Hex(gameInfoData), manifest.gameInfoSha256)
        let packageInfo = try JSONDecoder().decode(PackageGameInfo.self, from: gameInfoData)
        try PortablePackageRules.validatePackagedGameInfo(packageInfo, manifest: manifest)
        print("  manifest: title=\(manifest.titleID) pack=\(manifest.pack.bytes) B sha=\(manifest.pack.sha256.prefix(16))... team=\(manifest.signature?.teamId ?? "-") rom=\(manifest.rom?.included ?? false)")
    }

    if let dylibPath = env["PCFREE_SMOKE_DYLIB"] {
        tests.test("smoke: real signed GamePack Mach-O + CMS certificate/OU") {
            let manifest = smokeManifest
            let signature = manifest?.signature ?? makeSignature()
            let expectedBytes: UInt64? = env["PCFREE_SMOKE_DYLIB_SIZE"].flatMap { UInt64($0) }
            let inspection = try GamePackVerifier.verify(url: URL(fileURLWithPath: dylibPath),
                                                         expectedSignedBytes: expectedBytes,
                                                         signature: signature,
                                                         appTeamID: teamID)
            print("  macho: size=\(inspection.fileSize) codeSignature=(\(inspection.codeSignatureOffset),\(inspection.codeSignatureSize)) cdTeam=\(inspection.codeDirectoryTeamID ?? "-") certs=\(inspection.certificateSHA256s)")
            tests.expectEqual(inspection.loadDylibs, [])
            tests.expectEqual(manifest?.pack.bytes ?? inspection.fileSize, inspection.fileSize)
            if let expectedCert = env["PCFREE_SMOKE_EXPECT_CERT"] {
                tests.expect(inspection.certificateSHA256s.contains(expectedCert), "leaf certificate must be present")
            }
        }
    }

    if let unsignedPath = env["PCFREE_SMOKE_UNSIGNED_DYLIB"] {
        tests.test("smoke: real unsigned GamePack is rejected") {
            let signature = smokeManifest?.signature ?? makeSignature()
            expectImportError("untrusted-signature") {
                _ = try GamePackVerifier.verify(url: URL(fileURLWithPath: unsignedPath),
                                                expectedSignedBytes: nil,
                                                signature: signature,
                                                appTeamID: teamID)
            }
        }
    }

    if let adHocPath = env["PCFREE_SMOKE_ADHOC_DYLIB"] {
        tests.test("smoke: real ad-hoc GamePack (CodeDirectory without CMS) is rejected as adhoc") {
            let signature = smokeManifest?.signature ?? makeSignature()
            expectImportError("adhoc") {
                _ = try GamePackVerifier.verify(url: URL(fileURLWithPath: adHocPath),
                                                expectedSignedBytes: nil,
                                                signature: signature,
                                                appTeamID: teamID)
            }
        }
    }
}

func runPortablePackageTests() {
    runPortablePackageRulesTests()
    runPortablePackageArchiveTests()
    runGamePackInspectionTests()
}
