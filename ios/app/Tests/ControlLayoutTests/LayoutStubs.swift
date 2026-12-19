//
//  LayoutStubs.swift
//  ControlLayoutTests
//
//  Pure-Swift stubs for symbols that ControlLayout.swift / the tests use but that
//  live in UIKit-bound app files (not compiled by this pure test runner). Keep in
//  sync with the real definitions:
//    - ZKButton: ios/ZakuroBridge.h ZK_BUTTON_* bits (mirrored in InputState.swift)
//  ControlElement.minimumDiameter, the D-pad group helpers and ControlFrame live
//  in GameViewGeometry.swift, which is Foundation/CoreGraphics only apart from
//  two `#if canImport(UIKit)` live-window accessors and is compiled by this runner
//  (0.6.3), so no duplicate mirrors are needed here.
//

import Foundation
import CoreGraphics

enum ZKButton {
    static let a = UInt32(1 << 0)
    static let b = UInt32(1 << 1)
    static let select = UInt32(1 << 2)
    static let start = UInt32(1 << 3)
    static let right = UInt32(1 << 4)
    static let left = UInt32(1 << 5)
    static let up = UInt32(1 << 6)
    static let down = UInt32(1 << 7)
    static let r = UInt32(1 << 8)
    static let l = UInt32(1 << 9)
    static let x = UInt32(1 << 10)
    static let y = UInt32(1 << 11)
    static let zl = UInt32(1 << 14)
    static let zr = UInt32(1 << 15)
}
