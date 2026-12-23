//
//  TestSupport.swift
//  Cheat document/manager unit tests (run with swiftc on macOS; no simulator).
//
//  A tiny assertion harness plus test stubs for the three app symbols
//  CheatManager uses outside its own file (StorageInspector.documentsURL,
//  AtomicFileWriter.write, GameCatalog.normalizedTitleID). Every fixture is
//  synthetic: the repository never contains a game's cheat file.
//

import Foundation

// MARK: - Harness

final class TestHarness {
    static let shared = TestHarness()

    private(set) var failures: [String] = []
    private(set) var testsRun = 0
    private var currentTest = "?"
    private var currentTestFailed = false

    func test(_ name: String, _ body: () throws -> Void) {
        currentTest = name
        currentTestFailed = false
        testsRun += 1
        do {
            try body()
        } catch {
            fail("threw \(error)")
        }
        if currentTestFailed {
            print("FAIL \(name)")
        } else {
            print("ok   \(name)")
        }
    }

    func fail(_ message: String) {
        currentTestFailed = true
        failures.append("\(currentTest): \(message)")
    }

    func expect(_ condition: Bool, _ message: @autoclosure () -> String = "") {
        if !condition { fail(message()) }
    }

    func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "") {
        if actual != expected {
            fail("expected \(expected), got \(actual) \(message)")
        }
    }

    func finish() -> Int32 {
        print("")
        if failures.isEmpty {
            print("PASS \(testsRun) tests")
            return 0
        }
        print("FAILED \(failures.count) of \(testsRun) tests:")
        for failure in failures {
            print(" - \(failure)")
        }
        return 1
    }
}

let tests = TestHarness.shared

// MARK: - Test stubs for the app symbols CheatManager reads

/// Test-controlled Documents folder (the app points this at the app container).
enum StorageInspector {
    static var documentsURL: URL = FileManager.default.temporaryDirectory
}

/// The app's atomic writer; the stub uses Foundation's atomic write so the
/// manager's write/refuse paths behave the same on the test host.
enum AtomicFileWriter {
    static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }
}

/// The title-id normaliser used by CheatManager.fileURL: 16 hex digits
/// (optionally 0x-prefixed), upper-cased; anything else falls back to nil.
enum GameCatalog {
    static func normalizedTitleID(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("0x") || text.hasPrefix("0X") { text.removeFirst(2) }
        guard text.count == 16, text.allSatisfy({ $0.isHexDigit }) else { return nil }
        return text.uppercased()
    }
}

// MARK: - Fixtures

enum CheatFixtures {
    static let titleID = "0004000000197100"
    static let codeA = "00123456 00000063"
    static let codeB = "00123457 00000001"
    static let codeC = "00123458 00000002"

    /// A brand-new Documents folder under the system temporary directory; the
    /// manager's documents root is pointed at it.
    static func makeDocuments() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("3ds2apple-cheat-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        StorageInspector.documentsURL = url
        return url
    }

    static func cleanUp(_ documents: URL) {
        try? FileManager.default.removeItem(at: documents)
    }

    /// A cheat line that is not a valid code, kept by the runtime as invalid.
    static let invalidLine = "this is not a code"
}
