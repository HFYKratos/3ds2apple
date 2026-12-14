//
//  Main.swift
//  FreeRunPacer tests: @main entry point so the suite can be compiled with
//  swiftc on the macOS VM (no XCTest bundle, no simulator).
//

import Foundation

@main
struct FreeRunPacerTestsMain {
    static func main() {
        runFreeRunPacerTests()
        exit(tests.finish())
    }
}
