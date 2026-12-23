//
//  CheatStore.swift
//  3ds2apple macOS launcher
//
//  Launcher-side Citra/Azahar cheat archive. The user imports their own
//  <TITLEID>.txt; the file is parsed, validated and normalized with the same
//  rules the iOS app (CheatDocument) and runtime (zk_cheats_load) enforce:
//      cheats/<TITLEID> - <SMDH English name>/<TITLEID>.txt
//  and pushed by Deploy to the app Documents/Cheats/<TITLEID>.txt.
//
//  Nothing is enabled automatically and no codes are bundled.
//
//  Format (0.6.6 parity with app/core): drop NULs and one leading UTF-8 BOM,
//  trim each line, split on LF only; [name] starts a section (name = everything
//  between the first and last character), exact *citra_enabled enables it,
//  other * lines are notes, every other non-empty line is retained; a line is a
//  runnable code when it is 17 ASCII chars (8 hex + any one separator char +
//  8 hex); invalid lines are kept, counted and never run; a section is kept only
//  when it has at least one retained line; lines before the first [name] form an
//  initial unnamed section. Canonical text writes [name], *citra_enabled, notes,
//  lines and one blank line after each section (code separators normalized to a
//  single space). Limits: 256 KiB raw/canonical, 128 cheats, 1024 retained lines
//  per cheat. Empty / zero-cheat files are accepted.
//

import Foundation

enum LauncherCheatError: LocalizedError {
    case failure(code: String, message: String)

    var errorDescription: String? {
        switch self {
        case .failure(_, let message): return message
        }
    }

    var code: String {
        switch self {
        case .failure(let code, _): return code
        }
    }

    var launcherFailure: LauncherFailure {
        switch self {
        case .failure(let code, let message):
            return LauncherFailure(code: code, message: message, hint: "", detail: "", exitCode: nil)
        }
    }
}

struct LauncherCheatEntry: Equatable {
    var name: String
    var enabled: Bool
    var codeLines: Int
    var invalidLines: Int
    var noteLines: Int

    var lineCount: Int { codeLines + invalidLines }
}

struct LauncherCheatDocument: Equatable {
    var entries: [LauncherCheatEntry]
    var text: String

    var cheatCount: Int { entries.count }
    var codeLines: Int { entries.reduce(0) { $0 + $1.codeLines } }
    var invalidLines: Int { entries.reduce(0) { $0 + $1.invalidLines } }
    var noteLines: Int { entries.reduce(0) { $0 + $1.noteLines } }
    var lineCount: Int { entries.reduce(0) { $0 + $1.lineCount } }
    var enabledCheats: Int { entries.filter { $0.enabled }.count }
}

struct LauncherCheatFile: Equatable {
    var titleID: String
    var folderPath: String
    var filePath: String
    var bytes: Int64
    var sha256: String
    var cheatCount: Int
    var codeLines: Int
    var invalidLines: Int
    var noteLines: Int

    var fileName: String { (filePath as NSString).lastPathComponent }
}

enum LauncherCheatStore {
    static let maxFileBytes = 256 * 1024
    static let maxCheats = 128
    static let maxLinesPerCheat = 1024

    private static let titleIDPattern = try! NSRegularExpression(pattern: "^[0-9A-F]{16}$")
    private static let enableMarker = "*citra_enabled"
    private static let invalidFolderChars = CharacterSet(charactersIn: "<>:\"/\\|?*").union(.controlCharacters)

    private struct ParsedSection {
        var name = ""
        var enabled = false
        var notes: [String] = []
        var lines: [String] = []
    }

    /// <workspace>/cheats, next to the pack CLI out/ directory.
    static func root(workspaceRoot: String) -> URL {
        URL(fileURLWithPath: workspaceRoot).appendingPathComponent("cheats", isDirectory: true)
    }

    static func root(launcherDataRoot: URL) -> URL {
        launcherDataRoot.appendingPathComponent("cheats", isDirectory: true)
    }

    static func normalizeTitleID(_ titleID: String) throws -> String {
        let normalized = titleID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !matches(normalized, titleIDPattern) {
            throw LauncherCheatError.failure(code: "cheat_title_invalid", message: "A cheat file name must be a 16-digit hexadecimal title ID (got: \(titleID)).")
        }
        return normalized
    }

    static func folderName(titleID: String, englishName: String?) throws -> String {
        let normalized = try normalizeTitleID(titleID)
        let cleaned = sanitize(englishName ?? "")
        return normalized + " - " + (cleaned.isEmpty ? "Game" : cleaned)
    }

    static func validateFileName(_ sourcePath: String, expectedTitleID: String) throws {
        let expected = try normalizeTitleID(expectedTitleID)
        let name = (sourcePath as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension
        guard ext.caseInsensitiveCompare("txt") == .orderedSame else {
            throw LauncherCheatError.failure(code: "cheat_filename_invalid",
                message: "Choose a .txt cheat file named after the game title ID (\(expected).txt). Got: \(name)")
        }
        let stem = (name as NSString).deletingPathExtension
        guard matches(stem.uppercased(), titleIDPattern) else {
            throw LauncherCheatError.failure(code: "cheat_filename_invalid",
                message: "The cheat file name must be exactly the 16-digit title ID plus .txt (\(expected).txt). Got: \(name)")
        }
        guard stem.caseInsensitiveCompare(expected) == .orderedSame else {
            throw LauncherCheatError.failure(code: "cheat_title_mismatch",
                message: "This cheat file belongs to \(stem.uppercased()), but the selected game is \(expected). Rename the file to \(expected).txt or open the matching game card.")
        }
    }

    /// Read and parse one Citra/Azahar text file (no storage side effects).
    static func validateSource(_ sourcePath: String, expectedTitleID: String) throws -> LauncherCheatDocument {
        try validateFileName(sourcePath, expectedTitleID: expectedTitleID)
        guard FileProbe.exists(sourcePath) else {
            throw LauncherCheatError.failure(code: "cheat_source_missing", message: "The cheat file does not exist: \(sourcePath)")
        }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: sourcePath)) else {
            throw LauncherCheatError.failure(code: "cheat_source_unreadable", message: "Could not read the cheat file.")
        }
        return try parse(data: data, label: sourcePath)
    }

    /// Parse and validate raw file bytes as UTF-8 Citra/Azahar text.
    static func parse(data: Data, label: String) throws -> LauncherCheatDocument {
        if data.count > maxFileBytes {
            throw tooLarge(data.count)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw LauncherCheatError.failure(code: "cheat_not_utf8", message: "The cheat file must be UTF-8 text (\(label)).")
        }
        return try parseText(text, rawBytes: data.count)
    }

    /// Parse one text document. rawBytes is the original file size when known.
    static func parseText(_ text: String, rawBytes: Int? = nil) throws -> LauncherCheatDocument {
        let raw = rawBytes ?? text.utf8.count
        if raw > maxFileBytes {
            throw tooLarge(raw)
        }
        var cleaned = text.replacingOccurrences(of: "\0", with: "")
        if cleaned.hasPrefix("\u{FEFF}") { cleaned.removeFirst() }
        var sections: [ParsedSection] = []
        var current = ParsedSection()
        func finish() {
            if !current.lines.isEmpty { sections.append(current) }
            current = ParsedSection()
        }
        for rawLine in cleaned.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.count >= 2, line.hasPrefix("[") {
                finish()
                current.name = String(line.dropFirst().dropLast())
            } else if line.hasPrefix("*") {
                if line == enableMarker {
                    current.enabled = true
                } else {
                    current.notes.append(String(line.dropFirst()))
                }
            } else if !line.isEmpty {
                current.lines.append(line)
            }
        }
        finish()
        if sections.count > maxCheats {
            throw LauncherCheatError.failure(code: "cheat_too_many_cheats",
                message: "This file defines \(sections.count) cheats; this build reads at most \(maxCheats).")
        }
        var entries: [LauncherCheatEntry] = []
        entries.reserveCapacity(sections.count)
        for section in sections {
            if section.lines.count > maxLinesPerCheat {
                throw LauncherCheatError.failure(code: "cheat_too_many_lines",
                    message: "The cheat \u{201C}\(section.name)\u{201D} has \(section.lines.count) lines; this build reads at most \(maxLinesPerCheat).")
            }
            let code = section.lines.filter(isCodeLine).count
            entries.append(LauncherCheatEntry(name: section.name, enabled: section.enabled, codeLines: code, invalidLines: section.lines.count - code, noteLines: section.notes.count))
        }
        let canonical = canonicalText(sections)
        let canonicalBytes = canonical.utf8.count
        if canonicalBytes > maxFileBytes {
            throw tooLarge(canonicalBytes)
        }
        return LauncherCheatDocument(entries: entries, text: canonical)
    }

    /// Copy one parsed cheat file into the archive (canonical text), replacing only when allowed.
    static func importFile(workspaceRoot: String, titleID: String, englishName: String?, sourcePath: String, overwrite: Bool) throws -> LauncherCheatFile {
        let normalized = try normalizeTitleID(titleID)
        let document = try validateSource(sourcePath, expectedTitleID: normalized)
        if let existing = find(workspaceRoot: workspaceRoot, titleID: normalized), !overwrite {
            throw LauncherCheatError.failure(code: "cheat_already_imported",
                message: "A cheat file for \(normalized) is already imported (\(existing.filePath)). Replace it?")
        }
        let root = root(workspaceRoot: workspaceRoot)
        let folder = root.appendingPathComponent(try folderName(titleID: normalized, englishName: englishName), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(normalized + ".txt")
        do {
            try Data(document.text.utf8).write(to: destination, options: .atomic)
        } catch {
            throw LauncherCheatError.failure(code: "cheat_save_failed", message: "Could not save the cheat file: \(error.localizedDescription)")
        }
        // Keep exactly one archive folder per title when the SMDH English name changes.
        for old in findFolders(workspaceRoot: root, titleID: normalized) where old.standardizedFileURL != folder.standardizedFileURL {
            try? FileManager.default.removeItem(at: old)
        }
        guard let stored = find(workspaceRoot: workspaceRoot, titleID: normalized) else {
            throw LauncherCheatError.failure(code: "cheat_save_failed", message: "The cheat file was written but could not be read back.")
        }
        return stored
    }

    /// Find the stored cheat for one title, if any (archive folder may have an old display name).
    static func find(workspaceRoot: String, titleID: String) -> LauncherCheatFile? {
        guard let normalized = try? normalizeTitleID(titleID) else { return nil }
        let root = root(workspaceRoot: workspaceRoot)
        for folder in findFolders(workspaceRoot: root, titleID: normalized) {
            guard let file = findFile(folder, titleID: normalized) else { continue }
            let bytes = FileProbe.size(file.path) ?? 0
            let sha = FileProbe.sha256(ofFile: file.path) ?? ""
            let data = (try? Data(contentsOf: file)) ?? Data()
            var cheatCount = 0
            var codeLines = 0
            var invalidLines = 0
            var noteLines = 0
            if let document = try? parse(data: data, label: file.path) {
                cheatCount = document.cheatCount
                codeLines = document.codeLines
                invalidLines = document.invalidLines
                noteLines = document.noteLines
            }
            return LauncherCheatFile(titleID: normalized, folderPath: folder.path, filePath: file.path,
                                     bytes: bytes, sha256: sha, cheatCount: cheatCount, codeLines: codeLines, invalidLines: invalidLines, noteLines: noteLines)
        }
        return nil
    }

    static func remove(workspaceRoot: String, titleID: String) -> Bool {
        guard let normalized = try? normalizeTitleID(titleID) else { return false }
        let root = root(workspaceRoot: workspaceRoot)
        var removed = false
        for folder in findFolders(workspaceRoot: root, titleID: normalized) {
            do { try FileManager.default.removeItem(at: folder); removed = true } catch { }
        }
        return removed
    }

    /// 17 ASCII chars: 8 hex, any one separator char at index 8, 8 hex.
    static func isCodeLine(_ line: String) -> Bool {
        let bytes = Array(line.utf8)
        guard bytes.count == 17, bytes.allSatisfy({ $0 < 0x80 }) else { return false }
        for index in 0..<17 where index != 8 {
            let byte = bytes[index]
            let isHex = (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x46) || (byte >= 0x61 && byte <= 0x66)
            if !isHex { return false }
        }
        return true
    }

    /// Canonical text: [name], enable marker, notes, lines, then a blank line per section.
    private static func canonicalText(_ sections: [ParsedSection]) -> String {
        var out = ""
        for section in sections {
            out += "[" + section.name + "]\n"
            if section.enabled { out += enableMarker + "\n" }
            for note in section.notes { out += "*" + note + "\n" }
            for line in section.lines {
                if isCodeLine(line) {
                    let bytes = Array(line.utf8)
                    let normalized = Array(bytes[0..<8]) + [0x20] + Array(bytes[9..<17])
                    out += String(decoding: normalized, as: UTF8.self) + "\n"
                } else {
                    out += line + "\n"
                }
            }
            out += "\n"
        }
        return out
    }

    private static func tooLarge(_ bytes: Int) -> LauncherCheatError {
        .failure(code: "cheat_file_too_large",
                 message: "The cheat file is \(bytes) bytes; this build reads at most \(maxFileBytes / 1024) KiB.")
    }

    private static func findFolders(workspaceRoot: URL, titleID: String) -> [URL] {
        guard let children = try? FileManager.default.contentsOfDirectory(at: workspaceRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        let prefix = titleID + " - "
        return children.filter { url in
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { return false }
            let name = url.lastPathComponent
            return name.uppercased().hasPrefix(prefix) || name.caseInsensitiveCompare(titleID) == .orderedSame
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func findFile(_ folder: URL, titleID: String) -> URL? {
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return nil
        }
        return files.first {
            $0.pathExtension.caseInsensitiveCompare("txt") == .orderedSame
                && ($0.deletingPathExtension().lastPathComponent).caseInsensitiveCompare(titleID) == .orderedSame
        }
    }

    private static func sanitize(_ name: String) -> String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var mapped = ""
        for scalar in value.unicodeScalars {
            mapped += invalidFolderChars.contains(scalar) ? "_" : String(scalar)
        }
        var cleaned = mapped.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if cleaned.count > 120 { cleaned = String(cleaned.prefix(120)).trimmingCharacters(in: CharacterSet(charactersIn: " .")) }
        return cleaned
    }

    private static func matches(_ text: String, _ regex: NSRegularExpression) -> Bool {
        regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) != nil
    }
}
