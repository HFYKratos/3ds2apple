//
//  DraftSealer.swift - F4a: seal a signed v4 .32a from a draft .32a + signed dylib.
//
//  Store-only ZIP32 writer (no compression) so the signed package keeps the
//  exact entry set/order of the draft: manifest.json first, then GamePack dylib,
//  GameInfo.json, cover/ROM/update/DLC. Manifest gets state=signed, signature
//  (v3 fields + signer/signedAt), pack normalized to the signed dylib;
//  provenance (origin=device, jobId, draftId, sourceRom...) is preserved.
//
import Foundation
import CryptoKit

struct StoreOnlyZipWriter {
    struct Entry { let name: String; let source: Data }
    static let maxEntries = 128
    static let maxTotal: UInt64 = 0xFFFF_FFFF

    static func write(entries: [Entry], to url: URL) throws {
        guard entries.count <= maxEntries, let first = entries.first, first.name == "manifest.json" else { throw SigningError.signFailed }
        var total: UInt64 = 0
        for e in entries { total += UInt64(e.source.count); if total > maxTotal { throw SigningError.signFailed } }
        let fm = FileManager.default
        let staging = url.deletingLastPathComponent().appendingPathComponent(".staging-seal-\(UUID().uuidString).32a")
        try? fm.removeItem(at: staging)
        guard fm.createFile(atPath: staging.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw SigningError.signingIOError }
        let handle: FileHandle
        do { handle = try FileHandle(forWritingTo: staging) } catch { try? fm.removeItem(at: staging); throw SigningError.signingIOError }
        var central: [UInt8] = []
        var offset: UInt64 = 0
        func le16(_ v: UInt16) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
        func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)] }
        func crc32(_ data: Data) -> UInt32 {
            var c = PortableCRC32(); c.update(data); return c.finalize()
        }
        do {
            for e in entries {
                let name = Array(e.name.utf8)
                let data = e.source
                let crc = crc32(data)
                let size = UInt32(data.count)
                let localOffset = UInt32(offset)
                var header: [UInt8] = []
                header.append(contentsOf: le32(0x0403_4B50))
                header.append(contentsOf: le16(20)); header.append(contentsOf: le16(0x0800))
                header.append(contentsOf: le16(0)); header.append(contentsOf: le16(0)); header.append(contentsOf: le16(0))
                header.append(contentsOf: le32(crc)); header.append(contentsOf: le32(size)); header.append(contentsOf: le32(size))
                header.append(contentsOf: le16(UInt16(name.count))); header.append(contentsOf: le16(0))
                header.append(contentsOf: name)
                try handle.write(contentsOf: Data(header))
                try handle.write(contentsOf: data)
                central.append(contentsOf: le32(0x0201_4B50))
                central.append(contentsOf: le16(20)); central.append(contentsOf: le16(20))
                central.append(contentsOf: le16(0x0800)); central.append(contentsOf: le16(0)); central.append(contentsOf: le16(0)); central.append(contentsOf: le16(0))
                central.append(contentsOf: le32(crc)); central.append(contentsOf: le32(size)); central.append(contentsOf: le32(size))
                central.append(contentsOf: le16(UInt16(name.count))); central.append(contentsOf: le16(0)); central.append(contentsOf: le16(0))
                central.append(contentsOf: le16(0)); central.append(contentsOf: le16(0)); central.append(contentsOf: le32(0))
                central.append(contentsOf: le32(localOffset))
                central.append(contentsOf: name)
                offset += UInt64(header.count) + UInt64(data.count)
            }
            let cdOffset = UInt32(offset)
            try handle.write(contentsOf: Data(central))
            var eocd: [UInt8] = []
            eocd.append(contentsOf: le32(0x0605_4B50)); eocd.append(contentsOf: le16(0)); eocd.append(contentsOf: le16(0))
            eocd.append(contentsOf: le16(UInt16(entries.count))); eocd.append(contentsOf: le16(UInt16(entries.count)))
            eocd.append(contentsOf: le32(UInt32(central.count))); eocd.append(contentsOf: le32(cdOffset)); eocd.append(contentsOf: le16(0))
            try handle.write(contentsOf: Data(eocd))
            try handle.synchronize(); try handle.close()
            if fm.fileExists(atPath: url.path) { _ = try fm.replaceItemAt(url, withItemAt: staging) } else { try fm.moveItem(at: staging, to: url) }
        } catch {
            try? handle.close(); try? fm.removeItem(at: staging); throw SigningError.signingIOError
        }
    }
}

enum DraftSealer {
    static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.string(from: date)
    }
    static func sha256Hex(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// Builds a signed v4 .32a. Throws on any shape/linkage problem (never writes a partial output).
    static func seal(draftURL: URL, signedDylibURL: URL, signing: StreamingSignResult, signer: String, signedAt: Date, outputURL: URL) throws {
        guard signer == "device" || signer == "pc" else { throw SigningError.invalidBuildManifest }
        guard let signedDylib = try? Data(contentsOf: signedDylibURL), UInt64(signedDylib.count) == signing.signedBytes,
              sha256Hex(signedDylib) == signing.signedSHA256 else { throw SigningError.signFailed }
        let reader: PortableArchiveReader
        do { reader = try PortableArchiveReader(url: draftURL) } catch { throw SigningError.invalidBuildManifest }
        guard let manifestEntry = reader.entries.first, manifestEntry.name == "manifest.json",
              let manifestData = try? reader.readEntryData(manifestEntry, maxBytes: PortablePackageConstants.maxManifestBytes),
              let manifestObj = try? JSONSerialization.jsonObject(with: manifestData) as? [String: Any],
              (manifestObj["state"] as? String) == "draft", manifestObj["signature"] == nil,
              let titleID = manifestObj["titleID"] as? String,
              let pack = manifestObj["pack"] as? [String: Any],
              let packFile = pack["file"] as? String, packFile == "GamePack-\(titleID).dylib",
              let prov = manifestObj["provenance"] as? [String: Any],
              (prov["origin"] as? String) == "device",
              let draftId = prov["draftId"] as? String else { throw SigningError.invalidBuildManifest }
        // v4 signature.unsigned* describes the WHOLE draft dylib file (including its
        // draft LC slot), i.e. the draft pack bytes whose sha256 is draftId (gpu §2.4).
        guard let draftPackEntry = reader.entry(named: packFile),
              let draftPackData = try? reader.readEntryData(draftPackEntry, maxBytes: PortablePackageConstants.maxArchiveBytes),
              sha256Hex(draftPackData) == draftId else { throw SigningError.invalidBuildManifest }
        let draftBytes = UInt64(draftPackData.count)
        let signedAtString = iso(signedAt)
        var newManifest = manifestObj
        newManifest["state"] = "signed"
        var signature: [String: Any] = [
            "format": PortablePackageConstants.signatureFormat,
            "kind": PortablePackageConstants.signatureKind,
            "teamId": signing.teamID,
            "certificateSha256": signing.certificateSHA256,
            "unsignedBytes": draftBytes,
            "unsignedSha256": draftId,
            "signer": signer,
            "signedAt": signedAtString
        ]
        if !signing.certificateSerial.isEmpty { signature["certificateSerial"] = signing.certificateSerial }
        newManifest["signature"] = signature
        newManifest["pack"] = ["file": packFile, "bytes": signing.signedBytes, "sha256": signing.signedSHA256, "format": "gamepack-macho", "abiVersion": 1]
        // normalize GameInfo.pack + gameInfoSha256 when GameInfo.json is present
        var gameInfoData: Data?
        if let giEntry = reader.entry(named: "GameInfo.json"),
           let giData = try? reader.readEntryData(giEntry, maxBytes: PortablePackageConstants.maxGameInfoBytes),
           var giObj = try? JSONSerialization.jsonObject(with: giData) as? [String: Any] {
            if var giPack = giObj["pack"] as? [String: Any] {
                giPack["sha256"] = signing.signedSHA256
                giPack["bytes"] = signing.signedBytes
                giPack["format"] = "macho"
                giObj["pack"] = giPack
            }
            guard let encoded = try? JSONSerialization.data(withJSONObject: giObj, options: [.sortedKeys]) else { throw SigningError.invalidBuildManifest }
            gameInfoData = encoded
            newManifest["gameInfoSha256"] = sha256Hex(encoded)
        }
        guard let newManifestData = try? JSONSerialization.data(withJSONObject: newManifest, options: [.prettyPrinted, .sortedKeys]),
              newManifestData.count <= Int(PortablePackageConstants.maxManifestBytes) else { throw SigningError.invalidBuildManifest }
        var entries: [StoreOnlyZipWriter.Entry] = [.init(name: "manifest.json", source: newManifestData)]
        do {
            for entry in reader.entries where entry.name != "manifest.json" {
                if entry.name == packFile { entries.append(.init(name: packFile, source: signedDylib)); continue }
                if entry.name == "GameInfo.json", let gameInfoData {
                    entries.append(.init(name: "GameInfo.json", source: gameInfoData)); continue
                }
                let data = try reader.readEntryData(entry, maxBytes: PortablePackageConstants.maxArchiveBytes)
                entries.append(.init(name: entry.name, source: data))
            }
        } catch { throw SigningError.invalidBuildManifest }
        try StoreOnlyZipWriter.write(entries: entries, to: outputURL)
    }
}
