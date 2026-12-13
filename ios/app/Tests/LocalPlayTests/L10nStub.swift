//
//  L10nStub.swift
//  LocalPlay unit tests (macOS VM or Linux host): the minimal L10n surface
//  LocalPlayModel/LocalPlayErrorMessage use. run.sh always compiles this stub,
//  never the app-only Localization.swift (which depends on AppLog/Combine).
//

import Foundation

enum AppLanguage: String {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
}

enum L10n {
    static var currentLanguage: AppLanguage { .english }

    static func tr(_ source: String) -> String { source }

    static func format(_ source: String, _ arguments: CVarArg...) -> String {
        String(format: source, arguments: arguments)
    }
}
