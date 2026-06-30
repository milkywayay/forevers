//
//  AIConsentSheetView.swift
//  AI-lovers - 第三方 AI 数据共享披露与同意（App Store 5.1.1(i) / 5.1.2(i)）
//

import SwiftUI

/// 隐私政策 URL（与后端公开页一致）
private let privacyPolicyURL = "https://message.cosmicps.com/privacy.html"

struct AIConsentSheetView: View {
    @EnvironmentObject var languageSettings: AppLanguageSettings
    var onAgree: () -> Void
    var onDecline: () -> Void

    private var lang: AppLanguage { languageSettings.current }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.spacingL) {
                    Text(L10n.t(.aiConsentIntro, lang: lang))
                        .font(AppTheme.Typography.body)
                    Text(L10n.t(.aiConsentDataSentHeader, lang: lang))
                        .font(AppTheme.Typography.headline)
                    Text("• \(L10n.t(.aiConsentDataSentItem, lang: lang))")
                        .font(AppTheme.Typography.subheadline)
                        .foregroundColor(AppTheme.secondaryText)
                    Text(L10n.t(.aiConsentRecipientsHeader, lang: lang))
                        .font(AppTheme.Typography.headline)
                    Text(L10n.t(.aiConsentRecipientsDetail, lang: lang))
                        .font(AppTheme.Typography.subheadline)
                        .foregroundColor(AppTheme.secondaryText)
                    Text(L10n.t(.aiConsentFooter, lang: lang))
                        .font(AppTheme.Typography.footnote)
                        .foregroundColor(AppTheme.secondaryText)
                    if let url = URL(string: privacyPolicyURL) {
                        Link(destination: url) {
                            HStack(spacing: 6) {
                                Image(systemName: "hand.raised.square")
                                Text(L10n.t(.aiConsentPrivacyLink, lang: lang))
                            }
                            .font(AppTheme.Typography.subheadline)
                        }
                        .tint(AppTheme.accentGreen)
                    }
                }
                .padding(AppTheme.spacingXL)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(L10n.t(.aiConsentTitle, lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.aiConsentDecline, lang: lang)) {
                        onDecline()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t(.aiConsentAgree, lang: lang)) {
                        onAgree()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

#Preview {
    AIConsentSheetView(onAgree: {}, onDecline: {})
        .environmentObject(AppLanguageSettings())
}
