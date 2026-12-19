//
//  SkinScreenFilterEncoding.swift
//  3ds2apple
//
//  Pure support list and JSON encoder for DeltaSkin screens[].filters, used by
//  skin validation and the GPU presenter wiring. The Rust presenter applies the
//  same eight colour filters and reports unsupported entries; the app runs this
//  list on the import path and passes the encoded arrays to
//  zk_presenter_set_screen_filters().
//
//  Parameters keep the decoded SkinFilterValue structure: numbers, booleans,
//  strings, arrays (CIVector components) and objects; nothing is flattened to a
//  Core Image string here. The readback fallback maps the decoded values
//  through SkinScreenFilters.applied().
//

import Foundation

public enum SkinScreenFilterLimit {
    /// The GPU presenter applies at most this many filters per screen; the
    /// readback path uses the same cap.
    public static let maximumCount = 12
}

/// The filter names the GPU presenter implements (see the ABI contract). Any
/// other name is skipped by the GPU path (readback still applies it) and is
/// reported by validation as ignored.
public enum SkinScreenFilterSupport {
    public static let gpuSupportedNames: Set<String> = [
        "CIColorControls",
        "CIExposureAdjust",
        "CIGammaAdjust",
        "CIHueAdjust",
        "CIColorMatrix",
        "CIColorInvert",
        "CIColorClamp",
        "CIColorPolynomial"
    ]

    public static func gpuSupports(_ name: String) -> Bool {
        gpuSupportedNames.contains(name)
    }
}

/// Encodes decoded screen filters into the JSON arrays the presenter expects.
public enum SkinScreenFilterEncoder {
    /// The JSON array for one screen's chain, or nil when it is empty (the ABI
    /// treats NULL as "clear this screen"). Only the first
    /// `SkinScreenFilterLimit.maximumCount` filters are sent, matching the
    /// presenter/readback cap.
    public static func jsonString(_ filters: [SkinScreenFilter]?) -> String? {
        guard let filters, !filters.isEmpty else { return nil }
        let bounded = Array(filters.prefix(SkinScreenFilterLimit.maximumCount))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(bounded) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// The two screen chains, nil when empty. Filters follow screen identity:
    /// swapping pictures or slots never swaps these arguments.
    public static func topBottomJSON(top: [SkinScreenFilter]?,
                                     bottom: [SkinScreenFilter]?) -> (top: String?, bottom: String?) {
        (jsonString(top), jsonString(bottom))
    }
}

extension SkinFilterValue: Encodable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let values): try container.encode(values)
        case .object(let object): try container.encode(object)
        }
    }
}

extension SkinScreenFilter: Encodable {
    // Internal (not private): a private CodingKeys nested in a cross-file
    // extension crashes swiftc 6.3.3 -Onone -g during IRGen/verification.
    enum CodingKeys: String, CodingKey {
        case name
        case parameters
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(parameters, forKey: .parameters)
    }
}
