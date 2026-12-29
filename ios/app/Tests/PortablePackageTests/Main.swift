//
//  Main.swift
//  PortablePackage tests: @main entry point so the suite can be compiled with
//  swiftc on the macOS VM (no XCTest bundle, no simulator).
//

import Foundation

@main
struct PortablePackageTestsMain {
    static func main() {
        runPortablePackageTests()
        runPortablePackageSmokeTests()
        exit(tests.finish())
    }
}
