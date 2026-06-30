//
//  FushengAuthView.swift
//  AI-lovers
//
//  浮生寰语内「授权登录第三方 App」弹窗：将当前 token 通过 callbackScheme://auth?token=xxx 回传。
//  用于浮生寰员（mem）、浮生寰代（ruanzhu）等。
//

import SwiftUI

struct FushengAuthView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings

    /// 回调 URL scheme，如 "mem" 或 "ruanzhu"
    let callbackScheme: String
    /// 第三方 App 显示名称，如 "浮生寰员" 或 "浮生寰代"
    let appDisplayName: String

    private static let authTokenKey = "auth_token"

    private var token: String? {
        UserDefaults.standard.string(forKey: Self.authTokenKey)
    }

    private var isLoggedIn: Bool {
        guard let t = token, !t.isEmpty else { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if isLoggedIn {
                    let brand = L10n.appName(lang: languageSettings.current)
                    Text(L10n.raw("授权「\(appDisplayName)」使用您的\(brand)账号？", "Allow \"\(appDisplayName)\" to use your \(brand) account?", lang: languageSettings.current))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    Button(action: confirmAuth) {
                        Text(L10n.raw("确认授权", "Authorize", lang: languageSettings.current))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.accentColor)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .padding(.horizontal, 24)
                } else {
                    let brand = L10n.appName(lang: languageSettings.current)
                    Text(L10n.raw("请先登录\(brand)后再授权\(appDisplayName)。", "Please sign in to \(brand) before authorizing \(appDisplayName).", lang: languageSettings.current))
                        .font(.headline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()
            }
            .padding(.top, 32)
            .navigationTitle(L10n.raw("授权登录\(appDisplayName)", "Authorize \(appDisplayName)", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.cancel, lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func confirmAuth() {
        guard let t = token, !t.isEmpty,
              let encoded = t.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(callbackScheme)://auth?token=\(encoded)") else { return }
        UIApplication.shared.open(url)
        dismiss()
    }
}
