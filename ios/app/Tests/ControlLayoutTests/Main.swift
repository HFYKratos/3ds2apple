//
//  Main.swift
//  ControlLayoutTests: @main entry point for swiftc on the macOS VM.
//

import Foundation

@main
struct ControlLayoutTestsMain {
    static func main() {
        runControlLayoutTests()
        exit(tests.finish())
    }
}
