//
//  AppSettingsLayoutStub.swift
//  SettingsModelTests
//
//  Pure-Swift mirror of the display-layout enums in ios/app/Sources/AppSettings.swift
//  (that file pulls in the UIKit/SwiftUI app shell and is not compiled by this
//  pure runner). Keep in sync with AppSettings.swift: ScreenLayout cases,
//  LandscapeScreenLayout / PortraitScreenLayout cases/presenterLayout/title/
//  defaultLayout, ScreenRotation cases and ScreenAspect cases (the pure
//  ScreenGeometry / CustomScreenLayout / AzaharScreenLayoutGeometry /
//  BuiltInScreenPreviewGeometry sources compiled by this runner use only those
//  cases).
//

import Foundation

enum ScreenLayout: String, CaseIterable, Identifiable {
    case stacked
    case sideBySide
    case largeTop
    case upperOnly
    case lowerOnly
    case largeTopRight
    case hybrid
    case topFullWidth
    case custom
    var id: String { rawValue }
}

enum LandscapeScreenLayout: String, CaseIterable, Identifiable {
    case large
    case single
    case side
    case hybrid
    case original
    case custom
    static let defaultLayout: LandscapeScreenLayout = .large
    var id: String { rawValue }
    var presenterLayout: ScreenLayout? {
        switch self {
        case .large: return .largeTopRight
        case .single: return .upperOnly
        case .side: return .sideBySide
        case .hybrid: return .hybrid
        case .original: return .stacked
        case .custom: return .custom
        }
    }
    var title: String {
        switch self {
        case .large: return "Large screen"
        case .single: return "Single screen"
        case .side: return "Side by side"
        case .hybrid: return "Hybrid"
        case .original: return "Original"
        case .custom: return "Custom layout"
        }
    }
}

enum PortraitScreenLayout: String, CaseIterable, Identifiable {
    case topFullWidth
    case original
    case custom
    static let defaultLayout: PortraitScreenLayout = .topFullWidth
    var id: String { rawValue }
    var presenterLayout: ScreenLayout? {
        switch self {
        case .topFullWidth: return .topFullWidth
        case .original: return .stacked
        case .custom: return .custom
        }
    }
    var title: String {
        switch self {
        case .topFullWidth: return "Default"
        case .original: return "Original"
        case .custom: return "Custom layout"
        }
    }
}

enum ScreenRotation: String, CaseIterable, Identifiable {
    case upright
    case clockwise
    case upsideDown
    case counterClockwise
    var id: String { rawValue }
}

enum ScreenAspect: String, CaseIterable, Identifiable {
    case fit
    case fourThree
    case stretch
    var id: String { rawValue }
}
