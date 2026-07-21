import SwiftUI

/// 查看他人资料（朋友圈点头像、聊天用户信息等）
struct OtherUserProfileSheet: View {
    let userId: Int
    var fallbackUser: User? = nil
    var fallbackThemeHex: String? = nil

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authViewModel: AuthViewModel
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @EnvironmentObject private var friendsViewModel: FriendsViewModel

    @State private var targetUser: User?
    @State private var isLoading = true

    private var accentColor: Color {
        if let hex = targetUser?.theme_color ?? fallbackThemeHex {
            return Color(hex: hex)
        }
        return Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                if isLoading {
                    ProgressView(L10n.t(.loading, lang: languageSettings.current))
                } else if let user = targetUser {
                    OtherUserProfileContent(
                        user: user,
                        userId: userId,
                        accentColor: accentColor
                    )
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .environmentObject(friendsViewModel)
                } else {
                    OtherUserProfileEmptyState(
                        message: L10n.raw("无法加载用户信息", "Unable to load user info", lang: languageSettings.current),
                        accentColor: accentColor,
                        retry: loadUserInfo
                    )
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(L10n.raw("个人资料", "Profile", lang: languageSettings.current))
                        .font(AppTheme.Typography.headline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        dismiss()
                    }
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(accentColor)
                }
            }
            .task { loadUserInfo() }
        }
    }

    private func loadUserInfo() {
        isLoading = true
        Task {
            do {
                let response = try await APIService.shared.getUserByIdAsync(userId: userId)
                targetUser = response.user
            } catch {
                print("❌ 加载用户信息失败: \(error.localizedDescription)")
                targetUser = fallbackUser
            }
            isLoading = false
        }
    }
}

struct OtherUserProfileContent: View {
    let user: User
    let userId: Int
    let accentColor: Color

    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @EnvironmentObject private var friendsViewModel: FriendsViewModel
    @EnvironmentObject private var authViewModel: AuthViewModel
    @ObservedObject private var socketService = SocketService.shared

    @State private var friendshipStatus = "loading"
    @State private var canRequestFriend = false
    @State private var friendActionMessage: String?
    @State private var showReportSheet = false

    private var isSelf: Bool {
        authViewModel.currentUser?.id == userId
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                profileHero
                mainCard
                    .padding(.horizontal, AppTheme.padding)
                    .padding(.top, -36)
                Spacer(minLength: 28)
            }
        }
        .task { await loadFriendshipStatus() }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(targetType: "user", targetId: userId)
                .environmentObject(languageSettings)
        }
    }

    @MainActor
    private func loadFriendshipStatus() async {
        guard !isSelf else {
            friendshipStatus = "self"
            return
        }
        do {
            let status = try await APIService.shared.getFriendshipStatusAsync(userId: userId)
            friendshipStatus = status.status
            canRequestFriend = status.can_request ?? false
        } catch {
            friendshipStatus = "unknown"
            canRequestFriend = false
        }
    }

    private var friendActionButton: some View {
        Group {
            if isSelf {
                EmptyView()
            } else {
                Button {
                    handleFriendAction()
                } label: {
                    Text(friendActionTitle)
                        .font(AppTheme.Typography.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                                .fill(canRequestFriend ? accentColor : AppTheme.tertiaryText.opacity(0.45))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canRequestFriend)
            }
        }
    }

    private var friendActionTitle: String {
        switch friendshipStatus {
        case "accepted":
            return L10n.raw("已是好友", "Already friends", lang: languageSettings.current)
        case "pending_outgoing":
            return L10n.raw("等待对方通过", "Request pending", lang: languageSettings.current)
        case "pending_incoming":
            return L10n.raw("对方已请求加你", "They requested you", lang: languageSettings.current)
        case "blocked":
            return L10n.raw("无法添加", "Unavailable", lang: languageSettings.current)
        default:
            return L10n.raw("添加好友", "Add friend", lang: languageSettings.current)
        }
    }

    private func handleFriendAction() {
        guard canRequestFriend else { return }
        friendsViewModel.sendFriendRequest(friendId: userId)
        friendshipStatus = "pending_outgoing"
        canRequestFriend = false
        friendActionMessage = L10n.raw("已发送好友请求", "Friend request sent", lang: languageSettings.current)
    }

    private var profileHero: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    accentColor.opacity(0.92),
                    accentColor.opacity(0.55),
                    AppTheme.background.opacity(0.1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 210)
            .overlay {
                Circle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 180, height: 180)
                    .offset(x: 120, y: -30)
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 120, height: 120)
                    .offset(x: -110, y: 20)
            }

            VStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    profileAvatar
                    if socketService.onlineUserIds.contains(userId) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                            .offset(x: -4, y: -4)
                    }
                }
                Text(user.displayName)
                    .font(AppTheme.Typography.title2)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)

                if let email = user.email, !email.isEmpty {
                    Text(email)
                        .font(AppTheme.Typography.subheadline)
                        .foregroundColor(.white.opacity(0.88))
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 52)
        }
    }

    @ViewBuilder
    private var profileAvatar: some View {
        PreviewableAvatar(urlString: user.avatar_url) {
            Group {
                if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                    SecureAsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        avatarPlaceholder
                    }
                } else {
                    avatarPlaceholder
                }
            }
            .frame(width: 96, height: 96)
            .clipShape(Circle())
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.95), lineWidth: 3)
            )
            .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [accentColor, accentColor.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Text(user.displayName.prefix(1).uppercased())
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(.white)
            }
    }

    private var mainCard: some View {
        VStack(spacing: AppTheme.spacingS) {
            friendActionButton

            if !isSelf {
                Button {
                    showReportSheet = true
                } label: {
                    Text(L10n.raw("举报", "Report", lang: languageSettings.current))
                        .font(AppTheme.Typography.subheadline)
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                                .fill(Color.red.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
            }

            if let friendActionMessage {
                Text(friendActionMessage)
                    .font(AppTheme.Typography.caption)
                    .foregroundColor(accentColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 0) {
                if let email = user.email, !email.isEmpty {
                    profileInfoRow(
                        icon: "person.crop.circle",
                        title: L10n.raw("账号", "Account", lang: languageSettings.current),
                        value: email
                    )
                    rowDivider
                }

                profileInfoRow(
                    icon: "textformat",
                    title: L10n.raw("昵称", "Nickname", lang: languageSettings.current),
                    value: user.nickname ?? L10n.raw("未设置", "Not set", lang: languageSettings.current)
                )
            }
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            .shadow(
                color: AppTheme.cardShadow.color,
                radius: AppTheme.cardShadow.radius,
                x: AppTheme.cardShadow.x,
                y: AppTheme.cardShadow.y
            )

            NavigationLink {
                MomentsListView(
                    title: L10n.raw("TA的朋友圈", "Their Moments", lang: languageSettings.current),
                    source: .user(userId: userId)
                )
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(accentColor.opacity(0.14))
                            .frame(width: 44, height: 44)
                        Image(systemName: "play.rectangle.on.rectangle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(accentColor)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.raw("TA的朋友圈", "Their Moments", lang: languageSettings.current))
                            .font(AppTheme.Typography.headline)
                            .foregroundColor(AppTheme.primaryText)
                        Text(L10n.raw("查看 TA 发布的动态", "View their posts", lang: languageSettings.current))
                            .font(AppTheme.Typography.caption)
                            .foregroundColor(AppTheme.secondaryText)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(AppTheme.tertiaryText)
                }
                .padding(AppTheme.spacingS)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
                .shadow(
                    color: AppTheme.cardShadowLight.color,
                    radius: AppTheme.cardShadowLight.radius,
                    x: AppTheme.cardShadowLight.x,
                    y: AppTheme.cardShadowLight.y
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func profileInfoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(accentColor)
                .frame(width: 28)

            Text(title)
                .font(AppTheme.Typography.subheadline)
                .foregroundColor(AppTheme.secondaryText)

            Spacer(minLength: 8)

            Text(value)
                .font(AppTheme.Typography.body)
                .foregroundColor(AppTheme.primaryText)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.horizontal, AppTheme.spacingS)
        .padding(.vertical, 14)
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, 52)
    }
}

private struct OtherUserProfileEmptyState: View {
    let message: String
    let accentColor: Color
    let retry: () -> Void

    @EnvironmentObject private var languageSettings: AppLanguageSettings

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 48))
                .foregroundColor(AppTheme.tertiaryText)
            Text(message)
                .font(AppTheme.Typography.body)
                .foregroundColor(AppTheme.secondaryText)
            Button(L10n.raw("重试", "Retry", lang: languageSettings.current), action: retry)
                .buttonStyle(PrimaryButtonStyle(color: accentColor))
                .frame(width: 120)
        }
        .padding()
    }
}
