//
//  SkinScreenFilterApplyTests.swift
//  Skin artwork unit tests: CoreImage readback chain (`SkinScreenFilters.applied`)
//  and the decoded-parameter mapping (`SkinScreenFilters.mappedValue`).
//
//  Pure Swift + CoreImage/CoreGraphics/Foundation: runs with swiftc on the macOS build
//  VM, no simulator and no app target. Tiny 1-row images keep the pixel assertions
//  independent of orientation; Core Image's default working space is linear sRGB, so
//  exact checks use 0/1 endpoints and mid-tone checks compare against each other or
//  against wide ranges instead of hard-coding encoded values.
//

import CoreGraphics
import CoreImage
import Foundation

// MARK: - Pixel helpers (1-row images; alpha is opaque)

private func makeRowImage(_ colors: [(UInt8, UInt8, UInt8)]) -> CGImage? {
    let width = colors.count
    guard width > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var bytes = [UInt8](repeating: 0, count: width * 4)
    for (index, color) in colors.enumerated() {
        bytes[index * 4] = color.0
        bytes[index * 4 + 1] = color.1
        bytes[index * 4 + 2] = color.2
        bytes[index * 4 + 3] = 255
    }
    guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
    return CGImage(width: width,
                   height: 1,
                   bitsPerComponent: 8,
                   bitsPerPixel: 32,
                   bytesPerRow: width * 4,
                   space: space,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider,
                   decode: nil,
                   shouldInterpolate: false,
                   intent: .defaultIntent)
}

private func makeImage(width: Int, height: Int, gray: UInt8) -> CGImage? {
    guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for index in 0..<(width * height) {
        bytes[index * 4] = gray
        bytes[index * 4 + 1] = gray
        bytes[index * 4 + 2] = gray
        bytes[index * 4 + 3] = 255
    }
    guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
    return CGImage(width: width,
                   height: height,
                   bitsPerComponent: 8,
                   bitsPerPixel: 32,
                   bytesPerRow: width * 4,
                   space: space,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider,
                   decode: nil,
                   shouldInterpolate: false,
                   intent: .defaultIntent)
}

/// Draws the image into an sRGB RGBA8 buffer. The test images are one row tall, so
/// the row order of the buffer is the single row left to right.
private func readRow(_ image: CGImage) -> [UInt8] {
    let width = image.width
    let height = image.height
    let count = width * height * 4
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
    buffer.initialize(repeating: 0, count: count)
    defer { buffer.deallocate() }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: buffer,
                                  width: width,
                                  height: height,
                                  bitsPerComponent: 8,
                                  bytesPerRow: width * 4,
                                  space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return Array(UnsafeBufferPointer(start: buffer, count: count))
}

private func rgb(_ bytes: [UInt8], _ x: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    let offset = x * 4
    guard offset + 3 < bytes.count else { return (-1, -1, -1, -1) }
    return (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]), Int(bytes[offset + 3]))
}

private func expectNear(_ actual: (r: Int, g: Int, b: Int, a: Int),
                        _ expected: (r: Int, g: Int, b: Int),
                        tolerance: Int = 4,
                        _ message: @autoclosure () -> String = "") {
    let ok = abs(actual.r - expected.r) <= tolerance
        && abs(actual.g - expected.g) <= tolerance
        && abs(actual.b - expected.b) <= tolerance
        && actual.a >= 250
    tests.expect(ok, "\(message()) expected ~\(expected) got \(actual)")
}

private func expectUnchanged(_ bytes: [UInt8], _ original: [UInt8], tolerance: Int = 4,
                             _ message: @autoclosure () -> String = "") {
    guard bytes.count == original.count else {
        tests.fail("\(message()) size changed: \(bytes.count) vs \(original.count)")
        return
    }
    var worst = 0
    for (index, value) in bytes.enumerated() {
        worst = max(worst, abs(Int(value) - Int(original[index])))
    }
    tests.expect(worst <= tolerance, "\(message()) pixel drift \(worst) > \(tolerance)")
}

private func filter(_ name: String, _ parameters: [String: SkinFilterValue]? = nil) -> SkinScreenFilter {
    SkinScreenFilter(name: name, parameters: parameters)
}

private let identityMatrix: [String: SkinFilterValue] = [
    "inputRVector": .array([.number(1), .number(0), .number(0), .number(0)]),
    "inputGVector": .array([.number(0), .number(1), .number(0), .number(0)]),
    "inputBVector": .array([.number(0), .number(0), .number(1), .number(0)]),
    "inputAVector": .array([.number(0), .number(0), .number(0), .number(1)]),
    "inputBiasVector": .array([.number(0), .number(0), .number(0), .number(0)])
]

private let zeroRedMatrix: [String: SkinFilterValue] = [
    "inputRVector": .array([.number(0), .number(0), .number(0), .number(0)]),
    "inputGVector": .array([.number(0), .number(1), .number(0), .number(0)]),
    "inputBVector": .array([.number(0), .number(0), .number(1), .number(0)]),
    "inputAVector": .array([.number(0), .number(0), .number(0), .number(1)]),
    "inputBiasVector": .array([.number(0), .number(0), .number(0), .number(0)])
]

private let identityPolynomial: [String: SkinFilterValue] = [
    "inputRedCoefficients": .array([.number(0), .number(1), .number(0), .number(0)]),
    "inputGreenCoefficients": .array([.number(0), .number(1), .number(0), .number(0)]),
    "inputBlueCoefficients": .array([.number(0), .number(1), .number(0), .number(0)]),
    "inputAlphaCoefficients": .array([.number(0), .number(1), .number(0), .number(0)])
]

// MARK: - Tests

func runSkinScreenFilterApplyTests() {

    // MARK: Parameter mapping (`mappedValue`)

    tests.test("readback filter mapping: numbers, booleans and strings keep their CoreImage types") {
        let number = SkinScreenFilters.mappedValue(.number(0.25), forKey: "inputEV") as? NSNumber
        tests.expectClose(number?.doubleValue ?? -1, 0.25)
        let integer = SkinScreenFilters.mappedValue(.number(2), forKey: "inputLevels") as? NSNumber
        tests.expectClose(integer?.doubleValue ?? -1, 2)
        let flag = SkinScreenFilters.mappedValue(.bool(true), forKey: "inputEnabled") as? NSNumber
        tests.expect(flag?.boolValue == true, "true bool should map to NSNumber(true)")
        let flagOff = SkinScreenFilters.mappedValue(.bool(false)) as? NSNumber
        tests.expect(flagOff?.boolValue == false, "false bool should map to NSNumber(false)")
        let text = SkinScreenFilters.mappedValue(.string("hello"), forKey: "inputName") as? String
        tests.expect(text == "hello", "string should pass through")
        tests.expectNil(SkinScreenFilters.mappedValue(.number(1), forKey: "x") as? String)
    }

    tests.test("readback filter mapping: numeric arrays become CIVectors only for vector keys") {
        // CIColorMatrix / CIColorClamp / CIColorPolynomial input keys.
        for key in ["inputRVector", "inputGVector", "inputBVector", "inputAVector",
                    "inputBiasVector", "inputMinComponents", "inputMaxComponents",
                    "inputRedCoefficients", "inputGreenCoefficients", "inputBlueCoefficients",
                    "inputAlphaCoefficients", "inputVector", "inputComponents",
                    "inputCoefficients", "RVector", "biasvector", "INPUTCOEFFICIENTS"] {
            guard let vector = SkinScreenFilters.mappedValue(
                .array([.number(1), .number(2), .number(3), .number(4)]), forKey: key) as? CIVector else {
                tests.fail("\(key) should map to CIVector"); continue
            }
            tests.expectClose(Double(vector.x), 1, tolerance: 0.0001, key)
            tests.expectClose(Double(vector.y), 2, tolerance: 0.0001, key)
            tests.expectClose(Double(vector.z), 3, tolerance: 0.0001, key)
            tests.expectClose(Double(vector.w), 4, tolerance: 0.0001, key)
        }
        // One to four components fill x/y/z/w; the rest default to 0.
        let one = SkinScreenFilters.mappedValue(.array([.number(5)]), forKey: "inputVector") as? CIVector
        tests.expectClose(Double(one?.x ?? -1), 5, tolerance: 0.0001)
        tests.expectClose(Double(one?.y ?? -1), 0, tolerance: 0.0001)
        tests.expectClose(Double(one?.z ?? -1), 0, tolerance: 0.0001)
        tests.expectClose(Double(one?.w ?? -1), 0, tolerance: 0.0001)
        let two = SkinScreenFilters.mappedValue(.array([.number(7), .number(8)]), forKey: "inputComponents") as? CIVector
        tests.expectClose(Double(two?.x ?? -1), 7, tolerance: 0.0001)
        tests.expectClose(Double(two?.y ?? -1), 8, tolerance: 0.0001)
        tests.expectClose(Double(two?.z ?? -1), 0, tolerance: 0.0001)
        let three = SkinScreenFilters.mappedValue(
            .array([.number(7), .number(8), .number(9)]), forKey: "inputCoefficients") as? CIVector
        tests.expectClose(Double(three?.z ?? -1), 9, tolerance: 0.0001)
        tests.expectClose(Double(three?.w ?? -1), 0, tolerance: 0.0001)
        // Five components do not fit a CIVector: the array maps elementwise.
        let five = SkinScreenFilters.mappedValue(
            .array([.number(1), .number(2), .number(3), .number(4), .number(5)]), forKey: "inputVector") as? [Any]
        tests.expect(five?.count == 5, "five components should stay an array")
        tests.expectClose((five?.first as? NSNumber)?.doubleValue ?? -1, 1)
        // An empty vector key array stays an empty array, not a zero vector.
        let empty = SkinScreenFilters.mappedValue(.array([]), forKey: "inputVector") as? [Any]
        tests.expect(empty?.count == 0, "an empty vector-key array should stay empty")
        // A non-vector key keeps a plain array of numbers (e.g. CIToneCurve).
        let plain = SkinScreenFilters.mappedValue(
            .array([.number(1), .number(2)]), forKey: "inputIntensity") as? [Any]
        tests.expect(plain?.count == 2, "a non-vector key should keep an array")
        tests.expectClose((plain?.last as? NSNumber)?.doubleValue ?? -1, 2)
        // A vector key with a non-numeric entry is not a vector either.
        let mixed = SkinScreenFilters.mappedValue(
            .array([.number(1), .string("x")]), forKey: "inputVector") as? [Any]
        tests.expect(mixed?.count == 2, "a mixed array should stay an array")
        tests.expect((mixed?.first as? NSNumber)?.doubleValue == 1)
        tests.expect((mixed?.last as? String) == "x")
        tests.expectNil(SkinScreenFilters.mappedValue(.array([.bool(true)]), forKey: "inputVector") as? CIVector)
        // The default key never treats an array as a vector.
        let defaulted = SkinScreenFilters.mappedValue(.array([.number(3), .number(4)])) as? CIVector
        tests.expectNil(defaulted)
    }

    tests.test("readback filter mapping: objects map to CIColor, rectangles and vectors") {
        // Delta's CIColor objects use 0...255 channels; values above 1 divide by 255.
        let colour255 = SkinScreenFilters.mappedValue(
            .object(["r": .number(255), "g": .number(51), "b": .number(0), "a": .number(255)]),
            forKey: "inputColor") as? CIColor
        tests.expect(colour255 != nil, "colour255 should map to CIColor")
        tests.expectClose(Double(colour255?.red ?? -1), 1, tolerance: 0.0001)
        tests.expectClose(Double(colour255?.green ?? -1), 0.2, tolerance: 0.0001)
        tests.expectClose(Double(colour255?.blue ?? -1), 0, tolerance: 0.0001)
        tests.expectClose(Double(colour255?.alpha ?? -1), 1, tolerance: 0.0001)
        // Unit-range channels and the long names; alpha defaults to 1.
        let colourUnit = SkinScreenFilters.mappedValue(
            .object(["red": .number(0.5), "green": .number(0.25), "blue": .number(0.75)]),
            forKey: "inputColor") as? CIColor
        tests.expectClose(Double(colourUnit?.red ?? -1), 0.5, tolerance: 0.0001)
        tests.expectClose(Double(colourUnit?.green ?? -1), 0.25, tolerance: 0.0001)
        tests.expectClose(Double(colourUnit?.blue ?? -1), 0.75, tolerance: 0.0001)
        tests.expectClose(Double(colourUnit?.alpha ?? -1), 1, tolerance: 0.0001)
        let colourAlpha = SkinScreenFilters.mappedValue(
            .object(["r": .number(0.2), "g": .number(0.4), "b": .number(0.6), "alpha": .number(128)]),
            forKey: "inputColor") as? CIColor
        tests.expectClose(Double(colourAlpha?.alpha ?? -1), 128.0 / 255.0, tolerance: 0.0001)
        // CICrop.inputRectangle: {x, y, width, height} -> CIVector(cgRect:).
        let rectangle = SkinScreenFilters.mappedValue(
            .object(["x": .number(10), "y": .number(20), "width": .number(30), "height": .number(40)]),
            forKey: "inputRectangle") as? CIVector
        tests.expect(rectangle != nil, "the rectangle object should map to CIVector")
        tests.expectClose(Double(rectangle?.x ?? -1), 10, tolerance: 0.0001)
        tests.expectClose(Double(rectangle?.y ?? -1), 20, tolerance: 0.0001)
        tests.expectClose(Double(rectangle?.z ?? -1), 30, tolerance: 0.0001)
        tests.expectClose(Double(rectangle?.w ?? -1), 40, tolerance: 0.0001)
        // Point/vector objects: x/y/z/w components; missing ones default to 0.
        let four = SkinScreenFilters.mappedValue(
            .object(["x": .number(1), "y": .number(2), "z": .number(3), "w": .number(4)])) as? CIVector
        tests.expectClose(Double(four?.x ?? -1), 1, tolerance: 0.0001)
        tests.expectClose(Double(four?.w ?? -1), 4, tolerance: 0.0001)
        let three = SkinScreenFilters.mappedValue(
            .object(["x": .number(5), "y": .number(6), "z": .number(7)])) as? CIVector
        tests.expectClose(Double(three?.z ?? -1), 7, tolerance: 0.0001)
        tests.expectClose(Double(three?.w ?? -1), 0, tolerance: 0.0001)
        let onlyX = SkinScreenFilters.mappedValue(.object(["x": .number(5)])) as? CIVector
        tests.expectClose(Double(onlyX?.x ?? -1), 5, tolerance: 0.0001)
        tests.expectClose(Double(onlyX?.y ?? -1), 0, tolerance: 0.0001)
        // A colour object wins over rectangle/point fields when both are present.
        let both = SkinScreenFilters.mappedValue(
            .object(["r": .number(1), "g": .number(0), "b": .number(0), "x": .number(9), "y": .number(9)]),
            forKey: "inputColor") as? CIColor
        tests.expect(both != nil, "a colour object should win over point fields")
        tests.expectClose(Double(both?.red ?? -1), 1, tolerance: 0.0001)
        // Unknown objects and objects with a non-numeric x map to nil.
        tests.expectNil(SkinScreenFilters.mappedValue(.object(["foo": .number(1)]), forKey: "inputThing"))
        tests.expectNil(SkinScreenFilters.mappedValue(.object(["x": .string("no")]), forKey: "inputPoint"))
        tests.expectNil(SkinScreenFilters.mappedValue(.object([:]), forKey: "inputColor"))
    }

    tests.test("readback filter mapping: nested arrays map elementwise") {
        // e.g. CIToneCurve-style arrays stay arrays of numbers.
        let curve = SkinScreenFilters.mappedValue(
            .array([.array([.number(0), .number(0)]), .array([.number(0.5), .number(0.6)])]),
            forKey: "inputPoint0") as? [Any]
        tests.expect(curve?.count == 2, "nested arrays should keep their count")
        let first = curve?.first as? [Any]
        tests.expect(first?.count == 2, "nested array elements should map elementwise")
        tests.expectClose((first?.last as? NSNumber)?.doubleValue ?? -1, 0)
        // An array of CIColor objects maps to an array of CIColors.
        let colours = SkinScreenFilters.mappedValue(
            .array([.object(["r": .number(1), "g": .number(0), "b": .number(0)]),
                    .object(["r": .number(0), "g": .number(1), "b": .number(0)])]),
            forKey: "inputColors") as? [Any]
        tests.expect(colours?.count == 2, "an array of colour objects should keep its count")
        tests.expect(colours?.first is CIColor, "first element should be CIColor")
        tests.expect(colours?.last is CIColor, "last element should be CIColor")
        // An unrecognized object inside an array is dropped by compactMap.
        let partial = SkinScreenFilters.mappedValue(
            .array([.number(1), .object(["foo": .number(2)]), .number(3)]),
            forKey: "inputAmount") as? [Any]
        tests.expect(partial?.count == 2, "unmappable array entries are dropped")
    }

    // MARK: `applied` (CoreImage readback chain)

    tests.test("readback filters: nil and empty lists return the input image unchanged") {
        guard let input = makeRowImage([(255, 0, 0), (12, 128, 240)]) else {
            return tests.fail("could not build the input image")
        }
        tests.expect(SkinScreenFilters.applied(input, filters: nil) === input,
                     "nil filters should return the same image instance")
        tests.expect(SkinScreenFilters.applied(input, filters: []) === input,
                     "an empty chain should return the same image instance")
        let original = readRow(input)
        let unknownOnly = SkinScreenFilters.applied(input, filters: [filter("CINotARealFilter")])
        expectUnchanged(readRow(unknownOnly), original)
    }

    tests.test("readback filters: CIColorInvert inverts endpoints and keeps the size") {
        guard let input = makeRowImage([(0, 0, 0), (255, 255, 255), (255, 0, 0), (0, 255, 0), (0, 0, 255)]) else {
            return tests.fail("could not build the input image")
        }
        let output = SkinScreenFilters.applied(input, filters: [filter("CIColorInvert")])
        tests.expectEqual(output.width, 5)
        tests.expectEqual(output.height, 1)
        if let sized = makeImage(width: 5, height: 3, gray: 128) {
            let sizedOutput = SkinScreenFilters.applied(sized, filters: [filter("CIColorInvert")])
            tests.expectEqual(sizedOutput.width, 5)
            tests.expectEqual(sizedOutput.height, 3)
        } else {
            tests.fail("could not build the multi-row image")
        }
        let pixels = readRow(output)
        expectNear(rgb(pixels, 0), (r: 255, g: 255, b: 255), tolerance: 3, "black must invert to white")
        expectNear(rgb(pixels, 1), (r: 0, g: 0, b: 0), tolerance: 3, "white must invert to black")
        expectNear(rgb(pixels, 2), (r: 0, g: 255, b: 255), tolerance: 4, "red must invert to cyan")
        expectNear(rgb(pixels, 3), (r: 255, g: 0, b: 255), tolerance: 4, "green must invert to magenta")
        expectNear(rgb(pixels, 4), (r: 255, g: 255, b: 0), tolerance: 4, "blue must invert to yellow")
    }

    tests.test("readback filters: CIColorControls maps saturation, contrast and brightness") {
        guard let primary = makeRowImage([(255, 0, 0)]),
              let gray = makeRowImage([(128, 128, 128)]),
              let white = makeRowImage([(255, 255, 255)]),
              let extremes = makeRowImage([(64, 64, 64), (230, 230, 230)]) else {
            return tests.fail("could not build the input images")
        }
        // saturation 0 turns pure red into a neutral gray.
        let desaturated = SkinScreenFilters.applied(primary, filters: [
            filter("CIColorControls", ["inputSaturation": .number(0),
                                       "inputBrightness": .number(0),
                                       "inputContrast": .number(1)])
        ])
        let d = rgb(readRow(desaturated), 0)
        tests.expect(abs(d.r - d.g) <= 3 && abs(d.g - d.b) <= 3, "saturation 0 should be neutral: \(d)")
        tests.expect(d.r > 80 && d.r < 175, "red luma should stay mid-range: \(d)")
        // brightness +0.5 lifts the mid gray substantially; white stays white.
        let brighter = SkinScreenFilters.applied(gray, filters: [
            filter("CIColorControls", ["inputSaturation": .number(1),
                                       "inputBrightness": .number(0.5),
                                       "inputContrast": .number(1)])
        ])
        let b = rgb(readRow(brighter), 0)
        tests.expect(b.r > 190 && abs(b.r - b.g) <= 2 && abs(b.g - b.b) <= 2, "brightness should lift gray: \(b)")
        // High contrast pushes a dark gray darker and a near-white gray to white
        // (Core Image applies contrast around 0.5 in its linear working space: a
        // 230 gray becomes ~240+, a 192 gray only 196).
        let contrast = SkinScreenFilters.applied(extremes, filters: [
            filter("CIColorControls", ["inputSaturation": .number(1),
                                       "inputBrightness": .number(0),
                                       "inputContrast": .number(2.0)])
        ])
        let contrastRow = readRow(contrast)
        let darkGray = rgb(contrastRow, 0).r
        let brightGray = rgb(contrastRow, 1).r
        tests.expect(darkGray < 64 - 15, "high contrast should darken the dark gray: \(darkGray)")
        tests.expect(brightGray > 240, "high contrast should lift the near-white gray: \(brightGray)")
        let whiteOut = SkinScreenFilters.applied(white, filters: [
            filter("CIColorControls", ["inputSaturation": .number(1),
                                       "inputBrightness": .number(0),
                                       "inputContrast": .number(2.0)])
        ])
        expectNear(rgb(readRow(whiteOut), 0), (r: 255, g: 255, b: 255), tolerance: 4, "white should clip to white")
    }

    tests.test("readback filters: CIExposureAdjust scales linear light") {
        guard let white = makeRowImage([(255, 255, 255)]),
              let gray = makeRowImage([(128, 128, 128)]),
              let black = makeRowImage([(0, 0, 0)]) else {
            return tests.fail("could not build the input images")
        }
        let neutral = filter("CIExposureAdjust", ["inputEV": .number(0)])
        expectUnchanged(readRow(SkinScreenFilters.applied(white, filters: [neutral])), readRow(white),
                        "EV 0 is the identity")
        expectUnchanged(readRow(SkinScreenFilters.applied(gray, filters: [neutral])), readRow(gray),
                        tolerance: 5, "EV 0 is the identity")
        let minusOne = SkinScreenFilters.applied(white, filters: [
            filter("CIExposureAdjust", ["inputEV": .number(-1)])
        ])
        let dark = rgb(readRow(minusOne), 0)
        tests.expect(dark.r < 220 && dark.r > 90, "-1 EV should darken white to about half linear: \(dark)")
        tests.expect(abs(dark.r - dark.g) <= 2 && abs(dark.g - dark.b) <= 2, "-1 EV keeps white neutral")
        let plusOne = SkinScreenFilters.applied(gray, filters: [
            filter("CIExposureAdjust", ["inputEV": .number(1)])
        ])
        let brighter = rgb(readRow(plusOne), 0)
        tests.expect(brighter.r > 128 + 20, "+1 EV should brighten the mid gray: \(brighter)")
        let blackOut = SkinScreenFilters.applied(black, filters: [
            filter("CIExposureAdjust", ["inputEV": .number(1)])
        ])
        expectNear(rgb(readRow(blackOut), 0), (r: 0, g: 0, b: 0), tolerance: 3, "black stays black")
    }

    tests.test("readback filters: CIGammaAdjust bends mid-tones around fixed endpoints") {
        guard let gray = makeRowImage([(128, 128, 128)]),
              let white = makeRowImage([(255, 255, 255)]),
              let black = makeRowImage([(0, 0, 0)]) else {
            return tests.fail("could not build the input images")
        }
        let squared = SkinScreenFilters.applied(gray, filters: [
            filter("CIGammaAdjust", ["inputPower": .number(2)])
        ])
        let half = SkinScreenFilters.applied(gray, filters: [
            filter("CIGammaAdjust", ["inputPower": .number(0.5)])
        ])
        let dark = rgb(readRow(squared), 0).r
        let bright = rgb(readRow(half), 0).r
        tests.expect(dark < 128 - 15, "power 2 should darken the mid gray: \(dark)")
        tests.expect(bright > dark + 40, "power 0.5 should be much brighter than power 2: \(bright) vs \(dark)")
        tests.expect(bright != 128, "power 0.5 should change the mid gray: \(bright)")
        expectNear(rgb(readRow(SkinScreenFilters.applied(white, filters: [
            filter("CIGammaAdjust", ["inputPower": .number(2)])])), 0), (r: 255, g: 255, b: 255), tolerance: 4,
            "white is fixed by gamma")
        expectNear(rgb(readRow(SkinScreenFilters.applied(black, filters: [
            filter("CIGammaAdjust", ["inputPower": .number(0.5)])])), 0), (r: 0, g: 0, b: 0), tolerance: 3,
            "black is fixed by gamma")
    }

    tests.test("readback filters: CIHueAdjust keeps angle 0 and rotates a non-zero angle") {
        guard let red = makeRowImage([(255, 0, 0)]) else {
            return tests.fail("could not build the input image")
        }
        let zero = SkinScreenFilters.applied(red, filters: [
            filter("CIHueAdjust", ["inputAngle": .number(0)])
        ])
        expectNear(rgb(readRow(zero), 0), (r: 255, g: 0, b: 0), tolerance: 5, "hue 0 is the identity")
        let rotated = SkinScreenFilters.applied(red, filters: [
            filter("CIHueAdjust", ["inputAngle": .number(1.5708)])
        ])
        let out = rgb(readRow(rotated), 0)
        let delta = max(abs(out.r - 255), abs(out.g), abs(out.b))
        tests.expect(delta > 40, "a 90 degree hue rotation must change pure red: \(out)")
        tests.expectEqual(rotated.width, 1)
        tests.expectEqual(rotated.height, 1)
    }

    tests.test("readback filters: CIColorMatrix maps vector rows and the bias vector") {
        guard let input = makeRowImage([(255, 128, 64)]) else {
            return tests.fail("could not build the input image")
        }
        let original = readRow(input)
        let identity = SkinScreenFilters.applied(input, filters: [
            filter("CIColorMatrix", identityMatrix)
        ])
        expectUnchanged(readRow(identity), original, tolerance: 5, "the identity matrix keeps the pixel")
        let noRed = SkinScreenFilters.applied(input, filters: [
            filter("CIColorMatrix", zeroRedMatrix)
        ])
        let zero = rgb(readRow(noRed), 0)
        tests.expect(zero.r <= 4, "a zero red row should remove red: \(zero)")
        expectNear((r: 0, g: zero.g, b: zero.b, a: zero.a), (r: 0, g: 128, b: 64), tolerance: 5, "green and blue pass through")
        var bias = zeroRedMatrix
        bias["inputBiasVector"] = .array([.number(1), .number(0), .number(0), .number(0)])
        let biased = SkinScreenFilters.applied(input, filters: [filter("CIColorMatrix", bias)])
        let biasedPixel = rgb(readRow(biased), 0)
        tests.expect(biasedPixel.r >= 250, "a red bias of 1 should restore full red: \(biasedPixel)")
        expectNear((r: biasedPixel.r, g: biasedPixel.g, b: biasedPixel.b, a: biasedPixel.a), (r: 255, g: 128, b: 64),
                   tolerance: 6, "the bias leaves green and blue unchanged")
    }

    tests.test("readback filters: CIColorClamp maps min/max component vectors") {
        guard let input = makeRowImage([(128, 64, 200)]) else {
            return tests.fail("could not build the input image")
        }
        let clampWhite = SkinScreenFilters.applied(input, filters: [
            filter("CIColorClamp", ["inputMinComponents": .array([.number(1), .number(1), .number(1), .number(0)]),
                                     "inputMaxComponents": .array([.number(1), .number(1), .number(1), .number(1)])])
        ])
        expectNear(rgb(readRow(clampWhite), 0), (r: 255, g: 255, b: 255), tolerance: 4, "min 1 clamps to white")
        let clampBlack = SkinScreenFilters.applied(input, filters: [
            filter("CIColorClamp", ["inputMinComponents": .array([.number(0), .number(0), .number(0), .number(0)]),
                                     "inputMaxComponents": .array([.number(0), .number(0), .number(0), .number(1)])])
        ])
        expectNear(rgb(readRow(clampBlack), 0), (r: 0, g: 0, b: 0), tolerance: 4, "max 0 clamps to black")
        let clampRed = SkinScreenFilters.applied(input, filters: [
            filter("CIColorClamp", ["inputMinComponents": .array([.number(1), .number(0), .number(0), .number(0)]),
                                     "inputMaxComponents": .array([.number(1), .number(1), .number(1), .number(1)])])
        ])
        let redOnly = rgb(readRow(clampRed), 0)
        tests.expect(redOnly.r >= 250, "only red is clamped high: \(redOnly)")
        tests.expect(abs(redOnly.g - 64) <= 6 && abs(redOnly.b - 200) <= 6, "green and blue stay in range: \(redOnly)")
    }

    tests.test("readback filters: CIColorPolynomial maps per-channel coefficient vectors") {
        guard let input = makeRowImage([(255, 128, 64)]) else {
            return tests.fail("could not build the input image")
        }
        let original = readRow(input)
        let identity = SkinScreenFilters.applied(input, filters: [
            filter("CIColorPolynomial", identityPolynomial)
        ])
        expectUnchanged(readRow(identity), original, tolerance: 5, "identity coefficients keep the pixel")
        var zeroRed = identityPolynomial
        zeroRed["inputRedCoefficients"] = .array([.number(0), .number(0), .number(0), .number(0)])
        let noRed = SkinScreenFilters.applied(input, filters: [filter("CIColorPolynomial", zeroRed)])
        let out = rgb(readRow(noRed), 0)
        tests.expect(out.r <= 4, "zero red coefficients should remove red: \(out)")
        tests.expect(abs(out.g - 128) <= 6 && abs(out.b - 64) <= 6, "green and blue polynomials stay identity: \(out)")
    }

    tests.test("readback filters: all eight supported filters chain in order") {
        guard let white = makeRowImage([(255, 255, 255)]),
              let red = makeRowImage([(255, 0, 0)]) else {
            return tests.fail("could not build the input images")
        }
        let identityChain: [SkinScreenFilter] = [
            filter("CIColorControls", ["inputSaturation": .number(1),
                                       "inputBrightness": .number(0),
                                       "inputContrast": .number(1)]),
            filter("CIExposureAdjust", ["inputEV": .number(0)]),
            filter("CIGammaAdjust", ["inputPower": .number(1)]),
            filter("CIHueAdjust", ["inputAngle": .number(0)]),
            filter("CIColorMatrix", identityMatrix),
            filter("CIColorInvert"),
            filter("CIColorClamp", ["inputMinComponents": .array([.number(0), .number(0), .number(0), .number(0)]),
                                     "inputMaxComponents": .array([.number(1), .number(1), .number(1), .number(1)])]),
            filter("CIColorPolynomial", identityPolynomial)
        ]
        tests.expectEqual(identityChain.count, 8)
        let whiteOut = SkinScreenFilters.applied(white, filters: identityChain)
        expectNear(rgb(readRow(whiteOut), 0), (r: 0, g: 0, b: 0), tolerance: 5,
                   "identity filters + invert turn white black")
        tests.expectEqual(whiteOut.width, 1)
        // Order matters: zeroing red then inverting is white; inverting then
        // zeroing red leaves cyan.
        let zeroThenInvert = SkinScreenFilters.applied(red, filters: [
            filter("CIColorMatrix", zeroRedMatrix), filter("CIColorInvert")
        ])
        expectNear(rgb(readRow(zeroThenInvert), 0), (r: 255, g: 255, b: 255), tolerance: 5,
                   "matrix then invert on red is white")
        let invertThenZero = SkinScreenFilters.applied(red, filters: [
            filter("CIColorInvert"), filter("CIColorMatrix", zeroRedMatrix)
        ])
        expectNear(rgb(readRow(invertThenZero), 0), (r: 0, g: 255, b: 255), tolerance: 5,
                   "invert then matrix on red is cyan")
    }

    tests.test("readback filters: unsupported Core Image filters still run on the readback path") {
        guard let gray = makeRowImage([(64, 64, 64), (128, 128, 128), (192, 192, 192)]) else {
            return tests.fail("could not build the input image")
        }
        tests.expect(!SkinScreenFilterSupport.gpuSupports("CIColorPosterize"),
                     "CIColorPosterize is GPU-unsupported")
        tests.expect(!SkinScreenFilterSupport.gpuSupports("CISepiaTone"),
                     "CISepiaTone is GPU-unsupported")
        // The readback chain keeps unsupported filters (unlike the GPU path).
        let posterized = SkinScreenFilters.applied(gray, filters: [
            filter("CIColorPosterize", ["inputLevels": .number(2)])
        ])
        let posterizedRow = readRow(posterized)
        let originalRow = readRow(gray)
        var posterizeDelta = 0
        for index in 0..<min(posterizedRow.count, originalRow.count) {
            posterizeDelta = max(posterizeDelta, abs(Int(posterizedRow[index]) - Int(originalRow[index])))
        }
        tests.expect(posterizeDelta > 8,
                     "the readback path should still apply the GPU-unsupported CIColorPosterize (delta \(posterizeDelta))")
        tests.expectEqual(posterized.width, 3)
        tests.expectEqual(posterized.height, 1)
        // A second GPU-unsupported filter: sepia warms the mid gray (R above B).
        let sepia = SkinScreenFilters.applied(gray, filters: [
            filter("CISepiaTone", ["inputIntensity": .number(1)])
        ])
        let sepiaRow = readRow(sepia)
        let warmPixel = rgb(sepiaRow, 1)
        tests.expect(warmPixel.r > warmPixel.b + 12,
                     "CISepiaTone should warm the mid gray: \(warmPixel)")
        tests.expectEqual(sepia.width, 3)
        tests.expectEqual(sepia.height, 1)
    }

    tests.test("readback filters: unknown and non-CI names are skipped") {
        guard let white = makeRowImage([(255, 255, 255)]) else {
            return tests.fail("could not build the input image")
        }
        let original = readRow(white)
        for chain in [[filter("CINotARealFilter")],
                      [filter("")],
                      [filter("ColorInvert")],
                      [filter("CINotARealFilter"), filter("ColorInvert")]] {
            let output = SkinScreenFilters.applied(white, filters: chain)
            expectUnchanged(readRow(output), original)
        }
        let mixed = SkinScreenFilters.applied(white, filters: [
            filter("CINotARealFilter"), filter("CIColorInvert"), filter("ColorInvert")
        ])
        expectNear(rgb(readRow(mixed), 0), (r: 0, g: 0, b: 0), tolerance: 4,
                   "only the valid CI filter runs in the chain")
    }

    tests.test("readback filters: the 12-filter cap bounds the chain") {
        guard let white = makeRowImage([(255, 255, 255)]),
              let gray = makeRowImage([(128, 128, 128)]) else {
            return tests.fail("could not build the input images")
        }
        tests.expectEqual(SkinScreenFilters.maximumFilterCount, 12)
        tests.expectEqual(SkinScreenFilters.maximumFilterCount, SkinScreenFilterLimit.maximumCount)
        let thirteenInverts = Array(repeating: filter("CIColorInvert"), count: 13)
        let capped = SkinScreenFilters.applied(white, filters: thirteenInverts)
        expectNear(rgb(readRow(capped), 0), (r: 255, g: 255, b: 255), tolerance: 5,
                   "12 inverts are applied and the 13th is dropped")
        let twelveInvertsPlusSepia = Array(repeating: filter("CIColorInvert"), count: 12)
            + [filter("CISepiaTone", ["inputIntensity": .number(1)])]
        let dropped = SkinScreenFilters.applied(gray, filters: twelveInvertsPlusSepia)
        expectUnchanged(readRow(dropped), readRow(gray), tolerance: 5,
                        "an unsupported 13th filter is dropped by the cap too")
    }
}