//
//  Main.swift
//  MotionTiltTests: @main entry point for swiftc on the macOS VM.
//

import Foundation

@main
struct MotionTiltTestsMain {
    static func main() {
        runMotionTiltTests()
        exit(tests.finish())
    }
}
