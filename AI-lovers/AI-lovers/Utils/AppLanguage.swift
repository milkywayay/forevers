import Foundation
import SwiftUI
import Combine

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case zhHans
    case en

    var id: String { rawValue }

    func title(lang: AppLanguage = .system) -> String {
        let effectiveLang = L10n.effectiveLanguage(from: lang)
        switch self {
        case .system:
            return effectiveLang == .en ? "Follow System" : "跟随系统"
        case .zhHans:
            return effectiveLang == .en ? "Simplified Chinese" : "简体中文"
        case .en:
            return "English"
        }
    }
    
    // 保持向后兼容
    var title: String {
        return title(lang: .system)
    }

    var locale: Locale? {
        switch self {
        case .system:
            return nil
        case .zhHans:
            return Locale(identifier: "zh-Hans")
        case .en:
            return Locale(identifier: "en")
        }
    }
}

final class AppLanguageSettings: ObservableObject {
    /// 供非 View 层（ViewModel / Service / 错误本地化）读取当前语言的全局镜像
    static private(set) var currentLanguage: AppLanguage = .system

    @Published var current: AppLanguage {
        didSet {
            UserDefaults.standard.set(current.rawValue, forKey: "app_language")
            AppLanguageSettings.currentLanguage = current
        }
    }

    init() {
        let saved = UserDefaults.standard.string(forKey: "app_language") ?? AppLanguage.system.rawValue
        let lang = AppLanguage(rawValue: saved) ?? .system
        current = lang
        AppLanguageSettings.currentLanguage = lang
    }
}

