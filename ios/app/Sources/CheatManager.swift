//
//  CheatManager.swift
//  3ds2apple
//
//  Cheat codes are the player's own text file, not something the app ships:
//  Documents/Cheats/<TITLEID>.txt in the Citra/Azahar format, the same text the
//  desktop tools use. This file owns that file's model (parse, serialize,
//  validate, read, write); the runtime half is CheatBridge.swift.
//
//  The format, as the runtime parses it:
//
//    [Cheat name]
//    *citra_enabled
//    *by someone
//    00123456 00000063
//    0012345A 00000001
//
//  A section starts with "[name]"; a line after a "*" is a note, except the
//  exact "*citra_enabled" marker that turns the cheat on for the next cheat
//  tick (the runtime runs player cheats every 50,000,000 ticks, ~5.36 Hz,
//  within about 0.2 s; built-in enhancements stay per frame).
//  Every other non-empty line is kept as written; only "XXXXXXXX YYYYYYYY"
//  (8 hex digits, a separator, 8 hex digits) runs. A section with no other line
//  defines no cheat, exactly like the runtime.
//
//  0.6.6: the file model mirrors the runtime parser byte for byte (gpu 0015):
//  a leading UTF-8 BOM is dropped, lines split on LF only (a trailing CR is
//  trimmed), a header without its closing "]" drops its last character
//  ("[abc" -> "ab"), invalid lines are kept and counted, and the written text
//  is canonical (LF, "[name]", optional *citra_enabled, *notes, code lines with
//  a single-space separator, a blank line after each section). The in-game
//  editor (CheatEditorView + the editor model below) edits the same model.
//
//  Limits mirror the runtime ABI (ios/ZakuroBridge.h + ios/zakuro-ios/src/cheats.rs):
//  file <= 256 KiB, <= 128 cheats, <= 1024 lines per cheat. A load past those is
//  refused by the runtime, so the app refuses to save such a file too and says
//  which limit was hit.
//
//  Nothing here downloads or bundles codes; the Files-app import (0.6.5) and
//  the in-game Add/Edit/Delete editor (0.6.6, Azahar ConfigureCheats-style) are
//  the only ways a file appears.
//

import Foundation

// MARK: - Text model

/// One cheat section of the file. `lines` is every non-note line of the section
/// as written (codes and lines the runtime keeps but does not run); `notes` is
/// the text after a "*" that is not the enable marker.
struct CheatEntry: Identifiable, Equatable {
    /// Stable per parse; the runtime identifies entries by list order instead.
    let id = UUID()
    var name: String
    var enabled: Bool
    var notes: [String]
    var lines: [String]

    var codeLineCount: Int { lines.reduce(0) { $0 + (CheatDocument.isCodeLine($1) ? 1 : 0) } }
    var invalidLineCount: Int { lines.count - codeLineCount }

    /// Content equality ignores the per-parse `id`: two entries are the same
    /// when their name, on-state, notes and lines match (the editor and the
    /// tests compare documents, not view identities).
    static func == (lhs: CheatEntry, rhs: CheatEntry) -> Bool {
        lhs.name == rhs.name && lhs.enabled == rhs.enabled
            && lhs.notes == rhs.notes && lhs.lines == rhs.lines
    }
}

/// One reason a file cannot be loaded/saved: the runtime ABI's limits.
enum CheatLimitIssue: Equatable {
    case fileTooLarge(bytes: Int)
    case tooManyCheats(count: Int)
    case tooManyLines(name: String, count: Int)

    var localizedMessage: String {
        switch self {
        case .fileTooLarge(let bytes):
            return L10n.format(
                "The cheat file is %ld bytes; this build reads at most %ld KiB.",
                bytes,
                CheatDocument.maxFileBytes / 1024
            )
        case .tooManyCheats(let count):
            return L10n.format(
                "This file defines %ld cheats; this build reads at most %ld.",
                count,
                CheatDocument.maxCheats
            )
        case .tooManyLines(let name, let count):
            return L10n.format(
                "The cheat “%@” has %ld lines; this build reads at most %ld.",
                name,
                count,
                CheatDocument.maxLinesPerCheat
            )
        }
    }
}

/// A whole cheat file. Parses and writes the Citra/Azahar text the runtime reads.
struct CheatDocument: Equatable {
    /// 256 KiB, the runtime ABI's largest file (ZK_CHEATS_MAX_FILE_BYTES).
    static let maxFileBytes = 256 * 1024
    /// 128, the runtime ABI's most cheats in one file (ZK_CHEATS_MAX_CHEATS).
    static let maxCheats = 128
    /// 1024, the runtime ABI's longest line list for one cheat (ZK_CHEATS_MAX_LINES).
    static let maxLinesPerCheat = 1024

    var entries: [CheatEntry]

    init(entries: [CheatEntry] = []) {
        self.entries = entries
    }

    /// Parses the text exactly the way the runtime does.
    init(text: String) {
        var parsed: [CheatEntry] = []
        var name = ""
        var notes: [String] = []
        var lines: [String] = []
        var enabled = false
        func finish() {
            // The runtime only keeps a section that has at least one line after
            // its notes; a header with nothing under it defines no cheat.
            if !lines.isEmpty {
                parsed.append(CheatEntry(name: name, enabled: enabled, notes: notes, lines: lines))
            }
            notes = []
            lines = []
            enabled = false
        }
        // 0.6.6: mirror the runtime parser exactly so import/editor and the
        // runtime agree on every byte: remove NULs, drop a leading UTF-8 BOM
        // (U+FEFF; otherwise a BOM-ed file becomes an initial invalid
        // section), and split only on LF like Rust `str::lines()` (a CR before
        // the LF, or at the end of a line, is removed by the trim).
        var cleaned = text.replacingOccurrences(of: "\0", with: "")
        if cleaned.hasPrefix("\u{FEFF}") { cleaned.removeFirst() }
        for rawLine in cleaned.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.count >= 2, line.hasPrefix("[") {
                finish()
                // Mirrors the runtime: everything between the first and last
                // character of the header line is the name.
                name = String(line.dropFirst().dropLast())
            } else if line.hasPrefix("*") {
                if line == "*citra_enabled" {
                    enabled = true
                } else {
                    notes.append(String(line.dropFirst()))
                }
            } else if !line.isEmpty {
                lines.append(line)
            }
        }
        finish()
        entries = parsed
    }

    /// The file text in the runtime's format: header, enable marker, notes, then
    /// the lines as written, with one blank line between cheats.
    var text: String {
        var out = ""
        for entry in entries {
            out += "[" + entry.name + "]\n"
            if entry.enabled {
                out += "*citra_enabled\n"
            }
            for note in entry.notes {
                out += "*" + note + "\n"
            }
            for line in entry.lines {
                // 0.6.6 canonical write: a valid code line's ninth character is
                // an ignored separator; write the conventional single space so
                // imports/edits round-trip to the same text as the launcher.
                // Invalid lines are kept exactly as the runtime keeps them.
                if CheatDocument.isCodeLine(line) {
                    let chars = Array(line)
                    out += String(chars[0..<8]) + " " + String(chars[9..<17]) + "\n"
                } else {
                    out += line + "\n"
                }
            }
            out += "\n"
        }
        return out
    }

    var utf8ByteCount: Int { text.utf8.count }
    var enabledCount: Int { entries.filter { $0.enabled }.count }
    var invalidLineCount: Int { entries.reduce(0) { $0 + $1.invalidLineCount } }

    /// The runtime ABI's limits this document breaks, empty when it is savable.
    func limitIssues(fileBytes: Int? = nil) -> [CheatLimitIssue] {
        var issues: [CheatLimitIssue] = []
        let bytes = fileBytes ?? utf8ByteCount
        if bytes > Self.maxFileBytes {
            issues.append(.fileTooLarge(bytes: bytes))
        }
        if entries.count > Self.maxCheats {
            issues.append(.tooManyCheats(count: entries.count))
        }
        for entry in entries where entry.lines.count > Self.maxLinesPerCheat {
            issues.append(.tooManyLines(name: entry.name, count: entry.lines.count))
        }
        return issues
    }

    /// One line of "XXXXXXXX YYYYYYYY": 8 hex digits, any separator, 8 hex
    /// digits. Mirrors the runtime's parser, so the app's count of the lines
    /// that run matches the runtime's `lines`/`invalidLines` JSON.
    static func isCodeLine(_ line: String) -> Bool {
        guard line.count == 17, line.allSatisfy({ $0.isASCII }) else { return false }
        let characters = Array(line)
        let first = characters[0..<8]
        let last = characters[9..<17]
        return first.allSatisfy { $0.isHexDigit } && last.allSatisfy { $0.isHexDigit }
    }
}

// MARK: - Storage

/// What a title's cheat file looks like right now, for the in-game Cheats page
/// and the diagnostics report.
struct CheatFileSnapshot {
    let titleID: String
    let url: URL
    let exists: Bool
    let bytes: Int
    /// The text the file holds, nil when it is missing or not readable as UTF-8.
    let text: String?
    let document: CheatDocument?
    let readError: String?
    let limitIssues: [CheatLimitIssue]

    var fileName: String { url.lastPathComponent }
    var entries: [CheatEntry] { document?.entries ?? [] }
}

/// The app's authority for cheat files: Documents/Cheats/<TITLEID>.txt.
///
/// The folder is inside the app's Documents, so the Files app and the share
/// sheet can import/export a file; it is outside Documents/data, so the Save
/// Manager's archive of a game's data does not sweep the codes in.
enum CheatManager {
    /// Documents/Cheats.
    static let folderName = "Cheats"

    /// Documents/Cheats, created on the first save.
    static var folderURL: URL {
        StorageInspector.documentsURL.appendingPathComponent(folderName, isDirectory: true)
    }

    /// Documents/Cheats/<TITLEID>.txt, the one authority for a title's codes.
    static func fileURL(titleID: String) -> URL {
        folderURL.appendingPathComponent(normalizedTitleID(titleID) + ".txt", isDirectory: false)
    }

    /// Upper-case 16 hex digits when possible, else the raw name upper-cased (a
    /// title id the app cannot normalise never gets a path outside the folder).
    static func normalizedTitleID(_ raw: String) -> String {
        GameCatalog.normalizedTitleID(raw) ?? raw.uppercased()
    }

    /// Reads and parses one title's file. Missing is not an error (it means the
    /// player has no codes for that title yet); an unreadable/non-UTF-8 file is
    /// reported so the UI can offer to replace it.
    static func snapshot(titleID: String) -> CheatFileSnapshot {
        let url = fileURL(titleID: titleID)
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else {
            return CheatFileSnapshot(
                titleID: titleID,
                url: url,
                exists: false,
                bytes: 0,
                text: nil,
                document: nil,
                readError: nil,
                limitIssues: []
            )
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return CheatFileSnapshot(
                titleID: titleID,
                url: url,
                exists: true,
                bytes: 0,
                text: nil,
                document: nil,
                readError: L10n.format("Could not read the selected file: %@", error.localizedDescription),
                limitIssues: []
            )
        }
        guard let text = String(data: data, encoding: .utf8) else {
            var issues: [CheatLimitIssue] = []
            if data.count > CheatDocument.maxFileBytes {
                issues.append(.fileTooLarge(bytes: data.count))
            }
            return CheatFileSnapshot(
                titleID: titleID,
                url: url,
                exists: true,
                bytes: data.count,
                text: nil,
                document: nil,
                readError: L10n.tr("The selected file is not UTF-8 text."),
                limitIssues: issues
            )
        }
        let document = CheatDocument(text: text)
        return CheatFileSnapshot(
            titleID: titleID,
            url: url,
            exists: true,
            bytes: data.count,
            text: text,
            document: document,
            readError: nil,
            limitIssues: document.limitIssues(fileBytes: data.count)
        )
    }

    /// Writes a parsed document. Refuses a document past the runtime limits and
    /// writes atomically (temporary file + rename), so an interrupted save
    /// leaves the previous file whole.
    static func write(_ document: CheatDocument, titleID: String) throws {
        let issues = document.limitIssues()
        guard issues.isEmpty else {
            throw CheatFileError.limit(issues.map(\.localizedMessage).joined(separator: " "))
        }
        try writeText(document.text, titleID: titleID)
    }

    /// Writes text the caller already validated (the import/text-editor paths
    /// parse it first). Creates Documents/Cheats on the first save.
    static func writeText(_ text: String, titleID: String) throws {
        guard let data = text.data(using: .utf8) else {
            throw CheatFileError.notUTF8
        }
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)
            try AtomicFileWriter.write(data, to: fileURL(titleID: titleID))
        } catch {
            throw CheatFileError.writeFailed(error.localizedDescription)
        }
    }

    /// One line for the library list: the file's cheat/enable counts, or why it
    /// cannot be read.
    static func summaryLine(titleID: String) -> String {
        let snapshot = snapshot(titleID: titleID)
        if let error = snapshot.readError {
            return error
        }
        guard snapshot.exists, let document = snapshot.document else {
            return L10n.tr("No cheat file")
        }
        var summary = L10n.format("%ld cheats · %ld on", document.entries.count, document.enabledCount)
        if document.invalidLineCount > 0 {
            summary += L10n.format(" · %ld lines not run", document.invalidLineCount)
        }
        return summary
    }

    /// The diagnostics report's `cheats_file=`: the file's state and the number
    /// of entries/enabled cheats, or "no game loaded"/"absent".
    static func diagnosticsLine(titleID: String?) -> String {
        guard let titleID, !titleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "no game loaded (Documents/Cheats keeps one file per title)"
        }
        let snapshot = snapshot(titleID: titleID)
        var parts = [
            "file=Documents/\(folderName)/\(snapshot.fileName)",
            "exists=\(snapshot.exists ? 1 : 0)",
            "bytes=\(snapshot.bytes)",
        ]
        if let document = snapshot.document {
            parts.append("entries=\(document.entries.count)")
            parts.append("enabled=\(document.enabledCount)")
            parts.append("invalid_lines=\(document.invalidLineCount)")
        }
        if let error = snapshot.readError {
            parts.append("error=\(error)")
        }
        if !snapshot.limitIssues.isEmpty {
            parts.append("limits=\(snapshot.limitIssues.map(\.localizedMessage).joined(separator: " "))")
        }
        return parts.joined(separator: " ")
    }
}

/// Errors from the file side of the Cheats UI.
enum CheatFileError: LocalizedError {
    case notUTF8
    case limit(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .notUTF8:
            return L10n.tr("The selected file is not UTF-8 text.")
        case .limit(let detail):
            return detail
        case .writeFailed(let detail):
            return L10n.format("Could not write the cheat file: %@", detail)
        }
    }
}
// MARK: - In-game editor model (0.6.6)

/// One cheat as the in-game editor shows it: the name, the notes as one text
/// block (one note per line) and the code as one text block (one line per
/// code). The on/off switch stays on the list, so the draft only carries the
/// state through unchanged.
struct CheatDraft: Equatable {
    var name: String
    var notes: String
    var code: String
    var enabled: Bool
}

/// What the editor's draft validates to against the runtime format and limits.
struct CheatDraftValidation: Equatable {
    /// The trimmed name that would be written.
    let name: String
    /// The notes, one per line (trailing whitespace trimmed, trailing blank
    /// lines dropped; interior blank lines stay as empty notes, "`*`" in the
    /// file).
    let notes: [String]
    /// The code lines (trimmed, blank lines dropped), kept exactly as written
    /// so invalid lines are preserved the way the runtime keeps them.
    let codeLines: [String]
    /// 1-based positions of code lines that are not `XXXXXXXX YYYYYYYY`.
    let invalidLineNumbers: [Int]
    /// The runtime ABI's limits the resulting document would break.
    let limitIssues: [CheatLimitIssue]
    /// Why the draft cannot be saved at all (empty name, empty code or a
    /// runtime limit), nil when it can. Mirrors Azahar's Save Cheat checks.
    let blockingMessage: String?
    /// A warning for kept lines the runtime will not run (nil when every code
    /// line is a valid code). Saving with invalid lines asks for confirmation
    /// in the editor, like Azahar's "ignore the error and continue?" prompt.
    let invalidLineWarning: String?

    var canSave: Bool { blockingMessage == nil }
    var needsInvalidLineConfirmation: Bool { !invalidLineNumbers.isEmpty }
    var invalidLineCount: Int { invalidLineNumbers.count }
}

extension CheatDocument {
    /// The trimmed name the file/editor writes.
    static func normalizedName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits editor text into lines the way a paste of CRLF/CR/LF text should
    /// behave (all three become LF; any other character stays in its line).
    private static func draftTextLines(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    /// Editor notes text -> notes. Leading spaces after the "*" are kept (the
    /// parser keeps them too); trailing spaces/tabs are dropped (the parser
    /// trims them); trailing blank lines are dropped, interior blank lines
    /// stay as empty notes ("*" lines).
    static func normalizedNotes(_ raw: String) -> [String] {
        var lines = draftTextLines(raw).map { line -> String in
            var text = line
            while let last = text.last, last == " " || last == "\t" { text.removeLast() }
            return text
        }
        while let last = lines.last, last.isEmpty { lines.removeLast() }
        return lines
    }

    /// Editor code text -> code lines. Every line is trimmed and blank lines
    /// are dropped; invalid lines are kept as written (trimmed) so the runtime
    /// keeps them and counts them as `invalidLines`.
    static func normalizedCodeLines(_ raw: String) -> [String] {
        draftTextLines(raw)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Validates a draft in the context of this document: either as a new entry
    /// (`index == nil`) or replacing the entry at `index`. The checks follow
    /// Azahar's Save Cheat (name required, code required) plus the runtime ABI's
    /// limits; invalid code lines are a warning, not a block.
    func validating(_ draft: CheatDraft, at index: Int?) -> CheatDraftValidation {
        let name = CheatDocument.normalizedName(draft.name)
        let notes = CheatDocument.normalizedNotes(draft.notes)
        let codeLines = CheatDocument.normalizedCodeLines(draft.code)
        var invalid: [Int] = []
        for (offset, line) in codeLines.enumerated() where !CheatDocument.isCodeLine(line) {
            invalid.append(offset + 1)
        }
        // C-09: a note line that is exactly "citra_enabled" (after the trailing
        // whitespace normalizedNotes drops) would be written as "*citra_enabled"
        // and turn the cheat on, so it is refused. A leading space is safe and
        // stays a note ("* citra_enabled" parses as the note " citra_enabled"),
        // and "*citra_enabled" typed as a note is written "**citra_enabled".
        let hasReservedNote = notes.contains("citra_enabled")
        let candidate = applying(draft, at: index)
        let issues = candidate.limitIssues()
        var blocking: String?
        if name.isEmpty {
            blocking = L10n.tr("Please enter a cheat name.")
        } else if codeLines.isEmpty {
            blocking = L10n.tr("Please enter the cheat code.")
        } else if hasReservedNote {
            blocking = L10n.tr("This note line is reserved; it would turn the cheat on.")
        } else if !issues.isEmpty {
            blocking = issues.map(\.localizedMessage).joined(separator: " ")
        }
        var warning: String?
        if !invalid.isEmpty {
            let positions = invalid.map { String($0) }.joined(separator: ", ")
            warning = L10n.format(
                "%ld line(s) are not valid code (line %@); expected 8 hex + space + 8 hex; they are kept but will not run.",
                invalid.count,
                positions
            )
        }
        return CheatDraftValidation(
            name: name,
            notes: notes,
            codeLines: codeLines,
            invalidLineNumbers: invalid,
            limitIssues: issues,
            blockingMessage: blocking,
            invalidLineWarning: warning
        )
    }

    /// Applies a draft: replaces the entry at `index`, or appends a new entry
    /// when `index == nil`. (Callers validate first; this does not enforce the
    /// limits itself, so the candidate can be checked by `validating`.)
    func applying(_ draft: CheatDraft, at index: Int?) -> CheatDocument {
        let entry = CheatEntry(
            name: CheatDocument.normalizedName(draft.name),
            enabled: draft.enabled,
            notes: CheatDocument.normalizedNotes(draft.notes),
            lines: CheatDocument.normalizedCodeLines(draft.code)
        )
        var updated = self
        if let index, updated.entries.indices.contains(index) {
            updated.entries[index] = entry
        } else {
            updated.entries.append(entry)
        }
        return updated
    }

    /// Removes the entry at `index` (the Delete button in the editor); the
    /// caller writes the resulting document, which may be empty).
    func removingEntry(at index: Int) -> CheatDocument {
        var updated = self
        guard updated.entries.indices.contains(index) else { return updated }
        updated.entries.remove(at: index)
        return updated
    }

    /// Sets one entry's on state in memory (the list switch itself goes through
    /// the runtime's zk_cheats_set_enabled + zk_cheats_save; this is for file
    /// edits and tests).
    func settingEnabled(at index: Int, enabled: Bool) -> CheatDocument {
        var updated = self
        guard updated.entries.indices.contains(index) else { return updated }
        updated.entries[index].enabled = enabled
        return updated
    }
}
