//
//  TestSuite.swift
//  Cheat document/manager unit tests: the app-side format, validation, editor
//  model, limits and file authority that must match the runtime's cheats.rs
//  byte for byte (gpu 0015). Every fixture is synthetic.
//

import Foundation

func runCheatDocumentTests() {
    // MARK: Parsing (runtime parity)

    tests.test("parse: sections, notes, enable marker and invalid lines") {
        let text = """
        [One]
        *first note
        *second note
        *citra_enabled
        \(CheatFixtures.codeA)
        this is not a code
        [Two]
        *only note
        \(CheatFixtures.codeB)
        """
        let document = CheatDocument(text: text)
        tests.expectEqual(document.entries.count, 2)
        let one = document.entries[0]
        tests.expectEqual(one.name, "One")
        tests.expectEqual(one.notes, ["first note", "second note"])
        tests.expect(one.enabled)
        tests.expectEqual(one.lines, [CheatFixtures.codeA, "this is not a code"])
        tests.expectEqual(one.codeLineCount, 1)
        tests.expectEqual(one.invalidLineCount, 1)
        let two = document.entries[1]
        tests.expectEqual(two.name, "Two")
        tests.expectEqual(two.notes, ["only note"])
        tests.expect(!two.enabled)
        tests.expectEqual(two.lines, [CheatFixtures.codeB])
        tests.expectEqual(document.enabledCount, 1)
        tests.expectEqual(document.invalidLineCount, 1)
    }

    tests.test("parse: BOM, CRLF, NUL, LF-only split, header edges and leading notes") {
        // BOM is dropped; CRLF becomes LF; NULs are removed; a valid code line
        // with a non-space separator stays one kept line.
        let bom = "\u{FEFF}[Name]\r\n*note\r\n00123456-00000063\r\n"
        let bomDoc = CheatDocument(text: bom)
        tests.expectEqual(bomDoc.entries.count, 1)
        tests.expectEqual(bomDoc.entries[0].name, "Name")
        tests.expectEqual(bomDoc.entries[0].notes, ["note"])
        tests.expectEqual(bomDoc.entries[0].lines, ["00123456-00000063"])
        tests.expectEqual(bomDoc.text, "[Name]\n*note\n00123456 00000063\n\n")

        // Only LF splits lines: a lone CR or VT inside a line stays there (and
        // its ends are trimmed as whitespace), matching Rust str::lines()+trim.
        let oddBreaks = "[A]\n\(CheatFixtures.codeA)\rB\n\u{000B}\(CheatFixtures.codeB)\u{000B}\n"
        let oddDoc = CheatDocument(text: oddBreaks)
        tests.expectEqual(oddDoc.entries[0].lines, ["\(CheatFixtures.codeA)\rB", CheatFixtures.codeB])
        tests.expectEqual(oddDoc.entries[0].codeLineCount, 1)
        tests.expectEqual(oddDoc.entries[0].invalidLineCount, 1)

        // Header edges: \"[abc\" drops its last character, \"[]\" and \"[é\"
        // become empty names, \"[中文]\" keeps its name; a header with no
        // lines defines no cheat; notes before the first header attach to an
        // initial empty-name section only when that section has lines.
        let headerEdges = "[abc\n\(CheatFixtures.codeA)\n[]\n\(CheatFixtures.codeB)\n[é\n\(CheatFixtures.codeA)\n[中文]\n\(CheatFixtures.codeB)\n[H]\n"
        let headerDoc = CheatDocument(text: headerEdges)
        tests.expectEqual(headerDoc.entries.map(\.name), ["ab", "", "", "中文"])
        let leading = CheatDocument(text: "*lead\n\(CheatFixtures.codeA)\n[H]\n*note\n\(CheatFixtures.codeB)\n")
        tests.expectEqual(leading.entries.count, 2)
        tests.expectEqual(leading.entries[0].name, "")
        tests.expectEqual(leading.entries[0].notes, ["lead"])
        tests.expectEqual(leading.entries[1].name, "H")
        tests.expectEqual(leading.entries[1].notes, ["note"])
        let dropped = CheatDocument(text: "*lead only\n[H]\n\(CheatFixtures.codeA)\n")
        tests.expectEqual(dropped.entries.count, 1)
        tests.expectEqual(dropped.entries[0].name, "H")
        tests.expectEqual(dropped.entries[0].notes, [])

        // NUL bytes inside a line are removed before parsing.
        let nul = CheatDocument(text: "[A]\n0012\u{0000}3456 00000063\n")
        tests.expectEqual(nul.entries[0].lines, [CheatFixtures.codeA])
    }

    tests.test("parse: *citra_enabled vs notes, ** prefix, // and # are invalid lines") {
        let text = "[A]\n*first\n*citra_enabled\n*second\n// comment\n# hash\n**literal star\n\(CheatFixtures.codeA)\n"
        let document = CheatDocument(text: text)
        let entry = document.entries[0]
        tests.expect(entry.enabled)
        tests.expectEqual(entry.notes, ["first", "second", "*literal star"])
        tests.expectEqual(entry.lines, ["// comment", "# hash", CheatFixtures.codeA])
        tests.expectEqual(entry.codeLineCount, 1)
        tests.expectEqual(entry.invalidLineCount, 2)
        // The canonical text always writes the marker before the notes, with
        // the invalid lines kept as written and the code line space-separated.
        let canonical = "[A]\n*citra_enabled\n*first\n*second\n**literal star\n// comment\n# hash\n\(CheatFixtures.codeA)\n\n"
        tests.expectEqual(document.text, canonical)
        tests.expectEqual(CheatDocument(text: canonical).text, canonical)
    }

    // MARK: Canonical ToString / round-trip

    tests.test("text: canonical layout, round-trip and code-line normalization") {
        let canonical = "[First]\n*citra_enabled\n*note one\n*note two\n\(CheatFixtures.codeA)\n\(CheatFixtures.codeB)\n\n[Second]\n\(CheatFixtures.codeC)\n\n"
        let document = CheatDocument(text: canonical)
        tests.expectEqual(document.text, canonical)
        tests.expectEqual(CheatDocument(text: document.text), document)
        tests.expectEqual(CheatDocument(text: "").text, "")

        // A non-space separator (dash, tab) is valid: the ninth character is
        // ignored. Both are canonicalized to a single space on write; invalid
        // lines (wrong length or non-hex) keep their trimmed text.
        let weird = "[W]\n00123456-00000063\n00123456\t00000063\n00123456  00000063\nnot  a  code\n"
        let weirdDoc = CheatDocument(text: weird)
        tests.expectEqual(weirdDoc.entries[0].lines, ["00123456-00000063", "00123456\t00000063", "00123456  00000063", "not  a  code"])
        tests.expectEqual(weirdDoc.entries[0].codeLineCount, 2)
        tests.expectEqual(weirdDoc.entries[0].invalidLineCount, 2)
        tests.expectEqual(weirdDoc.text, "[W]\n00123456 00000063\n00123456 00000063\n00123456  00000063\nnot  a  code\n\n")
    }

    tests.test("isCodeLine: 17 ASCII characters, 8 hex + any separator + 8 hex") {
        tests.expect(CheatDocument.isCodeLine("00123456 00000063"))
        tests.expect(CheatDocument.isCodeLine("00123456-00000063"))
        tests.expect(CheatDocument.isCodeLine("00123456\t00000063")) // any single ninth character
        tests.expect(CheatDocument.isCodeLine("00abcdef 00000063"))
        tests.expect(CheatDocument.isCodeLine("00ABCDEF 00000063"))
        tests.expect(!CheatDocument.isCodeLine("0012345 00000063"))
        tests.expect(!CheatDocument.isCodeLine("001234567 00000063"))
        tests.expect(!CheatDocument.isCodeLine("0012345G 00000063"))
        tests.expect(!CheatDocument.isCodeLine("00123456 0000006G"))
        tests.expect(!CheatDocument.isCodeLine("00123456  00000063")) // 18 characters
        tests.expect(!CheatDocument.isCodeLine("not a code"))
        tests.expect(!CheatDocument.isCodeLine("0012345é 00000063"))
    }

    // MARK: Limits

    tests.test("limits: 128 cheats, 1024 lines, 256 KiB and write refusal") {
        func entry(_ index: Int, lines: Int = 1) -> CheatEntry {
            CheatEntry(name: "C\(index)", enabled: false, notes: [], lines: Array(repeating: CheatFixtures.codeA, count: lines))
        }
        tests.expect(CheatDocument(entries: (0..<128).map { entry($0) }).limitIssues().isEmpty)
        tests.expectEqual(CheatDocument(entries: (0..<129).map { entry($0) }).limitIssues(), [.tooManyCheats(count: 129)])
        tests.expect(CheatDocument(entries: [entry(0, lines: 1024)]).limitIssues().isEmpty)
        tests.expectEqual(CheatDocument(entries: [entry(0, lines: 1025)]).limitIssues(), [.tooManyLines(name: "C0", count: 1025)])
        let huge = CheatDocument(entries: [CheatEntry(name: String(repeating: "x", count: 300_000), enabled: false, notes: [], lines: [CheatFixtures.codeA])])
        let issues = huge.limitIssues()
        tests.expectEqual(issues.count, 1)
        if case .fileTooLarge(let bytes)? = issues.first {
            tests.expect(bytes > CheatDocument.maxFileBytes)
            tests.expect(issues[0].localizedMessage.contains("262144") || issues[0].localizedMessage.contains("256"))
        } else {
            tests.fail("expected fileTooLarge, got \(issues)")
        }
        tests.expectEqual(CheatDocument.maxFileBytes, 256 * 1024)
        tests.expectEqual(CheatDocument.maxCheats, 128)
        tests.expectEqual(CheatDocument.maxLinesPerCheat, 1024)

        let documents = CheatFixtures.makeDocuments()
        defer { CheatFixtures.cleanUp(documents) }
        do {
            try CheatManager.write(huge, titleID: CheatFixtures.titleID)
            tests.fail("write should refuse a document past the limits")
        } catch let error as CheatFileError {
            if case .limit(let message) = error {
                tests.expect(message.contains("300") || message.contains("bytes"), message)
            } else {
                tests.fail("expected .limit, got \(error)")
            }
        } catch {
            tests.fail("expected CheatFileError, got \(error)")
        }
        tests.expect(!FileManager.default.fileExists(atPath: CheatManager.fileURL(titleID: CheatFixtures.titleID).path))
    }

    // MARK: Editor model

    tests.test("editor validation: name and code required, invalid lines warned with positions") {
        let base = CheatDocument(entries: [CheatEntry(name: "Old", enabled: true, notes: [], lines: [CheatFixtures.codeA])])
        let emptyName = base.validating(CheatDraft(name: "  ", notes: "", code: CheatFixtures.codeB, enabled: false), at: nil)
        tests.expect(!emptyName.canSave)
        tests.expectEqual(emptyName.blockingMessage, "Please enter a cheat name.")
        tests.expect(!emptyName.needsInvalidLineConfirmation)

        let emptyCode = base.validating(CheatDraft(name: "New", notes: "", code: " \n\n ", enabled: false), at: nil)
        tests.expect(!emptyCode.canSave)
        tests.expectEqual(emptyCode.blockingMessage, "Please enter the cheat code.")

        let mixed = base.validating(CheatDraft(name: "  New cheat  ", notes: "", code: "\(CheatFixtures.codeA)\r\nbad line\n\n\(CheatFixtures.codeB)\nbad two", enabled: true), at: nil)
        tests.expect(mixed.canSave)
        tests.expectEqual(mixed.name, "New cheat")
        tests.expectEqual(mixed.codeLines, [CheatFixtures.codeA, "bad line", CheatFixtures.codeB, "bad two"])
        tests.expectEqual(mixed.invalidLineNumbers, [2, 4])
        tests.expect(mixed.needsInvalidLineConfirmation)
        tests.expectEqual(mixed.invalidLineCount, 2)
        tests.expectEqual(mixed.invalidLineWarning, "2 line(s) are not valid code (line 2, 4); expected 8 hex + space + 8 hex; they are kept but will not run.")

        // Notes: trailing spaces/tabs dropped, trailing blank lines dropped,
        // interior blank lines kept, leading spaces kept.
        let notes = base.validating(CheatDraft(name: "N", notes: "  indented  \n\nsecond\t\n\n", code: CheatFixtures.codeA, enabled: false), at: nil)
        tests.expectEqual(notes.notes, ["  indented", "", "second"])
        tests.expect(notes.invalidLineWarning == nil)
    }

    tests.test("editor applying: add, replace, delete, enabled and limits") {
        let base = CheatDocument(entries: [
            CheatEntry(name: "One", enabled: true, notes: ["n"], lines: [CheatFixtures.codeA]),
            CheatEntry(name: "Two", enabled: false, notes: [], lines: [CheatFixtures.codeB]),
        ])
        let addDraft = CheatDraft(name: " Three ", notes: " note ", code: "\(CheatFixtures.codeC)", enabled: false)
        let added = base.applying(addDraft, at: nil)
        tests.expectEqual(added.entries.map(\.name), ["One", "Two", "Three"])
        tests.expectEqual(added.entries[2].notes, [" note"])
        tests.expectEqual(added.entries[2].lines, [CheatFixtures.codeC])
        tests.expect(!added.entries[2].enabled)

        let replaceDraft = CheatDraft(name: "Two edited", notes: "", code: "\(CheatFixtures.codeA)\n\(CheatFixtures.codeC)", enabled: true)
        let replaced = base.applying(replaceDraft, at: 1)
        tests.expectEqual(replaced.entries.map(\.name), ["One", "Two edited"])
        tests.expect(replaced.entries[1].enabled)
        tests.expectEqual(replaced.entries[1].lines, [CheatFixtures.codeA, CheatFixtures.codeC])

        let removed = base.removingEntry(at: 0)
        tests.expectEqual(removed.entries.map(\.name), ["Two"])
        tests.expectEqual(base.removingEntry(at: 9), base)
        tests.expectEqual(base.settingEnabled(at: 1, enabled: true).entries[1].enabled, true)
        tests.expectEqual(base.settingEnabled(at: 9, enabled: true), base)
        tests.expectEqual(base.removingEntry(at: 0).removingEntry(at: 0).entries, [])

        // A 129th cheat is blocked by the runtime limit, with a message.
        let full = CheatDocument(entries: (0..<128).map {
            CheatEntry(name: "C\($0)", enabled: false, notes: [], lines: [CheatFixtures.codeA])
        })
        let limitCheck = full.validating(CheatDraft(name: "Extra", notes: "", code: CheatFixtures.codeB, enabled: false), at: nil)
        tests.expect(!limitCheck.canSave)
        tests.expect(limitCheck.blockingMessage?.contains("129") == true, limitCheck.blockingMessage ?? "nil")
        tests.expectEqual(full.validating(CheatDraft(name: "One", notes: "", code: CheatFixtures.codeB, enabled: false), at: 0).canSave, true)
    }

    // MARK: File authority

    tests.test("CheatManager: title-id path, write, snapshot and diagnostics line") {
        let documents = CheatFixtures.makeDocuments()
        defer { CheatFixtures.cleanUp(documents) }
        tests.expectEqual(CheatManager.folderName, "Cheats")
        tests.expectEqual(CheatManager.fileURL(titleID: "0004000000197100").path,
                          documents.appendingPathComponent("Cheats").appendingPathComponent("0004000000197100.txt").path)
        tests.expectEqual(CheatManager.fileURL(titleID: "0x0004000000197100").lastPathComponent, "0004000000197100.txt")
        tests.expectEqual(CheatManager.fileURL(titleID: "0004000000197100").deletingLastPathComponent().lastPathComponent, "Cheats")

        let missing = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(!missing.exists)
        tests.expectEqual(missing.bytes, 0)
        tests.expect(missing.document == nil)
        tests.expect(missing.readError == nil)
        tests.expectEqual(CheatManager.summaryLine(titleID: CheatFixtures.titleID), "No cheat file")
        tests.expectEqual(CheatManager.diagnosticsLine(titleID: nil), "no game loaded (Documents/Cheats keeps one file per title)")

        let doc = CheatDocument(entries: [
            CheatEntry(name: "One", enabled: true, notes: ["note"], lines: [CheatFixtures.codeA, "bad line"]),
            CheatEntry(name: "Two", enabled: false, notes: [], lines: [CheatFixtures.codeB]),
        ])
        try? CheatManager.write(doc, titleID: CheatFixtures.titleID)
        let snap = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(snap.exists)
        tests.expect(snap.readError == nil)
        tests.expectEqual(snap.document, doc)
        tests.expectEqual(snap.entries.count, 2)
        tests.expectEqual(snap.bytes, doc.utf8ByteCount)
        tests.expectEqual(CheatManager.summaryLine(titleID: CheatFixtures.titleID), "2 cheats · 1 on · 1 lines not run")
        let diag = CheatManager.diagnosticsLine(titleID: CheatFixtures.titleID)
        tests.expect(diag.contains("file=Documents/Cheats/0004000000197100.txt"), diag)
        tests.expect(diag.contains("exists=1"), diag)
        tests.expect(diag.contains("entries=2"), diag)
        tests.expect(diag.contains("enabled=1"), diag)
        tests.expect(diag.contains("invalid_lines=1"), diag)

        let empty = CheatDocument()
        try? CheatManager.write(empty, titleID: CheatFixtures.titleID)
        let emptySnap = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(emptySnap.exists)
        tests.expectEqual(emptySnap.bytes, 0)
        tests.expectEqual(emptySnap.entries.count, 0)
        tests.expectEqual(CheatManager.summaryLine(titleID: CheatFixtures.titleID), "0 cheats · 0 on")
    }

    tests.test("CheatManager: non-UTF-8 read error, BOM normalization and canonical rewrite") {
        let documents = CheatFixtures.makeDocuments()
        defer { CheatFixtures.cleanUp(documents) }
        let url = CheatManager.fileURL(titleID: CheatFixtures.titleID)
        try? FileManager.default.createDirectory(at: CheatManager.folderURL, withIntermediateDirectories: true)
        try? Data([0xFF, 0xFE, 0x41]).write(to: url)
        let bad = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(bad.exists)
        tests.expectEqual(bad.readError, "The selected file is not UTF-8 text.")
        tests.expect(bad.document == nil)
        tests.expect(CheatManager.diagnosticsLine(titleID: CheatFixtures.titleID).contains("error=The selected file is not UTF-8 text."))

        // A BOM + CRLF + non-space separator file parses cleanly and a write
        // rewrites it as canonical LF text.
        let importText = "\u{FEFF}[Imported]\r\n*citra_enabled\r\n*note\r\n00123456-00000063\r\nbad\r\n"
        try? importText.write(to: url, atomically: true, encoding: .utf8)
        let imported = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(imported.readError == nil)
        tests.expectEqual(imported.entries.count, 1)
        tests.expectEqual(imported.entries[0].name, "Imported")
        tests.expect(imported.entries[0].enabled)
        if let document = imported.document {
            try? CheatManager.write(document, titleID: CheatFixtures.titleID)
        }
        let canonical = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        tests.expectEqual(canonical, "[Imported]\n*citra_enabled\n*note\n00123456 00000063\nbad\n\n")
        tests.expect(!canonical.hasPrefix("\u{FEFF}"))
        tests.expect(!canonical.contains("\r"))
    }

    tests.test("CheatManager: writeText and snapshot round-trip raw text; write refusal keeps the old file") {
        let documents = CheatFixtures.makeDocuments()
        defer { CheatFixtures.cleanUp(documents) }
        let raw = "[A]\n\(CheatFixtures.codeA)\n\n"
        try? CheatManager.writeText(raw, titleID: CheatFixtures.titleID)
        let snap = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expectEqual(snap.text, raw)
        tests.expectEqual(snap.entries.count, 1)

        // A refused limit write leaves the previous file intact.
        let tooMany = CheatDocument(entries: (0..<129).map {
            CheatEntry(name: "C\($0)", enabled: false, notes: [], lines: [CheatFixtures.codeA])
        })
        do {
            try CheatManager.write(tooMany, titleID: CheatFixtures.titleID)
            tests.fail("expected a limit refusal")
        } catch {
            tests.expect(error.localizedDescription.contains("129"), error.localizedDescription)
        }
        let after = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expectEqual(after.text, raw)
    }

    tests.test("editor validation: a note line named citra_enabled is refused; a leading space is a safe note") {
        let base = CheatDocument()
        let blocked = base.validating(
            CheatDraft(name: "N", notes: "note\ncitra_enabled", code: CheatFixtures.codeA, enabled: false), at: nil)
        tests.expect(!blocked.canSave)
        tests.expectEqual(blocked.blockingMessage, "This note line is reserved; it would turn the cheat on.")
        // Trailing spaces are normalized away before the reserved check, so a
        // trailing-space variant is the same dangerous note text.
        let trailing = base.validating(
            CheatDraft(name: "N", notes: "citra_enabled   ", code: CheatFixtures.codeA, enabled: false), at: nil)
        tests.expect(!trailing.canSave)
        // A leading space is safe: "* citra_enabled" is a note, not the marker.
        let safe = base.validating(
            CheatDraft(name: "N", notes: " citra_enabled\n*citra_enabled\n**x\n[x]\n//\n#", code: CheatFixtures.codeA, enabled: false), at: nil)
        tests.expect(safe.canSave, safe.blockingMessage ?? "nil")
        let doc = base.applying(
            CheatDraft(name: "N", notes: " citra_enabled\n*citra_enabled", code: CheatFixtures.codeA, enabled: false), at: nil)
        tests.expect(doc.text.contains("* citra_enabled\n**citra_enabled\n"), doc.text)
        let reparsed = CheatDocument(text: doc.text)
        tests.expect(!reparsed.entries[0].enabled, "the reserved-looking notes must not enable the cheat")
        tests.expectEqual(reparsed.entries[0].notes, [" citra_enabled", "*citra_enabled"])
    }

    tests.test("editor deleting the last cheat writes a 0-byte file and keeps the file") {
        let documents = CheatFixtures.makeDocuments()
        defer { CheatFixtures.cleanUp(documents) }
        let base = CheatDocument(entries: [CheatEntry(name: "Only", enabled: true, notes: [], lines: [CheatFixtures.codeA])])
        try? CheatManager.write(base, titleID: CheatFixtures.titleID)
        let emptied = base.removingEntry(at: 0)
        tests.expectEqual(emptied.entries.count, 0)
        try? CheatManager.write(emptied, titleID: CheatFixtures.titleID)
        let url = CheatManager.fileURL(titleID: CheatFixtures.titleID)
        tests.expect(FileManager.default.fileExists(atPath: url.path), "the file is kept, not deleted")
        tests.expectEqual((try? Data(contentsOf: url))?.count, 0)
        let snap = CheatManager.snapshot(titleID: CheatFixtures.titleID)
        tests.expect(snap.exists)
        tests.expectEqual(snap.bytes, 0)
        tests.expectEqual(snap.entries.count, 0)
        tests.expect(snap.document == emptied)
        tests.expectEqual(snap.document?.text, "")
    }

    // MARK: C-15 cross-implementation fixtures

    tests.test("C-15 fixtures: canonical text, entries and counts match the expected files (13 cases)") {
        let env = ProcessInfo.processInfo.environment["CHEAT_FIXTURES_DIR"]
        let fixtures = env.map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
        let inputDir = fixtures.appendingPathComponent("inputs", isDirectory: true)
        let expectedDir = fixtures.appendingPathComponent("expected", isDirectory: true)
        guard let jsonData = try? Data(contentsOf: expectedDir.appendingPathComponent("canonical-expected.json")),
              let cases = try? JSONDecoder().decode([String: CheatFixtureCase].self, from: jsonData) else {
            tests.fail("fixtures not found or unreadable at \(fixtures.path)")
            return
        }
        tests.expectEqual(cases.count, 13)
        var checked = 0
        for name in cases.keys.sorted() {
            guard let expected = cases[name],
                  let expectedText = try? String(contentsOf: expectedDir.appendingPathComponent("\(name).txt"), encoding: .utf8),
                  let inputData = try? Data(contentsOf: inputDir.appendingPathComponent("\(name).bin")),
                  let inputText = String(data: inputData, encoding: .utf8) else {
                tests.fail("fixture \(name) missing or not UTF-8")
                continue
            }
            let document = CheatDocument(text: inputText)
            tests.expectEqual(document.text, expectedText, "canonical text for \(name)")
            tests.expectEqual(document.text.utf8.count, expected.canonical_bytes, "canonical bytes for \(name)")
            tests.expectEqual(document.entries.count, expected.entries, "entries for \(name)")
            tests.expectEqual(document.entries.count, expected.rows.count, "rows for \(name)")
            for (i, row) in expected.rows.enumerated() where i < document.entries.count {
                let entry = document.entries[i]
                tests.expectEqual(entry.name, row.name, "name \(name)[\(i)]")
                tests.expectEqual(entry.enabled, row.enabled, "enabled \(name)[\(i)]")
                tests.expectEqual(entry.notes.count, row.notes, "notes \(name)[\(i)]")
                tests.expectEqual(entry.codeLineCount, row.lines_valid, "valid lines \(name)[\(i)]")
                tests.expectEqual(entry.invalidLineCount, row.invalidLines, "invalid lines \(name)[\(i)]")
                tests.expectEqual(entry.lines.count, row.lines_total, "total lines \(name)[\(i)]")
            }
            tests.expectEqual(CheatDocument(text: expectedText).text, expectedText, "idempotent \(name)")
            checked += 1
        }
        tests.expectEqual(checked, 13)
    }
}

private struct CheatFixtureCase: Decodable {
    let entries: Int
    let rows: [CheatFixtureRow]
    let canonical_bytes: Int
}

private struct CheatFixtureRow: Decodable {
    let name: String
    let enabled: Bool
    let notes: Int
    let lines_valid: Int
    let invalidLines: Int
    let lines_total: Int
}
