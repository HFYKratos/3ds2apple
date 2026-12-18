//
//  Main.swift
//  ControllerMappingTests: @main entry point for swiftc on the macOS VM.
//

import Foundation

@main
struct ControllerMappingTestsMain {
    static func main() {
        runControllerMappingTests()
        exit(tests.finish())
    }
}
