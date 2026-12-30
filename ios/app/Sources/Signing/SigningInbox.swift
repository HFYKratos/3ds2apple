//
//  SigningInbox.swift - launcher p12 inbox (channel B) protocol, contract final.
//
//  Directory: Library/Caches/Signing Inbox/ (single path; not Files visible;
//  not backed up). Launcher pushes identity.p12 + import.json (last = commit
//  marker); the app scans on launch/foreground/Signing page, prompts for the
//  password once, then deletes the p12 + manifest and writes import-result.json
//  (canonical fields, no secrets). Failure/cancel keep the encrypted p12 for
//  retry/delete. Three wrong passwords for one request -> terminal failed result.
//
import Foundation
import CryptoKit

struct SigningInboxCreator: Codable, Equatable { let os: String; let version: String }

struct SigningInboxRequest: Codable, Equatable {
    let format: String
    let schemaVersion: Int
    let requestId: String
    let nonce: String?
    let file: String
    let bytes: Int
    let sha256: String
    let createdAt: String
    let createdBy: SigningInboxCreator
    let expiresAt: String?
}

struct SigningInboxResult: Codable, Equatable {
    let format: String
    let schemaVersion: Int
    let requestId: String
    let nonce: String?
    let state: String          // imported | failed | cancelled
    let error: String?
    let at: String
    let teamId: String?
    let certificateSha256: String?
    let certificateSerial: String?
    let profileExpiresAt: String?
}

struct SigningInboxPending: Equatable {
    let request: SigningInboxRequest
    let fileURL: URL
    let isAdHoc: Bool
    var requestId: String { request.requestId }
    var fileName: String { request.file }
}

enum SigningInbox {
    static let directoryName = "Signing Inbox"
    static let requestFileName = "import.json"
    static let resultFileName = "import-result.json"
    static let failedDirectoryName = "failed"
    static let readmeName = "README.txt"
    static let requestFormat = "3ds2apple-p12-import"
    static let resultFormat = "3ds2apple-p12-import-result"
    static let maxP12Bytes = 1024 * 1024
    static let maxManifestBytes = 64 * 1024
    static let maxAttemptsPerRequest = 3

    static func defaultDirectory(fileManager: FileManager = .default) -> URL? {
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return caches.appendingPathComponent(directoryName, isDirectory: true)
    }

    static func ensureDirectory(_ directory: URL, fileManager: FileManager = .default) throws {
        do { try fileManager.createDirectory(at: directory, withIntermediateDirectories: true) }
        catch { throw SigningError.inboxInvalid }
        let readme = directory.appendingPathComponent(readmeName)
        if !fileManager.fileExists(atPath: readme.path) {
            let text = "3ds2apple signing inbox\nLauncher writes identity.p12 and import.json here; the app deletes them after import.\nDo not put passwords or private keys in this folder.\n"
            try? text.data(using: .utf8)?.write(to: readme, options: .atomic)
        }
    }

    static func sha256Hex(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    static func isSafeRequestId(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 64 else { return false }
        for scalar in value.unicodeScalars {
            let v = scalar.value
            let ok = (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) || v == 0x2D || v == 0x5F || v == 0x2E
            if !ok { return false }
        }
        return !value.contains("..")
    }

    static func isSafeFileName(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 64, !value.contains("/"), !value.contains("\\"), !value.contains("..") else { return false }
        let lower = value.lowercased()
        guard lower.hasSuffix(".p12") || lower.hasSuffix(".pfx") else { return false }
        for scalar in value.unicodeScalars {
            let v = scalar.value
            let ok = (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) || v == 0x2D || v == 0x5F || v == 0x2E
            if !ok { return false }
        }
        return true
    }

    private static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.string(from: date)
    }
    private static func parseISO(_ value: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.date(from: value)
    }

    /// True when import-result.json records a terminal failure for this request id.
    /// Such a request is NOT re-prompted; a new launcher push (new requestId)
    /// starts fresh, and removing result+p12 allows retry.
    static func hasTerminalFailure(directory: URL, requestId: String, fileManager: FileManager = .default) -> Bool {
        let url = directory.appendingPathComponent(resultFileName)
        guard let data = try? Data(contentsOf: url),
              let result = try? JSONDecoder().decode(SigningInboxResult.self, from: data),
              result.requestId == requestId, result.state == "failed", result.error != nil else { return false }
        return true
    }

    /// Writes a failed result when scanning itself failed (bad manifest, bad sha,
    /// expired, missing p12). Does not move/delete the files (launcher can retry
    /// or clean); requestId is taken from import.json when parseable.
    static func writeScanFailureResult(directory: URL, error: SigningError, now: Date = Date(), fileManager: FileManager = .default) {
        var requestId = "invalid"
        var nonce: String? = nil
        if let data = try? Data(contentsOf: directory.appendingPathComponent(requestFileName)),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let rid = obj["requestId"] as? String, isSafeRequestId(rid) { requestId = rid }
            nonce = obj["nonce"] as? String
        }
        let result = SigningInboxResult(format: resultFormat, schemaVersion: 1, requestId: requestId, nonce: nonce, state: "failed", error: error.token, at: iso(now), teamId: nil, certificateSha256: nil, certificateSerial: nil, profileExpiresAt: nil)
        try? writeResult(result, directory: directory, fileManager: fileManager)
    }

    /// Returns a pending request, or nil if the inbox has no request.
    static func scan(directory: URL, now: Date = Date(), fileManager: FileManager = .default) throws -> SigningInboxPending? {
        try ensureDirectory(directory, fileManager: fileManager)
        let manifestURL = directory.appendingPathComponent(requestFileName)
        let p12Files: [URL]
        do {
            p12Files = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                .filter { let ext = $0.pathExtension.lowercased(); return ext == "p12" || ext == "pfx" }
        } catch { throw SigningError.inboxInvalid }
        if fileManager.fileExists(atPath: manifestURL.path) {
            let vals = try? manifestURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard vals?.isRegularFile == true, vals?.isSymbolicLink != true, (vals?.fileSize ?? 0) > 0, (vals?.fileSize ?? 0) <= maxManifestBytes else { throw SigningError.inboxInvalid }
            let data: Data
            do { data = try Data(contentsOf: manifestURL) } catch { throw SigningError.inboxInvalid }
            let request: SigningInboxRequest
            do { request = try JSONDecoder().decode(SigningInboxRequest.self, from: data) } catch { throw SigningError.inboxInvalid }
            guard request.format == requestFormat, request.schemaVersion == 1, isSafeRequestId(request.requestId), isSafeFileName(request.file),
                  request.bytes > 0, request.bytes <= maxP12Bytes, request.sha256.count == 64 else { throw SigningError.inboxInvalid }
            if let expiresAt = request.expiresAt, let date = parseISO(expiresAt), date < now { throw SigningError.inboxInvalid }
            let fileURL = directory.appendingPathComponent(request.file)
            let fileVals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard let fileVals, fileVals.isRegularFile == true, fileVals.isSymbolicLink != true else { throw SigningError.inboxMissing }
            guard fileVals.fileSize == request.bytes else { throw SigningError.inboxMissing }
            let p12: Data
            do { p12 = try Data(contentsOf: fileURL) } catch { throw SigningError.inboxMissing }
            guard sha256Hex(p12) == request.sha256.lowercased() else { throw SigningError.inboxMissing }
            if hasTerminalFailure(directory: directory, requestId: request.requestId, fileManager: fileManager) { return nil }
            return SigningInboxPending(request: request, fileURL: fileURL, isAdHoc: false)
        }
        // No manifest: only a single p12 is treated as an ad-hoc request.
        guard p12Files.count == 1 else {
            if p12Files.isEmpty { return nil }
            throw SigningError.inboxInvalid
        }
        let fileURL = p12Files[0]
        let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard vals?.isRegularFile == true, vals?.isSymbolicLink != true, (vals?.fileSize ?? 0) > 0, (vals?.fileSize ?? 0) <= maxP12Bytes else { throw SigningError.inboxMissing }
        let p12: Data
        do { p12 = try Data(contentsOf: fileURL) } catch { throw SigningError.inboxMissing }
        let digest = sha256Hex(p12)
        let request = SigningInboxRequest(format: requestFormat, schemaVersion: 1, requestId: "adhoc-" + String(digest.prefix(16)), nonce: nil, file: fileURL.lastPathComponent, bytes: p12.count, sha256: digest, createdAt: iso(now), createdBy: SigningInboxCreator(os: "unknown", version: "unknown"), expiresAt: nil)
        return SigningInboxPending(request: request, fileURL: fileURL, isAdHoc: true)
    }

    static func readP12(_ pending: SigningInboxPending) throws -> Data {
        guard let data = try? Data(contentsOf: pending.fileURL), data.count == pending.request.bytes, data.count <= maxP12Bytes else { throw SigningError.inboxMissing }
        guard sha256Hex(data) == pending.request.sha256.lowercased() else { throw SigningError.inboxMissing }
        return data
    }

    // MARK: - Results

    static func makeResult(pending: SigningInboxPending, state: String, error: SigningError?, meta: SigningIdentityMeta?, now: Date = Date()) -> SigningInboxResult {
        SigningInboxResult(format: resultFormat, schemaVersion: 1, requestId: pending.requestId, nonce: pending.request.nonce, state: state, error: error?.token, at: iso(now), teamId: meta?.teamId, certificateSha256: meta?.certificateSha256, certificateSerial: meta?.certificateSerial, profileExpiresAt: meta?.profileExpiresAt)
    }

    static func writeResult(_ result: SigningInboxResult, directory: URL, fileManager: FileManager = .default) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data: Data
        do { data = try encoder.encode(result) } catch { throw SigningError.storageFailed }
        let target = directory.appendingPathComponent(resultFileName)
        let temp = directory.appendingPathComponent(".import-result-\(UUID().uuidString).tmp")
        do {
            try data.write(to: temp, options: [.atomic])
            if fileManager.fileExists(atPath: target.path) { _ = try fileManager.replaceItemAt(target, withItemAt: temp) }
            else { try fileManager.moveItem(at: temp, to: target) }
        } catch {
            try? fileManager.removeItem(at: temp)
            throw SigningError.storageFailed
        }
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
    }

    static func finishSuccess(pending: SigningInboxPending, meta: SigningIdentityMeta, directory: URL, now: Date = Date(), fileManager: FileManager = .default) throws {
        let result = makeResult(pending: pending, state: "imported", error: nil, meta: meta, now: now)
        try? fileManager.removeItem(at: directory.appendingPathComponent(requestFileName))
        try? fileManager.removeItem(at: pending.fileURL)
        try writeResult(result, directory: directory, fileManager: fileManager)
    }

    static func finishFailure(pending: SigningInboxPending, error: SigningError, directory: URL, moveToFailed: Bool = false, now: Date = Date(), fileManager: FileManager = .default) throws {
        let result = makeResult(pending: pending, state: "failed", error: error, meta: nil, now: now)
        if moveToFailed {
            let failedDir = directory.appendingPathComponent(failedDirectoryName, isDirectory: true)
            try? fileManager.createDirectory(at: failedDir, withIntermediateDirectories: true)
            let manifest = directory.appendingPathComponent(requestFileName)
            if fileManager.fileExists(atPath: manifest.path) { try? fileManager.moveItem(at: manifest, to: failedDir.appendingPathComponent("\(pending.requestId)-import.json")) }
            if fileManager.fileExists(atPath: pending.fileURL.path) { try? fileManager.moveItem(at: pending.fileURL, to: failedDir.appendingPathComponent("\(pending.requestId)-\(pending.fileName)")) }
            let txt = "error: signing: \(error.token)\nrequestId: \(pending.requestId)\nat: \(iso(now))\n"
            try? txt.data(using: .utf8)?.write(to: failedDir.appendingPathComponent("\(pending.requestId).error.txt"), options: .atomic)
        }
        try writeResult(result, directory: directory, fileManager: fileManager)
    }

    static func finishCancelled(pending: SigningInboxPending, directory: URL, now: Date = Date(), fileManager: FileManager = .default) throws {
        let result = makeResult(pending: pending, state: "cancelled", error: .cancelled, meta: nil, now: now)
        try writeResult(result, directory: directory, fileManager: fileManager)
    }

    static func cleanupCompleted(directory: URL, fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: directory.appendingPathComponent(resultFileName))
        if let failed = try? fileManager.contentsOfDirectory(at: directory.appendingPathComponent(failedDirectoryName, isDirectory: true), includingPropertiesForKeys: nil) {
            for url in failed { try? fileManager.removeItem(at: url) }
        }
    }
}
