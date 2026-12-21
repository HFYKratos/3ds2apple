//
//  Main.swift
//  Amiibo store unit tests: @main entry point so the suite can be compiled with
//  swiftc on macOS (no XCTest bundle, no simulator).
//

import Foundation

@main
struct AmiiboTestsMain {
    static func main() {
        runAmiiboStoreTests()
        exit(tests.finish())
    }
}