import SwiftUI
import Combine
import UIKit

struct MainTabView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var friendsViewModel = FriendsViewModel()
    @State private var selectedTab = 0
    @State private var toastText: String? = nil
    @State private var showToast = false
    @State private var showOnboarding = false
    @State private var qrScannedUserId: Int?
    
    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                ChatListView()
                    .tabItem {
                        Label(L10n.t(.tabChats, lang: languageSettings.current), systemImage: "bubble.left.and.bubble.right.fill")
                    }
                    .tag(0)
                
                MomentsView()
                    .tabItem {
                        Label(L10n.t(.tabMoments, lang: languageSettings.current), systemImage: "square.and.pencil")
                    }
                    .tag(1)
                
                VirtualCharacterView()
                    .tabItem {
                        Label(L10n.t(.tabAI, lang: languageSettings.current), systemImage: "sparkles")
                    }
                    .tag(2)
                
                ProfileView()
                    .tabItem {
                        Label(L10n.t(.tabMe, lang: languageSettings.current), systemImage: "person.crop.circle.fill")
                    }
                    .tag(3)
            }
            .tint(themeColor)
            .environmentObject(friendsViewModel)
            .onAppear {
                let appearance = UITabBarAppearance()
                appearance.configureWithDefaultBackground()
                appearance.backgroundColor = UIColor.systemBackground
                UITabBar.appearance().standardAppearance = appearance
                UITabBar.appearance().scrollEdgeAppearance = appearance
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
        }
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
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenMoment"))) { _ in
            selectedTab = 1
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
