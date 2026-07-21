import SwiftUI

struct AccountManagementView: View {
    @ObservedObject private var accountManager = AccountManager.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showAddAccount = false
    @State private var showDeleteAccountAlert = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        List {
            Section(header: Text(L10n.raw("当前账号", "Current account", lang: languageSettings.current))) {
                if let currentAccount = accountManager.getCurrentAccount() {
                    AccountRow(account: currentAccount, isCurrent: true)
                }
            }
            
            Section(header: Text(L10n.raw("其他账号", "Other accounts", lang: languageSettings.current))) {
                ForEach(accountManager.savedAccounts.filter { $0.id != accountManager.currentAccountId }) { account in
                    AccountRow(account: account, isCurrent: false)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                accountManager.removeAccount(account.id)
                            } label: {
                                Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                            }
                            
                            Button {
                                accountManager.switchToAccount(account.id)
                                // 重新验证token并刷新用户信息
                                authViewModel.verifyToken()
                            } label: {
                                Label(L10n.raw("切换", "Switch", lang: languageSettings.current), systemImage: "arrow.triangle.2.circlepath")
                            }
                            .tint(themeColor)
                        }
                }
            }
            
            Section {
                Button(action: { showAddAccount = true }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text(L10n.raw("添加账号", "Add account", lang: languageSettings.current))
                    }
                }
            }

            // App Store 5.1.1(v)：账号删除入口（与「我的」页一致）
            Section(header: Text(L10n.raw("账户安全", "Account safety", lang: languageSettings.current))) {
                Button(role: .destructive, action: { showDeleteAccountAlert = true }) {
                    Label(L10n.t(.deleteAccount, lang: languageSettings.current), systemImage: "trash")
                }
                .disabled(authViewModel.isDeletingAccount)
            }
        }
        .navigationTitle(L10n.t(.accountManagement, lang: languageSettings.current))
        .hidesMainTabBar()
        .onAppear { accountManager.loadAccounts() }
        .sheet(isPresented: $showAddAccount) {
            LoginView()
                .environmentObject(authViewModel)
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
    }
}

struct AccountRow: View {
    let account: SavedAccount
    let isCurrent: Bool
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        HStack {
            if let avatarUrl = account.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                SecureAsyncImage(url: url) { image in
                    image.resizable()
                } placeholder: {
                    Image(systemName: "person.circle.fill")
                        .foregroundColor(.gray)
                }
                .frame(width: 40, height: 40)
                .clipShape(Circle())
            } else {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.gray)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(account.nickname ?? account.email)
                    .font(.headline)
                Text(account.email)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if isCurrent {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(themeColor)
            }
        }
    }
}

#Preview {
    NavigationView {
        AccountManagementView()
            .environmentObject(AuthViewModel())
    }
}
