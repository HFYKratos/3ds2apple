//
//  SelfCheckCheats.swift
//  3ds2apple macOS launcher
//
//  Self-check part 6: the launcher-side Citra/Azahar cheat archive (0.6.6
//  parity with app CheatDocument and runtime zk_cheats_load/zk_cheats_save):
//  BOM/NUL/CRLF, header char safety, notes/enable markers, retained invalid
//  lines, limits, canonical text, archive import/replace/remove and push plan.
//

import Foundation

@MainActor
enum SelfCheckCheats {
    static func checks() -> [SelfCheck.Check] {
        var checks: [SelfCheck.Check] = []
        func expect(_ name: String, _ condition: Bool, _ detail: String = "") {
            checks.append(SelfCheck.Check(name: name, passed: condition, detail: condition ? "" : detail))
        }
        func canonical(_ sections: [[String]]) -> String {
            guard !sections.isEmpty else { return "" }
            return sections.map { $0.joined(separator: "\n") }.joined(separator: "\n\n") + "\n\n"
        }
        func errorCode(_ body: () throws -> Void) -> String {
            do { try body(); return "none" } catch let error as LauncherCheatError { return error.code } catch { return String(describing: error) }
        }

        let title = "0004000000197100"
        let sample = "* Example codes-Asuna\n[60fps]\n0088E584 EDD61A0C\n60D3A040 00000000\nB0D3A040 00000000\n006A34A0 42700000\nD2000000 00000000\n\n[Anti-aliasing off]\n*citra_enabled\n60D3A040 00000000\nB0D3A040 00000000\nDC000000 FFFA8470\n00000000 008F432A\nD2000000 00000000\n"
        let sampleCanonical = canonical([
            ["[60fps]", "0088E584 EDD61A0C", "60D3A040 00000000", "B0D3A040 00000000", "006A34A0 42700000", "D2000000 00000000"],
            ["[Anti-aliasing off]", "*citra_enabled", "60D3A040 00000000", "B0D3A040 00000000", "DC000000 FFFA8470", "00000000 008F432A", "D2000000 00000000"],
        ])

        // 1. Sample parse, canonical text and round-trip.
        do {
            let document = try LauncherCheatStore.parseText(sample)
            expect("cheats: sample parses 2 cheats / 10 code lines / 0 invalid",
                   document.cheatCount == 2 && document.codeLines == 10 && document.invalidLines == 0 && document.noteLines == 0,
                   "\(document.cheatCount)/\(document.codeLines)/\(document.invalidLines)")
            expect("cheats: sample names, enabled and note counts",
                   document.enabledCheats == 1 && document.entries[0].name == "60fps" && document.entries[1].name == "Anti-aliasing off" && document.entries[1].enabled,
                   document.entries.map { $0.name }.joined(separator: ","))
            expect("cheats: canonical text matches app/core format", document.text == sampleCanonical, document.text)
            let roundTrip = try LauncherCheatStore.parseText(document.text)
            expect("cheats: canonical text round-trips idempotently", roundTrip == document && roundTrip.text == document.text)
            let crlf = try LauncherCheatStore.parseText(sample.replacingOccurrences(of: "\n", with: "\r\n"))
            expect("cheats: CRLF input is normalized to LF canonical", crlf.text == sampleCanonical && !crlf.text.contains("\r"))
        } catch {
            expect("cheats: sample parse fixture", false, String(describing: error))
        }

        // 2. Exact enable marker, notes anywhere, stars kept in note text.
        do {
            let text = "[a]\n*citra_enabled\n*by someone\n**x\n*Citra_enabled\n00123456 00000001\n"
            let document = try LauncherCheatStore.parseText(text)
            let entry = document.entries.first
            expect("cheats: exact marker enables, other star lines are notes",
                   entry?.enabled == true && entry?.noteLines == 3 && entry?.codeLines == 1 && entry?.invalidLines == 0,
                   String(describing: entry))
            expect("cheats: notes are written before code with original stars",
                   document.text == canonical([["[a]", "*citra_enabled", "*by someone", "**x", "*Citra_enabled", "00123456 00000001"]]), document.text)
            let lateNotes = try LauncherCheatStore.parseText("[a]\n00123456 00000001\n*late note\n")
            expect("cheats: notes after code move before code in canonical text",
                   lateNotes.text == canonical([["[a]", "*late note", "00123456 00000001"]]), lateNotes.text)
            let repeated = try LauncherCheatStore.parseText("[a]\n*citra_enabled\n00123456 00000001\n*citra_enabled\n")
            expect("cheats: repeated enable marker is written once",
                   repeated.text == canonical([["[a]", "*citra_enabled", "00123456 00000001"]]), repeated.text)
        } catch {
            expect("cheats: notes/enable fixture", false, String(describing: error))
        }

        // 3. Section rules: empty/no-line sections drop, enabled never leaks.
        do {
            let text = "[empty]\n*citra_enabled\n*note\n[a]\n*citra_enabled\n00123456 00000001\n[b]\n00123456 00000002\n"
            let document = try LauncherCheatStore.parseText(text)
            expect("cheats: section with no lines is dropped and enabled does not leak",
                   document.cheatCount == 2 && document.entries[0].name == "a" && document.entries[0].enabled
                   && document.entries[1].name == "b" && !document.entries[1].enabled && document.entries[1].noteLines == 0,
                   document.entries.map { $0.name + ":" + String($0.enabled) }.joined(separator: ","))
            expect("cheats: dropped section is absent from canonical text",
                   document.text == canonical([["[a]", "*citra_enabled", "00123456 00000001"], ["[b]", "00123456 00000002"]]), document.text)
        } catch {
            expect("cheats: section fixture", false, String(describing: error))
        }

        // 4. Pre-header lines become an initial unnamed section; pre-header notes without lines drop.
        do {
            let document = try LauncherCheatStore.parseText("*pre note\n0012345 00000001\n[after]\n00123456 00000002\n")
            expect("cheats: pre-header lines form initial unnamed section",
                   document.cheatCount == 2 && document.entries[0].name == "" && document.entries[0].noteLines == 1
                   && document.entries[0].invalidLines == 1 && document.entries[0].codeLines == 0 && document.entries[1].name == "after",
                   String(describing: document.entries))
            expect("cheats: unnamed initial section is written as []",
                   document.text == canonical([["[]", "*pre note", "0012345 00000001"], ["[after]", "00123456 00000002"]]), document.text)
            let notesOnly = try LauncherCheatStore.parseText("*pre note\n*citra_enabled\n[after]\n00123456 00000002\n")
            expect("cheats: pre-header notes without lines are dropped on header",
                   notesOnly.cheatCount == 1 && notesOnly.entries[0].name == "after" && !notesOnly.entries[0].enabled && notesOnly.entries[0].noteLines == 0,
                   String(describing: notesOnly.entries))
        } catch {
            expect("cheats: pre-header fixture", false, String(describing: error))
        }

        // 5. Header character safety: missing ], empty name, CJK, combining, emoji, embedded ].
        do {
            let text = "[abc\n00123456 00000001\n[]\n00123456 00000002\n[中文]\n00123456 00000003\n[é\n00123456 00000004\n[a]b]\n00123456 00000005\n[😀]\n00123456 00000006\n"
            let document = try LauncherCheatStore.parseText(text)
            expect("cheats: header drops first/last character without panicking",
                   document.entries.map { $0.name } == ["ab", "", "中文", "", "a]b", "😀"],
                   document.entries.map { $0.name }.joined(separator: "|"))
            expect("cheats: canonical headers always close the bracket",
                   document.text == canonical([
                       ["[ab]", "00123456 00000001"],
                       ["[]", "00123456 00000002"],
                       ["[中文]", "00123456 00000003"],
                       ["[]", "00123456 00000004"],
                       ["[a]b]", "00123456 00000005"],
                       ["[😀]", "00123456 00000006"],
                   ]), document.text)
        } catch {
            expect("cheats: header fixture", false, String(describing: error))
        }

        // 6. Invalid lines and // # are retained (not rejected, not comments).
        do {
            let text = "[mixed]\n0012345 00000001\n00123456 00000002\n// note\n# hash\n"
            let document = try LauncherCheatStore.parseText(text)
            let entry = document.entries.first
            expect("cheats: invalid lines and // # are retained and counted",
                   document.cheatCount == 1 && entry?.codeLines == 1 && entry?.invalidLines == 3 && document.invalidLines == 3,
                   String(describing: entry))
            expect("cheats: invalid lines are written back unchanged",
                   document.text == canonical([["[mixed]", "0012345 00000001", "00123456 00000002", "// note", "# hash"]]), document.text)
        } catch {
            expect("cheats: invalid lines fixture", false, String(describing: error))
        }

        // 7. Code lines: 17 ASCII chars, 8 hex + any one separator + 8 hex; separator canonicalized to space.
        do {
            let valid = ["00123456 00000001", "abcdef01 89abcdef", "00123456\t00000001", "00123456X00000001"]
            let invalid = ["00123456  00000001", "0012345 000000001", "0012345 00000001", "00123456 0000000G", "0012345Z 00000001", "00123456 00000001 00000002", "0012345é 00000001"]
            let document = try LauncherCheatStore.parseText("[t]\n" + (valid + invalid).joined(separator: "\n") + "\n")
            let entry = document.entries.first
            expect("cheats: code line validity is strict 17 ASCII chars",
                   entry?.codeLines == 4 && entry?.invalidLines == 7 && entry?.lineCount == 11,
                   String(describing: entry))
            expect("cheats: canonical text normalizes valid separators to one space",
                   document.text == canonical([["[t]", "00123456 00000001", "abcdef01 89abcdef", "00123456 00000001", "00123456 00000001"] + invalid]), document.text)
        } catch {
            expect("cheats: code-line fixture", false, String(describing: error))
        }

        // 8. Split on LF only: CRLF trims CR, VT stays inside a line and is trimmed at ends.
        do {
            let text = "  [a]  \r\n\t00123456 00000001\r\n00123456\u{000B}00000001\n\u{000B}00123456 00000001\n"
            let document = try LauncherCheatStore.parseText(text)
            let entry = document.entries.first
            expect("cheats: CRLF/VT lines parse with trim and LF-only split",
                   entry?.codeLines == 3 && entry?.invalidLines == 0, String(describing: entry))
            expect("cheats: canonical output is LF with single-space separators",
                   document.text == canonical([["[a]", "00123456 00000001", "00123456 00000001", "00123456 00000001"]]) && !document.text.contains("\r"), document.text)
            let crOnly = try LauncherCheatStore.parseText("[a]\r00123456 00000001\r")
            expect("cheats: lone CR is not a line break", crOnly.cheatCount == 0, String(describing: crOnly.entries))
        } catch {
            expect("cheats: line-ending fixture", false, String(describing: error))
        }

        // 9. BOM, NUL and non-UTF-8.
        do {
            var bom = Data([0xEF, 0xBB, 0xBF])
            bom.append(Data("[a]\n00123456 00000001\n".utf8))
            let document = try LauncherCheatStore.parse(data: bom, label: "bom.txt")
            expect("cheats: one leading UTF-8 BOM is dropped",
                   document.cheatCount == 1 && document.entries[0].name == "a" && document.entries[0].codeLines == 1,
                   String(describing: document.entries))
            let nul = try LauncherCheatStore.parseText("[a]\0\n0012345\0 00000001\n00123456 00000002\n")
            let entry = nul.entries.first
            expect("cheats: NULs are ignored before parsing",
                   entry?.name == "a" && entry?.codeLines == 1 && entry?.invalidLines == 1, String(describing: entry))
            let notUtf8 = errorCode { _ = try LauncherCheatStore.parse(data: Data([0x5B, 0x61, 0x5D, 0x0A, 0xFF, 0xFE, 0x0A]), label: "bad.txt") }
            expect("cheats: non-UTF-8 bytes are rejected", notUtf8 == "cheat_not_utf8", notUtf8)
        } catch {
            expect("cheats: BOM/NUL fixture", false, String(describing: error))
        }

        // 10. Empty and zero-cheat files are valid.
        do {
            for text in ["", "* only a comment\n", "[empty name section]\n", "[empty name section]\n*note\n", "[]\n"] {
                let document = try LauncherCheatStore.parseText(text)
                expect("cheats: empty/no-cheat file parses as zero cheats (\(text.prefix(12)))", document.cheatCount == 0 && document.text == "", document.text)
            }
        } catch {
            expect("cheats: empty fixture", false, String(describing: error))
        }

        // 11. Limits: 128 cheats, 1024 retained lines (invalid included), 256 KiB raw/canonical.
        do {
            let many = (0..<LauncherCheatStore.maxCheats).map { "[c\($0)]\n00123456 00000001\n" }.joined()
            let ok = try LauncherCheatStore.parseText(many)
            expect("cheats: 128 cheats accepted", ok.cheatCount == 128, String(ok.cheatCount))
            let tooMany = many + "[c128]\n00123456 00000001\n"
            expect("cheats: 129 cheats rejected", errorCode { _ = try LauncherCheatStore.parseText(tooMany) } == "cheat_too_many_cheats")
            let long = "[long]\n" + String(repeating: "00123456 00000001\n", count: LauncherCheatStore.maxLinesPerCheat)
            let okLong = try LauncherCheatStore.parseText(long)
            expect("cheats: 1024 lines accepted", okLong.codeLines == 1024 && okLong.invalidLines == 0)
            let tooLong = long + "not a code line\n"
            expect("cheats: 1025 retained lines (invalid included) rejected", errorCode { _ = try LauncherCheatStore.parseText(tooLong) } == "cheat_too_many_lines")
            let mixedLong = "[long]\n" + String(repeating: "00123456 00000001\n", count: 1023) + "not a code line\n"
            let mixed = try LauncherCheatStore.parseText(mixedLong)
            expect("cheats: 1023 code + 1 invalid line accepted", mixed.lineCount == 1024 && mixed.invalidLines == 1)
            let tooBig = String(repeating: "x", count: LauncherCheatStore.maxFileBytes + 1)
            expect("cheats: raw file over 256 KiB rejected", errorCode { _ = try LauncherCheatStore.parseText(tooBig) } == "cheat_file_too_large")
            let boundary = String(repeating: " ", count: LauncherCheatStore.maxFileBytes)
            let boundaryDoc = try LauncherCheatStore.parseText(boundary)
            expect("cheats: 256 KiB whitespace boundary accepted as zero cheats", boundaryDoc.cheatCount == 0 && boundaryDoc.text == "")
            let invalidLine = "//" + String(repeating: "x", count: 2038)
            let expansion = (0..<128).map { "[s" + String(format: "%03d", $0) + "]\n" + invalidLine }.joined(separator: "\n")
            expect("cheats: canonical-expansion fixture raw is 262,143 bytes", expansion.utf8.count == 262143, String(expansion.utf8.count))
            expect("cheats: canonical expansion past 256 KiB rejected", errorCode { _ = try LauncherCheatStore.parseText(expansion) } == "cheat_file_too_large")
        } catch {
            expect("cheats: limits fixture", false, String(describing: error))
        }

        // 12. File validation, archive import/replace/remove, canonical bytes, defensive find.
        do {
            let fm = FileManager.default
            let temp = fm.temporaryDirectory.appendingPathComponent("zl-cheat-selfcheck-" + UUID().uuidString, isDirectory: true)
            try fm.createDirectory(at: temp, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: temp) }
            func writeSource(_ name: String, _ text: String) -> String {
                let path = temp.appendingPathComponent(name).path
                try? Data(text.utf8).write(to: URL(fileURLWithPath: path))
                return path
            }
            let source = writeSource(title + ".txt", sample)
            let mismatch = writeSource("0004000000000001.txt", sample)
            expect("cheats: mismatched title ID rejected", errorCode { _ = try LauncherCheatStore.validateSource(mismatch, expectedTitleID: title) } == "cheat_title_mismatch")
            for bad in [title + ".dat", "not-a-title.txt", "000400000019710.txt", "00040000001971000.txt"] {
                let badPath = writeSource(bad, sample)
                expect("cheats: malformed file name rejected (\(bad))", errorCode { _ = try LauncherCheatStore.validateSource(badPath, expectedTitleID: title) } == "cheat_filename_invalid")
            }
            let lower = writeSource(title.lowercased() + ".txt", sample)
            let lowerDoc = try LauncherCheatStore.validateSource(lower, expectedTitleID: title)
            expect("cheats: lowercase title ID file maps to the card", lowerDoc.cheatCount == 2)

            let workspace = temp.appendingPathComponent("ws", isDirectory: true).path
            let stored = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: title, englishName: "MONSTER HUNTER XX", sourcePath: source, overwrite: false)
            expect("cheats: import writes the canonical text into the archive folder",
                   stored.filePath.contains(title + " - MONSTER HUNTER XX") && stored.filePath.hasSuffix(title + ".txt")
                   && stored.cheatCount == 2 && stored.codeLines == 10 && stored.invalidLines == 0 && stored.noteLines == 0
                   && (try? String(contentsOfFile: stored.filePath, encoding: .utf8)) == sampleCanonical,
                   stored.filePath)
            expect("cheats: find resolves the archive by lowercase title ID",
                   LauncherCheatStore.find(workspaceRoot: workspace, titleID: title.lowercased())?.filePath == stored.filePath)
            expect("cheats: re-import without overwrite is refused",
                   errorCode { _ = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: title, englishName: "MONSTER HUNTER XX", sourcePath: source, overwrite: false) } == "cheat_already_imported")
            let replacement = writeSource(title + ".txt", "[replacement]\n00123456 00000001\n")
            let replaced = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: title, englishName: "New Name", sourcePath: replacement, overwrite: true)
            let folders = (try? fm.contentsOfDirectory(atPath: LauncherCheatStore.root(workspaceRoot: workspace).path)) ?? []
            expect("cheats: overwrite replaces the old display-name folder",
                   replaced.cheatCount == 1 && replaced.codeLines == 1 && folders == [title + " - New Name"], folders.joined(separator: ","))
            let emptySource = writeSource(title + ".txt", "")
            let emptyStored = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: title, englishName: "New Name", sourcePath: emptySource, overwrite: true)
            expect("cheats: empty file imports as a zero-byte archive file",
                   emptyStored.bytes == 0 && emptyStored.cheatCount == 0 && (try? Data(contentsOf: URL(fileURLWithPath: emptyStored.filePath))) == Data(),
                   "\(emptyStored.bytes)")
            expect("cheats: remove deletes the archive folder and is idempotent",
                   LauncherCheatStore.remove(workspaceRoot: workspace, titleID: title) && LauncherCheatStore.find(workspaceRoot: workspace, titleID: title) == nil && !LauncherCheatStore.remove(workspaceRoot: workspace, titleID: title))
            let corruptStored = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: title, englishName: "New Name", sourcePath: source, overwrite: true)
            try? Data([0xFF, 0xFE, 0xFD]).write(to: URL(fileURLWithPath: corruptStored.filePath))
            let corruptFound = LauncherCheatStore.find(workspaceRoot: workspace, titleID: title)
            expect("cheats: find is defensive on a corrupt archive file",
                   corruptFound != nil && corruptFound?.cheatCount == 0 && corruptFound?.codeLines == 0 && corruptFound?.invalidLines == 0 && corruptFound?.bytes == 3,
                   String(describing: corruptFound))
            _ = LauncherCheatStore.remove(workspaceRoot: workspace, titleID: title)
        } catch {
            expect("cheats: archive fixture", false, String(describing: error))
        }

        // 13. Deploy push plan carries the stored cheat to Documents/Cheats/<TITLEID>.txt.
        MockFixtures.ensurePackageTree()
        if let game = MockFixtures.games().first, let manifest = MockFixtures.manifests()[game.titleID] {
            let fm = FileManager.default
            let cheatSourceDir = fm.temporaryDirectory.appendingPathComponent("zl-cheat-push-" + UUID().uuidString, isDirectory: true)
            try? fm.createDirectory(at: cheatSourceDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: cheatSourceDir) }
            let cheatPath = cheatSourceDir.appendingPathComponent(game.titleID + ".txt").path
            try? Data(sample.utf8).write(to: URL(fileURLWithPath: cheatPath))
            do {
                let workspace = MockFixtures.root.path
                let stored = try LauncherCheatStore.importFile(workspaceRoot: workspace, titleID: game.titleID, englishName: "Pokemon Y", sourcePath: cheatPath, overwrite: true)
                defer { _ = LauncherCheatStore.remove(workspaceRoot: workspace, titleID: game.titleID) }
                var cheatGame = game
                cheatGame.cheat = stored
                let planner = PushPlanner(outRoot: MockFixtures.outRoot, bundleID: "com.kratos.3ds2apple.installed")
                let plan = try planner.plan(game: cheatGame, manifest: manifest, device: MockFixtures.devices.first, stagingDirectory: MockFixtures.stagingRoot)
                let cheatFile = plan.files.first { $0.remotePath == "Documents/Cheats/" + game.titleID.uppercased() + ".txt" }
                expect("cheats: push plan sends the archive file to Documents/Cheats/TITLEID.txt",
                       cheatFile != nil && cheatFile?.localPath == stored.filePath && cheatFile?.bytes == stored.bytes && cheatFile?.sha256 == stored.sha256,
                       String(describing: cheatFile))
                expect("cheats: push plan keeps GameInfo.json last with a cheat file", plan.files.last?.name == "GameInfo.json", plan.files.last?.name ?? "nil")
            } catch {
                expect("cheats: push plan fixture", false, String(describing: error))
            }
        } else {
            expect("cheats: push plan fixture", false, "no mock game or manifest")
        }

        return checks
    }
}
