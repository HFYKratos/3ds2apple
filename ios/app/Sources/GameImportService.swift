//
//  GameImportService.swift
//  3ds2apple
//
//  0.7.0 PC-free import pipeline. Everything here runs on a background queue
//  (ImportInbox owns the serial queue and the UI state machine):
//
//    prepare(sourceURL:)   validate the archive/manifest/signature/hashes into
//                          Documents/Import Here/.staging-<uuid>/ and return a
//                          confirmation preview; nothing visible changes.
//    install(prepared:)    move the validated pack to Documents/GamePacks/<TID>/
//                          (and the game data to Documents/Games/<TID>/ when the
//                          package carries a ROM) with backup + rollback, then
//                          delete the source .32a.
//    failSource(...)       move a rejected package to Import Here/failed/<name>
//                          and write <name>.error.txt.
//    removeImportedPack()  remove Documents/GamePacks/<TID>/ only (the game
//                          data, saves, save states, cheats and diagnostics stay).
//
//  No path ever deletes Documents/{data,states,Cheats,Diagnostics,Library};
//  a pack-only package never modifies Documents/Games/<TID>/; replacing game
//  data requires the confirmation shown with the preview.
//

import Foundation

/// Device paths used by the PC-free importer.
enum PortablePackagePaths {
    static var documents: URL { StorageInspector.documentsURL }
    static var importHere: URL {
        documents.appendingPathComponent(PortablePackageConstants.importHereDirectory, isDirectory: true)
    }
    static var failed: URL {
        importHere.appendingPathComponent(PortablePackageConstants.failedDirectory, isDirectory: true)
    }
    static var gamePacks: URL { DocumentsGamePacks.rootURL }
    static var games: URL { DocumentsGames.rootURL }

    static func gamePackDirectory(titleID: String) -> URL {
        DocumentsGamePacks.directoryURL(forTitleID: titleID)
    }
    static func gameDirectory(titleID: String) -> URL {
        games.appendingPathComponent(titleID.uppercased(), isDirectory: true)
    }
    static func stagingDirectory() -> URL {
        importHere.appendingPathComponent(PortablePackageConstants.stagingPrefix + UUID().uuidString,
                                          isDirectory: true)
    }
}

/// What the user confirms before an import starts. Built from the validated
/// manifest/GameInfo; never contains absolute paths or signing material.
struct GameImportPreview: Identifiable, Equatable {
    let id = UUID()
    let sourceName: String
    let titleID: String
    let displayName: String
    let productCode: String?
    let publisher: String?
    let aotVersion: Int
    let hasROM: Bool
    let romFile: String?
    let romBytes: UInt64?
    let hasUpdate: Bool
    let dlcCount: Int
    let hasCover: Bool
    let packBytes: UInt64
    let packSHA256: String
    let signatureTeamID: String
    let certificateSHA256: String
    /// Documents/Games/<TID>/ exists (valid or not): a ROM-carrying package
    /// replaces it after confirmation.
    let existingData: Bool
    /// Documents/GamePacks/<TID>/ exists: the imported pack is replaced.
    let existingPack: Bool
    /// The package carries a ROM and existing game data would be replaced.
    let replacesData: Bool
    /// The package carries no ROM: only the imported pack is updated.
    let packOnly: Bool
}

/// A validated package extracted into its staging folder, ready to install.
final class PreparedGameImport {
    let sourceURL: URL
    let sourceName: String
    let stagingRoot: URL
    let manifest: PortableBuildManifest
    let packageInfo: PackageGameInfo
    let signature: PortableSignature
    let preview: GameImportPreview
    let alreadyImported: Bool
    let packSourceURL: URL
    let gameInfoSourceURL: URL
    let romSourceURL: URL?
    let updateSourceURL: URL?
    let dlcSourceURLs: [URL]
    let coverSourceURL: URL?

    init(sourceURL: URL, sourceName: String, stagingRoot: URL,
         manifest: PortableBuildManifest, packageInfo: PackageGameInfo,
         signature: PortableSignature,
         preview: GameImportPreview, alreadyImported: Bool,
         packSourceURL: URL, gameInfoSourceURL: URL, romSourceURL: URL?,
         updateSourceURL: URL?, dlcSourceURLs: [URL], coverSourceURL: URL?) {
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.stagingRoot = stagingRoot
        self.manifest = manifest
        self.packageInfo = packageInfo
        self.signature = signature
        self.preview = preview
        self.alreadyImported = alreadyImported
        self.packSourceURL = packSourceURL
        self.gameInfoSourceURL = gameInfoSourceURL
        self.romSourceURL = romSourceURL
        self.updateSourceURL = updateSourceURL
        self.dlcSourceURLs = dlcSourceURLs
        self.coverSourceURL = coverSourceURL
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: stagingRoot)
    }
}

struct GameImportOutcome: Equatable {
    let titleID: String
    let displayName: String
    let alreadyImported: Bool
    let packOnly: Bool
    let removedSource: Bool
    let warnings: [String]
}

struct GamePackRemovalSummary: Equatable {
    let titleID: String
    let bytes: UInt64
    let bundleFallback: Bool
    let unloadedPackage: Bool
}

/// Validation, extraction, install/rollback, failure quarantine and removal.
final class GameImportService {
    static let shared = GameImportService()
    private init() {}

    /// Internal F4a entry: a signed v4 .32a sealed by DraftSealer is validated,
    /// installed and loaded through the same path as any imported package.
    func importLocalSignedPackage(_ sourceURL: URL) throws -> GameImportOutcome {
        let prepared = try prepare(sourceURL: sourceURL)
        if prepared.alreadyImported { return finishAlreadyImported(prepared) }
        return try install(prepared: prepared)
    }

    // MARK: - Prepare

    func prepare(sourceURL: URL) throws -> PreparedGameImport {
        let fileName = sourceURL.lastPathComponent
        guard sourceURL.isFileURL, sourceURL.pathExtension.lowercased() == "32a" else {
            throw GameImportError.invalidArchive("not a .32a package")
        }
        let fileManager = FileManager.default
        // Import Here must exist; the failed folder is created lazily.
        do {
            try fileManager.createDirectory(at: PortablePackagePaths.importHere, withIntermediateDirectories: true)
        } catch {
            throw GameImportError.ioError("the Import Here folder could not be created")
        }
        let staging = PortablePackagePaths.stagingDirectory()
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            throw GameImportError.ioError("the staging folder could not be created")
        }
        var keepStaging = false
        defer {
            if !keepStaging { try? fileManager.removeItem(at: staging) }
        }

        let reader: PortableArchiveReader
        do {
            reader = try PortableArchiveReader(url: sourceURL)
        } catch let error as GameImportError {
            if case .invalidArchive = error {
                // Distinguish "not a ZIP at all" for the log; user copy is the same.
                AppLog.log("[3ds2apple] pcfree: archive rejected file=%@ token=%@", fileName, error.token)
            }
            throw error
        } catch {
            throw GameImportError.invalidArchive("the archive could not be read")
        }
        guard let manifestEntry = reader.entries.first,
              manifestEntry.name == PortablePackageConstants.manifestEntry else {
            throw GameImportError.badManifest("manifest.json must be the first archive entry")
        }
        let manifestData = try reader.readEntryData(manifestEntry,
                                                    maxBytes: PortablePackageConstants.maxManifestBytes)
        let decoder = JSONDecoder()
        let probe: PortableManifestProbe
        do {
            probe = try decoder.decode(PortableManifestProbe.self, from: manifestData)
        } catch {
            throw GameImportError.badManifest("manifest.json is not valid JSON")
        }
        guard probe.format == PortablePackageConstants.format else {
            throw GameImportError.badManifest("manifest format is not 3ds2apple-build")
        }
        guard let schema = probe.schemaVersion else {
            throw GameImportError.badManifest("manifest schemaVersion is missing")
        }
        guard schema == PortablePackageConstants.schemaVersion || schema == PortablePackageConstants.schemaVersionV4 else {
            throw GameImportError.unsupportedSchema(schema)
        }
        if schema == PortablePackageConstants.schemaVersionV4 {
            guard let raw = (try? JSONSerialization.jsonObject(with: manifestData)) as? [String: Any] else {
                throw GameImportError.badManifest("manifest.json is not valid JSON")
            }
            let state = raw["state"] as? String
            if state == "draft" { throw GameImportError.draftNotSigned }
            guard state == "signed" else { throw GameImportError.invalidBuildManifest("state is missing or not signed") }
        }
        let manifest: PortableBuildManifest
        do {
            manifest = try decoder.decode(PortableBuildManifest.self, from: manifestData)
        } catch {
            if schema == PortablePackageConstants.schemaVersionV4 {
                // Classify v4 decode failures: provenance shape/enum errors are
                // invalid-provenance; other v4 structural failures are
                // invalid-build-manifest (gpu token table / fixtures).
                if let raw = (try? JSONSerialization.jsonObject(with: manifestData)) as? [String: Any] {
                    if raw["provenance"] == nil { throw GameImportError.invalidProvenance("provenance missing") }
                    guard let provObj = raw["provenance"] as? [String: Any] else { throw GameImportError.invalidProvenance("provenance is not an object") }
                    if let origin = provObj["origin"] as? String, origin != "pc", origin != "device" {
                        throw GameImportError.invalidProvenance("origin must be pc or device")
                    }
                    if (try? decoder.decode(PortableProvenance.self, from: JSONSerialization.data(withJSONObject: provObj))) == nil {
                        throw GameImportError.invalidProvenance("provenance fields invalid")
                    }
                }
                throw GameImportError.invalidBuildManifest("manifest decode failed")
            }
            throw GameImportError.badManifest("manifest.json is not a valid schema v3/v4 manifest")
        }
        if manifest.schemaVersion == PortablePackageConstants.schemaVersionV4 {
            guard let provenance = manifest.provenance else {
                throw GameImportError.invalidProvenance("provenance missing")
            }
            guard let signature = manifest.signature,
                  let signer = signature.signer,
                  let signedAt = signature.signedAt else {
                throw GameImportError.invalidBuildManifest("missing v4 signature/signer/signedAt fields")
            }
            let envelope = V4ManifestEnvelope(
                state: .signed,
                platform: manifest.platform ?? "",
                titleID: manifest.titleID,
                packSHA256: manifest.pack.sha256,
                packFile: manifest.pack.file,
                sourceLauncherPresent: manifest.sourceLauncher != nil,
                topLevelToolchainLLVM: manifest.toolchain?.llvm,
                topLevelBuildOptions: manifest.buildOptions.map { V4BuildOptionsView(optLevel: $0.optLevel ?? "", lto: $0.lto ?? false, fastMath: $0.fastMath ?? false) },
                signature: V4SignatureView(signer: signer, signedAt: signedAt, unsignedSHA256: signature.unsignedSha256))
            do { try PortableProvenanceValidator.validate(provenance: provenance, envelope: envelope) }
            catch let error as SigningError {
                if error == .invalidProvenance { throw GameImportError.invalidProvenance("provenance invalid") }
                if error == .invalidBuildManifest { throw GameImportError.invalidBuildManifest("manifest invalid") }
                throw GameImportError.invalidBuildManifest(error.token)
            } catch { throw GameImportError.invalidBuildManifest("provenance invalid") }
        }
        let appTeam = AppSigningIdentity.currentTeamID()
        try PortablePackageRules.validateManifestShape(manifest, appTeamID: appTeam)
        guard let signature = manifest.signature else {
            throw GameImportError.untrustedSignature(.unsigned)
        }

        // Entry whitelist: the archive must contain exactly the manifest's files.
        let expected = PortablePackageRules.expectedEntryNames(for: manifest)
        let actual = Set(reader.entryNames)
        if let unknown = actual.subtracting(expected).sorted().first {
            throw GameImportError.unsafeArchive("unknown archive entry \(unknown)")
        }
        if let missing = expected.subtracting(actual).sorted().first {
            throw GameImportError.missingEntry("required archive entry \(missing) is missing")
        }
        guard actual.count == expected.count else {
            throw GameImportError.unsafeArchive("the archive entry set does not match the manifest")
        }

        // Size limits, total, and free space before extracting anything.
        var total: UInt64 = 0
        for entry in reader.entries {
            let limit = PortablePackageRules.maximumBytes(forEntry: entry.name, manifest: manifest)
            guard limit > 0, entry.uncompressedSize > 0, entry.uncompressedSize <= limit else {
                throw GameImportError.unsafeArchive("archive entry \(entry.name) is outside the size limits")
            }
            guard entry.uncompressedSize <= PortablePackageConstants.maxTotalUncompressedBytes - total else {
                throw GameImportError.unsafeArchive("the package expands beyond the ZIP32 size limit")
            }
            total += entry.uncompressedSize
        }
        if let available = PortableDiskSpace.availableBytes(at: PortablePackagePaths.importHere) {
            let reserve = PortablePackageConstants.freeSpaceReserveBytes
            if total > available || available - total < reserve {
                throw GameImportError.noSpace("available=\(available) needed=\(total) reserve=\(reserve)")
            }
        }

        // Extract every entry except the manifest into the staging folder,
        // streaming with bounded memory and CSR/SHA-256 verification.
        var extracted: [String: PortableExtractedEntry] = [:]
        var urls: [String: URL] = [:]
        let stagingBase = staging.resolvingSymlinksInPath().standardizedFileURL
        for entry in reader.entries where entry.name != PortablePackageConstants.manifestEntry {
            let target = staging.appendingPathComponent(entry.name, isDirectory: false)
                .standardizedFileURL
            guard target.path.hasPrefix(stagingBase.path + "/") else {
                throw GameImportError.unsafeArchive("archive entry escapes the staging folder")
            }
            let limit = PortablePackageRules.maximumBytes(forEntry: entry.name, manifest: manifest)
            let result = try reader.extractEntry(entry,
                                                 to: target,
                                                 maxBytes: limit,
                                                 expectedUncompressed: entry.uncompressedSize)
            extracted[entry.name] = result
            urls[entry.name] = target
        }

        // Integrity against the manifest.
        let packName = PortablePackageRules.packFileName(titleID: manifest.titleID)
        guard let packResult = extracted[packName], let packURL = urls[packName] else {
            throw GameImportError.missingEntry("the GamePack entry is missing")
        }
        guard packResult.bytes == manifest.pack.bytes, packResult.sha256 == manifest.pack.sha256 else {
            throw GameImportError.hashMismatch("the GamePack bytes/SHA-256 do not match manifest.pack")
        }
        guard let gameInfoResult = extracted[PortablePackageConstants.gameInfoEntry],
              let gameInfoURL = urls[PortablePackageConstants.gameInfoEntry] else {
            throw GameImportError.missingEntry("GameInfo.json is missing")
        }
        guard let gameInfoData = try? Data(contentsOf: gameInfoURL), gameInfoData.count <= Int(PortablePackageConstants.maxGameInfoBytes) else {
            throw GameImportError.badManifest("GameInfo.json could not be read")
        }
        guard gameInfoResult.sha256 == manifest.gameInfoSha256 else {
            throw GameImportError.hashMismatch("GameInfo.json does not match manifest.gameInfoSha256")
        }
        let packageInfo: PackageGameInfo
        do {
            packageInfo = try decoder.decode(PackageGameInfo.self, from: gameInfoData)
        } catch {
            throw GameImportError.badManifest("GameInfo.json is not a valid builder manifest")
        }
        try PortablePackageRules.validatePackagedGameInfo(packageInfo, manifest: manifest)

        if let cover = manifest.coverSha256 {
            guard let coverResult = extracted[PortablePackageConstants.coverEntry],
                  coverResult.sha256 == cover else {
                throw GameImportError.hashMismatch("cover.png does not match manifest.coverSha256")
            }
        }
        if let rom = manifest.rom, rom.included, let file = rom.file {
            guard let romResult = extracted[file],
                  romResult.bytes == rom.bytes, romResult.sha256 == rom.sha256 else {
                throw GameImportError.hashMismatch("the ROM does not match manifest.rom")
            }
        }
        if let update = manifest.update {
            guard let updateResult = extracted[PortablePackageConstants.updateEntry],
                  updateResult.bytes == update.bytes, updateResult.sha256 == update.sha256 else {
                throw GameImportError.hashMismatch("update.cia does not match manifest.update")
            }
        }
        if let dlc = manifest.dlc {
            for entry in dlc {
                guard let result = extracted[entry.file],
                      result.bytes == entry.bytes, result.sha256 == entry.sha256 else {
                    throw GameImportError.hashMismatch("a DLC file does not match manifest.dlc")
                }
            }
        }

        // Mach-O + CMS + team (Tier-1) before anything is installed or loaded.
        try GamePackVerifier.verify(url: packURL,
                                    expectedSignedBytes: manifest.pack.bytes,
                                    signature: signature,
                                    appTeamID: appTeam,
                                    expectedIdentifier: manifest.schemaVersion == PortablePackageConstants.schemaVersionV4 ? (Bundle.main.bundleIdentifier ?? "") : nil)

        // Existing state.
        let titleID = manifest.titleID
        let existingDataDir = PortablePackagePaths.gameDirectory(titleID: titleID)
        let existingDataPresent = fileManager.fileExists(atPath: existingDataDir.path)
        let existingGame = DocumentsGames.scan().games.first { $0.titleID == titleID }
        let existingDataValid = existingGame != nil
            && existingGame?.romURL != nil
            && existingGame?.manifest != nil
            && existingGame?.titleID == titleID
        let packDir = PortablePackagePaths.gamePackDirectory(titleID: titleID)
        let existingPackPresent = fileManager.fileExists(atPath: packDir.path)
        let existingPackInfo = existingPackPresent
            ? DocumentsGamePacks.inspect(directory: packDir, titleID: titleID)
            : nil
        let packOnly = !(manifest.rom?.included ?? false)
        if packOnly && !existingDataValid {
            throw GameImportError.missingROM("pack-only package without valid existing game data")
        }
        var alreadyImported = false
        if let metadata = existingPackInfo?.metadata, existingPackInfo?.problem == nil,
           metadata.pack.sha256 == manifest.pack.sha256,
           metadata.pack.bytes == manifest.pack.bytes,
           metadata.signature == signature {
            if let rom = manifest.rom, rom.included {
                alreadyImported = metadata.rom == rom && existingDataPresent && existingDataValid
            } else {
                alreadyImported = true
            }
        }
        let displayName = Self.resolvedDisplayName(manifest: manifest, packageInfo: packageInfo)
        let preview = GameImportPreview(
            sourceName: fileName,
            titleID: titleID,
            displayName: displayName,
            productCode: packageInfo.productCode ?? manifest.productCode,
            publisher: packageInfo.publisher,
            aotVersion: manifest.aotVersion,
            hasROM: !packOnly,
            romFile: manifest.rom?.file,
            romBytes: manifest.rom?.bytes,
            hasUpdate: manifest.update != nil,
            dlcCount: manifest.dlc?.count ?? 0,
            hasCover: manifest.coverSha256 != nil,
            packBytes: manifest.pack.bytes,
            packSHA256: manifest.pack.sha256,
            signatureTeamID: signature.teamId,
            certificateSHA256: signature.certificateSha256,
            existingData: existingDataPresent,
            existingPack: existingPackPresent,
            replacesData: !packOnly && existingDataPresent,
            packOnly: packOnly
        )
        let prepared = PreparedGameImport(
            sourceURL: sourceURL,
            sourceName: fileName,
            stagingRoot: staging,
            manifest: manifest,
            packageInfo: packageInfo,
            signature: signature,
            preview: preview,
            alreadyImported: alreadyImported,
            packSourceURL: packURL,
            gameInfoSourceURL: gameInfoURL,
            romSourceURL: manifest.rom?.file.flatMap { urls[$0] },
            updateSourceURL: manifest.update == nil ? nil : urls[PortablePackageConstants.updateEntry],
            dlcSourceURLs: (manifest.dlc ?? []).compactMap { urls[$0.file] },
            coverSourceURL: manifest.coverSha256 == nil ? nil : urls[PortablePackageConstants.coverEntry]
        )
        keepStaging = true
        AppLog.log(
            "[3ds2apple] pcfree: validated file=%@ title=%@ packSha=%@ packBytes=%llu team=%@ cert=%@ rom=%@ update=%@ dlc=%ld packOnly=%@ alreadyImported=%@",
            fileName,
            titleID,
            manifest.pack.sha256,
            manifest.pack.bytes,
            signature.teamId,
            String(signature.certificateSha256.prefix(12)),
            packOnly ? "no" : (manifest.rom?.file ?? "yes"),
            manifest.update == nil ? "no" : "yes",
            manifest.dlc?.count ?? 0,
            packOnly ? "1" : "0",
            alreadyImported ? "1" : "0"
        )
        return prepared
    }

    // MARK: - Already imported (idempotent)

    /// A package whose signed pack + payload are already installed is not
    /// imported again: the staging copy is dropped and the source .32a removed.
    func finishAlreadyImported(_ prepared: PreparedGameImport) -> GameImportOutcome {
        prepared.cleanup()
        let removed = removeSource(prepared.sourceURL)
        var warnings: [String] = []
        if !removed { warnings.append("the source package could not be removed from Import Here") }
        AppLog.log("[3ds2apple] pcfree: already imported title=%@ packSha=%@ source=%@",
                   prepared.manifest.titleID, prepared.manifest.pack.sha256, prepared.sourceName)
        return GameImportOutcome(titleID: prepared.manifest.titleID,
                                 displayName: prepared.preview.displayName,
                                 alreadyImported: true,
                                 packOnly: prepared.preview.packOnly,
                                 removedSource: removed,
                                 warnings: warnings)
    }

    // MARK: - Install

    func install(prepared: PreparedGameImport) throws -> GameImportOutcome {
        if prepared.alreadyImported { return finishAlreadyImported(prepared) }
        let fm = FileManager.default
        let manifest = prepared.manifest
        let titleID = manifest.titleID
        let packName = PortablePackageRules.packFileName(titleID: titleID)
        let packOnly = prepared.preview.packOnly
        var warnings: [String] = []

        // Re-check the pack-only precondition (Files app could have removed the
        // game data between validation and confirmation).
        if packOnly {
            let existing = DocumentsGames.scan().games.first { $0.titleID == titleID }
            let valid = existing != nil && existing?.romURL != nil && existing?.manifest != nil
            guard valid else {
                prepared.cleanup()
                throw GameImportError.missingROM("existing game data disappeared before install")
            }
        }

        let staging = prepared.stagingRoot
        let packStageParent = staging.appendingPathComponent("install-GamePacks", isDirectory: true)
        let packStageDir = packStageParent.appendingPathComponent(titleID, isDirectory: true)
        let dataStageParent = staging.appendingPathComponent("install-Games", isDirectory: true)
        let dataStageDir = dataStageParent.appendingPathComponent(titleID, isDirectory: true)
        do {
            try fm.createDirectory(at: packStageDir, withIntermediateDirectories: true)
            try fm.moveItem(at: prepared.packSourceURL, to: packStageDir.appendingPathComponent(packName))
            let metadata = InstalledPackMetadata(
                schemaVersion: PortablePackageConstants.packMetadataSchemaVersion,
                titleID: titleID,
                displayName: prepared.preview.displayName,
                aotVersion: manifest.aotVersion,
                pack: InstalledPackRef(file: packName,
                                       bytes: manifest.pack.bytes,
                                       sha256: manifest.pack.sha256,
                                       abiVersion: manifest.pack.abiVersion),
                signature: prepared.signature,
                gameInfoSha256: manifest.gameInfoSha256,
                rom: manifest.rom,
                update: manifest.update,
                dlc: manifest.dlc,
                origin: InstalledPackOrigin(fileName: prepared.sourceName,
                                            importedAt: Self.iso8601(Date())),
                state: manifest.state,
                provenance: manifest.provenance
            )
            try Self.writeJSON(metadata, to: packStageDir.appendingPathComponent(PortablePackageConstants.packMetadataFileName))
            if !packOnly {
                try fm.createDirectory(at: dataStageDir, withIntermediateDirectories: true)
                if let romSource = prepared.romSourceURL, let romFile = manifest.rom?.file {
                    try fm.moveItem(at: romSource, to: dataStageDir.appendingPathComponent(romFile))
                }
                if let updateSource = prepared.updateSourceURL {
                    try fm.moveItem(at: updateSource, to: dataStageDir.appendingPathComponent(PortablePackageConstants.updateEntry))
                }
                if let dlc = manifest.dlc, !dlc.isEmpty {
                    let dlcDir = dataStageDir.appendingPathComponent(PortablePackageConstants.dlcDirectory, isDirectory: true)
                    try fm.createDirectory(at: dlcDir, withIntermediateDirectories: true)
                    for (index, entry) in dlc.enumerated() where index < prepared.dlcSourceURLs.count {
                        try fm.moveItem(at: prepared.dlcSourceURLs[index],
                                        to: dlcDir.appendingPathComponent(URL(fileURLWithPath: entry.file).lastPathComponent))
                    }
                }
                if let coverSource = prepared.coverSourceURL {
                    try fm.moveItem(at: coverSource, to: dataStageDir.appendingPathComponent(PortablePackageConstants.coverEntry))
                }
                let gameInfoData = try Self.makePushedGameInfoData(prepared: prepared)
                try AtomicFileWriter.write(gameInfoData, to: dataStageDir.appendingPathComponent(PortablePackageConstants.gameInfoEntry))
            }
        } catch {
            prepared.cleanup()
            if let importError = error as? GameImportError { throw importError }
            throw GameImportError.ioError("the validated files could not be staged for install")
        }

        // A loaded pack must not stay mapped while its files are replaced.
        let unloaded = AOTPackageLoader.shared.unloadPackage(titleID: titleID)
        if unloaded {
            AppLog.log("[3ds2apple] pcfree: unloaded the cached GamePack of %@ before replacing it", titleID)
        }

        let packTarget = PortablePackagePaths.gamePackDirectory(titleID: titleID)
        let gameTarget = PortablePackagePaths.gameDirectory(titleID: titleID)
        let gamesRoot = PortablePackagePaths.games
        let gamePacksRoot = PortablePackagePaths.gamePacks
        let backupID = UUID().uuidString
        let packBackupRoot = gamePacksRoot.appendingPathComponent(".backup-\(backupID)", isDirectory: true)
        let gamesBackupRoot = gamesRoot.appendingPathComponent(".backup-\(backupID)", isDirectory: true)
        var movedPackBackup = false
        var movedGamesBackup = false
        var placedPack = false
        var placedGames = false
        do {
            try fm.createDirectory(at: gamePacksRoot, withIntermediateDirectories: true)
            if fm.fileExists(atPath: packTarget.path) {
                try fm.createDirectory(at: packBackupRoot, withIntermediateDirectories: true)
                try fm.moveItem(at: packTarget, to: packBackupRoot.appendingPathComponent(titleID))
                movedPackBackup = true
            }
            try fm.moveItem(at: packStageDir, to: packTarget)
            placedPack = true
            if !packOnly {
                try fm.createDirectory(at: gamesRoot, withIntermediateDirectories: true)
                if fm.fileExists(atPath: gameTarget.path) {
                    try fm.createDirectory(at: gamesBackupRoot, withIntermediateDirectories: true)
                    try fm.moveItem(at: gameTarget, to: gamesBackupRoot.appendingPathComponent(titleID))
                    movedGamesBackup = true
                }
                try fm.moveItem(at: dataStageDir, to: gameTarget)
                placedGames = true
            }
        } catch {
            // Roll back: remove whatever was placed and restore the backups.
            if placedGames { try? fm.removeItem(at: gameTarget) }
            if movedGamesBackup {
                let backup = gamesBackupRoot.appendingPathComponent(titleID)
                if fm.fileExists(atPath: backup.path) { try? fm.moveItem(at: backup, to: gameTarget) }
            }
            if placedPack { try? fm.removeItem(at: packTarget) }
            if movedPackBackup {
                let backup = packBackupRoot.appendingPathComponent(titleID)
                if fm.fileExists(atPath: backup.path) { try? fm.moveItem(at: backup, to: packTarget) }
            }
            try? fm.removeItem(at: packBackupRoot)
            try? fm.removeItem(at: gamesBackupRoot)
            prepared.cleanup()
            throw GameImportError.ioError("the package could not be installed; the previous files were restored")
        }
        // Success: drop backups, staging leftovers and the source package.
        try? fm.removeItem(at: packBackupRoot)
        try? fm.removeItem(at: gamesBackupRoot)
        prepared.cleanup()
        let removedSource = removeSource(prepared.sourceURL)
        if !removedSource { warnings.append("the source package could not be removed from Import Here") }
        if packOnly {
            AppLog.log("[3ds2apple] pcfree: pack-only package: Documents/Games/%@ was left untouched (update/DLC entries in a pack-only package are not installed)", titleID)
        }
        AppLog.log(
            "[3ds2apple] pcfree: imported title=%@ mode=%@ packSha=%@ team=%@ source=%@ removedSource=%@",
            titleID,
            packOnly ? "pack-only" : "full",
            manifest.pack.sha256,
            prepared.preview.signatureTeamID,
            prepared.sourceName,
            removedSource ? "1" : "0"
        )
        if manifest.schemaVersion == PortablePackageConstants.schemaVersionV4,
           let unsignedSha = manifest.signature?.unsignedSha256 {
            _ = ExportHereService.cleanupIfImported(titleID: titleID, unsignedSha256: unsignedSha)
        }
        return GameImportOutcome(titleID: titleID,
                                 displayName: prepared.preview.displayName,
                                 alreadyImported: false,
                                 packOnly: packOnly,
                                 removedSource: removedSource,
                                 warnings: warnings)
    }

    // MARK: - Failure quarantine

    /// Moves a rejected package out of Import Here into Import Here/failed/ and
    /// writes <name>.error.txt next to it (error code + short localized reason).
    /// Returns the destination URL, or nil when the file could not be moved.
    @discardableResult
    func failSource(_ sourceURL: URL, error: GameImportError) -> URL? {
        let fm = FileManager.default
        let failedDir = PortablePackagePaths.failed
        try? fm.createDirectory(at: failedDir, withIntermediateDirectories: true)
        let base = sourceURL.lastPathComponent
        let destination = Self.uniqueDestination(in: failedDir, name: base)
        var moved = false
        if fm.fileExists(atPath: sourceURL.path) {
            do {
                try fm.moveItem(at: sourceURL, to: destination)
                moved = true
            } catch {
                // Different volume/permission: copy + remove.
                do {
                    try fm.copyItem(at: sourceURL, to: destination)
                    try? fm.removeItem(at: sourceURL)
                    moved = true
                } catch {
                    moved = false
                }
            }
        }
        if moved {
            let text = [
                "file: \(base)",
                "error: pcfree: \(error.token)",
                "message: \(error.userMessage)",
                "time: \(Self.iso8601(Date()))",
                ""
            ].joined(separator: "\n")
            try? text.write(to: destination.appendingPathExtension("error.txt"),
                            atomically: true, encoding: .utf8)
            AppLog.log("[3ds2apple] pcfree: failed file=%@ token=%@ detail=%@ -> failed/",
                       base, error.token, error.logDetail)
        } else {
            AppLog.log("[3ds2apple] pcfree: rejected file=%@ token=%@ detail=%@ (could not move it to failed/)",
                       base, error.token, error.logDetail)
        }
        return moved ? destination : nil
    }

    // MARK: - Removal (imported GamePack only)

    /// Removes Documents/GamePacks/<TID>/ and unloads the cached pack. The game
    /// data in Documents/Games/<TID>/, saves, save states, cheats, diagnostics
    /// and library records are never touched. Callers must ensure no game is
    /// running (the home page only offers removal while the runtime is idle).
    func removeImportedPack(titleID: String) throws -> GamePackRemovalSummary {
        let normalized = titleID.uppercased()
        guard PortablePackageRules.isBaseTitleID(normalized) else {
            throw GameImportError.titleMismatch("not a base title ID")
        }
        let directory = PortablePackagePaths.gamePackDirectory(titleID: normalized)
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else {
            throw GameImportError.missingEntry("no imported GamePack exists for the title")
        }
        let bytes = Self.directorySize(directory)
        let unloaded = AOTPackageLoader.shared.unloadPackage(titleID: normalized)
        do {
            try fm.removeItem(at: directory)
        } catch {
            throw GameImportError.ioError("the imported GamePack folder could not be removed")
        }
        let bundleFallback = GameCatalog.bundled.games.contains { $0.titleID == normalized }
        AppLog.log(
            "[3ds2apple] pcfree: removed imported GamePack title=%@ bytes=%llu unloaded=%@ bundleFallback=%@ dataPreserved=1",
            normalized,
            bytes,
            unloaded ? "1" : "0",
            bundleFallback ? "1" : "0"
        )
        return GamePackRemovalSummary(titleID: normalized,
                                      bytes: bytes,
                                      bundleFallback: bundleFallback,
                                      unloadedPackage: unloaded)
    }

    // MARK: - Generated pushed GameInfo.json

    /// Builds the Documents/Games/<TID>/GameInfo.json in the launcher-pushed
    /// schema 1 format the app already parses (InstalledGame/GameLibrary). The
    /// packaged builder GameInfo.json is NOT copied: it has a different shape
    /// (packFile/romFile/coverPath) and would lose the cover/hash records.
    private static func makePushedGameInfoData(prepared: PreparedGameImport) throws -> Data {
        let manifest = prepared.manifest
        let info = prepared.packageInfo
        let titleID = manifest.titleID
        let packName = PortablePackageRules.packFileName(titleID: titleID)
        let displayName = prepared.preview.displayName
        var romRecord: GameFileInfo?
        if let rom = manifest.rom, rom.included, let file = rom.file, let bytes = rom.bytes, let sha = rom.sha256 {
            // Launcher convention: multi-GB ROMs omit the optional hash so the
            // app does not re-hash them at every launch; pack.json records it.
            romRecord = GameFileInfo(file: file,
                                     size: bytes,
                                     sha256: bytes >= PortablePackageConstants.streamingROMHashThreshold ? nil : sha)
        }
        let updateRecord = manifest.update.map { entry in
            GameUpdateInfo(file: entry.file, titleID: entry.titleID, version: entry.version,
                           bytes: entry.bytes, sha256: entry.sha256)
        }
        let dlcRecords = manifest.dlc?.map { entry in
            GameDLCInfo(file: entry.file, titleID: entry.titleID, version: entry.version,
                        size: entry.bytes, sha256: entry.sha256, contentCount: entry.contentCount)
        }
        let cover = manifest.coverSha256 != nil ? PortablePackageConstants.coverEntry : nil
        let gameInfo = GameInfo(
            schemaVersion: 1,
            titleID: titleID,
            displayName: displayName,
            productCode: info.productCode ?? manifest.productCode,
            displayNames: info.displayNames,
            publisher: info.publisher,
            region: info.region,
            aot: true,
            aotVersion: manifest.aotVersion,
            packABIVersion: PortablePackageConstants.packABIVersion,
            registrationSymbol: PortablePackageConstants.defaultRegistrationSymbol,
            saveNamespace: titleID,
            pack: GameFileInfo(file: "GamePacks/\(titleID)/\(packName)",
                               size: manifest.pack.bytes,
                               sha256: manifest.pack.sha256),
            rom: romRecord,
            dlc: dlcRecords,
            update: updateRecord,
            cover: cover,
            launcherVersion: "3ds2apple-ios/0.7.0",
            pushedAt: iso8601(Date()),
            notes: info.notes
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(gameInfo)
        data.append(0x0A)
        return data
    }

    // MARK: - Helpers

    private static func resolvedDisplayName(manifest: PortableBuildManifest,
                                            packageInfo: PackageGameInfo) -> String {
        if let preferred = packageInfo.preferredDisplayName(), !preferred.isEmpty { return preferred }
        let trimmed = manifest.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? manifest.titleID : trimmed
    }

    private static func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(value)
        data.append(0x0A)
        try AtomicFileWriter.write(data, to: url)
    }

    @discardableResult
    private func removeSource(_ url: URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return true }
        do {
            try fm.removeItem(at: url)
            return true
        } catch {
            AppLog.log("[3ds2apple] pcfree: could not remove the imported source package")
            return false
        }
    }

    private static func uniqueDestination(in directory: URL, name: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(name)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        let stamp = Int(Date().timeIntervalSince1970)
        for index in 0..<100 {
            let suffix = index == 0 ? "-\(stamp)" : "-\(stamp)-\(index)"
            let unique = ext.isEmpty ? base + suffix : base + suffix + "." + ext
            candidate = directory.appendingPathComponent(unique)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return directory.appendingPathComponent(base + "-\(UUID().uuidString)" + (ext.isEmpty ? "" : "." + ext))
    }

    private static func directorySize(_ url: URL) -> UInt64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var bytes: UInt64 = 0
        for case let item as URL in enumerator {
            guard let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            bytes += UInt64(max(values.fileSize ?? 0, 0))
        }
        return bytes
    }

    static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
