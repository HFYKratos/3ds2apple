//
//  TestSupport.swift
//  MotionTilt pure tests (swiftc on the macOS VM; no simulator/app).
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

    func expectClose(_ actual: Double, _ expected: Double, tolerance: Double = 0.0001,
                     _ message: @autoclosure () -> String = "") {
        if !actual.isFinite || abs(actual - expected) > tolerance {
            fail("expected \(expected) +/-\(tolerance), got \(actual) \(message())")
        }
    }

    /// Vector comparison with the default radian tolerance; the fourth argument
    /// is the optional message.
    func expectVector(_ actual: MotionTiltVector, _ expectedX: Double, _ expectedY: Double,
                      _ message: @autoclosure () -> String = "") {
        expectVector(actual, expectedX, expectedY, 0.0001, message())
    }

    /// Vector comparison with an explicit tolerance (for degree-valued checks).
    func expectVector(_ actual: MotionTiltVector, _ expectedX: Double, _ expectedY: Double,
                      _ tolerance: Double, _ message: @autoclosure () -> String = "") {
        expectClose(actual.x, expectedX, tolerance: tolerance, "x \(message())")
        expectClose(actual.y, expectedY, tolerance: tolerance, "y \(message())")
    }

    func finish() -> Int32 {
        if failures.isEmpty {
            print("PASS \(testsRun) tests")
            return 0
        }
        print("FAILED \(failures.count) of \(testsRun) tests:")
        for failure in failures { print("  - \(failure)") }
        return 1
    }
}

let tests = TestHarness()

/// Radians -> degrees for readable vector assertions.
func degrees(_ vector: MotionTiltVector) -> (x: Double, y: Double) {
    (vector.x * 180 / .pi, vector.y * 180 / .pi)
}

func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }