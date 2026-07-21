import SwiftUI

struct AIPaywallView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) var dismiss

    let status: AIBillingStatus?
    let onRefresh: () -> Void
    let onTestAddCredits: ((Int) -> Void)?

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 46))
                    .foregroundColor(themeColor)
                    .padding(.top, 20)

                Text(L10n.raw("继续聊天需要付费", "Payment required to continue", lang: languageSettings.current))
                    .font(.title3)
                    .fontWeight(.semibold)

                if let s = status {
                    VStack(spacing: 8) {
                        HStack {
                            Text(L10n.raw("今日免费", "Free today", lang: languageSettings.current))
                            Spacer()
                            Text("\(s.used)/\(max(0, s.free_limit))")
                                .foregroundColor(.secondary)
                        }
                        HStack {
                            Text(L10n.raw("剩余次数", "Remaining", lang: languageSettings.current))
                            Spacer()
                            Text("\(max(0, s.credits))")
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)
                } else {
                    Text(L10n.raw("正在获取计费信息…", "Loading billing…", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                }

                // 充值入口（用于提审截图/实际购买）
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.raw("选择套餐", "Choose a plan", lang: languageSettings.current))
                        .font(.headline)
                        .padding(.horizontal)

                    NavigationLink {
                        AIRechargeView()
                            .environmentObject(authViewModel)
                    } label: {
                        HStack {
                            Label(L10n.raw("打开充值页面", "Open recharge", lang: languageSettings.current), systemImage: "cart")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    .buttonStyle(.plain)

                    Text(L10n.raw("购买完成后会自动发放次数；若未立即更新，可点下面“刷新”。", "Credits are granted automatically. If not updated, tap Refresh.", lang: languageSettings.current))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }

                Button {
                    onRefresh()
                } label: {
                    Text(L10n.raw("我已完成支付，刷新", "I paid, refresh", lang: languageSettings.current))
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(themeColor)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                        .padding(.horizontal)
                }

                if let onTestAddCredits {
                    Button {
                        onTestAddCredits(20)
                    } label: {
                        Text(L10n.raw("测试：增加 20 次", "Test: add 20 credits", lang: languageSettings.current))
                            .foregroundColor(themeColor)
                    }
                    .padding(.top, 6)
                }

                Spacer()
            }
            .navigationTitle(L10n.raw("付费解锁", "Unlock", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
            }
        }
    }
}

