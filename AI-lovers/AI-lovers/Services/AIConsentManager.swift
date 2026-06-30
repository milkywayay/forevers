//
//  AIConsentManager.swift
//  AI-lovers - 用户对「将对话内容发送至第三方 AI」的同意状态（满足 App Store 5.1.1/5.1.2）
//

import Foundation

enum AIConsentManager {
    private static let key = "ai_third_party_data_consent_given"

    static var hasConsent: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func setConsentGiven() {
        UserDefaults.standard.set(true, forKey: key)
    }

    static func clearConsent() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
