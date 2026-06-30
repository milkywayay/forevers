import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var friendRequestUnread = FriendRequestUnreadManager.shared
    @State private var showLogoutAlert = false
    @State private var showDeleteAccountAlert = false
    @State private var aiCreditsText: String = "Loading…"
    @State private var showLanguageAlert = false
    @State private var languageAlertText = ""
    @State private var navigateToEditProfile = false
    @State private var navigateToQRCode = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationStack {
            List {
                // 功能菜单（个人信息与设置同一卡片，视觉更统一）
                Section {
                    profileHeaderCard
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))

                    NavigationLink(destination: MyMomentsHubView().environmentObject(authViewModel)) {
                        Label {
                            Text(L10n.t(.myMoments, lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "rectangle.stack.person.crop.fill")
                                .foregroundColor(.blue)
                        }
                    }

                    NavigationLink(destination: PersonalQRCodeView().environmentObject(authViewModel)) {
                        Label {
                            Text(L10n.raw("我的二维码", "My QR Code", lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "qrcode")
                                .foregroundColor(themeColor)
                        }
                    }

                    NavigationLink(destination: FriendsView()) {
                        Label {
                            Text(L10n.t(.friends, lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "person.2.fill")
                                .foregroundColor(.green)
                        }
                    }
                    .badge(friendRequestUnread.unreadCount > 0 ? friendRequestUnread.unreadCount : 0)

                    NavigationLink(destination: EditProfileView()) {
                        Label {
                            Text(L10n.t(.editProfile, lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "person.text.rectangle.fill")
                                .foregroundColor(.orange)
                        }
                    }
                    
                    NavigationLink(destination: AccountManagementView()) {
                        Label {
                            Text(L10n.t(.accountManagement, lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "shield.fill")
                                .foregroundColor(.purple)
                        }
                    }
                    
                    NavigationLink(destination: NotificationSettingsView()) {
                        Label {
                            Text(L10n.raw("通知设置", "Notification Settings", lang: languageSettings.current))
                                .font(.body)
                        } icon: {
                            Image(systemName: "bell.fill")
                                .foregroundColor(.orange)
                        }
                    }
                    
                    Link(destination: URL(string: "https://message.cosmicps.com/privacy.html")!) {
                        Label {
                            Text(L10n.t(.aiConsentPrivacyLink, lang: languageSettings.current))
                                .font(.body)
                                .foregroundColor(.primary)
                        } icon: {
                            Image(systemName: "hand.raised.square.fill")
                                .foregroundColor(.indigo)
                        }
                    }
                    .tint(.primary)
                } header: {
                    Text(L10n.t(.settings, lang: languageSettings.current))
                        .font(AppTheme.Typography.footnote)
                        .foregroundColor(AppTheme.secondaryText)
                }
                
                Section {
                    HStack {
                        Label {
                            Text(L10n.t(.language, lang: languageSettings.current))
                        } icon: {
                            Image(systemName: "globe")
                                .foregroundColor(.blue)
                        }
                        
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
                        Label {
                            Text(L10n.t(.aiRecharge, lang: languageSettings.current))
                        } icon: {
                            Image(systemName: "creditcard.fill")
                                .foregroundColor(.red)
                        }
                    }
                }
                
                // 退出登录
                Section {
                    Button(action: { showLogoutAlert = true }) {
                        HStack {
                            Spacer()
                            Text(L10n.t(.logout, lang: languageSettings.current))
                                .font(.body.bold())
                                .foregroundColor(.red)
                            Spacer()
                        }
                    }
                }
                
                // 删除账户（App Store 5.1.1(v) 要求：支持账号创建的应用必须提供账号删除入口）
                Section {
                    Button(action: { showDeleteAccountAlert = true }) {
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
                
                // 版本号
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
            .scrollContentBackground(.visible)
            .navigationTitle(L10n.t(.titleMe, lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $navigateToEditProfile) {
                EditProfileView()
            }
            .navigationDestination(isPresented: $navigateToQRCode) {
                PersonalQRCodeView()
            }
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
        }
        .task {
            await refreshAICredits()
            if let userId = authViewModel.currentUser?.id {
                UserQRCode.prewarm(userId: userId)
            }
        }
        .task {
            guard authViewModel.isAuthenticated else { return }
            if let count = try? await APIService.shared.getFriendRequestsCountAsync() {
                friendRequestUnread.setIncomingCount(count.incoming)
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
    }

    private var profileHeaderCard: some View {
        HStack(alignment: .center, spacing: 14) {
            Button {
                navigateToEditProfile = true
            } label: {
                HStack(alignment: .center, spacing: 14) {
                    profileAvatarView

                    VStack(alignment: .leading, spacing: 8) {
                        Text(authViewModel.currentUser?.displayName ?? L10n.userFallback)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(AppTheme.primaryText)
                            .lineLimit(1)

                        if let email = authViewModel.currentUser?.email, !email.isEmpty {
                            Text(email)
                                .font(.subheadline)
                                .foregroundColor(AppTheme.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        aiCreditsPill
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color(.systemGray3))
                }
            }
            .buttonStyle(.plain)

            Button {
                navigateToQRCode = true
            } label: {
                Image(systemName: "qrcode")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(themeColor)
                    .frame(width: 46, height: 46)
                    .background(
                        Circle()
                            .fill(themeColor.opacity(0.12))
                    )
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L10n.raw("我的二维码", "My QR Code", lang: languageSettings.current))
        }
    }

    private var profileAvatarView: some View {
        Group {
            if let avatarUrl = authViewModel.currentUser?.avatar_url,
               !avatarUrl.isEmpty,
               let url = URL(string: avatarUrl) {
                SecureAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    ProgressView()
                }
            } else {
                LinearGradient(
                    gradient: Gradient(colors: [
                        themeColor,
                        themeColor.opacity(0.75)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay(
                    Text(authViewModel.currentUser?.displayName.prefix(1).uppercased() ?? "U")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)
                )
            }
        }
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var aiCreditsPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.caption2)
            Text(L10n.t(.aiRemaining, lang: languageSettings.current))
                .font(.caption)
            Text(aiCreditsText)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundColor(themeColor)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(themeColor.opacity(0.12))
        )
        .padding(.top, 2)
    }

    @MainActor
    private func refreshAICredits() async {
        guard authViewModel.isAuthenticated else {
            aiCreditsText = L10n.raw("未登录", "Not logged in", lang: languageSettings.current)
            return
        }
        do {
            let status = try await APIService.shared.getAIBillingStatusAsync()
            // 计算总剩余次数：付费credits + 剩余免费额度
            let remainingFree = max(0, status.free_limit - status.used)
            let totalRemaining = status.credits + remainingFree
            aiCreditsText = "\(totalRemaining)"
        } catch {
            aiCreditsText = L10n.raw("获取失败", "Failed", lang: languageSettings.current)
        }
    }
}

struct EditProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) var dismiss
    @State private var nickname = ""
    @State private var selectedAvatar: UIImage?
    @State private var showImagePicker = false
    @State private var themeColor = "#07C160"
    @State private var chatBackgroundUrl = ""
    @State private var selectedChatBackground: UIImage?
    @State private var showChatBackgroundPicker = false
    @State private var chatBackgroundOpacity: Double = 0.18
    @State private var isLoading = false
    
    var body: some View {
        Form {
            Section(header: Text(L10n.raw("个人信息", "Profile", lang: languageSettings.current))) {
                HStack {
                    Text(L10n.raw("头像", "Avatar", lang: languageSettings.current))
                    Spacer()
                    Button(action: { showImagePicker = true }) {
                        if let avatar = selectedAvatar {
                            Image(uiImage: avatar)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 60, height: 60)
                                .clipped()
                                .clipShape(Circle())
                        } else if let avatarUrl = authViewModel.currentUser?.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                            SecureAsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Image(systemName: "person.circle.fill")
                                    .foregroundColor(.gray)
                            }
                            .frame(width: 60, height: 60)
                            .clipped()
                            .clipShape(Circle())
                            .onAppear {
                                print("📸 [Profile] EditProfileView 显示头像，URL: \(avatarUrl)")
                            }
                        } else {
                            Image(systemName: "person.circle.fill")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                        }
                    }
                }
                
                TextField(L10n.raw("昵称", "Nickname", lang: languageSettings.current), text: $nickname)
                    .foregroundColor(.primary)
                    .font(.body)
            }
            
            Section(header: Text(L10n.raw("主题设置", "Appearance", lang: languageSettings.current))) {
                ColorPicker(L10n.raw("主题颜色", "Theme color", lang: languageSettings.current), selection: Binding(
                    get: { Color(hex: themeColor) },
                    set: { themeColor = $0.toHex() }
                ))

                HStack {
                    Text(L10n.raw("聊天背景", "Chat background", lang: languageSettings.current))
                    Spacer()
                    Button {
                        showChatBackgroundPicker = true
                    } label: {
                        if let img = selectedChatBackground {
                            Image(uiImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 80, height: 50)
                                .clipped()
                                .cornerRadius(10)
                        } else if let url = URL(string: chatBackgroundUrl), !chatBackgroundUrl.isEmpty {
                            SecureAsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.2))
                            }
                            .frame(width: 80, height: 50)
                            .clipped()
                            .cornerRadius(10)
                        } else {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.gray.opacity(0.15))
                                .frame(width: 80, height: 50)
                                .overlay(
                                    Image(systemName: "photo")
                                        .foregroundColor(.gray)
                                )
                        }
                    }
                    .buttonStyle(.plain)
                }

                // 透明度：支持自选 + 推荐值
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.raw("背景透明度", "Opacity", lang: languageSettings.current))
                        Spacer()
                        Text("\(Int(chatBackgroundOpacity * 100))%")
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }
                    // 0% ~ 100%
                    Slider(value: $chatBackgroundOpacity, in: 0.0...1.0, step: 0.01)
                    HStack(spacing: 12) {
                        Text(L10n.raw("推荐：18%", "Recommended: 18%", lang: languageSettings.current))
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Button(L10n.raw("使用推荐值", "Use recommended", lang: languageSettings.current)) { chatBackgroundOpacity = 0.18 }
                            .font(.caption)
                    }
                }

                if selectedChatBackground != nil || !chatBackgroundUrl.isEmpty {
                    Button(role: .destructive) {
                        selectedChatBackground = nil
                        chatBackgroundUrl = ""
                    } label: {
                        Text(L10n.raw("移除聊天背景", "Remove chat background", lang: languageSettings.current))
                    }
                }
            }
        }
        .navigationTitle(L10n.t(.editProfile, lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                    saveProfile()
                }
                .disabled(isLoading)
            }
        }
        .sheet(isPresented: $showImagePicker) {
            ImagePicker(selectedImages: Binding(
                get: { selectedAvatar.map { [$0] } ?? [] },
                set: { selectedAvatar = $0.first }
            ), maxSelection: 1)
        }
        .sheet(isPresented: $showChatBackgroundPicker) {
            ImagePicker(selectedImages: Binding(
                get: { selectedChatBackground.map { [$0] } ?? [] },
                set: { selectedChatBackground = $0.first }
            ), maxSelection: 1)
        }
        .onAppear {
            nickname = authViewModel.currentUser?.nickname ?? ""
            themeColor = authViewModel.currentUser?.theme_color ?? "#07C160"
            chatBackgroundUrl = authViewModel.currentUser?.chat_background ?? ""
            chatBackgroundOpacity = authViewModel.currentUser?.chat_background_opacity ?? 0.18
            print("📸 [Profile] EditProfileView 出现")
            print("📸 [Profile] 当前用户头像URL: \(authViewModel.currentUser?.avatar_url ?? "nil")")
            print("📸 [Profile] 昵称: \(nickname)")
        }
    }
    
    private func saveProfile() {
        isLoading = true
        
        Task {
            var avatarUrl: String? = authViewModel.currentUser?.avatar_url
            var backgroundUrl: String? = chatBackgroundUrl.isEmpty ? nil : chatBackgroundUrl
            let backgroundOpacity = min(max(chatBackgroundOpacity, 0.0), 1.0)
            print("📸 [Profile] 开始保存资料")
            print("📸 [Profile] 当前头像URL: \(avatarUrl ?? "nil")")
            print("📸 [Profile] 是否选择了新头像: \(selectedAvatar != nil)")
            
            // 上传新头像
            if let avatar = selectedAvatar, let imageData = avatar.jpegData(compressionQuality: 0.8) {
                print("📸 [Profile] 开始上传头像，图片大小: \(imageData.count) bytes")
                do {
                    let uploadResponse = try await APIService.shared.uploadAvatar(imageData: imageData).async()
                    avatarUrl = uploadResponse.url
                    print("📸 [Profile] ✅ 头像上传成功，新URL: \(avatarUrl ?? "nil")")
                } catch {
                    print("📸 [Profile] ❌ 头像上传失败: \(error.localizedDescription)")
                    authViewModel.errorMessage = L10n.raw("头像上传失败", "Avatar upload failed", lang: languageSettings.current)
                    isLoading = false
                    return
                }
            }

            // 上传聊天背景（真实上传，不让用户手填 URL）
            if let bg = selectedChatBackground, let bgData = bg.jpegData(compressionQuality: 0.85) {
                do {
                    let upload = try await APIService.shared.uploadImageAsync(imageData: bgData)
                    backgroundUrl = upload.url
                } catch {
                    authViewModel.errorMessage = L10n.raw("聊天背景上传失败", "Background upload failed", lang: languageSettings.current)
                    isLoading = false
                    return
                }
            }
            
            // 更新资料
            print("📸 [Profile] 开始更新用户资料")
            print("📸 [Profile] 要更新的头像URL: \(avatarUrl ?? "nil")")
            print("📸 [Profile] 昵称: \(nickname)")
            print("📸 [Profile] 主题颜色: \(themeColor)")
            print("📸 [Profile] 聊天背景: \(backgroundUrl ?? "nil")")
            print("📸 [Profile] 聊天背景透明度: \(backgroundOpacity)")
            
            do {
                let response = try await APIService.shared.updateProfile(
                    nickname: nickname.isEmpty ? nil : nickname,
                    avatar_url: avatarUrl,
                    theme_color: themeColor,
                    chat_background: backgroundUrl,
                    chat_background_opacity: backgroundOpacity
                ).async()
                
                print("📸 [Profile] ✅ 资料更新成功")
                print("📸 [Profile] 返回的用户信息:")
                print("📸 [Profile]   - ID: \(response.user.id)")
                print("📸 [Profile]   - 昵称: \(response.user.nickname ?? "nil")")
                print("📸 [Profile]   - 头像URL: \(response.user.avatar_url ?? "nil")")
                print("📸 [Profile]   - 主题颜色: \(response.user.theme_color ?? "nil")")
                print("📸 [Profile]   - 聊天背景: \(response.user.chat_background ?? "nil")")
                
                print("📸 [Profile] 更新前的 currentUser 头像: \(authViewModel.currentUser?.avatar_url ?? "nil")")
                LocalDataCache.shared.save(response.user, forKey: "current_user")
                authViewModel.currentUser = response.user
                print("📸 [Profile] 更新后的 currentUser 头像: \(authViewModel.currentUser?.avatar_url ?? "nil")")
                
                // 清除选中的头像，这样下次打开时会显示新的头像
                selectedAvatar = nil
                selectedChatBackground = nil
                print("📸 [Profile] 已清除 selectedAvatar")
                
                dismiss()
            } catch {
                print("📸 [Profile] ❌ 资料更新失败: \(error.localizedDescription)")
                authViewModel.errorMessage = L10n.raw("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)", lang: languageSettings.current)
            }
            
            isLoading = false
        }
    }
}

extension Color {
    func toHex() -> String {
        let uic = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        uic.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let rgb:Int = (Int)(red*255)<<16 | (Int)(green*255)<<8 | (Int)(blue*255)<<0
        return String(format:"#%06x", rgb)
    }
}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
}
