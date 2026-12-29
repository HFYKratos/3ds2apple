//
//  ImportInbox.swift
//  3ds2apple
//
//  App-target side of the 0.7.0 PC-free import entry points:
//
//  - Documents/Import Here/: created at launch (with a README.txt); scanned at
//    launch, when the app returns to the foreground and from the home page's
//    Scan button. Never scanned in the background.
//  - Files "Open with 3ds2apple" (.32a UTI): the opened file is copied into
//    Import Here first and then handled by the same scan.
//
//  One package is processed at a time: validate -> confirm -> install. The
//  published phase drives the home page's import card. A rejected package is
//  moved to Import Here/failed/ with a .error.txt file; a successful one
//  deletes its source .32a. The UI never shows absolute paths.
//

import Combine
import Foundation

/// One state of the import card on the home page.
enum ImportInboxPhase {
    /// Nothing discovered / nothing to show.
    case idle
    /// Reading and validating one package in the staging folder.
    case validating(fileName: String)
    /// Validated; waiting for the user to confirm (new title, pack update, or
    /// replacing the game data of an existing title).
    case ready(GameImportPreview)
    /// Installing the validated package (atomic move / backup).
    case importing(fileName: String)
    /// Imported, or already imported (idempotent repeat).
    case succeeded(GameImportOutcome)
    /// The user cancelled the confirmation: nothing changed.
    case cancelled(fileName: String)
    /// Rejected; the source .32a was moved to Import Here/failed/.
    case failed(fileName: String, error: GameImportError)
}

final class ImportInbox: ObservableObject {
    static let shared = ImportInbox()

    @Published private(set) var phase: ImportInboxPhase = .idle

    private let workQueue = DispatchQueue(label: "com.kratos.3ds2apple.pcfree.import", qos: .userInitiated)
    private var prepared: PreparedGameImport?
    private var waitingForConfirmation = false
    private var busy = false
    /// Sources the user cancelled in this app run: not re-prompted until the
    /// app is relaunched or the file changes (path + size + mtime).
    private var declinedKeys: Set<String> = []
    private var scanRequested = false

    private init() {}

    // MARK: - Directory

    /// Creates Documents/Import Here/ (and its README.txt) if needed. Safe to
    /// call on any thread.
    @discardableResult
    func directory() -> URL? {
        let fileManager = FileManager.default
        let url = PortablePackagePaths.importHere
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            AppLog.log("[3ds2apple] pcfree: cannot create Import Here: %@", error.localizedDescription)
            return nil
        }
        let readme = url.appendingPathComponent(PortablePackageConstants.readmeFileName, isDirectory: false)
        if !fileManager.fileExists(atPath: readme.path) {
            try? Self.readmeText.write(to: readme, atomically: true, encoding: .utf8)
        }
        return url
    }

    static let readmeText = [
        "3ds2apple - Import Here",
        "",
        "Put a 0.7.0 portable game package (.32a) in this folder, then open 3ds2apple.",
        "The app scans this folder at launch and when it returns to the foreground.",
        "",
        "- Only import packages you trust. A package can contain game data (your own ROM).",
        "- The package must be exported by the desktop launcher as a PC-free signed package",
        "  (manifest schema v3) for the same developer team as this installed app.",
        "- Importing updates the game library. The app is not reinstalled or re-signed.",
        "- Successful packages are removed from this folder automatically.",
        "- Rejected packages are moved to failed/ with a .error.txt file next to them.",
        "- Do not delete or edit files in Documents/Games, Documents/GamePacks, data,",
        "  states, Cheats, Diagnostics or Library unless you know what you are doing.",
        ""
    ].joined(separator: "\n")

    // MARK: - Scan

    /// Scans Import Here for .32a packages and starts validating the first one
    /// not declined in this run. Safe to call from any thread; ignored while a
    /// package is being validated/installed or waiting for confirmation.
    func scanNow() {
        onMain { [weak self] in
            self?.beginScan()
        }
    }

    private func beginScan() {
        guard !busy, !waitingForConfirmation, prepared == nil else {
            scanRequested = true
            return
        }
        scanRequested = false
        guard let directory = directory() else { return }
        let files = pendingPackageURLs(in: directory)
        for url in files {
            let key = sourceKey(url)
            if declinedKeys.contains(key) { continue }
            startPrepare(url: url, key: key)
            return
        }
    }

    private func pendingPackageURLs(in directory: URL) -> [URL] {
        let fileManager = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let children = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var result: [URL] = []
        for child in children {
            guard child.pathExtension.lowercased() == "32a" else { continue }
            let values = try? child.resourceValues(forKeys: keys)
            guard values?.isRegularFile == true, values?.isSymbolicLink != true else { continue }
            result.append(child)
        }
        return result.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func startPrepare(url: URL, key: String) {
        busy = true
        phase = .validating(fileName: url.lastPathComponent)
        AppLog.log("[3ds2apple] pcfree: discovered %@", url.lastPathComponent)
        workQueue.async { [weak self] in
            guard let self else { return }
            do {
                let prepared = try GameImportService.shared.prepare(sourceURL: url)
                DispatchQueue.main.async {
                    self.busy = false
                    if prepared.alreadyImported {
                        let outcome = GameImportService.shared.finishAlreadyImported(prepared)
                        GameLibrary.shared.refresh()
                        self.phase = .succeeded(outcome)
                        AppLog.log("[3ds2apple] pcfree: package already imported: %@", url.lastPathComponent)
                        self.continueAfterTerminalState()
                    } else {
                        self.prepared = prepared
                        self.waitingForConfirmation = true
                        self.phase = .ready(prepared.preview)
                    }
                }
            } catch {
                let importError = error as? GameImportError
                    ?? GameImportError.ioError("unexpected import error")
                // Quarantine the rejected package before reporting it: the
                // failed folder is never scanned again.
                _ = GameImportService.shared.failSource(url, error: importError)
                DispatchQueue.main.async {
                    self.busy = false
                    self.phase = .failed(fileName: url.lastPathComponent, error: importError)
                    AppLog.log("[3ds2apple] pcfree: rejected %@ token=%@", url.lastPathComponent, importError.token)
                }
            }
        }
    }

    // MARK: - Confirmation

    /// Installs the validated package after the user confirmed. Refused while
    /// a game is running (the caller also disables the button in that state).
    func confirmPending(runtimeActive: Bool) {
        onMain { [weak self] in
            guard let self, let prepared = self.prepared, self.waitingForConfirmation else { return }
            guard !runtimeActive else {
                AppLog.log("[3ds2apple] pcfree: import confirmation ignored while a game is running")
                return
            }
            self.prepared = nil
            self.waitingForConfirmation = false
            self.busy = true
            self.phase = .importing(fileName: prepared.sourceName)
            self.workQueue.async {
                do {
                    let outcome = try GameImportService.shared.install(prepared: prepared)
                    DispatchQueue.main.async {
                        self.busy = false
                        GameLibrary.shared.refresh()
                        self.phase = .succeeded(outcome)
                        AppLog.log("[3ds2apple] pcfree: import finished title=%@", outcome.titleID)
                    }
                } catch {
                    let importError = error as? GameImportError
                        ?? GameImportError.ioError("unexpected import error")
                    _ = GameImportService.shared.failSource(prepared.sourceURL, error: importError)
                    DispatchQueue.main.async {
                        self.busy = false
                        GameLibrary.shared.refresh()
                        self.phase = .failed(fileName: prepared.sourceName, error: importError)
                        AppLog.log("[3ds2apple] pcfree: import failed title=%@ token=%@",
                                   prepared.manifest.titleID, importError.token)
                    }
                }
            }
        }
    }

    /// Cancels the pending confirmation: staging is dropped, the source file
    /// stays in Import Here (not re-prompted in this app run) and nothing else
    /// changes.
    func cancelPending() {
        onMain { [weak self] in
            guard let self, let prepared = self.prepared, self.waitingForConfirmation else { return }
            self.declinedKeys.insert(self.sourceKey(prepared.sourceURL))
            self.prepared = nil
            self.waitingForConfirmation = false
            prepared.cleanup()
            self.phase = .cancelled(fileName: prepared.sourceName)
            AppLog.log("[3ds2apple] pcfree: import cancelled by the user: %@", prepared.sourceName)
            self.continueAfterTerminalState()
        }
    }

    /// Dismisses a finished (success/cancel/error) card and picks up the next
    /// package waiting in Import Here.
    func dismissResult() {
        onMain { [weak self] in
            guard let self, !self.busy, self.prepared == nil else { return }
            self.phase = .idle
            self.beginScan()
        }
    }

    // MARK: - Open in 3ds2apple

    /// Handles a .32a handed to the app from the Files app / share sheet: the
    /// file is copied into Import Here first, then processed by the normal scan.
    func handleOpenIn(_ url: URL) {
        onMain { [weak self] in
            guard let self else { return }
            guard url.isFileURL, url.pathExtension.lowercased() == "32a" else { return }
            guard let directory = self.directory() else {
                self.phase = .failed(fileName: url.lastPathComponent,
                                     error: .ioError("the Import Here folder could not be created"))
                return
            }
            let sourceName = url.lastPathComponent
            let destination = Self.uniqueDestination(in: directory, name: sourceName)
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                if url.standardizedFileURL.path != destination.standardizedFileURL.path {
                    try FileManager.default.copyItem(at: url, to: destination)
                }
            } catch {
                AppLog.log("[3ds2apple] pcfree: open-in copy failed for %@", sourceName)
                self.phase = .failed(fileName: sourceName,
                                     error: .ioError("the opened file could not be copied into Import Here"))
                return
            }
            AppLog.log("[3ds2apple] pcfree: open-in received %@", destination.lastPathComponent)
            self.scanNow()
        }
    }

    // MARK: - Helpers

    /// Called on the main queue after a success/cancel/error card: if another
    /// package is waiting in Import Here, validate it now (one at a time).
    private func continueAfterTerminalState() {
        guard !busy, prepared == nil, !waitingForConfirmation else { return }
        guard let directory = directory() else { return }
        let remaining = pendingPackageURLs(in: directory).filter { !declinedKeys.contains(sourceKey($0)) }
        if let next = remaining.first {
            startPrepare(url: next, key: sourceKey(next))
        } else if scanRequested {
            scanRequested = false
        }
    }

    private func sourceKey(_ url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = values?.fileSize ?? -1
        let stamp = values?.contentModificationDate?.timeIntervalSince1970 ?? -1
        return "\(url.lastPathComponent)|\(size)|\(stamp)"
    }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private static func uniqueDestination(in directory: URL, name: String) -> URL {
        let fileManager = FileManager.default
        var candidate = directory.appendingPathComponent(name)
        if !fileManager.fileExists(atPath: candidate.path) { return candidate }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        for index in 1..<1000 {
            let unique = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
            candidate = directory.appendingPathComponent(unique)
            if !fileManager.fileExists(atPath: candidate.path) { return candidate }
        }
        let fallback = ext.isEmpty ? "\(base)-\(UUID().uuidString)" : "\(base)-\(UUID().uuidString).\(ext)"
        return directory.appendingPathComponent(fallback)
    }
}
