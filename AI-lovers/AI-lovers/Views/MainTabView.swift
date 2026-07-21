import SwiftUI
import Combine

private enum MainTab: Int, CaseIterable, Identifiable {
    case chats
    case moments
    case characters
    case profile

    var id: Int { rawValue }

    /// 跨端统一自定义图标（Assets 中 template 渲染，可随主题色着色）
    var assetImage: String {
        switch self {
        case .chats: return "TabChats"
        case .moments: return "TabMoments"
        case .characters: return "TabAI"
        case .profile: return "TabProfile"
        }
    }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .chats: return L10n.t(.tabChats, lang: lang)
        case .moments: return L10n.t(.tabMoments, lang: lang)
        case .characters: return L10n.t(.tabAI, lang: lang)
        case .profile: return L10n.t(.tabMe, lang: lang)
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var friendsViewModel = FriendsViewModel()
    @State private var selectedTab = 0
    @State private var hideTabBarForChat = false
    @State private var hideTabBarForAI = false
    @State private var hideTabBarForProfile = false
    @State private var tabResetTokens = [0, 0, 0, 0]
    @State private var toastText: String? = nil
    @State private var showToast = false
    @State private var showOnboarding = false
    @State private var qrScannedUserId: Int?
    
    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    private var hideMainTabBar: Bool {
        switch selectedTab {
        case 0: return hideTabBarForChat
        case 2: return hideTabBarForAI
        case 3: return hideTabBarForProfile
        default: return false
        }
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            selectedTabContent
                .id("\(selectedTab)-\(tabResetTokens[selectedTab])")
            .environmentObject(friendsViewModel)
            .onAppear {
                if OnboardingManager.shouldShow {
                    showOnboarding = true
                }
            }
            .sheet(isPresented: $showOnboarding) {
                OnboardingView {
                    selectedTab = 2
                    NotificationCenter.default.post(name: NSNotification.Name("OpenCreateCharacter"), object: nil)
                }
                .environmentObject(languageSettings)
            }

            if showToast, let text = toastText {
                Text(text)
                    .font(AppTheme.Typography.subheadline)
                    .foregroundColor(.white)
                    .padding(.horizontal, AppTheme.spacingL)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                            .fill(Color.primary.opacity(0.88))
                    )
                    .padding(.top, 8)
                    .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture {
                        withAnimation { showToast = false }
                    }
            }

            CallOverlayHost()
                .environmentObject(languageSettings)
                .zIndex(999)
        }
        .alert(
            L10n.raw("通话", "Call", lang: languageSettings.current),
            isPresented: Binding(
                get: { CallCoordinator.shared.errorMessage != nil && !CallCoordinator.shared.isInCall },
                set: { if !$0 { CallCoordinator.shared.errorMessage = nil } }
            )
        ) {
            Button(L10n.raw("好的", "OK", lang: languageSettings.current), role: .cancel) {
                CallCoordinator.shared.errorMessage = nil
            }
        } message: {
            Text(CallCoordinator.shared.errorMessage ?? "")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !hideMainTabBar {
                customTabBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: hideMainTabBar)
        .onReceive(SocketService.shared.$receivedNotification.compactMap { $0 }) { n in
            toastText = toastMessage(for: n)
            withAnimation(.easeInOut(duration: 0.2)) { showToast = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                withAnimation(.easeInOut(duration: 0.2)) { showToast = false }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenChatSession"))) { _ in
            selectedTab = 0
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSessionFromPush"))) { notification in
            let isReplay = notification.userInfo?["fromMainTabReplay"] as? Bool == true
            let sessionId = (notification.userInfo?["sessionId"] as? Int)
                ?? PendingDeepLinkStore.pendingSessionId
            let chatType = (notification.userInfo?["chatType"] as? String)
                ?? (notification.userInfo?["chat_type"] as? String)
                ?? PendingDeepLinkStore.pendingChatType
            if let sessionId {
                PendingDeepLinkStore.store(sessionId: sessionId, chatType: chatType)
            }
            if PendingDeepLinkStore.isAIChatType {
                selectedTab = 2
            } else {
                selectedTab = 0
            }
            // Re-post after tab switch so the list view (if freshly mounted) can navigate.
            guard !isReplay else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                guard let id = PendingDeepLinkStore.pendingSessionId else { return }
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenSessionFromPush"),
                    object: nil,
                    userInfo: [
                        "sessionId": id,
                        "chatType": PendingDeepLinkStore.pendingChatType as Any,
                        "fromMainTabReplay": true
                    ]
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenMoment"))) { _ in
            selectedTab = 1
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenLive"))) { note in
            selectedTab = 1
            if let liveId = note.userInfo?["liveId"] as? Int {
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenLiveInMoments"),
                    object: nil,
                    userInfo: ["liveId": liveId]
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFriendRequests"))) { _ in
            selectedTab = 3
            NotificationCenter.default.post(name: NSNotification.Name("OpenFriendRequestsInFriendsView"), object: nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFriendsList"))) { _ in
            selectedTab = 3
            NotificationCenter.default.post(name: NSNotification.Name("OpenFriendsListInFriendsView"), object: nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AcceptFriendRequest"))) { notification in
            if let friendId = NotificationService.extractFriendId(from: notification.userInfo ?? [:]) {
                friendsViewModel.acceptFriendRequestFromNotification(friendId: friendId)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RejectFriendRequest"))) { notification in
            if let friendId = NotificationService.extractFriendId(from: notification.userInfo ?? [:]) {
                friendsViewModel.rejectFriendRequest(friendId: friendId)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("FriendRequestReceived"))) { _ in
            friendsViewModel.loadRequests()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenUserFromQRCode"))) { notification in
            if let userId = notification.userInfo?["userId"] as? Int {
                qrScannedUserId = userId
            }
        }
        .sheet(isPresented: Binding(
            get: { qrScannedUserId != nil },
            set: { if !$0 { qrScannedUserId = nil } }
        )) {
            if let userId = qrScannedUserId {
                ScannedUserSheet(userId: userId, friendsViewModel: friendsViewModel)
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
            }
        }
        .onAppear {
            // 注册通知分类
            NotificationService.shared.registerNotificationCategories()
            // Cold start: pending deep link may already be stored before this view mounted.
            if PendingDeepLinkStore.pendingSessionId != nil {
                if PendingDeepLinkStore.isAIChatType {
                    selectedTab = 2
                } else {
                    selectedTab = 0
                }
            }
        }
    }

    @ViewBuilder
    private var selectedTabContent: some View {
        switch selectedTab {
        case 0:
            ChatListView(
                hideTabBar: $hideTabBarForChat,
                isTabActive: true
            )
        case 1:
            TikTokMomentsView()
        case 2:
            VirtualCharacterView(
                hideTabBar: $hideTabBarForAI,
                isTabActive: true
            )
        default:
            ProfileView(
                hideTabBar: $hideTabBarForProfile,
                isTabActive: true
            )
        }
    }

    private var customTabBar: some View {
        let isVideoTab = selectedTab == MainTab.moments.rawValue
        let backgroundColor = isVideoTab ? Color.black : AppTheme.cardBackground
        let inactiveColor = isVideoTab ? Color.white.opacity(0.68) : Color.secondary

        return VStack(spacing: 0) {
            Rectangle()
                .fill(isVideoTab ? Color.white.opacity(0.14) : Color.primary.opacity(0.09))
                .frame(height: 0.5)

            HStack(spacing: 0) {
                ForEach(MainTab.allCases) { tab in
                    let isSelected = selectedTab == tab.rawValue

                    Button {
                        handleTabTap(tab.rawValue)
                    } label: {
                        VStack(spacing: 4) {
                            Image(tab.assetImage)
                                .renderingMode(.template)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 22, height: 22)

                            Text(tab.title(lang: languageSettings.current))
                                .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                        .foregroundStyle(isSelected ? themeColor : inactiveColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title(lang: languageSettings.current))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 8)
        }
        .background(backgroundColor.ignoresSafeArea(edges: .bottom))
    }

    private func handleTabTap(_ index: Int) {
        guard tabResetTokens.indices.contains(index) else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            tabResetTokens[index] += 1
            selectedTab = index
            resetTabBarVisibility(for: index)
        }
    }

    private func resetTabBarVisibility(for index: Int) {
        switch index {
        case 0: hideTabBarForChat = false
        case 2: hideTabBarForAI = false
        case 3: hideTabBarForProfile = false
        default: break
        }
    }

    private func toastMessage(for n: AppNotification) -> String {
        let name = n.actor_nickname ?? (L10n.effectiveLanguage(from: languageSettings.current) == .en ? "Someone" : "有人")
        switch n.type {
        case "moment_like":
            return L10n.toastMomentLike(lang: languageSettings.current, name: name)
        case "moment_comment":
            return L10n.toastMomentComment(lang: languageSettings.current, name: name)
        case "moment_ai_comment":
            return L10n.raw("\(name) 发表了 AI 评论", "\(name) left an AI comment", lang: languageSettings.current)
        case "moment_comment_reply":
            return L10n.raw("\(name) 回复了你的评论", "\(name) replied to your comment", lang: languageSettings.current)
        case "new_moment":
            if let preview = n.comment_preview, !preview.isEmpty {
                return "\(name)：\(preview)"
            }
            return L10n.raw("\(name) 发布了新动态", "\(name) posted a new moment", lang: languageSettings.current)
        case "friend_live":
            let title = n.comment_preview ?? ""
            if title.isEmpty {
                return L10n.raw("\(name) 开播了", "\(name) is live", lang: languageSettings.current)
            }
            return L10n.raw("\(name) 开播了：\(title)", "\(name) is live: \(title)", lang: languageSettings.current)
        default:
            return L10n.t(.toastNewMessage, lang: languageSettings.current)
        }
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

#Preview {
    MainTabView()
        .environmentObject(AuthViewModel())
}
