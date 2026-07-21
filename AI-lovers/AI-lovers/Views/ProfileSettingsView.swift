import SwiftUI

struct ProfileSettingsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @StateObject private var friendRequestUnread = FriendRequestUnreadManager.shared

    @State private var showLogoutAlert = false
    @State private var showDeleteAccountAlert = false
    @State private var showLanguageAlert = false
    @State private var languageAlertText = ""

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        List {
            Section {
                NavigationLink(destination: AccountManagementView()) {
                    Label(L10n.t(.accountManagement, lang: languageSettings.current), systemImage: "shield.fill")
                        .foregroundColor(.purple)
                }

                NavigationLink(destination: NotificationSettingsView()) {
                    Label(L10n.raw("通知设置", "Notification Settings", lang: languageSettings.current), systemImage: "bell.fill")
                        .foregroundColor(.orange)
                }

                NavigationLink(destination: FriendsView()) {
                    Label(L10n.t(.friends, lang: languageSettings.current), systemImage: "person.2.fill")
                        .foregroundColor(.green)
                }
                .badge(friendRequestUnread.unreadCount > 0 ? friendRequestUnread.unreadCount : 0)

                Link(destination: URL(string: "https://message.cosmicps.com/privacy.html")!) {
                    Label(L10n.t(.aiConsentPrivacyLink, lang: languageSettings.current), systemImage: "hand.raised.square.fill")
                        .foregroundColor(.indigo)
                }
                .tint(.primary)
            } header: {
                Text(L10n.t(.settings, lang: languageSettings.current))
            }

            Section {
                Toggle(
                    isOn: Binding(
                        get: { MomentsAICommentPrefs.isEnabled },
                        set: { MomentsAICommentPrefs.isEnabled = $0 }
                    )
                ) {
                    Label(
                        L10n.raw("朋友圈 AI 评论", "Moments AI comments", lang: languageSettings.current),
                        systemImage: "sparkles"
                    )
                }
                .tint(themeColor)
                Text(L10n.raw("关闭后评论页不显示「AI模拟评论」入口（默认关闭）", "When off, the AI comment entry is hidden (default off).", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text(L10n.raw("AI 功能", "AI Features", lang: languageSettings.current))
            }

            Section {
                HStack {
                    Label(L10n.t(.language, lang: languageSettings.current), systemImage: "globe")
                    Spacer()
                    Picker("", selection: Binding(
                        get: { languageSettings.current },
                        set: { languageSettings.current = $0 }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.title(lang: languageSettings.current)).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            Section {
                NavigationLink {
                    AIRechargeView()
                        .environmentObject(authViewModel)
                } label: {
                    Label(L10n.t(.aiRecharge, lang: languageSettings.current), systemImage: "creditcard.fill")
                        .foregroundColor(.red)
                }
            }

            Section {
                Button {
                    showLogoutAlert = true
                } label: {
                    HStack {
                        Spacer()
                        Text(L10n.t(.logout, lang: languageSettings.current))
                            .font(.body.bold())
                            .foregroundColor(.red)
                        Spacer()
                    }
                }
            }

            Section {
                Button {
                    showDeleteAccountAlert = true
                } label: {
                    HStack {
                        Spacer()
                        Text(L10n.t(.deleteAccount, lang: languageSettings.current))
                            .font(.body.bold())
                            .foregroundColor(.red)
                        Spacer()
                    }
                }
                .disabled(authViewModel.isDeletingAccount)
            }

            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 6) {
                        Text(L10n.appName(lang: languageSettings.current))
                            .font(AppTheme.Typography.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(AppTheme.secondaryText)
                        Text(L10n.t(.version, lang: languageSettings.current) + " 1.0.0")
                            .font(AppTheme.Typography.caption2)
                            .foregroundColor(AppTheme.tertiaryText)
                    }
                    Spacer()
                }
                .padding(.vertical, 16)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.insetGrouped)
        .navigationTitle(L10n.t(.settings, lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .alert(L10n.t(.logoutConfirmTitle, lang: languageSettings.current), isPresented: $showLogoutAlert) {
            Button(L10n.t(.cancel, lang: languageSettings.current), role: .cancel) {}
            Button(L10n.t(.logout, lang: languageSettings.current), role: .destructive) {
                authViewModel.logout()
            }
        } message: {
            Text(L10n.t(.logoutConfirmMessage, lang: languageSettings.current))
        }
        .alert(L10n.t(.deleteAccountConfirmTitle, lang: languageSettings.current), isPresented: $showDeleteAccountAlert) {
            Button(L10n.t(.cancel, lang: languageSettings.current), role: .cancel) {}
            Button(L10n.t(.deleteAccount, lang: languageSettings.current), role: .destructive) {
                authViewModel.deleteAccount()
            }
        } message: {
            Text(L10n.t(.deleteAccountConfirmMessage, lang: languageSettings.current))
        }
        .alert(L10n.raw("删除账户失败", "Delete Account Failed", lang: languageSettings.current), isPresented: Binding(
            get: { authViewModel.accountDeletionError != nil },
            set: { if !$0 { authViewModel.accountDeletionError = nil } }
        )) {
            Button(L10n.t(.ok, lang: languageSettings.current)) {
                authViewModel.accountDeletionError = nil
            }
        } message: {
            if let error = authViewModel.accountDeletionError {
                Text(error)
            }
        }
        .onChange(of: languageSettings.current) { newValue in
            languageAlertText = L10n.format(.languageSwitchedMessage, lang: newValue, newValue.title)
            showLanguageAlert = true
        }
        .alert(L10n.t(.languageSwitchedTitle, lang: languageSettings.current), isPresented: $showLanguageAlert) {
            Button(L10n.t(.ok, lang: languageSettings.current)) {}
        } message: {
            Text(languageAlertText)
        }
        .onAppear {
            friendsViewModel.loadFriends()
        }
    }
}
