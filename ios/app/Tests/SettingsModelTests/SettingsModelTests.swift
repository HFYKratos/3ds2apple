//
//  SettingsModelTests.swift
//  SettingsModel unit tests (swiftc on the macOS VM; no simulator, no app)
//
//  Covers the 0.5.0-beta1 settings model: the console region/country/language
//  values the FFI takes, the system clock conversion, the birthday rules, the
//  internal-resolution choices (including the automatic whole-scale rule), the
//  small-screen placements, the texture dump paths and the custom texture pack
//  status reader.
//

import CoreGraphics
import Foundation

func runSettingsModelTests() {
    runRegionTests()
    runCountryTests()
    runLanguageTests()
    runClockTests()
    runBirthdayTests()
    runTextureSamplingTests()
    runRenderResolutionTests()
    runSmallScreenPositionTests()
    runHybridSidebarSwapTests()
    runAzaharControlVisualsTests()
    runControlsAutoHidePolicyTests()
    runSkinQuickAnchorMergeTests()
    runCameraTests()
    runCameraDeviceTests()
    runCameraDefaultTests()
    runCameraFrameMathTests()
    runAOTUnavailableReasonTests()
    runCameraOrientationMappingTests()
    runAmiiboStoreTests()
    runSystemProfileTests()
    runSharedFontTests()
    runConsoleFontFileTests()
    runSnapshotTests()
    runTexturePackStatusTests()
    runVirtualControlTouchMathTests()
    runGameViewContentStageTests()
    runBuiltInPreviewGeometryTests()
    runAzaharScreenLayoutGeometryTests()
    runAzaharPresenterSwapTests()
    runHybridGlobalSwapTests()
}

// MARK: - Region

func runRegionTests() {
    tests.test("region values are the runtime ABI values") {
        tests.expectEqual(SystemRegion.auto.rawValue, 0)
        tests.expectEqual(SystemRegion.japan.rawValue, 1)
        tests.expectEqual(SystemRegion.usa.rawValue, 2)
        tests.expectEqual(SystemRegion.europe.rawValue, 3)
        tests.expectEqual(SystemRegion.australia.rawValue, 4)
        tests.expectEqual(SystemRegion.china.rawValue, 5)
        tests.expectEqual(SystemRegion.korea.rawValue, 6)
        tests.expectEqual(SystemRegion.taiwan.rawValue, 7)
        tests.expectEqual(SystemRegion.allCases.count, 8)
    }

    tests.test("region display values match the reference list") {
        tests.expectEqual(SystemRegion.auto.displayValue, "Auto")
        tests.expectEqual(SystemRegion.japan.displayValue, "JPN")
        tests.expectEqual(SystemRegion.usa.displayValue, "USA")
        tests.expectEqual(SystemRegion.europe.displayValue, "EUR")
        tests.expectEqual(SystemRegion.australia.displayValue, "AUS")
        tests.expectEqual(SystemRegion.china.displayValue, "CHN")
        tests.expectEqual(SystemRegion.korea.displayValue, "KOR")
        tests.expectEqual(SystemRegion.taiwan.displayValue, "TWN")
    }
}

// MARK: - Country

func runCountryTests() {
    tests.test("the country table has every console entry") {
        tests.expectEqual(SystemCountry.all.count, 133)
        tests.expectEqual(SystemCountry.all.first?.code, 1)
        tests.expectEqual(SystemCountry.all.first?.isoCode, "JP")
        tests.expectEqual(SystemCountry.all.last?.code, 186)
        tests.expectEqual(SystemCountry.all.last?.isoCode, "BM")
        // Table order is strictly increasing.
        var previous = 0
        for country in SystemCountry.all {
            tests.expect(country.code > previous, "table order for \(country.code)")
            previous = country.code
        }
    }

    tests.test("known country codes resolve to the console table") {
        tests.expectEqual(SystemCountry.country(forCode: 49)?.isoCode, "US")
        tests.expectEqual(SystemCountry.country(forCode: 110)?.isoCode, "GB")
        tests.expectEqual(SystemCountry.country(forCode: 160)?.isoCode, "CN")
        tests.expectEqual(SystemCountry.country(forCode: 128)?.isoCode, "TW")
        tests.expectEqual(SystemCountry.country(forCode: 136)?.isoCode, "KR")
        tests.expect(SystemCountry.country(forCode: 2) == nil, "an unused index is not a country")
    }

    tests.test("the automatic country entry shows as Automatic") {
        tests.expectEqual(SystemCountry.automaticCode, 0)
        tests.expectEqual(SystemCountry.displayName(forCode: 0), "Automatic")
        tests.expectEqual(SystemCountry.displayName(forCode: 49), "United States")
    }

    tests.test("the default country matches the runtime default (USA)") {
        tests.expectEqual(SystemCountry.unitedStates.code, 49)
        tests.expectEqual(SystemCountry.unitedStates.isoCode, "US")
        tests.expectEqual(SystemCountry.unitedStates.title, "United States")
    }

    tests.test("country titles are localized and never empty") {
        for country in SystemCountry.all {
            tests.expect(!country.title.isEmpty, "title for \(country.isoCode)")
            tests.expect(!country.englishName.isEmpty, "english name for \(country.isoCode)")
        }
        tests.expectEqual(SystemCountry.country(forCode: 1)?.title, "Japan")
        tests.expectEqual(SystemCountry.country(forCode: 77)?.title, "France")
    }
}

// MARK: - Language

func runLanguageTests() {
    tests.test("the twelve console languages are the runtime ABI values") {
        tests.expectEqual(SystemLanguage.allCases.count, 12)
        tests.expectEqual(SystemLanguage.japanese.rawValue, 0)
        tests.expectEqual(SystemLanguage.english.rawValue, 1)
        tests.expectEqual(SystemLanguage.french.rawValue, 2)
        tests.expectEqual(SystemLanguage.german.rawValue, 3)
        tests.expectEqual(SystemLanguage.italian.rawValue, 4)
        tests.expectEqual(SystemLanguage.spanish.rawValue, 5)
        tests.expectEqual(SystemLanguage.simplifiedChinese.rawValue, 6)
        tests.expectEqual(SystemLanguage.korean.rawValue, 7)
        tests.expectEqual(SystemLanguage.dutch.rawValue, 8)
        tests.expectEqual(SystemLanguage.portuguese.rawValue, 9)
        tests.expectEqual(SystemLanguage.russian.rawValue, 10)
        tests.expectEqual(SystemLanguage.traditionalChinese.rawValue, 11)
    }

    tests.test("language titles pair the app language with the native name") {
        tests.expectEqual(SystemLanguage.english.title, "English")
        tests.expectEqual(SystemLanguage.japanese.title, "Japanese (日本語)")
        tests.expectEqual(SystemLanguage.simplifiedChinese.title, "Simplified Chinese (简体中文)")
        for language in SystemLanguage.allCases {
            tests.expect(!language.nativeName.isEmpty, "native name for \(language.rawValue)")
            tests.expect(!language.localizedName.isEmpty, "localized name for \(language.rawValue)")
        }
    }
}

// MARK: - Clock

func runClockTests() {
    tests.test("the device clock sentinel is negative") {
        tests.expect(SystemClock.deviceClockMillis < 0, "device clock sentinel")
        tests.expectEqual(SystemClock.deviceClockMillis, -1)
    }

    tests.test("the 1900 epoch offset is the console's own") {
        tests.expectEqual(SystemClock.unixEpochOffset, 2_208_988_800)
    }

    tests.test("fixed clock millis round-trip") {
        let date = Date(timeIntervalSince1970: 946_782_001) // 2000-01-01 13:00:01 UTC
        let millis = SystemClock.millisSince1900(from: date)
        let back = SystemClock.date(fromMillisSince1900: millis)
        tests.expectEqual(millis, (946_782_001 + 2_208_988_800) * 1000)
        tests.expect(abs(back.timeIntervalSince1970 - date.timeIntervalSince1970) < 0.002,
                     "date round-trip")
    }

    tests.test("the default simulated time is the reference's 2000-01-01 13:00:01") {
        let components = Calendar(identifier: .gregorian)
            .dateComponents([.year, .month, .day, .hour, .minute, .second],
                            from: SystemClock.defaultSimulatedDate)
        tests.expectEqual(components.year, 2000)
        tests.expectEqual(components.month, 1)
        tests.expectEqual(components.day, 1)
        tests.expectEqual(components.hour, 13)
        tests.expectEqual(components.minute, 0)
        tests.expectEqual(components.second, 1)
    }

    tests.test("clock type choices are device and simulated") {
        tests.expectEqual(SystemClockType.allCases.count, 2)
        tests.expectEqual(SystemClockType.device.rawValue, "device")
        tests.expectEqual(SystemClockType.simulated.rawValue, "simulated")
    }
}

// MARK: - Birthday

func runBirthdayTests() {
    tests.test("birthday validation follows the console ranges") {
        tests.expect(SystemBirthday.isValid(month: 1, day: 1), "1/1")
        tests.expect(SystemBirthday.isValid(month: 12, day: 31), "12/31")
        tests.expect(!SystemBirthday.isValid(month: 0, day: 1), "month 0")
        tests.expect(!SystemBirthday.isValid(month: 13, day: 1), "month 13")
        tests.expect(!SystemBirthday.isValid(month: 1, day: 0), "day 0")
        tests.expect(!SystemBirthday.isValid(month: 1, day: 32), "day 32")
    }

    tests.test("birthday clamping keeps both values in range") {
        let clamped = SystemBirthday.clamped(month: 15, day: 0)
        tests.expectEqual(clamped.month, 12)
        tests.expectEqual(clamped.day, 1)
    }

    tests.test("birthday month titles are localized month names") {
        tests.expectEqual(SystemBirthday.monthTitle(1), "January")
        tests.expectEqual(SystemBirthday.monthTitle(11), "November")
        tests.expectEqual(SystemBirthday.monthTitle(12), "December")
    }
}

// MARK: - Texture sampling

func runTextureSamplingTests() {
    tests.test("texture sampling values are the runtime ABI values") {
        tests.expectEqual(TextureSampling.game.rawValue, 0)
        tests.expectEqual(TextureSampling.nearest.rawValue, 1)
        tests.expectEqual(TextureSampling.linear.rawValue, 2)
        tests.expectEqual(TextureSampling.allCases.count, 3)
        tests.expect(!TextureSampling.game.detail.isEmpty, "game detail")
        tests.expect(!TextureSampling.nearest.detail.isEmpty, "nearest detail")
        tests.expect(!TextureSampling.linear.detail.isEmpty, "linear detail")
    }
}

// MARK: - Render resolution

func runRenderResolutionTests() {
    tests.test("the picker offers auto, native and 2x...8x") {
        tests.expectEqual(RenderResolution.allCases.count, 11)
        tests.expectEqual(RenderResolution.selectableCases, [
            .auto, .native, .x2, .x3, .x4, .x5, .x6, .x7, .x8,
        ])
        tests.expect(!RenderResolution.selectableCases.contains(.x9), "9x is hidden")
        tests.expect(!RenderResolution.selectableCases.contains(.x10), "10x is hidden")
        tests.expectEqual(RenderResolution.auto.multiplier == nil, true)
        tests.expectEqual(RenderResolution.native.multiplier, 1)
        tests.expectEqual(RenderResolution.x2.multiplier, 2)
        tests.expectEqual(RenderResolution.x8.multiplier, 8)
        // Kept for decoding old stored values only.
        tests.expectEqual(RenderResolution.x10.multiplier, 10)
        tests.expectEqual(RenderResolution.maximumScale, 8)
    }

    tests.test("old 9x/10x stored values migrate to 8x") {
        tests.expectEqual(RenderResolution.migratingStoredValue("x9"), .x8)
        tests.expectEqual(RenderResolution.migratingStoredValue("x10"), .x8)
        tests.expectEqual(RenderResolution.migratingStoredValue("x8"), .x8)
        tests.expectEqual(RenderResolution.migratingStoredValue("auto"), .auto)
        tests.expect(RenderResolution.migratingStoredValue("garbage") == nil,
                     "unknown stored values are ignored")
    }

    tests.test("automatic scale fits whole multiples of 400x240 into the screen") {
        // iPhone 10,3 portrait: 1125x2436 pixels.
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 1125, screenHeight: 2436), 2)
        // The same device in landscape.
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 2436, screenHeight: 1125), 4)
        // An iPad Pro 12.9" (2048x2732 points pixels in portrait are 2048x2732).
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 2048, screenHeight: 2732), 5)
        // Tiny screens never go below 1x.
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 400, screenHeight: 240), 1)
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 0, screenHeight: 0), 1)
        // Huge screens clamp at the product maximum.
        tests.expectEqual(RenderResolution.autoScale(screenWidth: 8000, screenHeight: 6000), 8)
    }

    tests.test("effective scale honours the explicit choices") {
        tests.expectEqual(RenderResolution.native.effectiveScale(screenWidth: 2436,
                                                                screenHeight: 1125), 1)
        tests.expectEqual(RenderResolution.x3.effectiveScale(screenWidth: 1125,
                                                              screenHeight: 2436), 3)
        tests.expectEqual(RenderResolution.auto.effectiveScale(screenWidth: 2436,
                                                                screenHeight: 1125), 4)
        // An old explicit 9x/10x value can never exceed the product cap even if
        // it reaches the scale calculation without the init migration.
        tests.expectEqual(RenderResolution.x9.effectiveScale(screenWidth: 1125,
                                                              screenHeight: 2436), 8)
        tests.expectEqual(RenderResolution.x10.effectiveScale(screenWidth: 1125,
                                                               screenHeight: 2436), 8)
    }

    tests.test("5x and above are marked as very demanding") {
        tests.expect(!RenderResolution.x4.isVeryDemanding, "4x")
        tests.expect(RenderResolution.x5.isVeryDemanding, "5x")
        tests.expect(RenderResolution.x10.isVeryDemanding, "10x")
        tests.expect(!RenderResolution.auto.isVeryDemanding, "auto is not flagged by itself")
    }

    tests.test("resolution titles include the pixel size") {
        tests.expectEqual(RenderResolution.native.title, "Native (400×240)")
        tests.expectEqual(RenderResolution.x2.title, "2× (800×480)")
        tests.expectEqual(RenderResolution.auto.title, "Auto (screen size)")
    }
}

// MARK: - Small screen position

func runSmallScreenPositionTests() {
    tests.test("the small screen has the eight reference places, defaulting to the upper right") {
        tests.expectEqual(SmallScreenPosition.allCases.count, 8)
        tests.expectEqual(SmallScreenPosition.shippedDefault, .topRight)
        tests.expectEqual(SmallScreenPosition.topRight.rawValue, "topRight")
        tests.expectEqual(SmallScreenPosition.bottomRight.rawValue, "bottomRight")
        tests.expectEqual(SmallScreenPosition.bottom.rawValue, "bottom")
        for position in SmallScreenPosition.allCases {
            tests.expect(!position.title.isEmpty, "title for \(position.rawValue)")
            tests.expect(!position.detail.isEmpty, "detail for \(position.rawValue)")
            tests.expect(!position.title.contains("(default)"),
                         "no default suffix on \(position.rawValue)")
            tests.expect(!position.title.contains("（默认）"),
                         "no zh default suffix on \(position.rawValue)")
        }
        tests.expectEqual(SmallScreenPosition.topRight.title, "Top right")
        tests.expectEqual(SmallScreenPosition.bottomRight.title, "Bottom right")
        tests.expectEqual(SmallScreenPosition.topRight.detail,
                          "The shipped arrangement: small screen at the upper right.")
        tests.expect(SmallScreenPosition.bottomRight.detail != SmallScreenPosition.topRight.detail,
                     "only the default place has the shipped-arrangement hint")
    }

    tests.test("the Large screen preset stays the landscape default and pairs with the upper-right arrangement") {
        tests.expectEqual(LandscapeScreenLayout.defaultLayout, .large)
        tests.expectEqual(LandscapeScreenLayout.large.presenterLayout, .largeTopRight)
        tests.expectEqual(LandscapeScreenLayout.large.title, "Large screen")
        tests.expectEqual(LandscapeScreenLayout.hybrid.title, "Hybrid")
        tests.expectEqual(LandscapeScreenLayout.allCases.count, 6)
    }

    tests.test("the old lower-right default migrates to upper right once; explicit choices survive") {
        // Fresh install / missing value -> new default.
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault(nil, alreadyMigrated: false), .topRight)
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault(nil, alreadyMigrated: true), .topRight)
        // Pre-beta3 untouched default (lower right) -> upper right once.
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("bottomRight", alreadyMigrated: false), .topRight)
        // Any other old choice is kept and the marker is written by AppSettings.
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("topLeft", alreadyMigrated: false), .topLeft)
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("middleRight", alreadyMigrated: false), .middleRight)
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("topRight", alreadyMigrated: false), .topRight)
        // After the marker, an explicit lower-right choice is respected.
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("bottomRight", alreadyMigrated: true), .bottomRight)
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("bottomLeft", alreadyMigrated: true), .bottomLeft)
        // Garbage falls back to the shipped default in both states.
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("garbage", alreadyMigrated: false), .topRight)
        tests.expectEqual(SmallScreenPosition.migratingStoredDefault("garbage", alreadyMigrated: true), .topRight)
    }
}

// MARK: - Hybrid sidebar top/bottom screen swap (0.6.2-beta3)

func runHybridSidebarSwapTests() {
    tests.test("the Hybrid sidebar swap only applies to landscape Hybrid without skin artwork") {
        tests.expect(HybridSidebarGeometry.applies(setting: true, isLandscape: true,
                                                   layoutIsHybrid: true, skinArtworkActive: false))
        tests.expect(!HybridSidebarGeometry.applies(setting: false, isLandscape: true,
                                                     layoutIsHybrid: true, skinArtworkActive: false))
        tests.expect(!HybridSidebarGeometry.applies(setting: true, isLandscape: false,
                                                     layoutIsHybrid: true, skinArtworkActive: false))
        tests.expect(!HybridSidebarGeometry.applies(setting: true, isLandscape: true,
                                                     layoutIsHybrid: false, skinArtworkActive: false))
        tests.expect(!HybridSidebarGeometry.applies(setting: true, isLandscape: true,
                                                     layoutIsHybrid: true, skinArtworkActive: true))
    }

    tests.test("the Hybrid sidebar swaps natural heights (5:3/4:3) and keeps the 240 column and 578 arrangement") {
        tests.expectEqual(HybridSidebarGeometry.arrangementSize, CGSize(width: 578, height: 240))
        let normal = HybridSidebarGeometry.slotHeights(sidebarSwapped: false)
        tests.expectClose(Double(normal.upper), Double(240 / 2.25), 0.0001, "normal upper 5:3")
        tests.expectClose(Double(normal.lower), Double(240 - 240 / 2.25), 0.0001, "normal lower 4:3")
        tests.expectClose(Double(normal.upper + normal.lower), 240, 0.0001, "normal total")
        let swapped = HybridSidebarGeometry.slotHeights(sidebarSwapped: true)
        tests.expectClose(Double(swapped.upper), Double(240 - 240 / 2.25), 0.0001, "swapped upper 4:3")
        tests.expectClose(Double(swapped.lower), Double(240 / 2.25), 0.0001, "swapped lower 5:3")
        tests.expectClose(Double(swapped.upper + swapped.lower), 240, 0.0001, "swapped total")
        tests.expectClose(Double(normal.upper), Double(swapped.lower), 0.0001, "heights exchange")
        tests.expectClose(Double(normal.lower), Double(swapped.upper), 0.0001, "heights exchange 2")
        // x starts after the 400pt large screen; the column is 320/1.8 wide.
        let normalRects = HybridSidebarGeometry.slotRects(scale: 1, sidebarSwapped: false)
        let swappedRects = HybridSidebarGeometry.slotRects(scale: 1, sidebarSwapped: true)
        tests.expectClose(Double(normalRects.upper.minX), 400, 0.0001, "upper x")
        tests.expectClose(Double(normalRects.upper.width), Double(320 / 1.8), 0.0001, "upper width")
        tests.expectClose(Double(normalRects.lower.minX), 400, 0.0001, "lower x")
        tests.expectClose(Double(normalRects.lower.minY), Double(normal.upper), 0.0001, "lower y")
        tests.expectClose(Double(swappedRects.upper.height), Double(swapped.upper), 0.0001, "swapped upper rect")
        tests.expectClose(Double(swappedRects.lower.minY), Double(swapped.upper), 0.0001, "swapped lower y")
        tests.expectClose(Double(swappedRects.lower.maxY), 240, 0.0001, "swapped column bottom")
        let scaled = HybridSidebarGeometry.slotRects(scale: 2, sidebarSwapped: true)
        tests.expectClose(Double(scaled.upper.minX), 800, 0.0001, "scaled x")
        tests.expectClose(Double(scaled.lower.maxY), 480, 0.0001, "scaled column bottom")
    }

    tests.test("sidebar swap and global swap are orthogonal; touch follows the lower screen's content") {
        // Normal: left large + upper slot show the upper screen; lower slot is the touchscreen.
        tests.expect(HybridSidebarGeometry.largeScreenIsUpper(globalSwapped: false))
        tests.expect(HybridSidebarGeometry.screenIsUpper(slot: .upper, sidebarSwapped: false, globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.screenIsUpper(slot: .lower, sidebarSwapped: false, globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.slotIsTouchscreen(slot: .upper, sidebarSwapped: false, globalSwapped: false))
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .lower, sidebarSwapped: false, globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.largeIsTouchscreen(globalSwapped: false))
        // Sidebar swap only: upper slot becomes the lower screen (touch); lower slot the upper; large stays upper.
        tests.expect(HybridSidebarGeometry.largeScreenIsUpper(globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.screenIsUpper(slot: .upper, sidebarSwapped: true, globalSwapped: false))
        tests.expect(HybridSidebarGeometry.screenIsUpper(slot: .lower, sidebarSwapped: true, globalSwapped: false))
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .upper, sidebarSwapped: true, globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.slotIsTouchscreen(slot: .lower, sidebarSwapped: true, globalSwapped: false))
        tests.expect(!HybridSidebarGeometry.largeIsTouchscreen(globalSwapped: false))
        // Global swap only: every slot flips; large becomes the lower screen/touch; lower slot is the touchscreen.
        tests.expect(!HybridSidebarGeometry.largeScreenIsUpper(globalSwapped: true))
        tests.expect(HybridSidebarGeometry.largeIsTouchscreen(globalSwapped: true))
        tests.expect(!HybridSidebarGeometry.screenIsUpper(slot: .upper, sidebarSwapped: false, globalSwapped: true))
        tests.expect(HybridSidebarGeometry.screenIsUpper(slot: .lower, sidebarSwapped: false, globalSwapped: true))
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .upper, sidebarSwapped: false, globalSwapped: true))
        tests.expect(!HybridSidebarGeometry.slotIsTouchscreen(slot: .lower, sidebarSwapped: false, globalSwapped: true))
        // Both: upper slot becomes the upper screen (not touch); lower slot is the lower screen (touch); large is the lower screen (touch).
        tests.expect(!HybridSidebarGeometry.largeScreenIsUpper(globalSwapped: true))
        tests.expect(HybridSidebarGeometry.screenIsUpper(slot: .upper, sidebarSwapped: true, globalSwapped: true))
        tests.expect(!HybridSidebarGeometry.screenIsUpper(slot: .lower, sidebarSwapped: true, globalSwapped: true))
        tests.expect(!HybridSidebarGeometry.slotIsTouchscreen(slot: .upper, sidebarSwapped: true, globalSwapped: true))
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .lower, sidebarSwapped: true, globalSwapped: true))
    }
}

// MARK: - Azahar-style control components (0.6.2-beta3 task-109 ③)

func runAzaharControlVisualsTests() {
    tests.test("Azahar styles: pills for L/R/ZL/ZR, circles for face/Start/Select/Settings/Swap, chips for app-only Quick/FF") {
        tests.expectEqual(AzaharControlMetrics.style(forRawValue: "buttonL"), .shoulderPill(outerLeft: true))
        tests.expectEqual(AzaharControlMetrics.style(forRawValue: "buttonZL"), .shoulderPill(outerLeft: true))
        tests.expectEqual(AzaharControlMetrics.style(forRawValue: "buttonR"), .shoulderPill(outerLeft: false))
        tests.expectEqual(AzaharControlMetrics.style(forRawValue: "buttonZR"), .shoulderPill(outerLeft: false))
        for raw in ["buttonA", "buttonB", "buttonX", "buttonY", "buttonStart", "buttonSelect", "settings", "swapScreens"] {
            tests.expectEqual(AzaharControlMetrics.style(forRawValue: raw), .circle, raw)
        }
        for raw in ["quickSave", "quickLoad", "fastForward"] {
            tests.expectEqual(AzaharControlMetrics.style(forRawValue: raw), .chip, raw)
        }
        tests.expectEqual(AzaharControlMetrics.style(forRawValue: "unknown"), .chip)
    }

    tests.test("Azahar L/R pill: 2.04:1 visible pill at 49% of the slot, vertically centred, square slot/hit unchanged") {
        for slotSide in [CGFloat(77.4), 69.0, 42.0] {
            let slot = CGRect(x: 10, y: 20, width: slotSide, height: slotSide)
            let pill = AzaharControlMetrics.shoulderPillRect(in: slot)
            tests.expectClose(Double(pill.width), Double(slotSide), 0.0001, "pill width = slot")
            tests.expectClose(Double(pill.height), Double(slotSide * 0.49), 0.0001, "pill height 49%")
            tests.expectClose(Double(pill.midY), Double(slot.midY), 0.0001, "vertically centred")
            tests.expectClose(Double(pill.width / pill.height), 2.0408, 0.002, "2.04:1 aspect")
            tests.expect(pill.height < slot.height, "the pill does not fill the slot height")
            tests.expectEqual(AzaharControlMetrics.shoulderPillAspect, 2.04)
            tests.expectEqual(AzaharControlMetrics.shoulderPillHeightRatio, 0.49)
            tests.expectEqual(AzaharControlMetrics.shoulderGlyphHeightRatio, 0.59)
        }
    }

    tests.test("Azahar D-pad/stick proportions: 32.3% arms, 16% tip radius, 65%/77% caps, existing analog travel kept") {
        let span: CGFloat = 94.6
        tests.expectClose(Double(AzaharControlMetrics.dpadArmThickness(span: span)), 30.5558, 0.01, "arm 32.3%")
        tests.expectClose(Double(AzaharControlMetrics.dpadArmThickness(span: span) / span), 0.323, 0.0001)
        tests.expectClose(Double(AzaharControlMetrics.dpadTipRadius(span: span)), 4.8889, 0.01, "tip 16% arm")
        tests.expectClose(Double(AzaharControlMetrics.dpadBarLength(span: span)), 13.244, 0.01)
        tests.expectClose(Double(AzaharControlMetrics.dpadBarThickness(span: span)), 4.73, 0.01)
        tests.expectEqual(AzaharControlMetrics.circlePadCapRatio, 0.65)
        tests.expectEqual(AzaharControlMetrics.cStickCapRatio, 0.77)
        tests.expectClose(Double(AzaharControlMetrics.stickCapDiameter(slot: 118.3, isCStick: false)), 76.895, 0.01)
        tests.expectClose(Double(AzaharControlMetrics.stickCapDiameter(slot: 59.1, isCStick: true)), 45.507, 0.01)
        tests.expectEqual(AzaharControlMetrics.analogKnobTravel, VirtualControlTouchMath.analogKnobTravel,
                          "touch travel stays at the existing curve")
    }

    tests.test("Azahar D-pad directions: per-axis 0.5 dead zone, four cardinals, four adjacent diagonals, no three directions, slide/reverse") {
        let centre = CGPoint(x: 50, y: 50)
        let span: CGFloat = 100
        func dirs(_ dx: CGFloat, _ dy: CGFloat) -> Set<VirtualControlTouchMath.DpadDirection> {
            VirtualControlTouchMath.dpadDirections(at: CGPoint(x: centre.x + dx, y: centre.y + dy),
                                                    center: centre, span: span)
        }
        tests.expect(dirs(0, 0).isEmpty, "centre is neutral")
        tests.expect(dirs(24, 0).isEmpty, "inside the +/-25% per-axis dead zone")
        tests.expect(dirs(24, 24).isEmpty, "diagonal inside the dead zone")
        tests.expectEqual(dirs(51, 0), [.right])
        tests.expectEqual(dirs(-51, 0), [.left])
        tests.expectEqual(dirs(0, 51), [.down])
        tests.expectEqual(dirs(0, -51), [.up])
        tests.expectEqual(dirs(60, 60), [.right, .down])
        tests.expectEqual(dirs(60, -60), [.right, .up])
        tests.expectEqual(dirs(-60, 60), [.left, .down])
        tests.expectEqual(dirs(-60, -60), [.left, .up])
        // Press-and-slide out of the slot still reports; reverse and centre clear.
        tests.expectEqual(dirs(200, 0), [.right])
        tests.expectEqual(dirs(-200, 0), [.left])
        tests.expect(dirs(0, 0).isEmpty)
        // No combination can ever produce three or four directions.
        for x in stride(from: -200.0, through: 200.0, by: 25.0) {
            for y in stride(from: -200.0, through: 200.0, by: 25.0) {
                tests.expect(dirs(CGFloat(x), CGFloat(y)).count <= 2,
                             "at most two adjacent directions at (\(x), \(y))")
            }
        }
        // The legacy single-direction helper (arm diameter, 18% dead zone) stays compatible.
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 90, y: 50), center: centre, diameter: 60), .right)
        tests.expectNil(VirtualControlTouchMath.dpadDirection(at: centre, center: centre, diameter: 60))
    }
}

// MARK: - Auto-hidden-for-skin controls (0.6.2-beta3 build 2 task-113)

func runControlsAutoHidePolicyTests() {
    tests.test("auto-hidden controls restore when the skin stops owning the look; manual off stays off") {
        // Controls shown, skin selected -> auto-hide and remember the reason.
        let shown = ControlsAutoHideState(autoHidden: false, showControls: true)
        let hidden = ControlsAutoHidePolicy.afterSkinArtworkChange(shown, skinArtworkActive: true)
        tests.expectEqual(hidden, ControlsAutoHideState(autoHidden: true, showControls: false))
        // Skin deselected (Built-in) -> restore and clear the automatic flag.
        let restored = ControlsAutoHidePolicy.afterSkinArtworkChange(hidden, skinArtworkActive: false)
        tests.expectEqual(restored, ControlsAutoHideState(autoHidden: false, showControls: true))
        // Already hidden while the skin is still active -> keep both values.
        tests.expectEqual(ControlsAutoHidePolicy.afterSkinArtworkChange(hidden, skinArtworkActive: true), hidden)
        // A manual off while no skin is active is never turned back on by a skin change.
        let manualOff = ControlsAutoHideState(autoHidden: false, showControls: false)
        tests.expectEqual(ControlsAutoHidePolicy.afterSkinArtworkChange(manualOff, skinArtworkActive: true), manualOff)
        tests.expectEqual(ControlsAutoHidePolicy.afterSkinArtworkChange(manualOff, skinArtworkActive: false), manualOff)
        // Manually turning the controls on clears the automatic flag (so the next
        // skin change does not treat them as auto-hidden).
        let manualOn = ControlsAutoHidePolicy.afterManualShowToggle(hidden, showControls: true)
        tests.expectEqual(manualOn, ControlsAutoHideState(autoHidden: false, showControls: true))
        // Toggling off manually leaves an auto-hidden state restorable.
        let toggledOff = ControlsAutoHidePolicy.afterManualShowToggle(shown, showControls: false)
        tests.expectEqual(toggledOff, ControlsAutoHideState(autoHidden: false, showControls: false))
        tests.expectEqual(ControlsAutoHidePolicy.afterManualShowToggle(hidden, showControls: false), hidden)
    }

    tests.test("launch reconciliation restores only auto-hidden controls when the skin is gone; active skin/manual off keep state") {
        let autoHidden = ControlsAutoHideState(autoHidden: true, showControls: false)
        // Built-in selected while no GameView was mounted (or skin removed before launch).
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(autoHidden, skinArtworkActive: false),
                          ControlsAutoHideState(autoHidden: false, showControls: true))
        // Skin still active: keep the controls hidden; selecting Built-in later restores via afterSkinArtworkChange.
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(autoHidden, skinArtworkActive: true), autoHidden)
        // The user had turned the controls on before the relaunch: stale automatic flag is cleared.
        let stale = ControlsAutoHideState(autoHidden: true, showControls: true)
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(stale, skinArtworkActive: true),
                          ControlsAutoHideState(autoHidden: false, showControls: true))
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(stale, skinArtworkActive: false),
                          ControlsAutoHideState(autoHidden: false, showControls: true))
        // Manual off without the automatic flag is never changed at launch.
        let manualOff = ControlsAutoHideState(autoHidden: false, showControls: false)
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(manualOff, skinArtworkActive: false), manualOff)
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(manualOff, skinArtworkActive: true), manualOff)
        // Reconcile is idempotent on the restored state.
        let restored = ControlsAutoHideState(autoHidden: false, showControls: true)
        tests.expectEqual(ControlsAutoHidePolicy.reconcileAtLaunch(restored, skinArtworkActive: false), restored)
    }

    tests.test("direction change: portrait Built-in -> landscape skin auto-hides and remembers; leaving restores") {
        // Only a landscape skin is selected; portrait is Built-in.
        let shown = ControlsAutoHideState(autoHidden: false, showControls: true)
        let inLandscape = ControlsAutoHidePolicy.afterDirectionChange(shown, skinArtworkActive: true)
        tests.expectEqual(inLandscape, ControlsAutoHideState(autoHidden: true, showControls: false),
                          "entering the skin direction hides the app controls and sets the flag")
        let backToPortrait = ControlsAutoHidePolicy.afterDirectionChange(inLandscape, skinArtworkActive: false)
        tests.expectEqual(backToPortrait, ControlsAutoHideState(autoHidden: false, showControls: true),
                          "leaving the skin direction restores auto-hidden controls")
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(backToPortrait, skinArtworkActive: true),
                          inLandscape, "rotating back into the skin hides them again")
    }

    tests.test("direction change: manual off stays off; manual on over a skin re-hides on the next skin entry") {
        let manualOff = ControlsAutoHideState(autoHidden: false, showControls: false)
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(manualOff, skinArtworkActive: true), manualOff)
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(manualOff, skinArtworkActive: false), manualOff)
        // Auto-hidden, then the user turns the controls on over the skin.
        let autoHidden = ControlsAutoHideState(autoHidden: true, showControls: false)
        let manualOn = ControlsAutoHidePolicy.afterManualShowToggle(autoHidden, showControls: true)
        tests.expectEqual(manualOn, ControlsAutoHideState(autoHidden: false, showControls: true))
        // Leaving the skin direction keeps the manually shown controls (flag cleared).
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(manualOn, skinArtworkActive: false), manualOn)
        // Entering a skin direction again auto-hides them again (existing skin rule).
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(manualOn, skinArtworkActive: true),
                          ControlsAutoHideState(autoHidden: true, showControls: false))
    }

    tests.test("direction change: both directions skinned keeps auto-hidden state; manual toggle still wins") {
        let hidden = ControlsAutoHideState(autoHidden: true, showControls: false)
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(hidden, skinArtworkActive: true), hidden)
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(hidden, skinArtworkActive: true), hidden)
        let manualOn = ControlsAutoHideState(autoHidden: false, showControls: true)
        tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(manualOn, skinArtworkActive: true),
                          ControlsAutoHideState(autoHidden: true, showControls: false))
    }

    tests.test("direction change is the same transition as a skin artwork change for every state") {
        for autoHidden in [false, true] {
            for show in [false, true] {
                for active in [false, true] {
                    let state = ControlsAutoHideState(autoHidden: autoHidden, showControls: show)
                    tests.expectEqual(ControlsAutoHidePolicy.afterDirectionChange(state, skinArtworkActive: active),
                                      ControlsAutoHidePolicy.afterSkinArtworkChange(state, skinArtworkActive: active))
                }
            }
        }
    }
}

// MARK: - Skin layout Quick margin anchors (0.6.2-beta3 build 3 task-115)

func runSkinQuickAnchorMergeTests() {
    tests.test("standard + skin layout merges only the shipped Quick margin anchors; other controls keep skin values") {
        let standard = ControlLayoutProfile.standard(for: .portrait)
        var skin = standard
        // A skin layout: skin-declared controls override the defaults and the
        // skin's Quick chips carry no margin anchors (ControllerSkinIntegration
        // writes plain ControlPlacement values).
        skin.setPlacement(ControlPlacement(x: 0.41, y: 0.42, size: 0.23, opacity: 0.77), for: .buttonA)
        skin.setPlacement(ControlPlacement(x: 0.13, y: 0.37, size: 0.19), for: .dpadUp)
        skin.setPlacement(ControlPlacement(x: 0.22, y: 0.18, size: 0.11, opacity: 0.61), for: .quickSave)
        skin.setPlacement(ControlPlacement(x: 0.78, y: 0.18, size: 0.11, opacity: 0.62), for: .quickLoad)
        tests.expect(skin.placement(for: .quickSave).marginAnchor == nil, "skin Quick chip starts without an anchor")
        let merged = ControlLayoutProfile.resolvedForRuntime(
            modeIsCustom: false,
            customProfile: .standard(for: .portrait),
            skinProfile: skin,
            orientation: .portrait
        )
        // Quick: shipped placements, anchors and fallbacks restored.
        tests.expectEqual(merged.placement(for: .quickSave), standard.placement(for: .quickSave))
        tests.expectEqual(merged.placement(for: .quickLoad), standard.placement(for: .quickLoad))
        tests.expectEqual(merged.placement(for: .quickSave).marginAnchor, .topTrailing)
        tests.expectEqual(merged.placement(for: .quickLoad).marginAnchor, .topLeading)
        // Every other control keeps the skin's values.
        tests.expectEqual(merged.placement(for: .buttonA), skin.placement(for: .buttonA))
        tests.expectEqual(merged.placement(for: .dpadUp), skin.placement(for: .dpadUp))
        tests.expectEqual(merged.placement(for: .buttonB), skin.placement(for: .buttonB))
        tests.expectEqual(merged.version, skin.version)
        // No skin: the shipped standard profile.
        tests.expectEqual(ControlLayoutProfile.resolvedForRuntime(
            modeIsCustom: false, customProfile: .standard(for: .portrait),
            skinProfile: nil, orientation: .portrait), standard)
    }

    tests.test("landscape skin merges leading-strip Quick anchors; custom profile is returned untouched") {
        let standardL = ControlLayoutProfile.standard(for: .landscape)
        var skinL = standardL
        skinL.setPlacement(ControlPlacement(x: 0.5, y: 0.5, size: 0.2, opacity: 0.5), for: .buttonX)
        skinL.setPlacement(ControlPlacement(x: 0.3, y: 0.2, size: 0.1, opacity: 0.5), for: .quickSave)
        skinL.setPlacement(ControlPlacement(x: 0.7, y: 0.2, size: 0.1, opacity: 0.5), for: .quickLoad)
        let mergedL = ControlLayoutProfile.resolvedForRuntime(
            modeIsCustom: false, customProfile: standardL, skinProfile: skinL, orientation: .landscape
        )
        tests.expectEqual(mergedL.placement(for: .quickSave), standardL.placement(for: .quickSave))
        tests.expectEqual(mergedL.placement(for: .quickLoad), standardL.placement(for: .quickLoad))
        tests.expectEqual(mergedL.placement(for: .quickSave).marginAnchor, .leadingLower)
        tests.expectEqual(mergedL.placement(for: .quickLoad).marginAnchor, .leadingUpper)
        tests.expectEqual(mergedL.placement(for: .buttonX), skinL.placement(for: .buttonX))
        // Custom (edited) profile: untouched, Quick has no anchors, so the
        // content-box Quick and the skin's own chips remain (beta2 behaviour).
        let custom = ControlLayoutProfile.standard(for: .landscape).clearingMarginAnchors()
        let resolvedCustom = ControlLayoutProfile.resolvedForRuntime(
            modeIsCustom: true, customProfile: custom, skinProfile: skinL, orientation: .landscape
        )
        tests.expectEqual(resolvedCustom, custom)
        tests.expect(resolvedCustom.placement(for: .quickSave).marginAnchor == nil, "custom Quick stays in the content box")
    }
}

// MARK: - Camera

func runCameraTests() {
    tests.test("the camera source is blank, a picture or the camera") {
        tests.expectEqual(CameraSource.allCases.count, 3)
        tests.expectEqual(CameraSource.none.rawValue, "none")
        tests.expectEqual(CameraSource.picture.rawValue, "picture")
        tests.expectEqual(CameraSource.device.rawValue, "device")
        tests.expectEqual(CameraSource.none.title, "Blank")
        tests.expectEqual(CameraSource.picture.title, "Picture")
        tests.expectEqual(CameraSource.device.title, "Camera")
    }

    tests.test("the three cameras are the per-camera ABI slots") {
        tests.expectEqual(CameraSlot.allCases.count, 3)
        tests.expectEqual(CameraSlot.inner.rawValue, 0)
        tests.expectEqual(CameraSlot.outerLeft.rawValue, 1)
        tests.expectEqual(CameraSlot.outerRight.rawValue, 2)
        tests.expectEqual(CameraSlot.inner.pictureFileName, "inner.png")
        tests.expectEqual(CameraSlot.outerLeft.pictureFileName, "outer_left.png")
        tests.expectEqual(CameraSlot.outerRight.pictureFileName, "outer_right.png")
        for slot in CameraSlot.allCases {
            tests.expect(!slot.title.isEmpty, "title for \(slot.rawValue)")
        }
    }

    tests.test("each camera has its own source and flip") {
        var settings = CameraSettings.shippedDefault
        // 0.5.1 third UI round: every source starts blank; device preferences
        // are inner = front, outer = back and only apply once a source is live.
        tests.expectEqual(settings[.inner].source, .none)
        tests.expectEqual(settings[.inner].device, .front)
        tests.expectEqual(settings[.outerLeft].source, .none)
        tests.expectEqual(settings[.outerLeft].device, .backWide)
        tests.expectEqual(settings[.outerRight].source, .none)
        tests.expectEqual(settings[.outerRight].device, .backWide)
        tests.expectEqual(settings[.outerRight].flip, .none)
        settings[.inner] = CameraSlotSettings(source: .picture, flip: .horizontal)
        settings[.outerRight] = CameraSlotSettings(source: .picture, flip: .both)
        tests.expectEqual(settings[.inner].source, .picture)
        tests.expectEqual(settings[.inner].flip, .horizontal)
        // outerLeft stays at its blank default.
        tests.expectEqual(settings[.outerLeft].source, .none)
        tests.expectEqual(settings[.outerLeft].device, .backWide)
        tests.expectEqual(settings[.outerLeft].flip, .none)
        tests.expectEqual(settings[.outerRight].flip, .both)
        let encoded = try? JSONEncoder().encode(settings)
        let decoded = encoded.flatMap { try? JSONDecoder().decode(CameraSettings.self, from: $0) }
        tests.expectEqual(decoded, settings)
    }

    tests.test("the camera picture can be flipped four ways") {
        tests.expectEqual(CameraFlip.allCases.count, 4)
        tests.expectEqual(CameraFlip.none.rawValue, "none")
        tests.expectEqual(CameraFlip.horizontal.rawValue, "horizontal")
        tests.expectEqual(CameraFlip.vertical.rawValue, "vertical")
        tests.expectEqual(CameraFlip.both.rawValue, "both")
        tests.expect(!CameraFlip.none.flipsHorizontally, "none horizontal")
        tests.expect(!CameraFlip.none.flipsVertically, "none vertical")
        tests.expect(CameraFlip.horizontal.flipsHorizontally, "horizontal horizontal")
        tests.expect(!CameraFlip.horizontal.flipsVertically, "horizontal vertical")
        tests.expect(!CameraFlip.vertical.flipsHorizontally, "vertical horizontal")
        tests.expect(CameraFlip.vertical.flipsVertically, "vertical vertical")
        tests.expect(CameraFlip.both.flipsHorizontally, "both horizontal")
        tests.expect(CameraFlip.both.flipsVertically, "both vertical")
        for flip in CameraFlip.allCases {
            tests.expect(!flip.title.isEmpty, "title for (flip.rawValue)")
        }
    }
}

// MARK: - Snapshot

func runSnapshotTests() {
    tests.test("the shipped runtime snapshot matches the runtime defaults") {
        let snapshot = SystemSettingsSnapshot.shippedDefault
        tests.expectEqual(snapshot.region, .auto)
        tests.expectEqual(snapshot.countryCode, 49)
        tests.expectEqual(snapshot.language, .english)
        tests.expectEqual(snapshot.clockMillis, SystemClock.deviceClockMillis)
        tests.expectEqual(snapshot.birthdayMonth, 1)
        tests.expectEqual(snapshot.birthdayDay, 1)
        tests.expectEqual(snapshot.textureSampling, .game)
        tests.expectEqual(snapshot.disableRightEye, false)
        tests.expectEqual(snapshot.new3DS, false)
    }
}

// MARK: - Camera device choice (0.5.0 final)

func runCameraDeviceTests() {
    tests.test("the default camera device follows the console") {
        tests.expectEqual(CameraDevicePreference.defaultDevice.resolved(for: .inner), .front)
        tests.expectEqual(CameraDevicePreference.defaultDevice.resolved(for: .outerLeft), .backWide)
        tests.expectEqual(CameraDevicePreference.defaultDevice.resolved(for: .outerRight), .backWide)
        tests.expectEqual(CameraDevicePreference.front.resolved(for: .outerLeft), .front)
        tests.expectEqual(CameraDevicePreference.front.resolved(for: .outerRight), .front)
        tests.expectEqual(CameraDevicePreference.backWide.resolved(for: .outerRight), .backWide)
        tests.expectEqual(CameraDevicePreference.backUltraWide.resolved(for: .inner), .backUltraWide)
        tests.expectEqual(CameraDevicePreference.backTelephoto.resolved(for: .inner), .backTelephoto)
        for preference in CameraDevicePreference.allCases {
            tests.expect(!preference.title.isEmpty, "title for (preference.rawValue)")
        }
    }

    tests.test("a camera slot keeps its own device preference in JSON") {
        var settings = CameraSettings.shippedDefault
        settings[.inner] = CameraSlotSettings(source: .device,
                                              flip: .horizontal,
                                              device: .front)
        settings[.outerLeft] = CameraSlotSettings(source: .device,
                                                  flip: .none,
                                                  device: .backUltraWide)
        settings[.outerRight] = CameraSlotSettings(source: .device,
                                                   flip: .vertical,
                                                   device: .backTelephoto)
        tests.expectEqual(settings[.inner].device, .front)
        tests.expectEqual(settings[.outerLeft].device, .backUltraWide)
        tests.expectEqual(settings[.outerRight].device, .backTelephoto)
        let encoded = try? JSONEncoder().encode(settings)
        let decoded = encoded.flatMap { try? JSONDecoder().decode(CameraSettings.self, from: $0) }
        tests.expectEqual(decoded, settings)
        // Older JSON without "device" decodes as the default preference.
        let legacy = Data("""
        {"inner":{"source":"picture","flip":"none"},"outerLeft":{"source":"none","flip":"none"},"outerRight":{"source":"none","flip":"none"}}
        """.utf8)
        let legacySettings = try? JSONDecoder().decode(CameraSettings.self, from: legacy)
        tests.expectEqual(legacySettings?[.inner].source ?? .none, .picture)
        tests.expectEqual(legacySettings?[.inner].device ?? .defaultDevice, .defaultDevice)
    }
}

// MARK: - RGBA frame flips (0.5.0 final live camera shares this)

func runCameraFrameMathTests() {
    let red: [UInt8] = [255, 0, 0, 255]
    let green: [UInt8] = [0, 255, 0, 255]
    let blue: [UInt8] = [0, 0, 255, 255]
    let white: [UInt8] = [255, 255, 255, 255]
    let source = Data(red + green + blue + white) // 2x2: R G / B W

    tests.test("no flip leaves the RGBA buffer untouched") {
        let result = CameraFrameMath.applying(.none, to: source, width: 2, height: 2) ?? Data()
        tests.expectEqual(result, source)
    }

    tests.test("horizontal flip mirrors each row") {
        let result = CameraFrameMath.applying(.horizontal, to: source, width: 2, height: 2) ?? Data()
        tests.expectEqual(result, Data(green + red + white + blue))
    }

    tests.test("vertical flip swaps rows") {
        let result = CameraFrameMath.applying(.vertical, to: source, width: 2, height: 2) ?? Data()
        tests.expectEqual(result, Data(blue + white + red + green))
    }

    tests.test("both flips turn the picture upside down") {
        let result = CameraFrameMath.applying(.both, to: source, width: 2, height: 2) ?? Data()
        tests.expectEqual(result, Data(white + blue + green + red))
    }

    tests.test("a mismatched buffer is refused, not misread") {
        tests.expect(CameraFrameMath.applying(.none, to: source, width: 3, height: 3) == nil,
                     "size mismatch")
    }

    tests.test("BGRA pixels become opaque RGBA") {
        let bgra: [UInt8] = [10, 20, 30, 0, 40, 50, 60, 0]
        var rgba = [UInt8](repeating: 0, count: 8)
        bgra.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            CameraFrameMath.copyBGRAToRGBA(source: base,
                                           sourceOffset: 0,
                                           sourcePixelStep: 4,
                                           destination: &rgba,
                                           destinationOffset: 0,
                                           width: 2)
        }
        tests.expectEqual(rgba, [30, 20, 10, 255, 60, 50, 40, 255])
    }
}

// MARK: - Camera orientation mapping (0.5.1 beta3)

func runCameraOrientationMappingTests() {
    tests.test("portrait maps to portrait video orientation") {
        let back = CameraOrientationMath.mapping(interface: .portrait, isFrontCamera: false)
        tests.expectEqual(back.videoOrientation, .portrait)
        tests.expect(!back.mirrorsHorizontally, "back camera is not mirrored")
        let front = CameraOrientationMath.mapping(interface: .portrait, isFrontCamera: true)
        tests.expectEqual(front.videoOrientation, .portrait)
        tests.expect(front.mirrorsHorizontally, "front camera is mirrored")
    }

    tests.test("upside-down portrait maps to upside-down video") {
        tests.expectEqual(
            CameraOrientationMath.mapping(interface: .portraitUpsideDown, isFrontCamera: false).videoOrientation,
            .portraitUpsideDown
        )
    }

    tests.test("landscape interface orientations cross to the camera's video orientation") {
        // The camera's landscapeLeft/Right are described from the camera's
        // point of view, so the interface's left/right are crossed.
        tests.expectEqual(
            CameraOrientationMath.mapping(interface: .landscapeLeft, isFrontCamera: false).videoOrientation,
            .landscapeRight
        )
        tests.expectEqual(
            CameraOrientationMath.mapping(interface: .landscapeRight, isFrontCamera: false).videoOrientation,
            .landscapeLeft
        )
    }

    tests.test("the front camera keeps the same rotation and is mirrored in every orientation") {
        for interface in CameraInterfaceOrientation.allCases {
            let front = CameraOrientationMath.mapping(interface: interface, isFrontCamera: true)
            let back = CameraOrientationMath.mapping(interface: interface, isFrontCamera: false)
            tests.expectEqual(front.videoOrientation, back.videoOrientation)
            tests.expect(front.mirrorsHorizontally, "front mirrored for \(interface.rawValue)")
            tests.expect(!back.mirrorsHorizontally, "back not mirrored for \(interface.rawValue)")
        }
    }

    tests.test("all interface orientations are mapped") {
        tests.expectEqual(CameraInterfaceOrientation.allCases.count, 4)
        tests.expectEqual(Set(CameraInterfaceOrientation.allCases.map {
            CameraOrientationMath.mapping(interface: $0, isFrontCamera: false).videoOrientation
        }).count, 4)
    }
}

// MARK: - AOT load-failure messaging (0.5.3)

func runAOTUnavailableReasonTests() {
    tests.test("a failed pack load is not reported as a missing AOT build") {
        let reason = AOTUnavailableReason.packageInvalid("dlopen: vm_allocate result=3")
        tests.expect(reason.isPackageLoadFailure, "packageInvalid is a load failure")
        tests.expectEqual(reason.userNoticeTitle, "This game cannot be started")
        tests.expectEqual(
            reason.userNoticeMessage,
            "The game pack failed to load. Quit and reopen the app, then try again."
        )
        tests.expect(!reason.userNoticeMessage.contains("No AOT build"),
                     "the UI must not claim a missing AOT build")
        tests.expect(reason.localizedMessage.contains("vm_allocate result=3"),
                     "technical detail stays available for diagnostics")
    }

    tests.test("a missing pack keeps the missing-AOT notice") {
        let missing = AOTUnavailableReason.packageMissing("Frameworks/GamePack-0004000000055E00.dylib")
        tests.expect(!missing.isPackageLoadFailure, "packageMissing is not a load failure")
        tests.expectEqual(missing.userNoticeTitle, "No AOT build for this game")
        tests.expect(missing.userNoticeMessage.contains("missing from this app"),
                     "the missing package detail is preserved")
    }

    tests.test("other unavailable reasons keep the existing notice") {
        for reason in [AOTUnavailableReason.noAOTAllocated,
                       .noBundledGameData,
                       .noLinkedCode] {
            tests.expect(!reason.isPackageLoadFailure, "not a pack load failure")
            tests.expectEqual(reason.userNoticeTitle, "No AOT build for this game")
            tests.expectEqual(reason.userNoticeMessage, reason.localizedMessage)
        }
    }
}

// MARK: - Camera shipped default (0.5.1)

func runCameraDefaultTests() {
    tests.test("the shipped camera default is blank with front/back device preferences") {
        let defaults = CameraSettings.shippedDefault
        tests.expectEqual(defaults[.inner], CameraSlotSettings(source: .none, device: .front))
        tests.expectEqual(defaults[.outerLeft], CameraSlotSettings(source: .none, device: .backWide))
        tests.expectEqual(defaults[.outerRight], CameraSlotSettings(source: .none, device: .backWide))
        tests.expectEqual(CameraSettings.legacyShippedDefault, CameraSettings())
        tests.expectEqual(CameraSettings.legacyLiveFrontShippedDefault,
                          CameraSettings(inner: CameraSlotSettings(source: .device, device: .front),
                                         outerLeft: CameraSlotSettings(source: .device, device: .front),
                                         outerRight: CameraSlotSettings(source: .device, device: .front)))
        tests.expectEqual(CameraSettings.legacyOuterLiveShippedDefault,
                          CameraSettings(outerLeft: CameraSlotSettings(source: .device, device: .front),
                                         outerRight: CameraSlotSettings(source: .device, device: .front)))
        tests.expectEqual(CameraSettings.migratingLegacyConfiguration(CameraSettings.legacyShippedDefault),
                          CameraSettings.shippedDefault)
        tests.expectEqual(CameraSettings.migratingLegacyConfiguration(
                              CameraSettings.legacyLiveFrontShippedDefault),
                          CameraSettings.shippedDefault)
        tests.expectEqual(CameraSettings.migratingLegacyConfiguration(
                              CameraSettings.legacyOuterLiveShippedDefault),
                          CameraSettings.shippedDefault)
        // An explicit user configuration is left exactly as stored (no live
        // camera is silently turned on or off for it).
        var explicit = CameraSettings()
        explicit[.inner] = CameraSlotSettings(source: .picture, flip: .horizontal)
        explicit[.outerLeft] = CameraSlotSettings(source: .device, device: .backWide)
        let kept = CameraSettings.migratingLegacyConfiguration(explicit)
        tests.expectEqual(kept, explicit)
        var pictureOuter = CameraSettings()
        pictureOuter[.outerRight] = CameraSlotSettings(source: .picture, flip: .both)
        tests.expectEqual(CameraSettings.migratingLegacyConfiguration(pictureOuter), pictureOuter)
    }
}

// MARK: - Amiibo store (0.5.0 final)

func runAmiiboStoreTests() {
    tests.test("a 540-byte .bin dump becomes the current amiibo") {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-model-amiibo-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("tag.bin")
        let dump = Data(repeating: 0x5A, count: AmiiboStore.expectedDumpBytes)
        try? dump.write(to: source)
        let result = AmiiboStore.importFile(from: source, documents: documents)
        guard case .success(let file) = result else {
            tests.fail("expected a successful import")
            return
        }
        tests.expectEqual(file.bytes, 540)
        tests.expectEqual(file.name, "tag.bin")
        tests.expectEqual(AmiiboStore.currentFile(documents: documents)?.name ?? "", "tag.bin")
        // 0.5.1: the folder lists several dumps; importing another keeps both.
        let second = root.appendingPathComponent("other.bin")
        try? Data(repeating: 0x33, count: 540).write(to: second)
        _ = AmiiboStore.importFile(from: second, documents: documents)
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).count, 2)
        tests.expectEqual(AmiiboStore.currentFile(documents: documents)?.name ?? "", "other.bin")
        tests.expectEqual(AmiiboStore.file(named: "tag.bin", documents: documents)?.bytes ?? 0, 540)
        tests.expectNil(AmiiboStore.removeFile(named: "other.bin", documents: documents))
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).map { $0.name }, ["tag.bin"])
        tests.expectNil(AmiiboStore.removeFile(named: "tag.bin", documents: documents))
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).count, 0)
    }

    tests.test("the list shows every .bin and contains() only accepts documents dumps") {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-model-amiibolist-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let folder = AmiiboStore.folderURL(documents: documents)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["b.bin", "a.bin", "notes.txt"] {
            try? Data(repeating: 0x5A, count: 540).write(to: folder.appendingPathComponent(name))
        }
        tests.expectEqual(AmiiboStore.availableFiles(documents: documents).map { $0.name },
                          ["a.bin", "b.bin"])
        let inside = folder.appendingPathComponent("a.bin")
        tests.expect(AmiiboStore.contains(url: inside, documents: documents), "inside dump")
        tests.expect(!AmiiboStore.contains(url: root.appendingPathComponent("outside.bin"),
                                           documents: documents), "outside file")
    }

    tests.test("a file that is not a 540-byte dump is refused") {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-model-badamiibo-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("short.bin")
        try? Data(repeating: 0, count: 12).write(to: source)
        let result = AmiiboStore.importFile(from: source, documents: documents)
        if case .success = result {
            tests.fail("a 12-byte file must be refused")
        }
        tests.expectNil(AmiiboStore.currentFile(documents: documents))
    }

    tests.test("amiibo file names are sanitized and stay .bin") {
        tests.expectEqual(AmiiboStore.sanitizedName("../../Tag One.bin"), "TagOne.bin")
        tests.expectEqual(AmiiboStore.sanitizedName("ünïcode tag"), "ncodetag.bin")
        tests.expectEqual(AmiiboStore.sanitizedName(""), "amiibo.bin")
    }
}

// MARK: - Console profile (0.5.0 final)

func runSystemProfileTests() {
    tests.test("the user name is cut to the console's 10 UTF-16 units") {
        tests.expectEqual(SystemProfile.sanitizedUsername("Player"), "Player")
        tests.expectEqual(SystemProfile.sanitizedUsername(String(repeating: "A", count: 12)),
                          String(repeating: "A", count: 10))
        // an emoji is two UTF-16 units, so five emoji fit and the sixth is cut
        tests.expectEqual(SystemProfile.sanitizedUsername("😀😀😀😀😀😀"), "😀😀😀😀😀")
        tests.expectEqual(SystemProfile.sanitizedUsername("a\nb\tc"), "abc")
        tests.expectEqual(SystemProfile.sanitizedUsername(""), "")
    }

    tests.test("MAC addresses are parsed to the canonical colon form") {
        tests.expectEqual(SystemProfile.normalizedMAC("40:F4:07:00:00:01"), "40:F4:07:00:00:01")
        tests.expectEqual(SystemProfile.normalizedMAC("40-f4-07-00-00-01"), "40:F4:07:00:00:01")
        tests.expectEqual(SystemProfile.normalizedMAC("40F407000001"), "40:F4:07:00:00:01")
        tests.expectEqual(SystemProfile.normalizedMAC(" 40 f4 07 00 00 01 "), "40:F4:07:00:00:01")
        tests.expectNil(SystemProfile.normalizedMAC("40:F4:07:00:00"))
        tests.expectNil(SystemProfile.normalizedMAC("40:F4:07:00:00:01:99"))
        tests.expectNil(SystemProfile.normalizedMAC("GG:F4:07:00:00:01"))
        tests.expectNil(SystemProfile.normalizedMAC(""))
    }

    tests.test("coins and steps are clamped to the console ranges") {
        tests.expectEqual(SystemProfile.clampedPlayCoins(-1), 0)
        tests.expectEqual(SystemProfile.clampedPlayCoins(301), 300)
        tests.expectEqual(SystemProfile.clampedPlayCoins(123), 123)
        tests.expectEqual(SystemProfile.clampedStepsPerHour(-5), 0)
        tests.expectEqual(SystemProfile.clampedStepsPerHour(70_000), 65_535)
        tests.expectEqual(SystemProfile.clampedStepsPerHour(5_000), 5_000)
        tests.expectEqual(SystemProfile.playCoinsRange, 0...300)
        tests.expectEqual(SystemProfile.stepsPerHourRange, 0...65535)
    }

    tests.test("the console ID is shown as a fixed 0x hex value") {
        tests.expectEqual(SystemProfile.formattedConsoleID(0x5A4B_0000_0000_0001),
                          "0x5A4B000000000001")
        tests.expectEqual(SystemProfile.formattedConsoleID(0), "0x0000000000000000")
    }

    tests.test("the default profile matches the runtime defaults") {
        let snapshot = SystemSettingsSnapshot.shippedDefault
        tests.expectEqual(snapshot.username, "Zakuro")
        tests.expectEqual(snapshot.macAddress, "40:F4:07:00:00:01")
        tests.expectEqual(snapshot.playCoins, 42)
        tests.expectEqual(snapshot.stepsPerHour, 0)
    }
}

// MARK: - Shared font (0.5.2: built-in character set only)

func runSharedFontTests() {
    tests.test("the only shared-font environment is the user block") {
        tests.expectEqual(SharedFontSupport.blockEnvironmentKey, "ZAKURO_SHARED_FONT_BLOCK")
    }

    tests.test("the user block is unset unless a valid path is enabled") {
        let off = SharedFontSupport.consoleFontBlockPlan(enabled: false, path: "/app/shared_font.bin")
        tests.expectEqual(off.commands, [.unset(key: SharedFontSupport.blockEnvironmentKey)])
        tests.expect(off.warnings.isEmpty, "off has no warning")

        let on = SharedFontSupport.consoleFontBlockPlan(enabled: true, path: "/app/shared_font.bin")
        tests.expectEqual(on.commands, [
            .set(key: SharedFontSupport.blockEnvironmentKey, value: "/app/shared_font.bin"),
        ])
        tests.expect(on.warnings.isEmpty, "a valid file has no warning")

        let missing = SharedFontSupport.consoleFontBlockPlan(enabled: true, path: nil)
        tests.expectEqual(missing.commands, [.unset(key: SharedFontSupport.blockEnvironmentKey)])
        tests.expectEqual(missing.warnings.count, 1)
    }

    tests.test("configure applies only the user block command") {
        let configuration = SharedFontSupport.configure(
            consoleFontBlockPath: "/app/shared_font.bin",
            consoleFontBlockEnabled: true
        )
        tests.expectEqual(configuration.commands, [
            .set(key: SharedFontSupport.blockEnvironmentKey, value: "/app/shared_font.bin"),
        ])
        tests.expectEqual(configuration.consoleFontBlockPath, "/app/shared_font.bin")
        tests.expect(configuration.consoleFontBlockEnabled, "block enabled")
        tests.expect(configuration.warnings.isEmpty, "no warnings")
        for command in configuration.commands {
            if case .set(let key, _) = command {
                tests.expectEqual(key, SharedFontSupport.blockEnvironmentKey)
            }
        }
    }

    tests.test("diagnostics report the built-in character set and block state") {
        let off = SharedFontSupport.diagnosticsLine(environment: [:])
        tests.expect(off.contains("shared_font=builtin"), off)
        tests.expect(off.contains("shared_font_block=unset"), off)

        let on = SharedFontSupport.diagnosticsLine(environment: [
            SharedFontSupport.blockEnvironmentKey: "/app/shared_font.bin",
        ])
        tests.expect(on.contains("shared_font=builtin"), on)
        tests.expect(on.contains("shared_font_block=applied:/app/shared_font.bin"), on)
    }
}

// MARK: - Console font file (0.5.0 final)

/// Builds a synthetic CFNU shared font block: header + magic + zero payload.
private func makeConsoleFontBlock(status: UInt32 = 2,
                                  version: UInt32 = 1,
                                  blockSize: UInt32 = 0x1000,
                                  magic: String = "CFNU",
                                  fileSize: Int = 0x2000) -> Data {
    func write(_ value: UInt32, at offset: Int, in data: inout Data) {
        for index in 0..<4 {
            data[offset + index] = UInt8((value >> (8 * index)) & 0xFF)
        }
    }
    var data = Data(repeating: 0, count: max(fileSize, ConsoleFontFileStore.headerSize + 4))
    write(status, at: 0, in: &data)
    write(version, at: 4, in: &data)
    write(blockSize, at: 8, in: &data)
    let magicBytes = Array(magic.utf8.prefix(4))
    for (index, byte) in magicBytes.enumerated() {
        data[ConsoleFontFileStore.headerSize + index] = byte
    }
    return data
}

func runConsoleFontFileTests() {
    tests.test("a valid CFNU block passes validation") {
        let data = makeConsoleFontBlock()
        let result = ConsoleFontFileStore.validate(header: data,
                                                   fileSize: data.count,
                                                   url: URL(fileURLWithPath: "/tmp/shared_font.bin"))
        guard case .success(let file) = result else {
            tests.fail("expected a valid block")
            return
        }
        tests.expectEqual(file.blockSize, 0x1000)
        tests.expectEqual(file.bytes, data.count)
    }

    tests.test("bad console font headers are rejected") {
        let cases: [(String, Data, Int)] = [
            ("status", makeConsoleFontBlock(status: 1), 0x2000),
            ("version", makeConsoleFontBlock(version: 2), 0x2000),
            ("size zero", makeConsoleFontBlock(blockSize: 0), 0x2000),
            ("size too large", makeConsoleFontBlock(blockSize: 0x500000), 0x600000),
            ("magic", makeConsoleFontBlock(magic: "XXXX"), 0x2000),
            ("too short", makeConsoleFontBlock(), 0x40),
            ("size does not fit", makeConsoleFontBlock(blockSize: 0x1FF0), 0x2000),
        ]
        for (label, data, fileSize) in cases {
            let result = ConsoleFontFileStore.validate(header: data,
                                                       fileSize: fileSize,
                                                       url: URL(fileURLWithPath: "/tmp/shared_font.bin"))
            if case .success = result {
                tests.fail("expected " + label + " to be refused")
            }
        }
    }

    tests.test("import copies the block and remove deletes it") {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-model-consolefont-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("shared_font.bin")
        let data = makeConsoleFontBlock()
        try? data.write(to: source)

        switch ConsoleFontFileStore.importFile(from: source, documents: documents) {
        case .failure(let error):
            tests.fail("import failed: " + error.message)
        case .success:
            break
        }
        tests.expect(ConsoleFontFileStore.status(documents: documents).isValid,
                     "imported block should be valid")
        tests.expectEqual(ConsoleFontFileStore.diagnosticsLine(enabled: false, documents: documents), "off")
        tests.expect(ConsoleFontFileStore.diagnosticsLine(enabled: true, documents: documents)
            .hasPrefix("applied:"), "enabled diagnostics")
        tests.expectNil(ConsoleFontFileStore.remove(documents: documents))
        tests.expectEqual(ConsoleFontFileStore.status(documents: documents), .missing)
        tests.expectEqual(ConsoleFontFileStore.diagnosticsLine(enabled: true, documents: documents), "missing")
    }

    tests.test("an invalid console font file is refused on import") {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("settings-model-badconsolefont-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("shared_font.bin")
        try? Data(repeating: 0, count: 0x2000).write(to: source)
        switch ConsoleFontFileStore.importFile(from: source, documents: documents) {
        case .success:
            tests.fail("an all-zero file must be refused")
        case .failure:
            break
        }
        tests.expectEqual(ConsoleFontFileStore.status(documents: documents), .missing)
    }
}

// MARK: - Custom texture packs (0.5.1)

func runTexturePackStatusTests() {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("settings-model-texturepacks-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let documents = root.appendingPathComponent("Documents", isDirectory: true)
    try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)

    tests.test("installed packs are listed and disabling renames the folder") {
        let titleID = "0004000000055E00"
        let folder = TexturePackStatus.folderURL(documents: documents, titleID: titleID)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data("{}".utf8).write(to: folder.appendingPathComponent("pack.json"))
        try? Data("png".utf8).write(to: folder.appendingPathComponent("a.png"))
        try? Data("png".utf8).write(to: folder.appendingPathComponent("b.png"))

        let installed = TexturePackStatus.installed(documents: documents)
        tests.expectEqual(installed.count, 1)
        guard let pack = installed.first else { return }
        tests.expectEqual(pack.titleID, titleID)
        tests.expect(pack.isInstalled, "pack is installed")
        tests.expect(pack.isEnabled, "pack is enabled")
        tests.expectEqual(pack.pictureCount, 2)
        tests.expect(pack.hasManifest, "manifest")

        tests.expectNil(pack.setEnabled(false, documents: documents))
        let disabled = TexturePackStatus.installed(documents: documents)
        tests.expectEqual(disabled.count, 1)
        tests.expectEqual(disabled.first?.isEnabled, false)
        tests.expect(FileManager.default.fileExists(
            atPath: TexturePackStatus.disabledFolderURL(documents: documents, titleID: titleID).path
        ), "disabled folder exists")

        tests.expectNil(disabled[0].setEnabled(true, documents: documents))
        tests.expectEqual(TexturePackStatus.installed(documents: documents).first?.isEnabled, true)
    }

    tests.test("an empty data folder has no packs") {
        let empty = root.appendingPathComponent("EmptyDocuments", isDirectory: true)
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        tests.expectEqual(TexturePackStatus.installed(documents: empty).count, 0)
    }

    tests.test("only 16-digit hex title folders are considered") {
        let hexDocuments = root.appendingPathComponent("HexDocuments", isDirectory: true)
        let data = hexDocuments.appendingPathComponent("data", isDirectory: true)
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let bogus = data.appendingPathComponent("not-a-title", isDirectory: true)
        try? FileManager.default.createDirectory(at: bogus, withIntermediateDirectories: true)
        tests.expectEqual(TexturePackStatus.installed(documents: hexDocuments).count, 0)
    }
}


// MARK: - Virtual control touch math (0.6.2-beta1)

func runVirtualControlTouchMathTests() {
    tests.test("virtual D-pad: centre is neutral and the four arms report their direction") {
        let centre = CGPoint(x: 60, y: 60)
        tests.expectNil(VirtualControlTouchMath.dpadDirection(at: centre, center: centre, diameter: 60))
        tests.expectNil(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 65, y: 64), center: centre, diameter: 60),
                        "the middle dead zone stays neutral")
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 90, y: 60), center: centre, diameter: 60), .right)
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 30, y: 60), center: centre, diameter: 60), .left)
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 60, y: 90), center: centre, diameter: 60), .down)
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 60, y: 30), center: centre, diameter: 60), .up)
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 80, y: 72), center: centre, diameter: 60), .right,
                          "the dominant axis wins on a diagonal")
    }

    tests.test("virtual D-pad: the old 18% centre dead zone is preserved") {
        let centre = CGPoint(x: 50, y: 50)
        // diameter 100 -> 18 pt dead zone around the centre.
        tests.expectNil(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 67, y: 50), center: centre, diameter: 100))
        tests.expectEqual(VirtualControlTouchMath.dpadDirection(at: CGPoint(x: 69, y: 50), center: centre, diameter: 100), .right)
    }

    tests.test("virtual analog: centre and dead zone report zero and the knob stays inside the base") {
        let centre = VirtualControlTouchMath.analog(at: CGPoint(x: 50, y: 50), diameter: 100, deadzone: 0.14)
        tests.expectEqual(centre.knobOffset, .zero)
        tests.expectEqual(centre.x, 0)
        tests.expectEqual(centre.y, 0)
        let inside = VirtualControlTouchMath.analog(at: CGPoint(x: 55, y: 50), diameter: 100, deadzone: 0.14)
        tests.expectEqual(inside.x, 0, "inside the dead zone")
        tests.expectEqual(inside.y, 0)
        tests.expect(inside.knobOffset.width > 0 && inside.knobOffset.width < 31,
                      "the knob still follows the finger inside the dead zone")
    }

    tests.test("virtual analog: magnitude removes the dead zone, clamps at the base and inverts y for the 3DS") {
        let half = VirtualControlTouchMath.analog(at: CGPoint(x: 75, y: 50), diameter: 100, deadzone: 0.14)
        tests.expect(abs(half.x - 0.4186) < 0.002, "half deflection \(half.x)")
        tests.expectEqual(half.y, 0)
        tests.expect(abs(half.knobOffset.width - 15.5) < 0.01, "half knob travel")
        let full = VirtualControlTouchMath.analog(at: CGPoint(x: 100, y: 50), diameter: 100, deadzone: 0.14)
        tests.expect(abs(full.x - 1.0) < 0.001, "full deflection")
        tests.expect(abs(full.knobOffset.width - 31.0) < 0.01, "full knob travel")
        let up = VirtualControlTouchMath.analog(at: CGPoint(x: 50, y: 0), diameter: 100, deadzone: 0.14)
        tests.expect(abs(up.y - 1.0) < 0.001, "SwiftUI up is +y for the 3DS")
        let beyond = VirtualControlTouchMath.analog(at: CGPoint(x: 200, y: 50), diameter: 100, deadzone: 0.14)
        tests.expect(abs(beyond.x - 1.0) < 0.001, "beyond the base stays at 1.0")
        tests.expect(abs(beyond.knobOffset.width - 31.0) < 0.01, "knob travel is clamped")
    }

    tests.test("virtual analog: dead-zone edges are clamped") {
        let zero = VirtualControlTouchMath.analog(at: CGPoint(x: 90, y: 50), diameter: 100, deadzone: 2.0)
        tests.expectEqual(zero.x, 0, "dead zone clamps to 0.9")
        tests.expectEqual(zero.y, 0)
    }
}

// MARK: - Safe-area content stage (0.6.2-beta1)

func runGameViewContentStageTests() {
    tests.test("content stage: portrait notch + home indicator are excluded") {
        let stage = GameViewContentStage(fullSize: CGSize(width: 393, height: 852),
                                         top: 59, leading: 0, bottom: 34, trailing: 0)
        tests.expectEqual(stage.rect, CGRect(x: 0, y: 59, width: 393, height: 759))
        tests.expectEqual(stage.size, CGSize(width: 393, height: 759))
        tests.expectEqual(stage.origin, CGPoint(x: 0, y: 59))
    }

    tests.test("content stage: landscape Dynamic Island side insets and home bar are excluded") {
        let stage = GameViewContentStage(fullSize: CGSize(width: 852, height: 393),
                                         top: 0, leading: 59, bottom: 21, trailing: 59)
        tests.expectEqual(stage.rect, CGRect(x: 59, y: 0, width: 734, height: 372))
    }

    tests.test("content stage: no notch or home indicator keeps the full window") {
        let stage = GameViewContentStage(fullSize: CGSize(width: 768, height: 1024),
                                         top: 0, leading: 0, bottom: 0, trailing: 0)
        tests.expectEqual(stage.rect, CGRect(x: 0, y: 0, width: 768, height: 1024))
        let small = GameViewContentStage(fullSize: CGSize(width: 320, height: 480),
                                         top: 20, leading: 0, bottom: 0, trailing: 0)
        tests.expectEqual(small.rect, CGRect(x: 0, y: 20, width: 320, height: 460),
                          "a status bar on a small screen still insets the content")
    }

    tests.test("content stage: invalid/collapsed insets fall back to the full window") {
        let stage = GameViewContentStage(fullSize: CGSize(width: 393, height: 852),
                                         top: 500, leading: 0, bottom: 500, trailing: 0)
        tests.expectEqual(stage.rect, CGRect(x: 0, y: 0, width: 393, height: 852))
        let negative = GameViewContentStage(fullSize: CGSize(width: 393, height: 852),
                                            top: -20, leading: -10, bottom: 0, trailing: 0)
        tests.expectEqual(negative.rect, CGRect(x: 0, y: 0, width: 393, height: 852),
                          "negative insets clamp to zero")
        let tiny = GameViewContentStage(fullSize: .zero, top: 59, leading: 0, bottom: 34, trailing: 0)
        tests.expect(tiny.rect.width >= 1 && tiny.rect.height >= 1, "never a zero/negative box")
    }

    tests.test("content stage: rectInFull/pointInFull remain unit-tested mapping helpers") {
        let stage = GameViewContentStage(fullSize: CGSize(width: 393, height: 852),
                                         top: 59, leading: 0, bottom: 34, trailing: 0)
        let hole = CGRect(x: 10, y: 20, width: 100, height: 60)
        tests.expectEqual(stage.rectInFull(hole), CGRect(x: 10, y: 79, width: 100, height: 60))
        tests.expectEqual(stage.pointInFull(CGPoint(x: 5, y: 6)), CGPoint(x: 5, y: 65))
        let landscape = GameViewContentStage(fullSize: CGSize(width: 852, height: 393),
                                             top: 0, leading: 59, bottom: 21, trailing: 59)
        tests.expectEqual(landscape.rectInFull(hole), CGRect(x: 69, y: 20, width: 100, height: 60))
    }

    tests.test("content stage: whole-skin stage is the full window; stock keeps the safe-area content box") {
        let cases: [(name: String, full: CGSize, insets: (CGFloat, CGFloat, CGFloat, CGFloat))] = [
            ("A portrait", CGSize(width: 375, height: 812), (44, 0, 34, 0)),
            ("B portrait", CGSize(width: 430, height: 932), (59, 0, 34, 0)),
            ("A landscape", CGSize(width: 812, height: 375), (0, 44, 21, 44)),
            ("B landscape", CGSize(width: 932, height: 430), (0, 59, 21, 59)),
            ("no-notch portrait", CGSize(width: 375, height: 667), (0, 0, 0, 0)),
            ("iPad split landscape", CGSize(width: 700, height: 600), (0, 0, 20, 0))
        ]
        for item in cases {
            let content = GameViewContentStage(fullSize: item.full,
                                               top: item.insets.0, leading: item.insets.1,
                                               bottom: item.insets.2, trailing: item.insets.3)
            tests.expectEqual(content.stageRect(skinArtworkActive: true),
                              CGRect(origin: .zero, size: item.full), "\(item.name) skin stage")
            tests.expectEqual(content.stageSize(skinArtworkActive: true), item.full, "\(item.name) skin size")
            tests.expectEqual(content.stageRect(skinArtworkActive: false), content.rect,
                              "\(item.name) stock stage keeps the content box")
        }
        // The B landscape skin stage is the whole 932x430 window, not the 814x409 content box.
        let bLandscape = GameViewContentStage(fullSize: CGSize(width: 932, height: 430),
                                              top: 0, leading: 59, bottom: 21, trailing: 59)
        tests.expectEqual(bLandscape.stageRect(skinArtworkActive: true),
                          CGRect(x: 0, y: 0, width: 932, height: 430))
        tests.expectEqual(bLandscape.stageRect(skinArtworkActive: false),
                          CGRect(x: 59, y: 0, width: 814, height: 409))
        // A collapsed/transient inset does not shrink the whole-skin stage.
        let collapsed = GameViewContentStage(fullSize: CGSize(width: 932, height: 430),
                                             top: 500, leading: 500, bottom: 500, trailing: 500)
        tests.expectEqual(collapsed.stageRect(skinArtworkActive: true),
                          CGRect(x: 0, y: 0, width: 932, height: 430))
    }
}

// MARK: - Built-in gallery preview geometry (0.6.3)

private func builtInPreview(_ stage: CGSize,
                            orientation: ControlLayoutOrientation,
                            landscape: LandscapeScreenLayout = .large,
                            portrait: PortraitScreenLayout = .topFullWidth,
                            custom: CustomScreenLayout = .standard(),
                            smallScreen: SmallScreenPosition = .topRight,
                            largeScreenProportion: Double = AzaharScreenLayoutGeometry.defaultLargeProportion,
                            swapped: Bool = false,
                            rotation: ScreenRotation = .upright,
                            aspect: ScreenAspect = .fit,
                            integerScale: Bool = false,
                            displayScale: CGFloat = 3,
                            hybridSidebarSwap: Bool = false) -> BuiltInScreenPreviewGeometry.Viewports {
    BuiltInScreenPreviewGeometry.viewports(
        stage: stage,
        orientation: orientation,
        landscapeLayout: landscape,
        portraitLayout: portrait,
        customLayout: custom,
        smallScreen: smallScreen,
        largeScreenProportion: largeScreenProportion,
        swapped: swapped,
        rotation: rotation,
        aspect: aspect,
        integerScale: integerScale,
        displayScale: displayScale,
        hybridSidebarSwap: hybridSidebarSwap
    )
}

private func rectsOf(_ viewports: BuiltInScreenPreviewGeometry.Viewports) -> [CGRect] {
    [viewports.top, viewports.bottom, viewports.topSmall].compactMap { $0 }
}

func runBuiltInPreviewGeometryTests() {
    tests.test("built-in preview: portrait Default is the real 400x240 + 400x300 top-aligned stack") {
        // A portrait card is ~193x330; the shared stage inside the 10 pt inset is
        // 173x310. The old hard-coded 74% width was 207.6 pt and overflowed the card.
        let stage = CGSize(width: 173, height: 310)
        let viewports = builtInPreview(stage, orientation: .portrait)
        guard let top = viewports.top, let bottom = viewports.bottom else {
            tests.fail("portrait Default must draw both screens"); return
        }
        tests.expectNil(viewports.topSmall, "portrait Default has no sidebar slot")
        let scale = min(stage.width / 400, stage.height / 540)
        tests.expectClose(Double(top.minX), 0, 0.01, "top minX")
        tests.expectClose(Double(top.minY), 0, 0.01, "top is top-aligned")
        tests.expectClose(Double(top.width), 400 * Double(scale), 0.02, "top width")
        tests.expectClose(Double(top.height), 240 * Double(scale), 0.02, "top height (5:3)")
        tests.expectClose(Double(top.width / top.height), 5.0 / 3.0, 0.001, "top aspect")
        tests.expectClose(Double(bottom.minX), 0, 0.01, "bottom minX")
        tests.expectClose(Double(bottom.minY), Double(top.maxY), 0.02, "bottom starts right under the top screen")
        tests.expectClose(Double(bottom.width), 400 * Double(scale), 0.02, "bottom width")
        tests.expectClose(Double(bottom.height), 300 * Double(scale), 0.02, "bottom height (4:3)")
        tests.expectClose(Double(bottom.width / bottom.height), 4.0 / 3.0, 0.001, "bottom aspect")
        tests.expect(bottom.maxY < stage.height - 10,
                     "the arrangement stays top-aligned with black below (like the runtime)")
        tests.expect(top.width <= stage.width + 0.01 && bottom.width <= stage.width + 0.01,
                     "the portrait stack never overflows the card")
        for rect in [top, bottom] {
            tests.expect(rect.minX >= -0.01 && rect.minY >= -0.01
                         && rect.maxX <= stage.width + 0.01 && rect.maxY <= stage.height + 0.01,
                         "rect \(rect) fits the card stage")
        }
    }

    tests.test("built-in preview: landscape Default is the real Azahar Large layout (small lower screen upper right, centred)") {
        // A landscape card is ~398x200; the shared stage inside the 10 pt inset is
        // 378x180. Azahar LargeFrameLayout = 400x240 upper screen left + 320/2.25
        // = 142.22x106.67 small lower screen (4:3) at the upper right; the whole
        // 542.22x240 arrangement is fitted and centred in the stage.
        let stage = CGSize(width: 378, height: 180)
        let viewports = builtInPreview(stage, orientation: .landscape)
        guard let top = viewports.top, let bottom = viewports.bottom else {
            tests.fail("landscape Large must draw both screens"); return
        }
        tests.expectNil(viewports.topSmall, "Large has no hybrid sidebar slot")
        let union = CGSize(width: 400 + 320 / 2.25, height: 240)
        let scale = min(stage.width / union.width, stage.height / union.height)
        let offsetY = (stage.height - union.height * scale) / 2
        tests.expectClose(Double(top.minX), 0, 0.02, "large screen at the left")
        tests.expectClose(Double(top.minY), Double(offsetY), 0.02, "Large is centred vertically in the stage")
        tests.expect(top.minY > 1, "Large no longer sticks to the top edge")
        tests.expectClose(Double(top.width), 400 * Double(scale), 0.03, "large screen width")
        tests.expectClose(Double(top.height), 240 * Double(scale), 0.03, "large screen height")
        tests.expectClose(Double(top.width / top.height), 5.0 / 3.0, 0.001, "large top aspect")
        tests.expectClose(Double(bottom.minX), Double(top.maxX), 0.03, "small lower screen right of the large screen")
        tests.expectClose(Double(bottom.minY), Double(top.minY), 0.02, "small lower screen upper right (same top as the large one)")
        tests.expectClose(Double(bottom.width), (320 / 2.25) * Double(scale), 0.03, "small lower screen width")
        tests.expectClose(Double(bottom.height), (240 / 2.25) * Double(scale), 0.03, "small lower screen height (4:3)")
        tests.expectClose(Double(bottom.width / bottom.height), 4.0 / 3.0, 0.001, "small lower screen aspect")
        tests.expect(bottom.maxX <= stage.width + 0.01, "Large fits the card width")
        tests.expectClose(Double(top.maxY),
                          Double(stage.height - offsetY), 0.03, "Large has equal top/bottom margins")
        // Not the old side-by-side drawing (which would make both screens equally
        // tall and the lower one right of a 5:3 top screen).
        tests.expect(bottom.height < top.height * 0.6, "the lower screen is the small Large-screen inset")
        for rect in [top, bottom] {
            tests.expect(rect.minX >= -0.01 && rect.minY >= -0.01
                         && rect.maxX <= stage.width + 0.01 && rect.maxY <= stage.height + 0.01,
                         "rect \(rect) fits the card stage")
        }
        // At the real B landscape content-box stage (814x409) the shared geometry
        // gives the Azahar Large screens: top 600.49x360.30 centred with 24.35 pt
        // top/bottom margins, small lower screen 213.51x160.13 at the upper right;
        // preview and runtime agree.
        let runtime = builtInPreview(CGSize(width: 814, height: 409), orientation: .landscape)
        guard let rt = runtime.top, let rb = runtime.bottom else { tests.fail("runtime Large"); return }
        let runtimeOffset = (409.0 - 240.0 * 814.0 / (400.0 + 320.0 / 2.25)) / 2
        tests.expectClose(Double(rt.width), 814 / (400 + 320 / 2.25) * 400, 0.1, "runtime Large top width")
        tests.expectClose(Double(rt.height), Double(rt.width) * 240 / 400, 0.1, "runtime Large top height")
        tests.expectClose(Double(rb.width), Double(rt.width) * (320 / 2.25) / 400, 0.1, "runtime Large small width")
        tests.expectClose(Double(rb.height), 160.1, 0.2, "runtime Large small height")
        tests.expectClose(Double(rb.minX), Double(rt.maxX), 0.1, "runtime Large small screen adjoins the big one")
        tests.expectClose(Double(rt.minY), runtimeOffset, 0.1, "runtime Large top screen centred vertically")
        tests.expectClose(Double(rb.minY), Double(rt.minY), 0.01, "runtime Large small screen top-right")
    }

    tests.test("built-in preview: every built-in choice fits the portrait/landscape card stages without overflow") {
        let portraits = [("portrait card", CGSize(width: 173, height: 310)),
                         ("tall portrait card", CGSize(width: 230, height: 420))]
        for (name, stage) in portraits {
            for layout in PortraitScreenLayout.allCases {
                for swapped in [false, true] {
                    let viewports = builtInPreview(stage, orientation: .portrait,
                                                   portrait: layout, swapped: swapped)
                    for rect in rectsOf(viewports) {
                        tests.expect(rect.minX >= -0.01 && rect.minY >= -0.01
                                     && rect.maxX <= stage.width + 0.01 && rect.maxY <= stage.height + 0.01,
                                     "\(name) \(layout.rawValue) swapped=\(swapped) overflow: \(rect)")
                    }
                    tests.expect(viewports.top != nil, "\(name) \(layout.rawValue) swapped=\(swapped) draws the top screen")
                    tests.expect(viewports.bottom != nil, "\(name) \(layout.rawValue) swapped=\(swapped) draws the bottom screen")
                }
            }
        }
        let landscapes = [("landscape card", CGSize(width: 378, height: 180)),
                          ("wide landscape card", CGSize(width: 620, height: 240))]
        for (name, stage) in landscapes {
            for layout in LandscapeScreenLayout.allCases {
                for swapped in [false, true] {
                    let viewports = builtInPreview(stage, orientation: .landscape,
                                                   landscape: layout, swapped: swapped)
                    for rect in rectsOf(viewports) {
                        tests.expect(rect.minX >= -0.01 && rect.minY >= -0.01
                                     && rect.maxX <= stage.width + 0.01 && rect.maxY <= stage.height + 0.01,
                                     "\(name) \(layout.rawValue) swapped=\(swapped) overflow: \(rect)")
                    }
                    if layout == .single && swapped {
                        tests.expectNil(viewports.top, "\(name) swapped single shows only the lower screen")
                        tests.expect(viewports.bottom != nil, "\(name) swapped single draws the lower screen")
                    } else {
                        tests.expect(viewports.top != nil, "\(name) \(layout.rawValue) swapped=\(swapped) draws the top screen")
                    }
                    if layout == .single && !swapped {
                        tests.expectNil(viewports.bottom, "\(name) single draws only the upper screen")
                    } else if layout == .hybrid {
                        tests.expect(viewports.topSmall != nil, "\(name) hybrid draws the upper sidebar slot")
                        tests.expect(viewports.bottom != nil, "\(name) hybrid draws the lower sidebar slot")
                    } else if layout != .single {
                        tests.expectNil(viewports.topSmall, "\(name) \(layout.rawValue) has no sidebar slot")
                    }
                }
            }
        }
    }

    tests.test("built-in preview: Original/Single/hybrid/custom share the runtime fit, centring and top-align rules") {
        // Portrait Original: 400x480 stack fitted by width; the lower 320x240
        // screen is centred horizontally in the 400-wide stack, top-aligned.
        let portrait = builtInPreview(CGSize(width: 173, height: 310), orientation: .portrait,
                                      portrait: .original)
        guard let pTop = portrait.top, let pBottom = portrait.bottom else { tests.fail("portrait original"); return }
        let pScale = min(173.0 / 400.0, 310.0 / 480.0)
        tests.expectClose(Double(pTop.width), 400 * pScale, 0.02, "original top width")
        tests.expectClose(Double(pTop.height), 240 * pScale, 0.02, "original top height")
        tests.expectClose(Double(pTop.minY), 0, 0.01, "original top-aligned")
        tests.expectClose(Double(pBottom.width), 320 * pScale, 0.02, "original bottom width")
        tests.expectClose(Double(pBottom.height), 240 * pScale, 0.02, "original bottom height")
        tests.expectClose(Double(pBottom.minX), (400 - 320) / 2 * pScale, 0.02, "original bottom centred under top")
        tests.expectClose(Double(pBottom.minY), Double(pTop.maxY), 0.02, "original bottom under top")

        // Landscape Single: upper screen only, fitted by height and centred.
        let single = builtInPreview(CGSize(width: 378, height: 180), orientation: .landscape,
                                    landscape: .single)
        guard let sTop = single.top else { tests.fail("single top"); return }
        tests.expectNil(single.bottom, "single has no lower screen")
        tests.expectClose(Double(sTop.height), 180, 0.02, "single fills the stage height")
        tests.expectClose(Double(sTop.width), 300, 0.05, "single keeps 5:3")
        tests.expectClose(Double(sTop.minX), 39, 0.05, "single is horizontally centred")
        tests.expectClose(Double(sTop.minY), 0, 0.01, "single fills the stage height")

        // Landscape Hybrid: large upper screen left + upper/lower sidebar slots;
        // the sidebar swap exchanges the slot heights (normal upper 5:3, lower 4:3).
        let hybridStage = CGSize(width: 378, height: 180)
        let normal = builtInPreview(hybridStage, orientation: .landscape, landscape: .hybrid)
        guard let nTop = normal.top, let nUpper = normal.topSmall, let nLower = normal.bottom else {
            tests.fail("hybrid normal viewports"); return
        }
        let hybridScale = min(378.0 / (400.0 + 320.0 / 1.8), 180.0 / 240.0)
        let hybridOffsetY = (180.0 - 240.0 * hybridScale) / 2
        tests.expectClose(Double(nTop.minY), hybridOffsetY, 0.06, "hybrid centred vertically")
        tests.expectClose(Double(nUpper.minX), Double(nTop.maxX), 0.02, "sidebar starts at the large screen edge")
        tests.expectClose(Double(nUpper.minY), Double(nTop.minY), 0.02, "upper slot aligned with the large screen top")
        tests.expectClose(Double(nLower.minY), Double(nUpper.maxY), 0.02, "lower slot under upper")
        tests.expect(nUpper.height < nLower.height, "normal upper slot is the shorter 5:3 slot")
        let swapped = builtInPreview(hybridStage, orientation: .landscape, landscape: .hybrid,
                                     hybridSidebarSwap: true)
        guard let wUpper = swapped.topSmall, let wLower = swapped.bottom else { tests.fail("hybrid swapped"); return }
        tests.expect(wUpper.height > wLower.height, "swapped upper slot is the taller 4:3 slot")
        tests.expectClose(Double(wUpper.height + wLower.height), Double(nUpper.height + nLower.height), 0.05,
                          "sidebar total height is unchanged by the swap")
        tests.expectClose(Double(wUpper.minX), Double(nUpper.minX), 0.02)

        // Custom layout: the stored rectangles are used verbatim (normalised).
        var custom = CustomScreenLayout.standard()
        let placement = CustomScreenPlacement(top: ScreenRect(x: 0.05, y: 0.10, width: 0.5, height: 0.4),
                                              bottom: ScreenRect(x: 0.60, y: 0.20, width: 0.3, height: 0.5),
                                              showsTop: true, showsBottom: true)
        custom = CustomScreenLayout(version: CustomScreenLayout.currentVersion,
                                    portrait: CustomScreenLayout.defaultPlacement(for: .portrait),
                                    landscape: placement)
        let customStage = CGSize(width: 400, height: 200)
        let customViewports = builtInPreview(customStage, orientation: .landscape,
                                             landscape: .custom, custom: custom)
        guard let cTop = customViewports.top, let cBottom = customViewports.bottom else {
            tests.fail("custom viewports"); return
        }
        tests.expectClose(Double(cTop.minX), 20, 0.02, "custom top x")
        tests.expectClose(Double(cTop.minY), 20, 0.02, "custom top y")
        tests.expectClose(Double(cTop.width), 200, 0.02, "custom top width")
        tests.expectClose(Double(cBottom.minX), 240, 0.02, "custom bottom x")
        tests.expectClose(Double(cBottom.height), 100, 0.02, "custom bottom height")

        // Invalid stages never produce rects.
        let empty = builtInPreview(.zero, orientation: .landscape)
        tests.expectNil(empty.top, "zero stage") ; tests.expectNil(empty.bottom, "zero stage")
        let negative = builtInPreview(CGSize(width: -10, height: 20), orientation: .portrait)
        tests.expectNil(negative.top, "negative stage") ; tests.expectNil(negative.bottom, "negative stage")
    }
}

// MARK: - Azahar screen-layout alignment (0.6.3 task-6)

private func placementScreenRects(_ placement: CustomScreenPlacement,
                                  stage: CGSize,
                                  swapped: Bool) -> (top: CGRect, bottom: CGRect) {
    let slots = CustomScreenGeometry.viewports(available: stage,
                                              placement: placement,
                                              rotation: .upright,
                                              displayScale: 3,
                                              integerScale: false,
                                              screenSwapped: swapped)
    let screens = AzaharScreenLayoutGeometry.screenViewports(
        fromSlots: (top: slots.top, bottom: slots.bottom),
        swapped: swapped
    )
    return (screens.top ?? .zero, screens.bottom ?? .zero)
}

private func expectRect(_ rect: CGRect, _ expected: CGRect, tolerance: Double = 0.15,
                        _ label: @autoclosure () -> String = "") {
    tests.expectClose(Double(rect.minX), Double(expected.minX), tolerance, label() + " x")
    tests.expectClose(Double(rect.minY), Double(expected.minY), tolerance, label() + " y")
    tests.expectClose(Double(rect.width), Double(expected.width), tolerance, label() + " width")
    tests.expectClose(Double(rect.height), Double(expected.height), tolerance, label() + " height")
}

/// The viewports the ABI 8 presenter is given for a placement (normalised by
/// `CustomScreenGeometry.presenterNormalisedViewports`, scaled back to points).
private func presenterRects(_ placement: CustomScreenPlacement,
                            stage: CGSize,
                            swapped: Bool,
                            stretches: Bool = false) -> (top: CGRect, bottom: CGRect) {
    let viewports = CustomScreenGeometry.presenterNormalisedViewports(
        available: stage,
        placement: placement,
        stretchesToPlacement: stretches,
        screenSwapped: swapped
    )
    func points(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX * stage.width,
               y: rect.minY * stage.height,
               width: rect.width * stage.width,
               height: rect.height * stage.height)
    }
    return (points(viewports.top), points(viewports.bottom))
}

private func expectCentred(_ top: CGRect, _ bottom: CGRect, in stage: CGSize,
                           tolerance: Double = 0.2, _ label: @autoclosure () -> String = "") {
    let union = top.union(bottom)
    tests.expectClose(Double(union.minX), Double(stage.width - union.width) / 2, tolerance,
                      label() + " horizontal centring")
    tests.expectClose(Double(union.minY), Double(stage.height - union.height) / 2, tolerance,
                      label() + " vertical centring")
}

func runAzaharScreenLayoutGeometryTests() {
    tests.test("Azahar alignment: Large Screen Proportion defaults to 2.25, range 1...5, step 0.05") {
        tests.expectClose(AzaharScreenLayoutGeometry.defaultLargeProportion, 2.25, 0.0001)
        tests.expectEqual(AzaharScreenLayoutGeometry.largeProportionRange, 1.0...5.0)
        tests.expectClose(AzaharScreenLayoutGeometry.largeProportionStep, 0.05, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.clampedLargeProportion(2.25), 2.25, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.clampedLargeProportion(0.4), 1.0, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.clampedLargeProportion(9), 5.0, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.clampedLargeProportion(.nan), 2.25, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.clampedLargeProportion(.infinity), 2.25, 0.0001)
        tests.expectEqual(AzaharScreenLayoutGeometry.largeTopRightScale, 2.25)
        tests.expectClose(AzaharScreenLayoutGeometry.hybridColumnScale, 1.8, 0.0001)
        tests.expectClose(AzaharScreenLayoutGeometry.hybridSwappedScale, 2.25, 0.0001)
    }

    tests.test("Azahar alignment: cycle order matches landscapeValues and the portrait picker order") {
        tests.expectEqual(AzaharScreenLayoutGeometry.landscapeCycleOrder,
                          [.large, .single, .side, .hybrid, .original, .custom])
        tests.expectEqual(AzaharScreenLayoutGeometry.landscapeCycleOrder.map(\.rawValue),
                          ["large", "single", "side", "hybrid", "original", "custom"])
        tests.expectEqual(LandscapeScreenLayout.allCases.map(\.rawValue),
                          ["large", "single", "side", "hybrid", "original", "custom"])
        tests.expectEqual(AzaharScreenLayoutGeometry.portraitCycleOrder,
                          [.topFullWidth, .original, .custom])
        tests.expectEqual(AzaharScreenLayoutGeometry.portraitCycleOrder.map(\.rawValue),
                          ["topFullWidth", "original", "custom"])
        tests.expectEqual(PortraitScreenLayout.allCases.map(\.rawValue),
                          ["topFullWidth", "original", "custom"])
    }

    tests.test("Azahar alignment: effective layout maps every preset and swap to the presenter/custom path") {
        for swapped in [false, true] {
            for skin in [false, true] {
                for layout in LandscapeScreenLayout.allCases {
                    let expected: ScreenLayout
                    if skin {
                        expected = .custom
                    } else {
                        switch layout {
                        case .large: expected = .custom
                        case .single: expected = swapped ? .lowerOnly : .upperOnly
                        case .side: expected = swapped ? .custom : .sideBySide
                        case .hybrid: expected = .hybrid
                        case .original: expected = swapped ? .custom : .stacked
                        case .custom: expected = .custom
                        }
                    }
                    let got = AzaharScreenLayoutGeometry.effectiveLayout(
                        isLandscape: true, landscapeLayout: layout,
                        portraitLayout: .topFullWidth, skinActive: skin, swapped: swapped)
                    tests.expectEqual(got, expected, "landscape \(layout.rawValue) swapped=\(swapped) skin=\(skin)")
                }
                for layout in PortraitScreenLayout.allCases {
                    let expected: ScreenLayout
                    if skin {
                        expected = .custom
                    } else {
                        switch layout {
                        case .topFullWidth: expected = swapped ? .custom : .topFullWidth
                        case .original: expected = swapped ? .custom : .stacked
                        case .custom: expected = .custom
                        }
                    }
                    let got = AzaharScreenLayoutGeometry.effectiveLayout(
                        isLandscape: false, landscapeLayout: .large,
                        portraitLayout: layout, skinActive: skin, swapped: swapped)
                    tests.expectEqual(got, expected, "portrait \(layout.rawValue) swapped=\(swapped) skin=\(skin)")
                }
            }
        }
        // Single encodes the swap in its layout; every other swapped layout flips slots.
        tests.expect(!AzaharScreenLayoutGeometry.slotSwapApplies(layout: .upperOnly, rawSwap: true))
        tests.expect(!AzaharScreenLayoutGeometry.slotSwapApplies(layout: .lowerOnly, rawSwap: true))
        tests.expect(!AzaharScreenLayoutGeometry.slotSwapApplies(layout: .sideBySide, rawSwap: false))
        for layout in [ScreenLayout.sideBySide, .stacked, .hybrid, .custom] {
            tests.expect(AzaharScreenLayoutGeometry.slotSwapApplies(layout: layout, rawSwap: true),
                         "\(layout.rawValue) flips its slots when swapped")
        }
    }

    tests.test("Azahar Large: 2.25 at the upper right is 400x240 left + 142.22x106.67 right, centred") {
        let arrangement = AzaharScreenLayoutGeometry.largeArrangement(proportion: 2.25,
                                                                      smallScreen: .topRight,
                                                                      swapped: false)
        tests.expectClose(Double(arrangement.size.width), 400 + 320 / 2.25, 0.01, "arrangement width")
        tests.expectClose(Double(arrangement.size.height), 240, 0.01, "arrangement height")
        expectRect(arrangement.top, CGRect(x: 0, y: 0, width: 400, height: 240), tolerance: 0.01, "top screen")
        expectRect(arrangement.bottom,
                   CGRect(x: 400, y: 0, width: 320 / 2.25, height: 240 / 2.25),
                   tolerance: 0.01, "small lower screen")
        let stage = CGSize(width: 932, height: 430)
        let placement = AzaharScreenLayoutGeometry.largePlacement(stage: stage, proportion: 2.25,
                                                                  smallScreen: .topRight, swapped: false)
        let rects = placementScreenRects(placement, stage: stage, swapped: false)
        // 542.22x240 fitted in 932x430: width fills, 412.52 tall, 8.74 top/bottom margins.
        expectRect(rects.top, CGRect(x: 0, y: 8.74, width: 687.54, height: 412.52), tolerance: 0.15, "B landscape large")
        expectRect(rects.bottom, CGRect(x: 687.54, y: 8.74, width: 244.46, height: 183.34), tolerance: 0.15, "B landscape small")
        expectCentred(rects.top, rects.bottom, in: stage, "B landscape Large")
        tests.expect(rects.bottom.minX >= rects.top.maxX - 0.01, "small screen does not overlap the large one")
    }

    tests.test("Azahar Large: all eight small-screen places keep their relative position and the arrangement is centred") {
        let stage = CGSize(width: 932, height: 430)
        for place in SmallScreenPosition.allCases {
            let placement = AzaharScreenLayoutGeometry.largePlacement(stage: stage, proportion: 2.25,
                                                                      smallScreen: place, swapped: false)
            let rects = placementScreenRects(placement, stage: stage, swapped: false)
            let large = rects.top, small = rects.bottom
            expectCentred(large, small, in: stage, "\(place.rawValue)")
            tests.expect(large.minX >= -0.05 && large.minY >= -0.05
                         && large.maxX <= stage.width + 0.05 && large.maxY <= stage.height + 0.05,
                         "\(place.rawValue) large screen inside the stage")
            tests.expect(small.minX >= -0.05 && small.minY >= -0.05
                         && small.maxX <= stage.width + 0.05 && small.maxY <= stage.height + 0.05,
                         "\(place.rawValue) small screen inside the stage")
            switch place {
            case .topRight:
                tests.expectClose(Double(small.minX), Double(large.maxX), 0.15)
                tests.expectClose(Double(small.minY), Double(large.minY), 0.15)
            case .middleRight:
                tests.expectClose(Double(small.minX), Double(large.maxX), 0.15)
                tests.expectClose(Double(small.midY), Double(large.midY), 0.15)
            case .bottomRight:
                tests.expectClose(Double(small.minX), Double(large.maxX), 0.15)
                tests.expectClose(Double(small.maxY), Double(large.maxY), 0.15)
            case .topLeft:
                tests.expectClose(Double(small.maxX), Double(large.minX), 0.15)
                tests.expectClose(Double(small.minY), Double(large.minY), 0.15)
            case .middleLeft:
                tests.expectClose(Double(small.maxX), Double(large.minX), 0.15)
                tests.expectClose(Double(small.midY), Double(large.midY), 0.15)
            case .bottomLeft:
                tests.expectClose(Double(small.maxX), Double(large.minX), 0.15)
                tests.expectClose(Double(small.maxY), Double(large.maxY), 0.15)
            case .top:
                tests.expectClose(Double(small.midX), Double(large.midX), 0.15)
                tests.expectClose(Double(small.maxY), Double(large.minY), 0.15)
            case .bottom:
                tests.expectClose(Double(small.midX), Double(large.midX), 0.15)
                tests.expectClose(Double(small.minY), Double(large.maxY), 0.15)
            }
        }
    }

    tests.test("Azahar Large: the 1...5 proportion slider scales the small screen and keeps the arrangement fitted") {
        let stage = CGSize(width: 932, height: 430)
        for p in [1.0, 1.25, 2.25, 4.0, 5.0] {
            let arrangement = AzaharScreenLayoutGeometry.largeArrangement(proportion: p,
                                                                          smallScreen: .topRight,
                                                                          swapped: false)
            tests.expectClose(Double(arrangement.bottom.width / arrangement.top.width), 0.8 / p, 0.001,
                              "p=\(p) small/large width ratio")
            tests.expectClose(Double(arrangement.bottom.height / arrangement.top.height), 1.0 / p, 0.001,
                              "p=\(p) small/large height ratio")
            let placement = AzaharScreenLayoutGeometry.largePlacement(stage: stage, proportion: p,
                                                                      smallScreen: .topRight, swapped: false)
            let rects = placementScreenRects(placement, stage: stage, swapped: false)
            expectCentred(rects.top, rects.bottom, in: stage, "p=\(p)")
            tests.expectClose(Double(rects.top.midY), Double(stage.height) / 2, 0.2,
                              "p=\(p) large screen vertically centred")
            tests.expect(rects.top.minX >= -0.05 && rects.top.maxX <= stage.width + 0.05
                         && rects.bottom.maxX <= stage.width + 0.05,
                         "p=\(p) stays inside the stage")
            tests.expectClose(Double(rects.bottom.height), Double(rects.top.height) / p, 0.2,
                              "p=\(p) rendered small height")
            tests.expectClose(Double(rects.bottom.width), Double(rects.top.width) * 0.8 / p, 0.2,
                              "p=\(p) rendered small width")
        }
    }

    tests.test("Azahar Large + Swap screens: large lower 320x240 left, upper 400/proportion screen at the place") {
        let stage = CGSize(width: 932, height: 430)
        let topRight = AzaharScreenLayoutGeometry.largePlacement(stage: stage, proportion: 2.25,
                                                                 smallScreen: .topRight, swapped: true)
        let rects = placementScreenRects(topRight, stage: stage, swapped: true)
        // 497.78x240 fitted in 932x430: height fills, 891.86 wide, 20.07 side margins.
        expectRect(rects.top, CGRect(x: 593.41, y: 0, width: 318.52, height: 191.11),
                   tolerance: 0.2, "swapped top screen (small, upper right)")
        expectRect(rects.bottom, CGRect(x: 20.07, y: 0, width: 573.33, height: 430.0),
                   tolerance: 0.2, "swapped bottom screen (large, left)")
        tests.expectClose(Double(rects.top.width / rects.top.height), 5.0 / 3.0, 0.001, "small is the 5:3 upper screen")
        tests.expectClose(Double(rects.bottom.width / rects.bottom.height), 4.0 / 3.0, 0.001, "large is the 4:3 lower screen")
        tests.expectClose(Double(rects.top.minX), Double(rects.bottom.maxX), 0.2, "upper screen right of the lower one")
        tests.expectClose(Double(rects.top.minY), 0, 0.2, "top-right place aligns the top screen top")
        // All eight places: the top (small) screen sits relative to the bottom (large) screen.
        for place in SmallScreenPosition.allCases {
            let placement = AzaharScreenLayoutGeometry.largePlacement(stage: stage, proportion: 2.25,
                                                                      smallScreen: place, swapped: true)
            let r = placementScreenRects(placement, stage: stage, swapped: true)
            let top = r.top, bottom = r.bottom
            expectCentred(top, bottom, in: stage, "swapped \(place.rawValue)")
            switch place {
            case .topRight:
                tests.expectClose(Double(top.minX), Double(bottom.maxX), 0.2)
                tests.expectClose(Double(top.minY), Double(bottom.minY), 0.2)
            case .middleRight:
                tests.expectClose(Double(top.minX), Double(bottom.maxX), 0.2)
                tests.expectClose(Double(top.midY), Double(bottom.midY), 0.2)
            case .bottomRight:
                tests.expectClose(Double(top.minX), Double(bottom.maxX), 0.2)
                tests.expectClose(Double(top.maxY), Double(bottom.maxY), 0.2)
            case .topLeft:
                tests.expectClose(Double(top.maxX), Double(bottom.minX), 0.2)
                tests.expectClose(Double(top.minY), Double(bottom.minY), 0.2)
            case .middleLeft:
                tests.expectClose(Double(top.maxX), Double(bottom.minX), 0.2)
                tests.expectClose(Double(top.midY), Double(bottom.midY), 0.2)
            case .bottomLeft:
                tests.expectClose(Double(top.maxX), Double(bottom.minX), 0.2)
                tests.expectClose(Double(top.maxY), Double(bottom.maxY), 0.2)
            case .top:
                tests.expectClose(Double(top.midX), Double(bottom.midX), 0.2)
                tests.expectClose(Double(top.maxY), Double(bottom.minY), 0.2)
            case .bottom:
                tests.expectClose(Double(top.midX), Double(bottom.midX), 0.2)
                tests.expectClose(Double(top.minY), Double(bottom.maxY), 0.2)
            }
        }
    }

    tests.test("Azahar Side/Original landscape: centred; Swap moves the lower 320x240 screen left/top") {
        let stage = CGSize(width: 932, height: 430)
        // Side unswapped: 720x240 fitted width, centred vertically (59.67 margins).
        let side = builtInPreview(stage, orientation: .landscape, landscape: .side)
        expectRect(side.top ?? .zero, CGRect(x: 0, y: 59.67, width: 517.78, height: 310.67),
                   tolerance: 0.2, "side top")
        expectRect(side.bottom ?? .zero, CGRect(x: 517.78, y: 59.67, width: 414.22, height: 310.67),
                   tolerance: 0.2, "side bottom")
        // Side swapped: lower 320x240 left, upper 400x240 right.
        let sideSwapped = builtInPreview(stage, orientation: .landscape, landscape: .side, swapped: true)
        expectRect(sideSwapped.top ?? .zero, CGRect(x: 414.22, y: 59.67, width: 517.78, height: 310.67),
                   tolerance: 0.2, "swapped side top")
        expectRect(sideSwapped.bottom ?? .zero, CGRect(x: 0, y: 59.67, width: 414.22, height: 310.67),
                   tolerance: 0.2, "swapped side bottom")
        // Original unswapped: 400x480 centred horizontally (286.83 margins), height fills.
        let original = builtInPreview(stage, orientation: .landscape, landscape: .original)
        expectRect(original.top ?? .zero, CGRect(x: 286.83, y: 0, width: 358.33, height: 215.0),
                   tolerance: 0.2, "original top")
        expectRect(original.bottom ?? .zero, CGRect(x: 322.67, y: 215.0, width: 286.67, height: 215.0),
                   tolerance: 0.2, "original bottom")
        // Original swapped: lower 320x240 top row, upper 400x240 bottom row.
        let originalSwapped = builtInPreview(stage, orientation: .landscape, landscape: .original, swapped: true)
        expectRect(originalSwapped.top ?? .zero, CGRect(x: 286.83, y: 215.0, width: 358.33, height: 215.0),
                   tolerance: 0.2, "swapped original top")
        expectRect(originalSwapped.bottom ?? .zero, CGRect(x: 322.67, y: 0, width: 286.67, height: 215.0),
                   tolerance: 0.2, "swapped original bottom")
    }

    tests.test("Azahar Portrait Default/Original: top-aligned; Swap uses the 320x432 / swapped-row geometry") {
        let stage = CGSize(width: 430, height: 932)
        let defaultValue = builtInPreview(stage, orientation: .portrait, portrait: .topFullWidth)
        expectRect(defaultValue.top ?? .zero, CGRect(x: 0, y: 0, width: 430, height: 258),
                   tolerance: 0.2, "portrait default top")
        expectRect(defaultValue.bottom ?? .zero, CGRect(x: 0, y: 258, width: 430, height: 322.5),
                   tolerance: 0.2, "portrait default bottom")
        let defaultSwapped = builtInPreview(stage, orientation: .portrait, portrait: .topFullWidth,
                                            swapped: true)
        expectRect(defaultSwapped.top ?? .zero, CGRect(x: 0, y: 322.5, width: 430, height: 258),
                   tolerance: 0.2, "swapped portrait default top screen")
        expectRect(defaultSwapped.bottom ?? .zero, CGRect(x: 0, y: 0, width: 430, height: 322.5),
                   tolerance: 0.2, "swapped portrait default bottom screen")
        let original = builtInPreview(stage, orientation: .portrait, portrait: .original)
        expectRect(original.top ?? .zero, CGRect(x: 0, y: 0, width: 430, height: 258),
                   tolerance: 0.2, "portrait original top")
        expectRect(original.bottom ?? .zero, CGRect(x: 43, y: 258, width: 344, height: 258),
                   tolerance: 0.2, "portrait original bottom")
        let originalSwapped = builtInPreview(stage, orientation: .portrait, portrait: .original,
                                             swapped: true)
        expectRect(originalSwapped.top ?? .zero, CGRect(x: 0, y: 258, width: 430, height: 258),
                   tolerance: 0.2, "swapped portrait original top screen")
        expectRect(originalSwapped.bottom ?? .zero, CGRect(x: 43, y: 0, width: 344, height: 258),
                   tolerance: 0.2, "swapped portrait original bottom screen")
    }

    tests.test("Azahar Single: centred; Swap shows the lower 4:3 screen centred") {
        let stage = CGSize(width: 932, height: 430)
        let upper = builtInPreview(stage, orientation: .landscape, landscape: .single)
        tests.expectNil(upper.bottom, "unswapped Single shows only the upper screen")
        expectRect(upper.top ?? .zero, CGRect(x: 107.67, y: 0, width: 716.67, height: 430),
                   tolerance: 0.2, "single upper")
        tests.expectClose(Double((upper.top ?? .zero).width / (upper.top ?? .zero).height), 5.0 / 3.0, 0.001)
        let lower = builtInPreview(stage, orientation: .landscape, landscape: .single, swapped: true)
        tests.expectNil(lower.top, "swapped Single shows only the lower screen")
        expectRect(lower.bottom ?? .zero, CGRect(x: 179.33, y: 0, width: 573.33, height: 430),
                   tolerance: 0.2, "swapped single lower")
        tests.expectClose(Double((lower.bottom ?? .zero).width / (lower.bottom ?? .zero).height), 4.0 / 3.0, 0.001)
    }

    tests.test("Azahar Hybrid reference: normal 578x240; swapped 497.78x240 with a third lower-screen slot (analysis)") {
        let normal = AzaharScreenLayoutGeometry.hybridArrangement(swapped: false)
        tests.expectClose(Double(normal.size.width), 400 + 320 / 1.8, 0.01)
        tests.expectClose(Double(normal.size.height), 240, 0.01)
        expectRect(normal.top, CGRect(x: 0, y: 0, width: 400, height: 240), tolerance: 0.01, "hybrid top")
        expectRect(normal.additionalUpper ?? .zero,
                   CGRect(x: 400, y: 0, width: 320 / 1.8, height: 240 / 2.25), tolerance: 0.01, "hybrid upper slot")
        expectRect(normal.bottom,
                   CGRect(x: 400, y: 240 / 2.25, width: 320 / 1.8, height: 240 - 240 / 2.25),
                   tolerance: 0.01, "hybrid lower slot")
        let swapped = AzaharScreenLayoutGeometry.hybridArrangement(swapped: true)
        tests.expectClose(Double(swapped.size.width), 320 + 400 / 2.25, 0.01, "swapped hybrid width 497.78")
        tests.expectClose(Double(swapped.size.height), 240, 0.01)
        expectRect(swapped.top,
                   CGRect(x: 320, y: 0, width: 400 / 2.25, height: 240 / 2.25), tolerance: 0.01,
                   "swapped hybrid upper sidebar (top screen)")
        expectRect(swapped.bottom, CGRect(x: 0, y: 0, width: 320, height: 240), tolerance: 0.01,
                   "swapped hybrid large left (bottom screen)")
        expectRect(swapped.additionalLower ?? .zero,
                   CGRect(x: 320, y: 240 / 2.25, width: 400 / 2.25, height: 240 - 240 / 2.25),
                   tolerance: 0.01, "swapped hybrid lower sidebar (bottom screen again)")
        tests.expectNil(swapped.additionalUpper, "swapped hybrid has no additional top-screen slot")
        // The preview (and runtime) now mirror Azahar's swapped Hybrid three-slot
        // form: 497.78x240 fitted and centred in the 932x430 stage.
        let preview = builtInPreview(CGSize(width: 932, height: 430), orientation: .landscape,
                                     landscape: .hybrid, swapped: true)
        guard let pLarge = preview.top, let pUpper = preview.topSmall, let pLower = preview.bottom else {
            tests.fail("swapped Hybrid preview must draw three slots"); return
        }
        expectRect(pLarge, CGRect(x: 20.07, y: 0, width: 573.33, height: 430.0),
                   tolerance: 0.2, "swapped Hybrid preview large (bottom screen)")
        expectRect(pUpper, CGRect(x: 593.41, y: 0, width: 318.52, height: 191.11),
                   tolerance: 0.2, "swapped Hybrid preview upper slot (top screen)")
        expectRect(pLower, CGRect(x: 593.41, y: 191.11, width: 318.52, height: 238.89),
                   tolerance: 0.2, "swapped Hybrid preview lower slot (repeated bottom screen)")
    }
}

func runAzaharPresenterSwapTests() {
    tests.test("Azahar presenter Swap: Large/Side/Original/Portrait content fills the swapped 4:3 lower / 5:3 upper slots") {
        let landscape = CGSize(width: 932, height: 430)
        let portrait = CGSize(width: 430, height: 932)
        func checkSwapped(_ placement: CustomScreenPlacement, stage: CGSize, _ label: String) {
            let viewports = presenterRects(placement, stage: stage, swapped: true)
            let screens = placementScreenRects(placement, stage: stage, swapped: true)
            // Swap on: the top slot displays the lower (4:3) screen and the
            // bottom slot the upper (5:3) screen. Their slot rectangles already
            // have the shown screen's exact shape (Azahar placements); the
            // presenter viewport must fill that slot instead of fitting the
            // unswapped screen shape inside it a second time.
            expectRect(viewports.top, screens.bottom, tolerance: 0.2,
                       "\(label) presenter top = lower screen")
            expectRect(viewports.bottom, screens.top, tolerance: 0.2,
                       "\(label) presenter bottom = upper screen")
            tests.expectClose(Double(viewports.top.width / viewports.top.height), 4.0 / 3.0, 0.002,
                              "\(label) lower content is 4:3")
            tests.expectClose(Double(viewports.bottom.width / viewports.bottom.height), 5.0 / 3.0, 0.002,
                              "\(label) upper content is 5:3")
        }
        for place in SmallScreenPosition.allCases {
            let placement = AzaharScreenLayoutGeometry.largePlacement(stage: landscape,
                                                                      proportion: 2.25,
                                                                      smallScreen: place,
                                                                      swapped: true)
            checkSwapped(placement, stage: landscape, "Large+swap \(place.rawValue)")
        }
        for proportion in [1.0, 2.25, 4.0, 5.0] {
            let placement = AzaharScreenLayoutGeometry.largePlacement(stage: landscape,
                                                                      proportion: proportion,
                                                                      smallScreen: .topRight,
                                                                      swapped: true)
            checkSwapped(placement, stage: landscape, "Large+swap p=\(proportion)")
        }
        checkSwapped(AzaharScreenLayoutGeometry.sidePlacement(stage: landscape, swapped: true),
                     stage: landscape, "Side+swap")
        checkSwapped(AzaharScreenLayoutGeometry.originalPlacement(stage: landscape, swapped: true),
                     stage: landscape, "Original+swap")
        checkSwapped(AzaharScreenLayoutGeometry.portraitTopFullWidthPlacement(stage: portrait,
                                                                               swapped: true),
                     stage: portrait, "Portrait Default+swap")
        checkSwapped(AzaharScreenLayoutGeometry.portraitOriginalPlacement(stage: portrait,
                                                                           swapped: true),
                     stage: portrait, "Portrait Original+swap")

        // The QA-observed Large+Swap case: the lower 4:3 large slot is
        // 573.33x430 at x=20.07; the upper 5:3 small slot is 318.52x191.11 at
        // x=593.41. The old code fitted 400x240 into the 4:3 slot and 320x240
        // into the 5:3 slot, producing 5:3 and 4:3 content instead.
        let large = AzaharScreenLayoutGeometry.largePlacement(stage: landscape,
                                                              proportion: 2.25,
                                                              smallScreen: .topRight,
                                                              swapped: true)
        let rects = presenterRects(large, stage: landscape, swapped: true)
        expectRect(rects.top, CGRect(x: 20.07, y: 0, width: 573.33, height: 430.0),
                   tolerance: 0.2, "Large+swap presenter large lower 4:3")
        expectRect(rects.bottom, CGRect(x: 593.41, y: 0, width: 318.52, height: 191.11),
                   tolerance: 0.2, "Large+swap presenter small upper 5:3")
    }

    tests.test("Presenter fit: unswapped Azahar/Custom unchanged; Custom+swap fits the shown screen; skin stretches") {
        let landscape = CGSize(width: 932, height: 430)
        // Unswapped Large: the slot rects already match the shown screen (upper
        // large 5:3, lower small 4:3); the presenter viewports are unchanged.
        let large = AzaharScreenLayoutGeometry.largePlacement(stage: landscape,
                                                              proportion: 2.25,
                                                              smallScreen: .topRight,
                                                              swapped: false)
        let largeViewports = presenterRects(large, stage: landscape, swapped: false)
        let largeScreens = placementScreenRects(large, stage: landscape, swapped: false)
        expectRect(largeViewports.top, largeScreens.top, tolerance: 0.2,
                   "Large unswapped presenter top")
        expectRect(largeViewports.bottom, largeScreens.bottom, tolerance: 0.2,
                   "Large unswapped presenter bottom")
        tests.expectClose(Double(largeViewports.top.width / largeViewports.top.height), 5.0 / 3.0, 0.002)
        tests.expectClose(Double(largeViewports.bottom.width / largeViewports.bottom.height), 4.0 / 3.0, 0.002)
        let portrait = CGSize(width: 430, height: 932)
        let defaultPlacement = AzaharScreenLayoutGeometry.portraitTopFullWidthPlacement(stage: portrait,
                                                                                        swapped: false)
        let defaultViewports = presenterRects(defaultPlacement, stage: portrait, swapped: false)
        tests.expectClose(Double(defaultViewports.top.width / defaultViewports.top.height), 5.0 / 3.0, 0.002)
        tests.expectClose(Double(defaultViewports.bottom.width / defaultViewports.bottom.height), 4.0 / 3.0, 0.002)

        // User Custom: each screen is aspect-fitted inside its own rectangle.
        let stage = CGSize(width: 400, height: 200)
        let placement = CustomScreenPlacement(
            top: ScreenRect(x: 0.05, y: 0.10, width: 0.5, height: 0.4),
            bottom: ScreenRect(x: 0.60, y: 0.20, width: 0.3, height: 0.5),
            showsTop: true,
            showsBottom: true
        )
        let unswapped = presenterRects(placement, stage: stage, swapped: false)
        expectRect(unswapped.top, CGRect(x: 53.33, y: 20, width: 133.33, height: 80),
                   tolerance: 0.2, "Custom unswapped top fits upper 5:3")
        expectRect(unswapped.bottom, CGRect(x: 240, y: 45, width: 120, height: 90),
                   tolerance: 0.2, "Custom unswapped bottom fits lower 4:3")

        // Custom + Swap: the two rectangles swap screen identities, so the upper
        // rectangle fits the lower 4:3 screen and the lower rectangle the upper
        // 5:3 screen (preserving the Custom fit semantics, not stretching).
        let swapped = presenterRects(placement, stage: stage, swapped: true)
        expectRect(swapped.top, CGRect(x: 66.67, y: 20, width: 106.67, height: 80),
                   tolerance: 0.2, "Custom+swap top fits lower 4:3")
        expectRect(swapped.bottom, CGRect(x: 240, y: 54, width: 120, height: 72),
                   tolerance: 0.2, "Custom+swap bottom fits upper 5:3")
        tests.expectClose(Double(swapped.top.width / swapped.top.height), 4.0 / 3.0, 0.002)
        tests.expectClose(Double(swapped.bottom.width / swapped.bottom.height), 5.0 / 3.0, 0.002)

        // Readback/preview integer snapping uses the shown screen's native
        // multiple too (here the upper rectangle shows the lower 4:3 screen).
        let snapped = CustomScreenGeometry.viewports(
            available: stage,
            placement: placement,
            rotation: .upright,
            displayScale: 3,
            integerScale: true,
            screenSwapped: true
        )
        expectRect(snapped.top ?? .zero, CGRect(x: 66.67, y: 20, width: 106.67, height: 80),
                   tolerance: 0.2, "Custom+swap integer-snapped top uses lower 4:3 native")

        // Skin presentation: outputFrame is the exact picture rectangle, so the
        // viewports stretch to it and ignore the native fit even with Swap on.
        let stretched = presenterRects(placement, stage: stage, swapped: true, stretches: true)
        expectRect(stretched.top, CGRect(x: 20, y: 20, width: 200, height: 80),
                   tolerance: 0.05, "skin top stretches to outputFrame")
        expectRect(stretched.bottom, CGRect(x: 240, y: 40, width: 120, height: 100),
                   tolerance: 0.05, "skin bottom stretches to outputFrame")
    }
}

func runHybridGlobalSwapTests() {
    tests.test("Hybrid + global Swap: Azahar 497.78 geometry and 498x240 drawable, rotated and unchanged cases") {
        let upright = ScreenGeometry.layoutPixelSize(layout: .hybrid, rotation: .upright,
                                                     screenSwapped: true, hybridSidebarSwap: false)
        tests.expectClose(Double(upright.width), 320 + 400 / 2.25, 0.01, "swapped Hybrid width 497.78")
        tests.expectClose(Double(upright.height), 240, 0.01, "swapped Hybrid height")
        let drawable = ScreenGeometry.drawablePixelSize(layout: .hybrid, rotation: .upright,
                                                        renderScale: 1, screenSwapped: true,
                                                        hybridSidebarSwap: false)
        tests.expectEqual(drawable, CGSize(width: 498, height: 240))
        let drawable2x = ScreenGeometry.drawablePixelSize(layout: .hybrid, rotation: .clockwise,
                                                          renderScale: 2, screenSwapped: true,
                                                          hybridSidebarSwap: false)
        tests.expectEqual(drawable2x, CGSize(width: 480, height: 996))
        tests.expectEqual(ScreenGeometry.drawablePixelSize(layout: .hybrid, rotation: .upright,
                                                           renderScale: 1, screenSwapped: true,
                                                           hybridSidebarSwap: true),
                          CGSize(width: 498, height: 240))
        // Global swap off (or another layout): the old sizes are unchanged.
        tests.expectEqual(ScreenGeometry.drawablePixelSize(layout: .hybrid, rotation: .upright,
                                                           renderScale: 1, screenSwapped: false,
                                                           hybridSidebarSwap: true),
                          CGSize(width: 578, height: 240))
        tests.expectEqual(ScreenGeometry.layoutPixelSize(layout: .sideBySide, rotation: .upright,
                                                         screenSwapped: true, hybridSidebarSwap: false),
                          CGSize(width: 720, height: 240))
    }

    tests.test("Hybrid + global Swap: three centred slots, sidebar orthogonality and left-large-only touch") {
        let stage = CGSize(width: 932, height: 430)
        let viewports = ScreenGeometry.layoutViewports(available: stage, layout: .hybrid,
                                                       rotation: .upright, hybridSidebarSwap: false,
                                                       screenSwapped: true)
        guard let large = viewports.top, let upper = viewports.topSmall,
              let lower = viewports.bottom else {
            tests.fail("swapped Hybrid needs three viewports"); return
        }
        expectRect(large, CGRect(x: 20.07, y: 0, width: 573.33, height: 430.0),
                   tolerance: 0.2, "swapped Hybrid large")
        expectRect(upper, CGRect(x: 593.41, y: 0, width: 318.52, height: 191.11),
                   tolerance: 0.2, "swapped Hybrid upper slot")
        expectRect(lower, CGRect(x: 593.41, y: 191.11, width: 318.52, height: 238.89),
                   tolerance: 0.2, "swapped Hybrid lower slot")
        tests.expectClose(Double(large.width / large.height), 4.0 / 3.0, 0.001, "large is the lower screen 4:3")
        tests.expectClose(Double(upper.width / upper.height), 5.0 / 3.0, 0.001, "upper slot is the top screen 5:3")
        tests.expectClose(Double(lower.width / lower.height), 4.0 / 3.0, 0.001, "lower slot repeats the lower screen 4:3")
        let union = large.union(upper).union(lower)
        tests.expectClose(Double(union.minX), Double(stage.width - union.width) / 2, 0.2,
                          "swapped Hybrid is centred horizontally")
        tests.expectClose(Double(union.minY), Double(stage.height - union.height) / 2, 0.2,
                          "swapped Hybrid is centred vertically")
        // Sidebar swap is orthogonal: it only exchanges the right-column slots
        // and their natural heights; the left large place stays the lower screen.
        let side = ScreenGeometry.layoutViewports(available: stage, layout: .hybrid,
                                                  rotation: .upright, hybridSidebarSwap: true,
                                                  screenSwapped: true)
        guard let largeS = side.top, let upperS = side.topSmall, let lowerS = side.bottom else {
            tests.fail("swapped Hybrid sidebar viewports"); return
        }
        expectRect(largeS, large, tolerance: 0.05, "sidebar swap keeps the large place")
        expectRect(upperS, CGRect(x: 593.41, y: 0, width: 318.52, height: 238.89),
                   tolerance: 0.2, "sidebar swap upper slot becomes the 4:3 lower screen")
        expectRect(lowerS, CGRect(x: 593.41, y: 238.89, width: 318.52, height: 191.11),
                   tolerance: 0.2, "sidebar swap lower slot becomes the 5:3 top screen")
        // Screen identities and touch.
        tests.expect(HybridSidebarGeometry.swappedUpperSlotIsUpper(sidebarSwapped: false))
        tests.expect(!HybridSidebarGeometry.swappedLowerSlotIsUpper(sidebarSwapped: false))
        tests.expect(!HybridSidebarGeometry.swappedUpperSlotIsUpper(sidebarSwapped: true))
        tests.expect(HybridSidebarGeometry.swappedLowerSlotIsUpper(sidebarSwapped: true))
        tests.expect(!HybridSidebarGeometry.swappedLargeIsUpper(), "large place shows the lower screen")
        tests.expect(HybridSidebarGeometry.swappedLargeIsTouchscreen(), "only the large place is touchable")
        tests.expect(HybridSidebarGeometry.largeIsTouchscreen(globalSwapped: false) == false,
                     "normal Hybrid large place is not touchable")
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .lower, sidebarSwapped: false,
                                                             globalSwapped: false))
        tests.expect(HybridSidebarGeometry.slotIsTouchscreen(slot: .upper, sidebarSwapped: true,
                                                             globalSwapped: false))
        // Normal Hybrid keeps the 578-wide preview geometry.
        let normal = builtInPreview(stage, orientation: .landscape, landscape: .hybrid, swapped: false)
        tests.expectClose(Double((normal.top ?? .zero).width), 644.98, 0.5, "normal Hybrid stays 578 wide")
    }
}
