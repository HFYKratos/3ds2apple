//
//  SkinScreenFilters.swift
//  3ds2apple
//
//  DeltaSkin screens[].filters support for the readback path. The GPU presenter
//  applies the eight supported colour filters live (see
//  SkinScreenFilterSupport / zk_presenter_set_screen_filters); this file keeps
//  the full Core Image chain for the readback fallback, including filters the
//  GPU path skips. Validation reports unsupported names and the 12-filter cap.
//
//  The filter list comes from an untrusted info.json: only CoreImage built-ins
//  (CI...) are instantiated, the count is capped, and every parameter is mapped
//  explicitly (numbers, strings, booleans, points/rectangles, vectors, colours,
//  arrays).
//

import CoreImage
import CoreGraphics
import Foundation

enum SkinScreenFilters {
    /// A hostile skin cannot ask the fallback path to run an unbounded chain.
    static let maximumFilterCount = SkinScreenFilterLimit.maximumCount

    /// Applies the filter chain to one decoded screen image. Returns the input
    /// image unchanged when nothing can be applied (the caller keeps drawing).
    static func applied(_ image: CGImage, filters: [SkinScreenFilter]?) -> CGImage {
        guard let filters, !filters.isEmpty else { return image }
        var ciImage = CIImage(cgImage: image)
        let context = CIContext(options: [.useSoftwareRenderer: false])
        for filter in filters.prefix(maximumFilterCount) {
            guard filter.name.hasPrefix("CI"),
                  let ciFilter = CIFilter(name: filter.name) else { continue }
            ciFilter.setValue(ciImage, forKey: kCIInputImageKey)
            for (key, value) in filter.parameters ?? [:] {
                if let mapped = mappedValue(value, forKey: key) {
                    ciFilter.setValue(mapped, forKey: key)
                }
            }
            guard let output = ciFilter.outputImage else { continue }
            ciImage = output
        }
        return context.createCGImage(ciImage, from: ciImage.extent) ?? image
    }

    /// Maps one decoded filter parameter to the Core Image input type. The key
    /// decides whether a numeric array is a CIVector (colour-matrix rows, clamp
    /// bounds, polynomial coefficients) or stays an array (e.g. CIToneCurve);
    /// objects with x/y/z/w become CIVectors and r/g/b objects become CIColors.
    static func mappedValue(_ value: SkinFilterValue, forKey key: String = "") -> Any? {
        switch value {
        case .number(let number): return NSNumber(value: number)
        case .bool(let flag): return NSNumber(value: flag)
        case .string(let string): return string
        case .array(let values):
            if isVectorKey(key), !values.isEmpty, values.count <= 4,
               let components = numericComponents(values) {
                return vector(components)
            }
            return values.compactMap { mappedValue($0, forKey: key) }
        case .object(let object):
            if let colour = colourValue(object) { return colour }
            if let x = object["x"]?.doubleValue,
               let y = object["y"]?.doubleValue,
               let width = object["width"]?.doubleValue,
               let height = object["height"]?.doubleValue {
                // CICrop.inputRectangle and similar rectangle parameters.
                return CIVector(cgRect: CGRect(x: x, y: y, width: width, height: height))
            }
            if let x = object["x"]?.doubleValue {
                let y = object["y"]?.doubleValue ?? 0
                let z = object["z"]?.doubleValue
                let w = object["w"]?.doubleValue
                if let z, let w { return CIVector(x: CGFloat(x), y: CGFloat(y), z: CGFloat(z), w: CGFloat(w)) }
                if let z { return CIVector(x: CGFloat(x), y: CGFloat(y), z: CGFloat(z)) }
                return CIVector(x: CGFloat(x), y: CGFloat(y))
            }
            return nil
        }
    }

    private static func isVectorKey(_ key: String) -> Bool {
        var name = key.lowercased()
        if name.hasPrefix("input") { name.removeFirst(5) }
        return name.contains("vector") || name.contains("components") || name.contains("coefficients")
    }

    private static func numericComponents(_ values: [SkinFilterValue]) -> [Double]? {
        var components: [Double] = []
        for value in values {
            guard let number = value.doubleValue else { return nil }
            components.append(number)
        }
        return components
    }

    private static func vector(_ components: [Double]) -> CIVector {
        switch components.count {
        case 1: return CIVector(x: CGFloat(components[0]), y: 0)
        case 2: return CIVector(x: CGFloat(components[0]), y: CGFloat(components[1]))
        case 3: return CIVector(x: CGFloat(components[0]), y: CGFloat(components[1]),
                                z: CGFloat(components[2]))
        default: return CIVector(x: CGFloat(components[0]), y: CGFloat(components[1]),
                                 z: CGFloat(components[2]), w: CGFloat(components[3]))
        }
    }

    /// A DeltaSkin CIColor object ({r,g,b[,a]}); Delta's examples use 0...255
    /// channels, so values above 1 are normalised by 255.
    private static func colourValue(_ object: [String: SkinFilterValue]) -> CIColor? {
        let red = object["r"]?.doubleValue ?? object["red"]?.doubleValue
        let green = object["g"]?.doubleValue ?? object["green"]?.doubleValue
        let blue = object["b"]?.doubleValue ?? object["blue"]?.doubleValue
        guard let red, let green, let blue else { return nil }
        let alpha = object["a"]?.doubleValue ?? object["alpha"]?.doubleValue ?? 1
        func normalised(_ value: Double) -> CGFloat {
            CGFloat(value > 1 ? value / 255 : value)
        }
        return CIColor(red: normalised(red), green: normalised(green),
                       blue: normalised(blue), alpha: normalised(alpha))
    }
}
