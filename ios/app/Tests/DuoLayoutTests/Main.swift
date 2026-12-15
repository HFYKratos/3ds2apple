//
//  Main.swift
//  Duo layout unit tests: @main entry point so the suite can be compiled with
//  swiftc on the macOS VM (no XCTest bundle, no simulator, no app target).
//

import Foundation

@main
struct DuoLayoutTestsMain {
    static func main() {
        runDuoLayoutTests()
        runErgonomicsTests()
        runTouchTargetTests()
        runWideColumnTests()
        runClamshellTests()
        runDpadTests()
        exit(tests.finish())
    }
}
