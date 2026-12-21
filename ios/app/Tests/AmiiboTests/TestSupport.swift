//
//  TestSupport.swift
//  Amiibo store unit tests (run with swiftc on macOS; no simulator, no app target)
//
//  A tiny assertion harness plus synthetic 540-byte dump helpers. Every fixture
//  is generated here from scratch: the repository and the test build never
//  contain a real amiibo dump, key or retail tag.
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

// MARK: - Synthetic dumps and temporary Documents folders

enum AmiiboFixtures {
    static let expectedBytes = 540

    /// A brand-new Documents folder under the system temporary directory.
    static func makeDocuments() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("3ds2apple-amiibo-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func cleanUp(_ documents: URL) {
        try? FileManager.default.removeItem(at: documents)
    }

    /// A 540-byte dump with byte `index` equal to seed + index (mod 256).
    static func dump(seed: UInt8, count: Int = expectedBytes) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        for index in 0..<count {
            bytes[index] = UInt8((Int(seed) + index) % 256)
        }
        return Data(bytes)
    }

    static func amiiboFolder(_ documents: URL) -> URL {
        documents.appendingPathComponent("Amiibo", isDirectory: true)
    }

    static func backupsFolder(_ documents: URL) -> URL {
        amiiboFolder(documents).appendingPathComponent("Backups", isDirectory: true)
    }

    /// Writes a dump into Documents/Amiibo (creating the folder), returning its URL.
    @discardableResult
    static func writeWorking(named name: String = "tag.bin", seed: UInt8 = 7,
                             count: Int = expectedBytes, documents: URL) -> URL {
        let url = amiiboFolder(documents).appendingPathComponent(name, isDirectory: false)
        try? FileManager.default.createDirectory(at: amiiboFolder(documents), withIntermediateDirectories: true)
        try? dump(seed: seed, count: count).write(to: url, options: .atomic)
        return url
    }

    /// Writes a backup copy directly under Backups/ (for restore-error tests).
    @discardableResult
    static func writeBackup(named name: String = "tag.bin", seed: UInt8 = 7,
                            count: Int = expectedBytes, documents: URL) -> URL {
        let url = backupsFolder(documents).appendingPathComponent(name, isDirectory: false)
        try? FileManager.default.createDirectory(at: backupsFolder(documents), withIntermediateDirectories: true)
        try? dump(seed: seed, count: count).write(to: url, options: .atomic)
        return url
    }

    static func bytes(at url: URL) -> Data? {
        try? Data(contentsOf: url)
    }
}