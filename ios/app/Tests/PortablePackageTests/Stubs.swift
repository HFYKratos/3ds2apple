//
//  Stubs.swift
//  Minimal app symbols the pure 0.7.0 PC-free parser files reference:
//  DocumentsGamePacks.scan() logs through AppLog and resolves Documents through
//  StorageInspector. The tests never touch the real app container.
//

import Foundation

enum StorageInspector {
    static var documentsURL: URL {
        URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("pcfree-unit-documents", isDirectory: true)
    }
}

enum AppLog {
    static func log(_ format: String, _ arguments: CVarArg...) {}
}
