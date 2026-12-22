//
//  AmiiboStore.swift
//  3ds2apple
//
//  The in-game Amiibo page's file side. Documents/Amiibo is a folder of
//  dumps: a decrypted 540-byte .bin (the tag's NFC read) or an encrypted retail
//  dump that the runtime serves read-only without keys. The page lists them and
//  taps one to load it, and the Files picker can copy another one in. The
//  runtime is pointed at the chosen file with zk_set_amiibo_path; "Remove"
//  unloads the active tag without deleting the dump (files are visible in the
//  Files app under On My iPhone -> 3ds2apple/Documents/Amiibo).
//
//  Backups: before the runtime can write a tag back to its .bin, the first load
//  copies the working file to Documents/Amiibo/Backups/<name>.bin. The backup is
//  never overwritten by later loads, so "Restore backup" can put the original
//  dump back; re-importing a file with the same name refreshes its backup to the
//  newly imported bytes. The Backups subfolder is not listed as a dump.
//
//  Foundation only: the file handling is host-testable (AmiiboTests) and the
//  picker UI lives in AmiiboPageView (the in-game menu).
//

import Foundation

/// A user-facing amiibo import/backup failure (the message is localized when shown).
struct AmiiboImportError: Error, Equatable {
    let message: String
}

/// One amiibo dump the user loaded.
struct AmiiboFile: Equatable, Identifiable {
    let url: URL
    let bytes: Int

    var name: String { url.lastPathComponent }
    var id: String { name }
}

/// Snapshot decoded from the runtime's `zk_amiibo_status()` JSON (all fields are
/// optional and parsed tolerantly: bools may arrive as 0/1, numbers as strings).
/// The runtime parses the dump; the app only displays this for the Amiibo page
/// and the diagnostics report.
struct AmiiboRuntimeStatus: Equatable {
    var loaded = false
    var mode = ""
    var readOnly = false
    var uid: String?
    var name: String?
    var appAreaInitialized = false
    var applicationID: Int?
    var writeCounter: Int?
    var writeDate: String?
    var persisted = false
    var writes: Int?
    var lastWrite: String?
    var lastWriteError: String?
    // 0.6.5 user-supplied keys state. The runtime always includes these in
    // zk_amiibo_status(), even with no tag loaded (then loaded=false):
    // keys_loaded/encrypted_rw booleans and keys_error (last key-related
    // failure, or nil).
    var keysLoaded = false
    var encryptedRW = false
    var keysError: String?

    static let empty = AmiiboRuntimeStatus()

    static func parse(_ json: String) -> AmiiboRuntimeStatus {
        var status = AmiiboRuntimeStatus()
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return status
        }
        func flag(_ key: String) -> Bool? {
            if let value = object[key] as? Bool { return value }
            if let value = object[key] as? NSNumber { return value.boolValue }
            return nil
        }
        func integer(_ key: String) -> Int? {
            if let value = object[key] as? NSNumber { return value.intValue }
            if let value = object[key] as? String { return Int(value) }
            return nil
        }
        func text(_ key: String) -> String? {
            guard let value = object[key] as? String, !value.isEmpty else { return nil }
            return value
        }
        status.loaded = flag("loaded") ?? false
        status.mode = text("mode") ?? ""
        status.readOnly = flag("read_only") ?? false
        status.uid = text("uid")
        status.name = text("name")
        status.appAreaInitialized = flag("appdata_initialized") ?? false
        status.applicationID = integer("application_id")
        status.writeCounter = integer("write_counter")
        status.writeDate = text("write_date")
        status.persisted = flag("persisted") ?? false
        status.writes = integer("writes")
        status.lastWrite = text("last_write")
        status.lastWriteError = text("last_write_error")
        status.keysLoaded = flag("keys_loaded") ?? false
        status.encryptedRW = flag("encrypted_rw") ?? false
        status.keysError = text("keys_error")
        return status
    }
}

enum AmiiboStore {
    static let folderName = "Amiibo"
    /// Backups of the working dumps live in a subfolder so `availableFiles`
    /// (top-level .bin only) never lists them as tags.
    static let backupsFolderName = "Backups"
    /// A decrypted amiibo dump is the tag's 540-byte NFC read (the runtime takes
    /// that format); an encrypted retail dump is also 540 bytes and the runtime
    /// serves it read-only without keys. Anything else is refused with an
    /// explanatory message.
    static let expectedDumpBytes = 540
    /// Cheap upper bound before reading a picked file into memory (a dump can
    /// carry a little padding, but a multi-megabyte file is not a dump).
    static let maximumDumpBytes = 4096

    static func folderURL(documents: URL) -> URL {
        documents.appendingPathComponent(folderName, isDirectory: true)
    }

    static func backupsFolderURL(documents: URL) -> URL {
        folderURL(documents: documents).appendingPathComponent(backupsFolderName, isDirectory: true)
    }

    /// The working dump URL for a safe .bin name, nil for an unsafe name.
    static func workingURL(named name: String, documents: URL) -> URL? {
        let safeName = (name as NSString).lastPathComponent
        guard safeName == name, safeName.lowercased().hasSuffix(".bin"),
              safeName != "..", !safeName.isEmpty else { return nil }
        return folderURL(documents: documents).appendingPathComponent(safeName, isDirectory: false)
    }

    /// The backup URL for a safe .bin name, nil for an unsafe name.
    static func backupURL(named name: String, documents: URL) -> URL? {
        guard let working = workingURL(named: name, documents: documents) else { return nil }
        return backupsFolderURL(documents: documents).appendingPathComponent(working.lastPathComponent,
                                                                          isDirectory: false)
    }

    /// Every .bin dump in Documents/Amiibo, sorted by file name.
    static func availableFiles(documents: URL) -> [AmiiboFile] {
        let folder = folderURL(documents: documents)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else {
            return []
        }
        return names
            .filter { $0.lowercased().hasSuffix(".bin") }
            .sorted()
            .map { name in
                let url = folder.appendingPathComponent(name, isDirectory: false)
                let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return AmiiboFile(url: url, bytes: bytes)
            }
    }

    /// The first dump (the next-load fallback when no file name is stored).
    static func currentFile(documents: URL) -> AmiiboFile? {
        availableFiles(documents: documents).first
    }

    /// One named dump, nil when it does not exist.
    static func file(named name: String, documents: URL) -> AmiiboFile? {
        guard let url = workingURL(named: name, documents: documents),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return AmiiboFile(url: url, bytes: bytes)
    }

    /// Whether url is one of the .bin files in Documents/Amiibo (the page only
    /// loads files from that folder, never an arbitrary URL).
    static func contains(url: URL, documents: URL) -> Bool {
        let folder = folderURL(documents: documents).standardizedFileURL.path
        let candidate = url.standardizedFileURL.path
        guard candidate.hasPrefix(folder + "/") else { return false }
        return candidate.lowercased().hasSuffix(".bin")
    }

    /// Copies the picked .bin into Documents/Amiibo. The folder keeps the other
    /// dumps: an import adds or replaces the picked file name only. Returns the
    /// stored file, or a user-facing error.
    /// The caller (the Files picker page) owns the file access; this helper only
    /// reads and copies it, so it stays Foundation-only and host-testable.
    static func importFile(from source: URL, documents: URL) -> Result<AmiiboFile, AmiiboImportError> {
        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo file could not be read: %@", error.localizedDescription)))
        }
        guard !data.isEmpty, data.count <= maximumDumpBytes else {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo file is %ld bytes; a 540-byte .bin dump is expected.", data.count)))
        }
        guard data.count == expectedDumpBytes else {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo file is %ld bytes; read a 540-byte .bin dump from your tag.", data.count)))
        }
        let folder = folderURL(documents: documents)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failure(AmiiboImportError(message: error.localizedDescription))
        }
        let name = sanitizedName(source.lastPathComponent)
        guard let destination = workingURL(named: name, documents: documents) else {
            return .failure(AmiiboImportError(message: L10n.tr("Could not store the amiibo file.")))
        }
        do {
            try data.write(to: destination, options: Data.WritingOptions.atomic)
        } catch {
            return .failure(AmiiboImportError(message: error.localizedDescription))
        }
        // A re-imported file replaces the original, so an existing backup copy
        // is refreshed to the newly imported bytes (it is the state Restore
        // brings back). If the refresh fails the stale backup is dropped so the
        // next load creates a fresh one instead of resurrecting older data.
        if let backup = backupURL(named: name, documents: documents),
           FileManager.default.fileExists(atPath: backup.path) {
            do {
                try data.write(to: backup, options: Data.WritingOptions.atomic)
            } catch {
                try? FileManager.default.removeItem(at: backup)
            }
        }
        return .success(AmiiboFile(url: destination, bytes: data.count))
    }

    // MARK: - Backups (pre-write state)

    static func backupExists(named name: String, documents: URL) -> Bool {
        guard let backup = backupURL(named: name, documents: documents) else { return false }
        return FileManager.default.fileExists(atPath: backup.path)
    }

    /// Copies the working dump into `Backups/` before the runtime can write to it.
    /// An existing backup is never overwritten: it is the pre-write state the
    /// user can restore to. Returns the backup file, or a user-facing error.
    static func ensureBackup(named name: String, documents: URL) -> Result<AmiiboFile, AmiiboImportError> {
        guard let backup = backupURL(named: name, documents: documents) else {
            return .failure(AmiiboImportError(message: L10n.tr("The amiibo backup is missing.")))
        }
        if FileManager.default.fileExists(atPath: backup.path) {
            let bytes = (try? backup.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return .success(AmiiboFile(url: backup, bytes: bytes))
        }
        guard let working = file(named: name, documents: documents) else {
            return .failure(AmiiboImportError(message: L10n.tr("That amiibo file is missing.")))
        }
        let data: Data
        do {
            data = try Data(contentsOf: working.url)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo file could not be read: %@", error.localizedDescription)))
        }
        guard data.count == expectedDumpBytes else {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo file is %ld bytes; a 540-byte .bin dump is expected.", data.count)))
        }
        do {
            try FileManager.default.createDirectory(at: backupsFolderURL(documents: documents),
                                                    withIntermediateDirectories: true)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("Could not create the amiibo backup: %@", error.localizedDescription)))
        }
        do {
            try data.write(to: backup, options: Data.WritingOptions.atomic)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("Could not create the amiibo backup: %@", error.localizedDescription)))
        }
        return .success(AmiiboFile(url: backup, bytes: data.count))
    }

    /// Replaces the working dump with its backup copy (atomic). The backup stays
    /// in place, so a restore can be repeated; the caller reloads the runtime
    /// with `zk_set_amiibo_path`. Returns the restored working file or an error.
    static func restoreBackup(named name: String, documents: URL) -> Result<AmiiboFile, AmiiboImportError> {
        guard let backup = backupURL(named: name, documents: documents),
              let working = workingURL(named: name, documents: documents) else {
            return .failure(AmiiboImportError(message: L10n.tr("The amiibo backup is missing.")))
        }
        guard FileManager.default.fileExists(atPath: backup.path) else {
            return .failure(AmiiboImportError(message: L10n.tr("The amiibo backup is missing.")))
        }
        let data: Data
        do {
            data = try Data(contentsOf: backup)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("Could not restore the amiibo backup: %@", error.localizedDescription)))
        }
        guard data.count == expectedDumpBytes else {
            return .failure(AmiiboImportError(message: L10n.format("The amiibo backup is %ld bytes; a 540-byte .bin dump is expected.", data.count)))
        }
        do {
            try FileManager.default.createDirectory(at: folderURL(documents: documents),
                                                    withIntermediateDirectories: true)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("Could not restore the amiibo backup: %@", error.localizedDescription)))
        }
        do {
            try data.write(to: working, options: Data.WritingOptions.atomic)
        } catch {
            return .failure(AmiiboImportError(message: L10n.format("Could not restore the amiibo backup: %@", error.localizedDescription)))
        }
        return .success(AmiiboFile(url: working, bytes: data.count))
    }

    /// Removes one backup copy (the working dump is untouched).
    @discardableResult
    static func removeBackup(named name: String, documents: URL) -> String? {
        guard let backup = backupURL(named: name, documents: documents),
              FileManager.default.fileExists(atPath: backup.path) else { return nil }
        do {
            try FileManager.default.removeItem(at: backup)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Deletes one working dump (the runtime is cleared by the caller); other
    /// dumps and backups stay. The Amiibo page's Remove action only unloads the
    /// active tag, so this helper is reserved for explicit file deletion.
    @discardableResult
    static func removeFile(named name: String, documents: URL) -> String? {
        guard let url = workingURL(named: name, documents: documents),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            try FileManager.default.removeItem(at: url)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// A safe file name for the copy: the picked name reduced to ASCII letters,
    /// digits, dots, dashes and underscores, ending in .bin.
    static func sanitizedName(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent
        var stem = (base as NSString).deletingPathExtension
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        stem = String(stem.unicodeScalars.filter { allowed.contains($0) })
        if stem.isEmpty { stem = "amiibo" }
        if stem.count > 64 { stem = String(stem.prefix(64)) }
        return stem + ".bin"
    }

}