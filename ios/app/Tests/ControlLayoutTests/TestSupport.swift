//
//  TestSupport.swift
//  ControlLayout unit tests (swiftc on the macOS VM or a Mac; no simulator/app).
//  Minimal assertion harness copied in spirit from the other pure test suites.
//

import Foundation

final class TestHarness {
    private(set) var failures: [String] = []
    private(set) var testsRun = 0
    private var currentTest = "?"
    private var currentTestFailed = false

    func test(_ name: String, _ body: () throws -> Void) {
        currentTest = name
        currentTestFailed = false
        testsRun += 1
        do { try body() } catch { fail("threw \(error)") }
        if currentTestFailed { print("FAIL \(name)") } else { print("ok   \(name)") }
    }

    func fail(_ message: String) {
        currentTestFailed = true
        failures.append("\(currentTest): \(message)")
    }

    func expect(_ condition: Bool, _ message: @autoclosure () -> String = "") {
        if !condition { fail(message()) }
    }

    func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "") {
        if actual != expected { fail("expected \(expected), got \(actual) \(message)") }
    }

    func expectNil<T>(_ value: T?, _ message: @autoclosure () -> String = "") {
        if value != nil { fail(message()) }
    }

    func expectClose(_ actual: Double, _ expected: Double, _ tolerance: Double = 0.0015, _ label: String = "") {
        if abs(actual - expected) > tolerance {
            fail("\(label) expected \(expected), got \(actual) (tol \(tolerance))")
        }
    }

    func finish() -> Int32 {
        if failures.isEmpty {
            print("PASS \(testsRun) tests")
            return 0
        }
        print("FAILED \(failures.count) of \(testsRun) tests")
        for failure in failures { print("  - \(failure)") }
        return 1
    }
}

let tests = TestHarness()
