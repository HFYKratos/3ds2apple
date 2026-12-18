//
//  ControllerMappingTests.swift
//  Pure tests for the 0.6.2-beta2 face-button layout: auto detection
//  (Nintendo/Xbox/PlayStation/unknown), Auto vs manual effective layout, and the
//  positional A/B & X/Y swap used by Auto-Map (task-101 item 3 P0).
//

import Foundation

func runControllerMappingTests() {
    tests.test("auto detects Xbox by productCategory, vendorName or Xbox input profile") {
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Xbox Series X", vendorName: nil), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Xbox One", vendorName: nil), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: "Xbox Wireless Controller"), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: "Microsoft Corporation"), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: nil, isXboxProfile: true), .xbox)
    }

    tests.test("auto detects DualSense/DualShock/PlayStation as positional (Xbox-style) layout") {
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "DualSense Wireless Controller", vendorName: "Sony"), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "DualShock 4", vendorName: nil), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: "PlayStation Controller"), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: "Sony Interactive Entertainment"), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: nil, isPlayStationProfile: true), .xbox)
    }

    tests.test("auto keeps Nintendo/Switch/Joy-Con/Pro Controller on the identity layout") {
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Nintendo Switch Pro Controller", vendorName: "Nintendo"), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Joy-Con (L)", vendorName: nil), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: "Nintendo"), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Pro Controller", vendorName: nil), .nintendo)
    }

    tests.test("unknown and generic MFi controllers keep identity (pre-beta2 Auto-Map behaviour)") {
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: nil, vendorName: nil), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "", vendorName: ""), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "MFi", vendorName: "GameSir"), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "SteelSeries Nimbus", vendorName: "SteelSeries"), .nintendo)
        // Nintendo wording wins even if a profile flag were also set.
        tests.expectEqual(ControllerFaceLayoutResolver.detected(productCategory: "Nintendo Switch", vendorName: nil, isXboxProfile: true), .nintendo)
    }

    tests.test("effective layout: Auto follows the detected layout, manual always overrides") {
        tests.expectEqual(ControllerFaceLayoutResolver.effective(selection: .auto, detected: .nintendo), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.effective(selection: .auto, detected: .xbox), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.effective(selection: .nintendo, detected: .xbox), .nintendo)
        tests.expectEqual(ControllerFaceLayoutResolver.effective(selection: .xbox, detected: .nintendo), .xbox)
        tests.expectEqual(ControllerFaceLayoutResolver.effective(selection: .auto, detected: .auto), .nintendo)
        tests.expectEqual(ControllerFaceLayout.auto.concrete, .nintendo)
        tests.expectEqual(ControllerFaceLayout.xbox.concrete, .xbox)
    }

    tests.test("Xbox positional layout swaps only the four face buttons: a<-B, b<-A, x<-Y, y<-X") {
        tests.expectEqual(ControllerFaceLayoutResolver.swappedInputRaw(forTargetRaw: "a"), "buttonB")
        tests.expectEqual(ControllerFaceLayoutResolver.swappedInputRaw(forTargetRaw: "b"), "buttonA")
        tests.expectEqual(ControllerFaceLayoutResolver.swappedInputRaw(forTargetRaw: "x"), "buttonY")
        tests.expectEqual(ControllerFaceLayoutResolver.swappedInputRaw(forTargetRaw: "y"), "buttonX")
        for raw in ["select", "start", "home", "l", "r", "zl", "zr", "dpadUp", "circleUp", "cStickRight"] {
            tests.expectNil(ControllerFaceLayoutResolver.swappedInputRaw(forTargetRaw: raw), "\(raw) is not swapped")
        }
    }

    tests.test("physical positions map to the 3DS positions on Xbox: bottom->B, right->A, top->X, left->Y") {
        // Physical (GCController) buttonA is bottom, buttonB right, buttonX left,
        // buttonY top; the 3DS has B bottom, A right, X top, Y left. The row
        // target -> physical input table above is the positional mapping.
        let targetToPhysical = ControllerFaceLayoutResolver.positionalFaceSwap
        tests.expectEqual(targetToPhysical["a"], "buttonB", "3DS A (right) = physical right")
        tests.expectEqual(targetToPhysical["b"], "buttonA", "3DS B (bottom) = physical bottom")
        tests.expectEqual(targetToPhysical["x"], "buttonY", "3DS X (top) = physical top")
        tests.expectEqual(targetToPhysical["y"], "buttonX", "3DS Y (left) = physical left")
        tests.expectEqual(targetToPhysical.count, 4)
    }

    tests.test("layout titles are stable, non-empty and identify the three choices") {
        tests.expectEqual(ControllerFaceLayout.allCases, [.auto, .nintendo, .xbox])
        for layout in ControllerFaceLayout.allCases {
            tests.expect(!layout.title.isEmpty, "\(layout.rawValue) title")
        }
        tests.expectEqual(ControllerFaceLayout.auto.title, "Auto")
        tests.expectEqual(ControllerFaceLayout.nintendo.title, "Nintendo")
        tests.expectEqual(ControllerFaceLayout.xbox.title, "Xbox")
    }
}
