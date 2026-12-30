//
//  BuildJobCoordinator.swift - F4a job registry / single-use signing context (M1b p2).
//
//  Only jobs registered here can be signed. A job is created from a validated
//  v4 draft.32a (built by the future in-app engine or, for QA-only builds, by
//  TestJobHook reading Documents/Test Jobs/<jobId>/). PackSigner.signFile
//  receives ONLY a job id and re-verifies the job record, the draft manifest
//  and the draft dylib hash before touching the Keychain identity.
//
import Foundation
import Security
import CryptoKit

enum BuildJobState: String, Codable, Equatable { case created, built, signing, signed, failed }

struct BuildJobRecord: Codable, Equatable {
    let jobId: String
    let titleID: String
    let draftId: String
    let manifestSha256: String
    let jobDir: String
    let outDir: String
    let source: String        // "engine" or "test-fixture"
    let createdAt: String
    var state: BuildJobState
    var tokenHash: String?
    var authorized: Bool?
    var attempts: Int?
    var error: String?
}

struct SigningJobContext {
    let jobId: String
    let titleID: String
    let draftId: String
    let manifestSha256: String
    let draftDylibURL: URL
    let outputURL: URL
    let identity: DeviceSigningIdentity
    let profile: DeviceProfileInfo
    let bundleId: String
    let wwdrG3DER: Data
    let appleRootDER: Data
    let signingTime: Date
}

enum BuildJobCoordinatorError: Error { case notFound, invalidJob, notAuthorized, resourcesMissing }

final class BuildJobCoordinator {
    static let shared = BuildJobCoordinator()
    static let jobFormat = "3ds2apple-test-job"
    static let maxAttempts = 3

    private let queue = DispatchQueue(label: "com.kratos.3ds2apple.buildjobs")
    private let fileManager: FileManager
    private let rootURL: URL
    private let bundle: Bundle
    private let identityProvider: () throws -> DeviceSigningIdentity
    private let profileProvider: () -> DeviceProfileInfo?
    private let now: () -> Date

    init(fileManager: FileManager = .default, bundle: Bundle = .main,
         rootURL: URL? = nil,
         identityProvider: @escaping () throws -> DeviceSigningIdentity = { try SigningIdentityStore.shared.loadActive() },
         profileProvider: @escaping () -> DeviceProfileInfo? = { DeviceSigningProfile.read() },
         now: @escaping () -> Date = { Date() }) {
        self.fileManager = fileManager
        self.bundle = bundle
        self.identityProvider = identityProvider
        self.profileProvider = profileProvider
        self.now = now
        if let rootURL { self.rootURL = rootURL }
        else {
            let base = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) ?? fileManager.temporaryDirectory
            self.rootURL = base.appendingPathComponent("3ds2apple/BuildJobs", isDirectory: true)
        }
    }

    private func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f.string(from: date)
    }

    private func jobOutDir(_ jobId: String) -> URL { rootURL.appendingPathComponent(jobId, isDirectory: true) }
    private func recordURL(_ jobId: String) -> URL { jobOutDir(jobId).appendingPathComponent("record.json") }

    private func loadRecord(_ jobId: String) -> BuildJobRecord? {
        guard let data = try? Data(contentsOf: recordURL(jobId)) else { return nil }
        return try? JSONDecoder().decode(BuildJobRecord.self, from: data)
    }
    private func saveRecord(_ record: BuildJobRecord) -> Bool {
        do {
            try fileManager.createDirectory(at: jobOutDir(record.jobId), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(record)
            let url = recordURL(record.jobId)
            try data.write(to: url, options: [.atomic])
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch { return false }
    }

    private static func isLowerHex(_ value: String, range: ClosedRange<Int>) -> Bool {
        guard range.contains(value.count) else { return false }
        for scalar in value.unicodeScalars {
            let v = scalar.value
            if !((v >= 0x30 && v <= 0x39) || (v >= 0x61 && v <= 0x66)) { return false }
        }
        return true
    }

    private static func isUpperHex16(_ value: String) -> Bool {
        guard value.count == 16 else { return false }
        for scalar in value.unicodeScalars {
            let v = scalar.value
            if !((v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x46)) { return false }
        }
        return true
    }

    private static func sha256Hex(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private static func sha256Hex(_ bytes: [UInt8]) -> String { sha256Hex(Data(bytes)) }

    // MARK: - Register

    /// Validates a QA-only test job directory (job.json + draft.32a) and registers it.
    @discardableResult
    func registerTestJob(directory: URL, source: String = "test-fixture") throws -> BuildJobRecord {
        try queue.sync { try registerLocked(directory: directory, source: source) }
    }

    private func registerLocked(directory: URL, source: String) throws -> BuildJobRecord {
        let jobURL = directory.appendingPathComponent("job.json")
        guard let jobData = try? Data(contentsOf: jobURL), jobData.count <= 64 * 1024,
              let jobObj = try? JSONSerialization.jsonObject(with: jobData) as? [String: Any],
              (jobObj["format"] as? String) == Self.jobFormat,
              (jobObj["schemaVersion"] as? Int) == 1,
              let jobId = jobObj["jobId"] as? String, Self.isLowerHex(jobId, range: 16...64),
              let titleID = jobObj["titleID"] as? String, Self.isUpperHex16(titleID),
              let draftId = jobObj["draftId"] as? String, Self.isLowerHex(draftId, range: 64...64),
              let createdAt = jobObj["createdAt"] as? String, !createdAt.isEmpty else {
            throw BuildJobCoordinatorError.invalidJob
        }
        let draftURL = directory.appendingPathComponent("draft.32a")
        guard fileManager.fileExists(atPath: draftURL.path) else { throw BuildJobCoordinatorError.invalidJob }
        let reader: PortableArchiveReader
        do { reader = try PortableArchiveReader(url: draftURL) } catch { throw BuildJobCoordinatorError.invalidJob }
        guard let manifestEntry = reader.entries.first, manifestEntry.name == "manifest.json",
              let manifestData = try? reader.readEntryData(manifestEntry, maxBytes: PortablePackageConstants.maxManifestBytes),
              let manifestObj = try? JSONSerialization.jsonObject(with: manifestData) as? [String: Any] else {
            throw BuildJobCoordinatorError.invalidJob
        }
        guard (manifestObj["format"] as? String) == PortablePackageConstants.format,
              (manifestObj["schemaVersion"] as? Int) == 4, (manifestObj["state"] as? String) == "draft",
              (manifestObj["titleID"] as? String) == titleID,
              manifestObj["signature"] == nil,
              let pack = manifestObj["pack"] as? [String: Any],
              let packFile = pack["file"] as? String, packFile == "GamePack-\(titleID).dylib",
              let packSHA = pack["sha256"] as? String, packSHA == draftId,
              let prov = manifestObj["provenance"] as? [String: Any],
              (prov["origin"] as? String) == "device",
              (prov["jobId"] as? String) == jobId,
              (prov["draftId"] as? String) == draftId,
              let sourceRom = prov["sourceRom"] as? [String: Any], (sourceRom["titleID"] as? String) == titleID,
              let builtBy = prov["builtBy"] as? [String: Any], let builtByName = builtBy["name"] as? String,
              !builtByName.isEmpty, builtByName != "3ds2apple-launcher" else {
            throw BuildJobCoordinatorError.invalidJob
        }
        guard let dylibEntry = reader.entry(named: packFile), let packBytes = pack["bytes"] as? Int,
              Int(dylibEntry.uncompressedSize) == packBytes, packBytes > 0, UInt64(packBytes) <= PortableV4Constants.maxPackBytes else {
            throw BuildJobCoordinatorError.invalidJob
        }
        let outDir = jobOutDir(jobId)
        do { try fileManager.createDirectory(at: outDir, withIntermediateDirectories: true) } catch { throw BuildJobCoordinatorError.invalidJob }
        let extracted = outDir.appendingPathComponent("draft-unsigned.dylib")
        let extractedInfo: PortableExtractedEntry
        do { extractedInfo = try reader.extractEntry(dylibEntry, to: extracted, maxBytes: PortableV4Constants.maxPackBytes) }
        catch { throw BuildJobCoordinatorError.invalidJob }
        guard extractedInfo.sha256 == draftId, UInt64(extractedInfo.bytes) == UInt64(packBytes) else {
            try? fileManager.removeItem(at: extracted)
            throw BuildJobCoordinatorError.invalidJob
        }
        let manifestSHA = Self.sha256Hex(manifestData)
        if let existing = loadRecord(jobId), existing.state == .signed { return existing }
        let attempts = loadRecord(jobId)?.attempts ?? 0
        var record = BuildJobRecord(jobId: jobId, titleID: titleID, draftId: draftId, manifestSha256: manifestSHA, jobDir: directory.path, outDir: outDir.path, source: source, createdAt: iso(now()), state: .built, tokenHash: nil, authorized: false, attempts: attempts, error: nil)
        record.state = .built
        record.tokenHash = nil
        record.authorized = false
        record.error = nil
        guard saveRecord(record) else { throw BuildJobCoordinatorError.invalidJob }
        return record
    }

    // MARK: - Lifecycle

    func record(jobId: String) -> BuildJobRecord? { queue.sync { loadRecord(jobId) } }

    /// Authorizes signing for a job; returns a single-use random token.
    func beginSigning(jobId: String) throws -> String {
        try queue.sync {
            guard var rec = loadRecord(jobId), rec.state == .built || rec.state == .failed else { throw BuildJobCoordinatorError.notAuthorized }
            guard (rec.attempts ?? 0) < Self.maxAttempts else { throw BuildJobCoordinatorError.notAuthorized }
            rec.attempts = (rec.attempts ?? 0) + 1
            var bytes = [UInt8](repeating: 0, count: 24)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw BuildJobCoordinatorError.notAuthorized }
            let token = bytes.map { String(format: "%02x", $0) }.joined()
            rec.state = .signing
            rec.tokenHash = Self.sha256Hex(Data(token.utf8))
            rec.authorized = false
            rec.error = nil
            guard saveRecord(rec) else { throw BuildJobCoordinatorError.notAuthorized }
            return token
        }
    }

    /// Validates the single-use token from the UI layer before PackSigner runs.
    func authorizeSigning(jobId: String, token: String) throws {
        try queue.sync {
            guard var rec = loadRecord(jobId), rec.state == .signing, let hash = rec.tokenHash,
                  hash == Self.sha256Hex(Data(token.utf8)) else { throw BuildJobCoordinatorError.notAuthorized }
            rec.tokenHash = nil   // single use: consumed here
            rec.authorized = true
            guard saveRecord(rec) else { rec.authorized = false; throw BuildJobCoordinatorError.notAuthorized }
        }
    }

    /// Resolves a signing context for an already-authorized job. Re-verifies the
    /// draft manifest and dylib hash every time.
    func signingContext(jobID: String, now: Date? = nil) throws -> SigningJobContext {
        try queue.sync {
            guard var rec = loadRecord(jobID), rec.state == .signing, rec.authorized == true else { throw BuildJobCoordinatorError.notAuthorized }
            rec.authorized = false   // consumed by this signing attempt
            guard saveRecord(rec) else { throw BuildJobCoordinatorError.notAuthorized }
            let draftURL = URL(fileURLWithPath: rec.jobDir).appendingPathComponent("draft.32a")
            let draftDylibURL = URL(fileURLWithPath: rec.outDir).appendingPathComponent("draft-unsigned.dylib")
            guard let manifestData = draftManifestData(draftURL) else { throw BuildJobCoordinatorError.invalidJob }
            guard Self.sha256Hex(manifestData) == rec.manifestSha256 else { throw BuildJobCoordinatorError.invalidJob }
            guard let dylibData = try? Data(contentsOf: draftDylibURL), dylibData.count <= Int(PortableV4Constants.maxPackBytes),
                  Self.sha256Hex(dylibData) == rec.draftId else { throw BuildJobCoordinatorError.invalidJob }
            let identity: DeviceSigningIdentity
            do { identity = try identityProvider() } catch { throw SigningError.map(error) }
            guard let profile = profileProvider() else { throw SigningError.profileMismatch }
            guard let bundleId = bundle.bundleIdentifier, !bundleId.isEmpty else { throw SigningError.profileMismatch }
            guard let wwdr = certData("WWDRG3"), let root = certData("AppleRootCA") else { throw BuildJobCoordinatorError.resourcesMissing }
            let expectedAppId = profile.teamID + "." + bundleId
            guard profile.applicationIdentifier == expectedAppId else { throw SigningError.profileMismatch }
            let outURL = URL(fileURLWithPath: rec.outDir).appendingPathComponent("signed-\(rec.titleID).dylib")
            return SigningJobContext(jobId: rec.jobId, titleID: rec.titleID, draftId: rec.draftId, manifestSha256: rec.manifestSha256, draftDylibURL: draftDylibURL, outputURL: outURL, identity: identity, profile: profile, bundleId: bundleId, wwdrG3DER: wwdr, appleRootDER: root, signingTime: now ?? self.now())
        }
    }

    private func draftManifestData(_ draftURL: URL) -> Data? {
        guard let reader = try? PortableArchiveReader(url: draftURL),
              let entry = reader.entries.first, entry.name == "manifest.json" else { return nil }
        return try? reader.readEntryData(entry, maxBytes: PortablePackageConstants.maxManifestBytes)
    }

    private func certData(_ name: String) -> Data? {
        if let url = bundle.url(forResource: name, withExtension: "der"), let data = try? Data(contentsOf: url), !data.isEmpty { return data }
        if let url = bundle.url(forResource: name, withExtension: "cer"), let data = try? Data(contentsOf: url), !data.isEmpty { return data }
        return nil
    }

    func completeSigning(jobId: String, result: StreamingSignResult) {
        queue.sync {
            guard var rec = loadRecord(jobId) else { return }
            rec.state = .signed
            rec.tokenHash = nil
            rec.authorized = false
            rec.error = nil
            _ = saveRecord(rec)
        }
    }

    func failSigning(jobId: String, error: SigningError) {
        queue.sync {
            guard var rec = loadRecord(jobId) else { return }
            rec.state = .failed
            rec.tokenHash = nil
            rec.authorized = false
            rec.error = error.token
            _ = saveRecord(rec)
        }
    }

    func cancelSigning(jobId: String) {
        queue.sync {
            guard var rec = loadRecord(jobId) else { return }
            if rec.state == .signing { rec.state = .failed; rec.tokenHash = nil; rec.authorized = false; rec.error = SigningError.signingCancelled.token }
            _ = saveRecord(rec)
            let out = URL(fileURLWithPath: rec.outDir)
            if let items = try? fileManager.contentsOfDirectory(at: out, includingPropertiesForKeys: nil) {
                for item in items where item.lastPathComponent.hasPrefix(".staging-sign-") || item.lastPathComponent.hasPrefix("signed-") {
                    try? fileManager.removeItem(at: item)
                }
            }
        }
    }

    func discardJob(jobId: String) {
        queue.sync {
            try? fileManager.removeItem(at: jobOutDir(jobId))
        }
    }
}
