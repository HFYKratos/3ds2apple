//
//  Main.swift
//  Cheat document/manager unit tests: @main entry point so the suite can be
//  compiled with swiftc on macOS (no XCTest bundle, no simulator).
//

import Foundation

@main
struct CheatTestsMain {
    static func main() {
        runCheatDocumentTests()
        exit(tests.finish())
    }
}
