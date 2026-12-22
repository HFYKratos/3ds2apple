//
//  TestSuite.swift
//  Amiibo store unit tests: file names, list/import, pre-write backups, restore,
//  removal and the runtime status JSON parser.
//

import Foundation

func runAmiiboStoreTests() {

    // MARK: Names and listing

    tests.test("sanitizedName: ASCII-only stem, .bin suffix, empty fallback and 64-char cap") {
        tests.expectEqual(AmiiboStore.sanitizedName("My Tag (1).bin"), "MyTag1.bin")
        tests.expectEqual(AmiiboStore.sanitizedName("/tmp/路径/hero-amiibo.BIN"), "hero-amiibo.bin")
        tests.expectEqual(AmiiboStore.sanitizedName("!!!.bin"), "amiibo.bin")
        let long = String(repeating: "a", count: 100) + ".bin"
        let shortened = AmiiboStore.sanitizedName(long)
        tests.expectEqual(shortened.count, 68, "64-char stem + .bin")
        tests.expect(shortened.hasSuffix(".bin"))
    }

    tests.test("availableFiles: top-level .bin only, sorted, backups and other files hidden") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "zeta.bin", seed: 1, documents: documents)
        AmiiboFixtures.writeWorking(named: "alpha.bin", seed: 2, documents: documents)
        AmiiboFixtures.writeBackup(named: "zeta.bin", seed: 1, documents: documents)
        try? Data([1, 2, 3]).write(to: AmiiboFixtures.amiiboFolder(documents).appendingPathComponent("notes.txt"))
        let files = AmiiboStore.availableFiles(documents: documents)
        tests.expectEqual(files.map(\.name), ["alpha.bin", "zeta.bin"])
        tests.expect(files.first?.bytes == AmiiboFixtures.expectedBytes)
        tests.expect(AmiiboStore.currentFile(documents: documents)?.name == "alpha.bin")
        tests.expectEqual(AmiiboStore.backupExists(named: "zeta.bin", documents: documents), true)
        tests.expectEqual(AmiiboStore.backupExists(named: "alpha.bin", documents: documents), false)
    }

    tests.test("file/contains: only safe .bin names inside Documents/Amiibo") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "tag.bin", seed: 1, documents: documents)
        AmiiboFixtures.writeWorking(named: "other.bin", seed: 2, documents: documents)
        tests.expect(AmiiboStore.file(named: "tag.bin", documents: documents)?.name == "tag.bin")
        tests.expect(AmiiboStore.file(named: "missing.bin", documents: documents) == nil)
        tests.expect(AmiiboStore.file(named: "../tag.bin", documents: documents) == nil)
        tests.expect(AmiiboStore.file(named: "tag.txt", documents: documents) == nil)
        let tagURL = AmiiboFixtures.amiiboFolder(documents).appendingPathComponent("tag.bin")
        let outside = documents.appendingPathComponent("tag.bin")
        try? AmiiboFixtures.dump(seed: 1).write(to: outside, options: .atomic)
        tests.expect(AmiiboStore.contains(url: tagURL, documents: documents))
        tests.expect(!AmiiboStore.contains(url: outside, documents: documents))
        tests.expect(!AmiiboStore.contains(url: tagURL.deletingLastPathComponent().appendingPathComponent("tag.txt"),
                                           documents: documents))
    }

    // MARK: Import

    tests.test("importFile: copies a 540-byte dump under its sanitized name and keeps other dumps") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "other.bin", seed: 3, documents: documents)
        let picked = documents.appendingPathComponent("picked", isDirectory: true)
        try? FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let source = picked.appendingPathComponent("My Tag!.bin")
        try? AmiiboFixtures.dump(seed: 9).write(to: source, options: .atomic)
        guard case .success(let file) = AmiiboStore.importFile(from: source, documents: documents) else {
            return tests.fail("a 540-byte dump should import")
        }
        tests.expectEqual(file.name, "MyTag.bin")
        tests.expectEqual(file.bytes, 540)
        tests.expectEqual(AmiiboFixtures.bytes(at: file.url), AmiiboFixtures.dump(seed: 9))
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).map(\.name), ["MyTag.bin", "other.bin"])
    }

    tests.test("importFile: rejects empty, wrong-size, oversized and unreadable files") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        let picked = documents.appendingPathComponent("picked", isDirectory: true)
        try? FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        for count in [0, 539, 541, 5000] {
            let source = picked.appendingPathComponent("bad-\(count).bin")
            try? AmiiboFixtures.dump(seed: 1, count: count).write(to: source, options: .atomic)
            guard case .failure(let error) = AmiiboStore.importFile(from: source, documents: documents) else {
                tests.fail("\(count) bytes should be refused"); continue
            }
            tests.expect(error.message.contains("540-byte"), "\(count): \(error.message)")
        }
        guard case .failure(let missing) = AmiiboStore.importFile(from: picked.appendingPathComponent("nope.bin"),
                                                                  documents: documents) else {
            return tests.fail("a missing source should fail")
        }
        tests.expect(missing.message.contains("could not be read"), missing.message)
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).count, 0)
    }

    tests.test("importFile: re-importing a name refreshes its existing backup to the new bytes") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "tag.bin", seed: 1, documents: documents)
        guard case .success(let backup) = AmiiboStore.ensureBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("initial backup should be created")
        }
        tests.expectEqual(AmiiboFixtures.bytes(at: backup.url), AmiiboFixtures.dump(seed: 1))
        let picked = documents.appendingPathComponent("picked", isDirectory: true)
        try? FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let source = picked.appendingPathComponent("tag.bin")
        try? AmiiboFixtures.dump(seed: 5).write(to: source, options: .atomic)
        guard case .success(_) = AmiiboStore.importFile(from: source, documents: documents) else {
            return tests.fail("re-import should succeed")
        }
        guard let backupURL = AmiiboStore.backupURL(named: "tag.bin", documents: documents) else {
            return tests.fail("backup URL should resolve")
        }
        tests.expectEqual(AmiiboFixtures.bytes(at: backupURL), AmiiboFixtures.dump(seed: 5),
                          "the backup is refreshed to the newly imported original")
        tests.expectEqual(AmiiboFixtures.bytes(at: AmiiboFixtures.amiiboFolder(documents).appendingPathComponent("tag.bin")),
                          AmiiboFixtures.dump(seed: 5))
    }

    // MARK: Backups and restore

    tests.test("ensureBackup: copies the dump under Backups/, never overwrites, and stays out of the list") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "tag.bin", seed: 11, documents: documents)
        guard case .success(let first) = AmiiboStore.ensureBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("backup should be created")
        }
        tests.expectEqual(first.name, "tag.bin")
        tests.expectEqual(first.bytes, 540)
        tests.expectEqual(first.url.deletingLastPathComponent().lastPathComponent, "Backups")
        tests.expectEqual(AmiiboFixtures.bytes(at: first.url), AmiiboFixtures.dump(seed: 11))
        tests.expectEqual(AmiiboFixtures.bytes(at: AmiiboFixtures.amiiboFolder(documents).appendingPathComponent("tag.bin")),
                          AmiiboFixtures.dump(seed: 11), "the working dump is not modified")
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).map(\.name), ["tag.bin"])
        // A later load or write must not replace the pre-write backup.
        AmiiboFixtures.writeWorking(named: "tag.bin", seed: 22, documents: documents)
        guard case .success(let second) = AmiiboStore.ensureBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("second ensureBackup should succeed")
        }
        tests.expectEqual(AmiiboFixtures.bytes(at: second.url), AmiiboFixtures.dump(seed: 11),
                          "an existing backup is never overwritten")
    }

    tests.test("ensureBackup: missing or wrong-size working dump fails without creating a backup") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        guard case .failure(let missing) = AmiiboStore.ensureBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("a missing dump should fail")
        }
        tests.expect(missing.message.contains("missing"), missing.message)
        AmiiboFixtures.writeWorking(named: "short.bin", seed: 1, count: 100, documents: documents)
        guard case .failure(let short) = AmiiboStore.ensureBackup(named: "short.bin", documents: documents) else {
            return tests.fail("a wrong-size dump should fail")
        }
        tests.expect(short.message.contains("540-byte"), short.message)
        tests.expectEqual(AmiiboStore.backupExists(named: "short.bin", documents: documents), false)
        tests.expectEqual(AmiiboStore.backupExists(named: "tag.bin", documents: documents), false)
    }

    tests.test("restoreBackup: replaces the working dump with the backup and keeps the backup") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        let workingURL = AmiiboFixtures.writeWorking(named: "tag.bin", seed: 31, documents: documents)
        guard case .success(_) = AmiiboStore.ensureBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("backup should be created")
        }
        try? AmiiboFixtures.dump(seed: 99).write(to: workingURL, options: .atomic)
        guard case .success(let restored) = AmiiboStore.restoreBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("restore should succeed")
        }
        tests.expectEqual(restored.name, "tag.bin")
        tests.expectEqual(restored.bytes, 540)
        tests.expectEqual(AmiiboFixtures.bytes(at: workingURL), AmiiboFixtures.dump(seed: 31))
        guard let backupURL = AmiiboStore.backupURL(named: "tag.bin", documents: documents) else {
            return tests.fail("backup URL should resolve")
        }
        tests.expectEqual(AmiiboFixtures.bytes(at: backupURL), AmiiboFixtures.dump(seed: 31),
                          "the backup stays for a later restore")
        // A second restore still brings the original back after another write.
        try? AmiiboFixtures.dump(seed: 77).write(to: workingURL, options: .atomic)
        guard case .success(_) = AmiiboStore.restoreBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("second restore should succeed")
        }
        tests.expectEqual(AmiiboFixtures.bytes(at: workingURL), AmiiboFixtures.dump(seed: 31))
    }

    tests.test("restoreBackup: missing or wrong-size backup fails and leaves the working dump intact") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        let workingURL = AmiiboFixtures.writeWorking(named: "tag.bin", seed: 41, documents: documents)
        guard case .failure(let missing) = AmiiboStore.restoreBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("a missing backup should fail")
        }
        tests.expect(missing.message.contains("backup"), missing.message)
        tests.expectEqual(AmiiboFixtures.bytes(at: workingURL), AmiiboFixtures.dump(seed: 41))
        AmiiboFixtures.writeBackup(named: "tag.bin", seed: 7, count: 100, documents: documents)
        guard case .failure(let wrongSize) = AmiiboStore.restoreBackup(named: "tag.bin", documents: documents) else {
            return tests.fail("a wrong-size backup should fail")
        }
        tests.expect(wrongSize.message.contains("540-byte"), wrongSize.message)
        tests.expectEqual(AmiiboFixtures.bytes(at: workingURL), AmiiboFixtures.dump(seed: 41))
    }

    tests.test("removeFile/removeBackup: each removes only its own file and tolerates missing ones") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        AmiiboFixtures.writeWorking(named: "a.bin", seed: 1, documents: documents)
        AmiiboFixtures.writeWorking(named: "b.bin", seed: 2, documents: documents)
        guard case .success(_) = AmiiboStore.ensureBackup(named: "a.bin", documents: documents) else {
            return tests.fail("backup should be created")
        }
        tests.expect(AmiiboStore.removeFile(named: "a.bin", documents: documents) == nil)
        tests.expect(AmiiboStore.file(named: "a.bin", documents: documents) == nil)
        tests.expectEqual(AmiiboStore.backupExists(named: "a.bin", documents: documents), true)
        tests.expect(AmiiboStore.file(named: "b.bin", documents: documents) != nil)
        tests.expect(AmiiboStore.removeFile(named: "a.bin", documents: documents) == nil)
        tests.expect(AmiiboStore.removeBackup(named: "a.bin", documents: documents) == nil)
        tests.expectEqual(AmiiboStore.backupExists(named: "a.bin", documents: documents), false)
        tests.expect(AmiiboStore.removeBackup(named: "missing.bin", documents: documents) == nil)
        tests.expect(AmiiboStore.removeFile(named: "missing.bin", documents: documents) == nil)
    }

    // MARK: Runtime status JSON

    tests.test("AmiiboRuntimeStatus.parse: decodes the runtime status fields and tolerates 0/1 flags") {
        let json = "{\"loaded\":true,\"source\":\"/docs/Amiibo/tag.bin\",\"mode\":\"retail-read-only\",\"read_only\":1,\"uid\":\"0123456789AB\",\"name\":\"Hero\",\"amiibo_initialized\":true,\"appdata_initialized\":0,\"app_area_id\":0,\"application_id\":270532608,\"write_counter\":3,\"application_write_counter\":2,\"write_date\":\"2026-12-21\",\"persisted\":true,\"writes\":3,\"last_write\":\"failed\",\"last_write_error\":\"disk full\"}"
        let status = AmiiboRuntimeStatus.parse(json)
        tests.expect(status.loaded)
        tests.expectEqual(status.mode, "retail-read-only")
        tests.expect(status.readOnly)
        tests.expectEqual(status.uid, "0123456789AB")
        tests.expectEqual(status.name, "Hero")
        tests.expectEqual(status.appAreaInitialized, false)
        tests.expect(status.applicationID == 270532608)
        tests.expect(status.writeCounter == 3)
        tests.expectEqual(status.writeDate, "2026-12-21")
        tests.expect(status.persisted)
        tests.expect(status.writes == 3)
        tests.expectEqual(status.lastWrite, "failed")
        tests.expectEqual(status.lastWriteError, "disk full")
    }

    tests.test("AmiiboRuntimeStatus.parse: empty, invalid and partial JSON are safe") {
        tests.expectEqual(AmiiboRuntimeStatus.parse("{}"), .empty)
        tests.expectEqual(AmiiboRuntimeStatus.parse(""), .empty)
        tests.expectEqual(AmiiboRuntimeStatus.parse("not json"), .empty)
        let minimal = AmiiboRuntimeStatus.parse("{\"loaded\":1,\"name\":\"\",\"read_only\":false,\"last_write\":\"skipped\"}")
        tests.expect(minimal.loaded)
        tests.expect(minimal.name == nil, "an empty name is treated as absent")
        tests.expect(!minimal.readOnly)
        tests.expectEqual(minimal.lastWrite, "skipped")
        let numeric = AmiiboRuntimeStatus.parse("{\"loaded\":true,\"write_counter\":\"7\",\"writes\":0}")
        tests.expect(numeric.writeCounter == 7)
        tests.expect(numeric.writes == 0)
        tests.expect(!numeric.persisted)
    }

    // MARK: User-supplied keys (0.6.5)

    tests.test("AmiiboRuntimeStatus.parse: keys fields with a tag, without a tag and with a key error") {
        let withKeys = AmiiboRuntimeStatus.parse("{\"loaded\":true,\"mode\":\"retail-encrypted\",\"read_only\":false,\"uid\":\"0A0B0C850E0F10\",\"name\":\"QA-TILT-06\",\"keys_loaded\":true,\"encrypted_rw\":true,\"keys_error\":null}")
        tests.expect(withKeys.loaded)
        tests.expectEqual(withKeys.mode, "retail-encrypted")
        tests.expect(!withKeys.readOnly)
        tests.expect(withKeys.keysLoaded)
        tests.expect(withKeys.encryptedRW)
        tests.expect(withKeys.keysError == nil)
        tests.expectEqual(withKeys.uid, "0A0B0C850E0F10")

        // No tag: the runtime still returns an object carrying the keys state.
        let noTag = AmiiboRuntimeStatus.parse("{\"loaded\":false,\"keys_loaded\":true,\"encrypted_rw\":true,\"keys_error\":null}")
        tests.expect(!noTag.loaded)
        tests.expect(noTag.keysLoaded)
        tests.expect(noTag.encryptedRW)
        tests.expect(noTag.keysError == nil)
        tests.expect(noTag.name == nil && noTag.uid == nil)

        let failed = AmiiboRuntimeStatus.parse("{\"loaded\":false,\"keys_loaded\":false,\"encrypted_rw\":false,\"keys_error\":\"not a 160-byte amiitool retail key file\"}")
        tests.expect(!failed.loaded && !failed.keysLoaded && !failed.encryptedRW)
        tests.expectEqual(failed.keysError, "not a 160-byte amiitool retail key file")

        // The 0.6.4 payload without keys fields keeps the defaults (none loaded).
        let legacy = AmiiboRuntimeStatus.parse("{\"loaded\":true,\"mode\":\"plain\",\"read_only\":false}")
        tests.expect(legacy.loaded && !legacy.keysLoaded && !legacy.encryptedRW && legacy.keysError == nil)
        tests.expectEqual(AmiiboRuntimeStatus.parse("{}"), .empty)
    }

    tests.test("AmiiboKeysStore: managed key path, staged import, install and remove") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        let expected = Array(repeating: UInt8(0x5A), count: AmiiboKeysStore.expectedKeyBytes)
        let keyData = Data(expected)

        tests.expectEqual(AmiiboKeysStore.expectedKeyBytes, 160)
        tests.expectEqual(AmiiboKeysStore.managedFileName, "key_retail.bin")
        tests.expectEqual(AmiiboKeysStore.managedKeyURL(documents: documents).path,
                          AmiiboFixtures.amiiboFolder(documents).appendingPathComponent("Keys").appendingPathComponent("key_retail.bin").path)
        tests.expect(!AmiiboKeysStore.managedKeyExists(documents: documents))
        tests.expect(AmiiboKeysStore.managedKeyBytes(documents: documents) == nil)

        // Staging writes a temporary incoming file; it is not the managed key yet.
        let staged: URL
        switch AmiiboKeysStore.stageKeyData(keyData, documents: documents) {
        case .failure(let error): return tests.fail("staging failed: \(error.message)")
        case .success(let url): staged = url
        }
        tests.expect(FileManager.default.fileExists(atPath: staged.path))
        tests.expectEqual(staged.deletingLastPathComponent().lastPathComponent, "Keys")
        tests.expect(!AmiiboKeysStore.managedKeyExists(documents: documents))

        // Installing moves the accepted bytes into key_retail.bin and removes the stage.
        tests.expect(AmiiboKeysStore.installStagedKey(staged, documents: documents) == nil)
        tests.expect(AmiiboKeysStore.managedKeyExists(documents: documents))
        tests.expectEqual(AmiiboKeysStore.managedKeyBytes(documents: documents), 160)
        tests.expect(AmiiboFixtures.bytes(at: AmiiboKeysStore.managedKeyURL(documents: documents)) == keyData)
        tests.expect(!FileManager.default.fileExists(atPath: staged.path))

        // Removing deletes the managed key; a second remove is a no-op.
        tests.expect(AmiiboKeysStore.removeManagedKey(documents: documents) == nil)
        tests.expect(!AmiiboKeysStore.managedKeyExists(documents: documents))
        tests.expect(AmiiboKeysStore.removeManagedKey(documents: documents) == nil)
    }

    tests.test("AmiiboKeysStore: a missing staged file fails install without touching the managed key") {
        let documents = AmiiboFixtures.makeDocuments()
        defer { AmiiboFixtures.cleanUp(documents) }
        let oldKey = Data(Array(repeating: UInt8(0x11), count: AmiiboKeysStore.expectedKeyBytes))
        let oldStaged: URL
        switch AmiiboKeysStore.stageKeyData(oldKey, documents: documents) {
        case .failure(let error): return tests.fail("staging old key failed: \(error.message)")
        case .success(let url): oldStaged = url
        }
        tests.expect(AmiiboKeysStore.installStagedKey(oldStaged, documents: documents) == nil)
        let managed = AmiiboKeysStore.managedKeyURL(documents: documents)
        tests.expect(AmiiboFixtures.bytes(at: managed) == oldKey)

        // A staged file that vanished before install must not replace the old key.
        let missingStage = AmiiboKeysStore.keysFolderURL(documents: documents)
            .appendingPathComponent("incoming-missing.bin")
        let error = AmiiboKeysStore.installStagedKey(missingStage, documents: documents)
        tests.expect(error != nil)
        tests.expect(AmiiboFixtures.bytes(at: managed) == oldKey, "the previous key file stays in place")
        tests.expectEqual(AmiiboKeysStore.managedKeyBytes(documents: documents), 160)
    }
}