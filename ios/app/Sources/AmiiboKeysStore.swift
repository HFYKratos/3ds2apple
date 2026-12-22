//
//  AmiiboKeysStore.swift
//  3ds2apple
//
//  0.6.5 user-supplied amiibo NFC keys: the app manages only the managed key
//  file at Documents/Amiibo/Keys/key_retail.bin (160-byte amiitool key file).
//  The user imports it from the Files app or drops it into that folder; the
//  runtime validates and loads it through zk_amiibo_set_keys_path() (format
//  checks and crypto live in the runtime - the app never parses or logs key
//  bytes, never bundles/downloads keys and never scans outside this folder).
//
//  Import is staged: the picked file is copied to a temporary incoming file in
//  the Keys folder, loaded by the runtime, and only after the runtime accepts
//  it is it installed as key_retail.bin. A bad key file therefore never
//  replaces a good one. Removing keys clears the runtime keys and deletes the
//  managed key file.
//

import Foundation

enum AmiiboKeysStore {
    /// Subfolder of Documents/Amiibo that holds the managed key file.
    static let folderName = "Keys"
    /// The one managed key file name; Runtime = 160-byte amiitool format.
    static let managedFileName = "key_retail.bin"
    /// Expected size of an amiitool retail key file (2 x 80 bytes).
    static let expectedKeyBytes = 160

    static func keysFolderURL(documents: URL) -> URL {
        AmiiboStore.folderURL(documents: documents)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    static func managedKeyURL(documents: URL) -> URL {
        keysFolderURL(documents: documents).appendingPathComponent(managedFileName)
    }

    static func managedKeyExists(documents: URL) -> Bool {
        let url = managedKeyURL(documents: documents)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && !isDirectory.boolValue
    }

    /// Size in bytes of the managed key file, if present.
    static func managedKeyBytes(documents: URL) -> Int? {
        guard managedKeyExists(documents: documents),
              let attributes = try? FileManager.default.attributesOfItem(
                atPath: managedKeyURL(documents: documents).path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.intValue
    }

    /// Writes the picked bytes to a temporary incoming file in the Keys folder.
    /// The runtime validates this file; it is only installed as key_retail.bin
    /// once the runtime accepts it.
    static func stageKeyData(_ data: Data, documents: URL) -> Result<URL, AmiiboImportError> {
        let folder = keysFolderURL(documents: documents)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failure(AmiiboImportError(message: L10n.tr("Could not create the amiibo keys folder.")))
        }
        let staged = folder.appendingPathComponent("incoming-\(UUID().uuidString).bin")
        do {
            try data.write(to: staged, options: Data.WritingOptions.atomic)
            return .success(staged)
        } catch {
            return .failure(AmiiboImportError(message: L10n.tr("Could not store the amiibo key file.")))
        }
    }

    /// Installs a runtime-accepted staged key file as key_retail.bin (atomic
    /// replace) and removes the staged copy. Returns an error message or nil.
    static func installStagedKey(_ staged: URL, documents: URL) -> String? {
        let data: Data
        do {
            data = try Data(contentsOf: staged)
        } catch {
            discardStagedKey(staged)
            return L10n.tr("Could not read the imported key file.")
        }
        let managed = managedKeyURL(documents: documents)
        do {
            try data.write(to: managed, options: Data.WritingOptions.atomic)
        } catch {
            discardStagedKey(staged)
            return L10n.tr("Could not store the amiibo key file.")
        }
        discardStagedKey(staged)
        return nil
    }

    /// Removes a temporary incoming key file (no-op when already gone).
    static func discardStagedKey(_ staged: URL) {
        try? FileManager.default.removeItem(at: staged)
    }

    /// Deletes the managed key file (used by Remove keys). A missing file is
    /// not an error.
    static func removeManagedKey(documents: URL) -> String? {
        let managed = managedKeyURL(documents: documents)
        guard FileManager.default.fileExists(atPath: managed.path) else { return nil }
        do {
            try FileManager.default.removeItem(at: managed)
            return nil
        } catch {
            return L10n.tr("Could not remove the amiibo key file.")
        }
    }
}
