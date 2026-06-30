import SwiftUI

enum OnboardingManager {
    private static let key = "has_seen_onboarding_v2"

    static var shouldShow: Bool {
        !UserDefaults.standard.bool(forKey: key)
    }

    static func markSeen() {
        UserDefaults.standard.set(true, forKey: key)
    }
}

struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    let onCreateCharacter: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 52))
                            .foregroundStyle(
                                LinearGradient(colors: [.green, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                        Text(L10n.raw("欢迎来到\(L10n.appName(lang: languageSettings.current))", "Welcome to \(L10n.appName(lang: languageSettings.current))", lang: languageSettings.current))
                            .font(.title2.bold())
                        Text(L10n.raw(
                            "这里不只是聊天——AI 可以陪你对话、替你续聊、在动态里模拟好友评论。",
                            "More than chat — AI companions, continue chats, and friend-style comments on moments.",
                            lang: languageSettings.current
                        ))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)

                    featureCard(
                        icon: "person.crop.circle.badge.sparkles",
                        title: L10n.raw("创建 AI 角色", "Create AI character", lang: languageSettings.current),
                        detail: L10n.raw("自定义名字与人设，随时语音或文字聊天。", "Custom name & personality. Chat by voice or text.", lang: languageSettings.current)
                    )
                    featureCard(
                        icon: "arrow.triangle.branch",
                        title: L10n.raw("AI 续聊", "AI continue chat", lang: languageSettings.current),
                        detail: L10n.raw("即使好友不在，也能用 TA 的风格继续对话。", "Keep chatting in a friend's style when they're away.", lang: languageSettings.current)
                    )
                    featureCard(
                        icon: "mic.fill",
                        title: L10n.raw("语音对话", "Voice chat", lang: languageSettings.current),
                        detail: L10n.raw("按住说话发送语音；AI 角色会以文字回复。", "Hold to send voice. AI characters reply in text.", lang: languageSettings.current)
                    )

                    Button {
                        OnboardingManager.markSeen()
                        dismiss()
                        onCreateCharacter()
                    } label: {
                        Text(L10n.raw("创建我的第一个 AI 角色", "Create my first AI character", lang: languageSettings.current))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                    Button {
                        OnboardingManager.markSeen()
                        dismiss()
                    } label: {
                        Text(L10n.raw("稍后再说", "Maybe later", lang: languageSettings.current))
                            .frame(maxWidth: .infinity)
                    }
                    .foregroundColor(.secondary)
                }
                .padding(24)
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func featureCard(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(.green)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
