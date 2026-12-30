//
//  ExportHereService.swift - F4b export (Documents/Export Here/<TID>/).
//
//  Only a registered job can be exported; this service never signs. Layout:
//  draft.32a + manifest.json (exact byte copy) + receipt.json (written last =
//  commit marker) + README.txt. Staging is .exporting-<uuid>/ + atomic rename.
//
import Foundation
import CryptoKit

struct ExportHereReceipt: Codable, Equatable {
    struct Unsigned: Codable, Equatable { let file: String; let bytes: Int; let sha256: String }
    struct TargetApp: Codable, Equatable { let teamId: String; let bundleId: String }
    let format: String
    let schemaVersion: Int
    let status: String
    let titleID: String
    let draftId: String
    let unsigned: Unsigned
    let draftFile: String
    let draftBytes: Int
    let draftSha256: String
    let targetApp: TargetApp
    let romIncluded: Bool
    let exportedAt: String
}

enum ExportHereService {
    static let format = "3ds2apple-export-receipt"
    static let readmeName = "README.txt"
    static let manifestName = "manifest.json"
    static let receiptName = "receipt.json"
    static let draftName = "draft.32a"

    static func exportRoot(fileManager: FileManager = .default) -> URL? {
        guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return docs.appendingPathComponent("Export Here", isDirectory: true)
    }

    static func sha256Hex(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func iso(_ date: Date) -> String { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.string(from: date) }

    /// Exports the job draft. Returns the slot directory. Never signs.
    @discardableResult
    static func validTeamId(_ value: String?) -> Bool {
        guard let value, value.count == 10 else { return false }
        return value.unicodeScalars.allSatisfy { ($0.value >= 0x30 && $0.value <= 0x39) || ($0.value >= 0x41 && $0.value <= 0x5A) }
    }

    static func export(jobID: String, coordinator: BuildJobCoordinator = .shared, root: URL? = nil, now: Date = Date(), fileManager: FileManager = .default,
                       teamIdProvider: () -> String? = { DeviceSigningProfile.read()?.teamID ?? SigningIdentityStore.shared.readMeta()?.teamId },
                       bundleIdProvider: () -> String? = { Bundle.main.bundleIdentifier }) throws -> URL {
        guard let record = coordinator.record(jobId: jobID), record.state == .built || record.state == .signed else { throw SigningError.draftExportFailed }
        guard let exportRoot = root ?? exportRoot(fileManager: fileManager) else { throw SigningError.draftExportFailed }
        let draftURL = URL(fileURLWithPath: record.jobDir).appendingPathComponent("draft.32a")
        guard let reader = try? PortableArchiveReader(url: draftURL),
              let manifestEntry = reader.entries.first, manifestEntry.name == "manifest.json",
              let manifestData = try? reader.readEntryData(manifestEntry, maxBytes: PortablePackageConstants.maxManifestBytes) else { throw SigningError.draftExportFailed }
        guard validTeamId(teamIdProvider()), let bundleId = bundleIdProvider(), !bundleId.isEmpty,
              let manifestObj = manifestObject(manifestData) else { throw SigningError.draftExportFailed }
        let targetTeam = teamIdProvider()!
        let romIncluded = ((manifestObj["rom"] as? [String: Any])?["included"] as? Bool) ?? false
        let slot = exportRoot.appendingPathComponent(record.titleID, isDirectory: true)
        do { try fileManager.createDirectory(at: exportRoot, withIntermediateDirectories: true) } catch { throw SigningError.draftExportFailed }
        let staging = exportRoot.appendingPathComponent(".exporting-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            try fileManager.copyItem(at: draftURL, to: staging.appendingPathComponent(draftName))
            try manifestData.write(to: staging.appendingPathComponent(manifestName), options: [.atomic])
            let draftData = try Data(contentsOf: draftURL)
            let receipt = ExportHereReceipt(format: format, schemaVersion: 1, status: "ready", titleID: record.titleID, draftId: record.draftId, unsigned: .init(file: "GamePack-\(record.titleID).dylib", bytes: 0, sha256: record.draftId), draftFile: draftName, draftBytes: draftData.count, draftSha256: sha256Hex(draftData), targetApp: .init(teamId: targetTeam, bundleId: bundleId), romIncluded: romIncluded, exportedAt: iso(now))
            // fill unsigned bytes from manifest pack.bytes
            let unsignedBytes = unsignedBytesFromManifest(manifestData) ?? 0
            let fullReceipt = ExportHereReceipt(format: receipt.format, schemaVersion: receipt.schemaVersion, status: receipt.status, titleID: receipt.titleID, draftId: receipt.draftId, unsigned: .init(file: receipt.unsigned.file, bytes: unsignedBytes, sha256: receipt.unsigned.sha256), draftFile: receipt.draftFile, draftBytes: receipt.draftBytes, draftSha256: receipt.draftSha256, targetApp: receipt.targetApp, romIncluded: receipt.romIncluded, exportedAt: receipt.exportedAt)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(fullReceipt).write(to: staging.appendingPathComponent(receiptName), options: [.atomic])
            let readme = "3ds2apple Export Here\nUnsigned build output for PC signing (F4b). Contains game data, not secrets. Do not upload.\n"
            try readme.data(using: .utf8)?.write(to: staging.appendingPathComponent(readmeName), options: [.atomic])
            if fileManager.fileExists(atPath: slot.path) { try fileManager.removeItem(at: slot) }
            try fileManager.moveItem(at: staging, to: slot)
            return slot
        } catch {
            try? fileManager.removeItem(at: staging)
            throw SigningError.draftExportFailed
        }
    }

    private static func manifestObject(_ data: Data) -> [String: Any]? { try? JSONSerialization.jsonObject(with: data) as? [String: Any] }
    private static func unsignedBytesFromManifest(_ data: Data) -> Int? { guard let obj = manifestObject(data), let pack = obj["pack"] as? [String: Any] else { return nil }; return pack["bytes"] as? Int }

    /// Removes Export Here/<TID> after a matching signed v4 import (Lead 10:55 OQ-6).
    @discardableResult
    static func cleanupIfImported(titleID: String, unsignedSha256: String, root: URL? = nil, fileManager: FileManager = .default) -> Bool {
        guard let root = root ?? exportRoot(fileManager: fileManager) else { return false }
        let slot = root.appendingPathComponent(titleID, isDirectory: true)
        guard let receiptData = try? Data(contentsOf: slot.appendingPathComponent(receiptName)),
              let obj = try? JSONSerialization.jsonObject(with: receiptData) as? [String: Any],
              (obj["draftId"] as? String) == unsignedSha256 else { return false }
        try? fileManager.removeItem(at: slot)
        return true
    }
}
