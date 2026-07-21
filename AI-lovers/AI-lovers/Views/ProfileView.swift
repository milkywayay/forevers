import SwiftUI

enum ProfileContentTab: Int, CaseIterable, Identifiable {
    case posts
    case likes
    case comments

    var id: Int { rawValue }

    var source: MomentsListSource {
        switch self {
        case .posts: return .mine
        case .likes: return .myLikes
        case .comments: return .myComments
        }
    }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .posts:
            return L10n.raw("作品", "Posts", lang: lang)
        case .likes:
            return L10n.raw("点赞", "Likes", lang: lang)
        case .comments:
            return L10n.raw("评论", "Comments", lang: lang)
        }
    }
}

struct ProfileFeedRoute: Identifiable {
    let id = UUID()
    let source: MomentsListSource
    let listQuery: MomentsListQuery
    let momentId: Int
}

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @Binding var hideTabBar: Bool
    var isTabActive: Bool
    @StateObject private var friendRequestUnread = FriendRequestUnreadManager.shared
    @StateObject private var momentsVM = MomentsViewModel()

    @State private var aiCreditsText: String = "Loading…"
    @State private var navigateToEditProfile = false
    @State private var navigateToQRCode = false
    @State private var navigateToSettings = false
    @State private var navigateToFriends = false
    @State private var navigateToLive = false
    @State private var selectedTab: ProfileContentTab = .posts
    @State private var feedRoute: ProfileFeedRoute?
    @State private var postsCount = 0
    @State private var visibilityFilter: MomentVisibilityFilter = .all
    @State private var contentTypeFilter: MomentContentTypeFilter = .all
    @State private var manageMoment: Moment? = nil
    @State private var deleteCandidate: Moment? = nil
    @State private var showPostMoment = false

    private let gridColumns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
    ]

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    private var currentListQuery: MomentsListQuery {
        MomentsListQuery(
            visibility: selectedTab == .posts ? visibilityFilter : .all,
            contentType: contentTypeFilter
        )
    }

    init(
        hideTabBar: Binding<Bool> = .constant(false),
        isTabActive: Bool = true
    ) {
        self._hideTabBar = hideTabBar
        self.isTabActive = isTabActive
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    profileHero
                    todayOverviewCard
                        .padding(.horizontal, AppTheme.padding)
                        .padding(.top, 14)
                    statsRow
                        .padding(.top, 18)
                    actionButtons
                        .padding(.top, 16)
                    tabPicker
                        .padding(.top, 20)
                    filterBars
                        .padding(.top, 10)
                    contentGrid
                        .padding(.top, 8)
                }
            }
            .background(AppTheme.background)
            .navigationTitle(L10n.t(.titleMe, lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            showPostMoment = true
                        } label: {
                            Image(systemName: "camera.fill")
                                .foregroundColor(themeColor)
                        }
                        .accessibilityLabel(L10n.raw("发布动态", "Post a moment", lang: languageSettings.current))
                        Button {
                            navigateToLive = true
                        } label: {
                            Image(systemName: "video.badge.waveform.fill")
                                .foregroundColor(themeColor)
                        }
                        .accessibilityLabel(L10n.raw("直播", "Live", lang: languageSettings.current))
                        Button {
                            navigateToQRCode = true
                        } label: {
                            Image(systemName: "qrcode")
                                .foregroundColor(themeColor)
                        }
                        .accessibilityLabel(L10n.raw("二维码", "QR", lang: languageSettings.current))
                        Button {
                            navigateToSettings = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .foregroundColor(themeColor)
                        }
                        .accessibilityLabel(L10n.raw("设置", "Settings", lang: languageSettings.current))
                    }
                }
            }
            .sheet(isPresented: $showPostMoment) {
                PostMomentView(viewModel: momentsVM)
                    .environmentObject(languageSettings)
                    .environmentObject(friendsViewModel)
                    .onDisappear {
                        Task {
                            momentsVM.setListSource(selectedTab.source)
                            momentsVM.setListQuery(currentListQuery)
                            await momentsVM.loadMomentsForCurrentSource()
                            if selectedTab == .posts {
                                postsCount = momentsVM.totalItems > 0 ? momentsVM.totalItems : momentsVM.moments.count
                            }
                        }
                    }
            }
            .navigationDestination(isPresented: $navigateToEditProfile) {
                EditProfileView()
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
            }
            .navigationDestination(isPresented: $navigateToQRCode) {
                PersonalQRCodeView()
            }
            .navigationDestination(isPresented: $navigateToFriends) {
                FriendsView()
            }
            .navigationDestination(isPresented: $navigateToLive) {
                LiveFeedView()
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
            }
            .navigationDestination(isPresented: $navigateToSettings) {
                ProfileSettingsView()
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .environmentObject(friendsViewModel)
            }
            .observeTabBarNavigation(hideTabBar: $hideTabBar, isActive: isTabActive)
            .fullScreenCover(item: $feedRoute) { route in
                NavigationStack {
                    TikTokMomentsView(
                        source: route.source,
                        listQuery: route.listQuery,
                        initialMomentId: route.momentId,
                        showPostButton: false,
                        includeLiveRooms: false
                    )
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .environmentObject(friendsViewModel)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) {
                                feedRoute = nil
                            }
                        }
                    }
                }
            }
            .sheet(item: $manageMoment) { moment in
                MomentManageSheet(
                    moment: moment,
                    friendsViewModel: friendsViewModel,
                    momentsViewModel: momentsVM
                ) {
                    Task { await loadCurrentTabMoments() }
                }
                .environmentObject(languageSettings)
            }
            .confirmationDialog(
                L10n.raw("删除这条动态？", "Delete this moment?", lang: languageSettings.current),
                isPresented: Binding(
                    get: { deleteCandidate != nil },
                    set: { if !$0 { deleteCandidate = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                    if let target = deleteCandidate {
                        Task {
                            let ok = await momentsVM.deleteMoment(momentId: target.id)
                            if ok { await loadCurrentTabMoments() }
                        }
                    }
                    deleteCandidate = nil
                }
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {
                    deleteCandidate = nil
                }
            } message: {
                Text(L10n.raw("删除后无法恢复", "This cannot be undone.", lang: languageSettings.current))
            }
        }
        .task {
            await refreshAICredits()
            if let userId = authViewModel.currentUser?.id {
                UserQRCode.prewarm(userId: userId)
            }
            friendsViewModel.loadFriends()
            await loadCurrentTabMoments()
        }
        .task {
            guard authViewModel.isAuthenticated else { return }
            if let count = try? await APIService.shared.getFriendRequestsCountAsync() {
                friendRequestUnread.setIncomingCount(count.incoming)
            }
        }
        .onChange(of: selectedTab) { _ in
            if selectedTab != .posts {
                visibilityFilter = .all
            }
            Task { await loadCurrentTabMoments() }
        }
        .onChange(of: visibilityFilter) { _ in
            Task { await loadCurrentTabMoments() }
        }
        .onChange(of: contentTypeFilter) { _ in
            Task { await loadCurrentTabMoments() }
        }
    }

    private var profileHero: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [themeColor.opacity(0.9), themeColor.opacity(0.45), AppTheme.background],
                startPoint: .topLeading,
                endPoint: .bottom
            )
            .frame(height: 220)

            VStack(spacing: 12) {
                profileAvatarView
                Text(authViewModel.currentUser?.displayName ?? L10n.userFallback)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                if let userId = authViewModel.currentUser?.id {
                    Text("ID \(userId)")
                        .font(AppTheme.Typography.caption)
                        .foregroundColor(.white.opacity(0.85))
                }
            }
            .padding(.bottom, 24)
        }
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            statItem(value: "\(postsCount)", label: L10n.raw("作品", "Posts", lang: languageSettings.current))
            Divider().frame(height: 28)
            statItem(value: "\(friendsViewModel.friends.count)", label: L10n.t(.friends, lang: languageSettings.current))
            Divider().frame(height: 28)
            statItem(value: aiCreditsText, label: L10n.t(.aiRemaining, lang: languageSettings.current))
        }
        .padding(.horizontal, AppTheme.padding)
    }

    private func statItem(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(AppTheme.primaryText)
            Text(label)
                .font(AppTheme.Typography.caption)
                .foregroundColor(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private var actionButtons: some View {
        HStack(spacing: 10) {
            profileActionButton(
                title: L10n.t(.editProfile, lang: languageSettings.current),
                systemImage: "pencil"
            ) {
                navigateToEditProfile = true
            }
            profileActionButton(
                title: L10n.raw("直播", "Live", lang: languageSettings.current),
                systemImage: "video.badge.waveform.fill"
            ) {
                navigateToLive = true
            }
            profileActionButton(
                title: L10n.t(.friends, lang: languageSettings.current),
                systemImage: "person.2.fill",
                badge: friendRequestUnread.unreadCount
            ) {
                navigateToFriends = true
            }
        }
        .padding(.horizontal, AppTheme.padding)
    }

    private var todayOverviewCard: some View {
        let snap = WidgetSharedStore.snapshot()
        return Button {
            // 概览本身可点进设置，便于发现 Widget 共享数据来源
            navigateToSettings = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.raw("今日概览", "Today's overview", lang: languageSettings.current))
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(AppTheme.primaryText)
                HStack(spacing: 16) {
                    overviewStat(
                        title: L10n.raw("未读", "Unread", lang: languageSettings.current),
                        value: "\(max(snap.unread, UIApplication.shared.applicationIconBadgeNumber))"
                    )
                    Divider().frame(height: 28)
                    overviewStat(
                        title: L10n.raw("亲密度", "Affinity", lang: languageSettings.current),
                        value: snap.affinityLevel > 0
                            ? "Lv.\(snap.affinityLevel)"
                            : L10n.raw("—", "—", lang: languageSettings.current)
                    )
                    if !snap.characterName.isEmpty {
                        Divider().frame(height: 28)
                        overviewStat(
                            title: L10n.raw("角色", "Character", lang: languageSettings.current),
                            value: snap.characterName
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            .shadow(
                color: AppTheme.cardShadow.color,
                radius: AppTheme.cardShadow.radius,
                x: AppTheme.cardShadow.x,
                y: AppTheme.cardShadow.y
            )
        }
        .buttonStyle(.plain)
    }

    private func overviewStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(AppTheme.primaryText)
                .lineLimit(1)
            Text(title)
                .font(AppTheme.Typography.caption2)
                .foregroundColor(AppTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func profileActionButton(
        title: String,
        systemImage: String,
        badge: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.red))
                }
            }
            .foregroundColor(AppTheme.primaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(.separator).opacity(0.25), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private var tabPicker: some View {
        HStack(spacing: 0) {
            ForEach(ProfileContentTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 8) {
                        Text(tab.title(lang: languageSettings.current))
                            .font(.system(size: 15, weight: selectedTab == tab ? .bold : .regular))
                            .foregroundColor(selectedTab == tab ? AppTheme.primaryText : AppTheme.secondaryText)
                        Rectangle()
                            .fill(selectedTab == tab ? themeColor : Color.clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, AppTheme.padding)
    }

    @ViewBuilder
    private var filterBars: some View {
        HStack(spacing: 10) {
            if selectedTab == .posts {
                filterMenu(
                    icon: visibilityFilter == .all ? "eye" : visibilityFilterIcon,
                    value: visibilityFilter.label(lang: languageSettings.current),
                    isActive: visibilityFilter != .all
                ) {
                    ForEach(MomentVisibilityFilter.allCases) { option in
                        Button {
                            visibilityFilter = option
                        } label: {
                            Label(
                                option.label(lang: languageSettings.current),
                                systemImage: visibilityFilter == option ? "checkmark" : ""
                            )
                        }
                    }
                }
            }

            filterMenu(
                icon: contentTypeIcon,
                value: contentTypeFilter.label(lang: languageSettings.current),
                isActive: contentTypeFilter != .all
            ) {
                ForEach(MomentContentTypeFilter.allCases) { option in
                    Button {
                        contentTypeFilter = option
                    } label: {
                        Label(
                            option.label(lang: languageSettings.current),
                            systemImage: contentTypeFilter == option ? "checkmark" : ""
                        )
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppTheme.padding)
    }

    private var visibilityFilterIcon: String {
        switch visibilityFilter {
        case .all: return "eye"
        case .public: return MomentVisibility.public.systemImage
        case .friends: return MomentVisibility.friends.systemImage
        case .private: return MomentVisibility.private.systemImage
        case .friendsExcept: return MomentVisibility.friendsExcept.systemImage
        }
    }

    private var contentTypeIcon: String {
        switch contentTypeFilter {
        case .all: return "square.grid.2x2"
        case .video: return "play.rectangle"
        case .image: return "photo"
        case .text: return "textformat"
        }
    }

    private func filterMenu<Content: View>(
        icon: String,
        value: String,
        isActive: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(isActive ? .white : AppTheme.primaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(isActive ? themeColor : AppTheme.cardBackground)
            )
            .overlay(
                Capsule().stroke(Color(.separator).opacity(isActive ? 0 : 0.3), lineWidth: 0.5)
            )
        }
    }

    @ViewBuilder
    private var contentGrid: some View {
        if momentsVM.isLoading && momentsVM.moments.isEmpty {
            ProgressView()
                .padding(.vertical, 40)
        } else if momentsVM.moments.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "play.rectangle.on.rectangle")
                    .font(.system(size: 42))
                    .foregroundColor(AppTheme.tertiaryText)
                Text(L10n.raw("暂无内容", "No content", lang: languageSettings.current))
                    .foregroundColor(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        } else {
            LazyVGrid(columns: gridColumns, spacing: 2) {
                ForEach(momentsVM.moments) { moment in
                    ProfileMomentGridCell(moment: moment, themeColor: themeColor, showPrivacyBadge: selectedTab == .posts)
                        .onTapGesture {
                            feedRoute = ProfileFeedRoute(
                                source: selectedTab.source,
                                listQuery: currentListQuery,
                                momentId: moment.id
                            )
                        }
                        .contextMenu {
                            if selectedTab == .posts {
                                Button {
                                    manageMoment = moment
                                } label: {
                                    Label(
                                        L10n.raw("管理", "Manage", lang: languageSettings.current),
                                        systemImage: "slider.horizontal.3"
                                    )
                                }
                                Button(role: .destructive) {
                                    deleteCandidate = moment
                                } label: {
                                    Label(
                                        L10n.raw("删除", "Delete", lang: languageSettings.current),
                                        systemImage: "trash"
                                    )
                                }
                            }
                        }
                        .onAppear {
                            if moment.id == momentsVM.moments.last?.id,
                               momentsVM.hasMorePages,
                               !momentsVM.isLoadingMore {
                                Task { await momentsVM.loadMoreMoments() }
                            }
                        }
                }
            }
            .padding(.horizontal, 2)

            if momentsVM.isLoadingMore {
                ProgressView()
                    .padding(.vertical, 16)
            }
        }
    }

    private var profileAvatarView: some View {
        PreviewableAvatar(urlString: authViewModel.currentUser?.avatar_url) {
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
                        ProgressView().tint(.white)
                    }
                } else {
                    LinearGradient(
                        gradient: Gradient(colors: [themeColor, themeColor.opacity(0.75)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay(
                        Text(authViewModel.currentUser?.displayName.prefix(1).uppercased() ?? "U")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                    )
                }
            }
            .frame(width: 92, height: 92)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 3))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        }
    }

    @MainActor
    private func loadCurrentTabMoments() async {
        momentsVM.setListSource(selectedTab.source)
        momentsVM.setListQuery(currentListQuery)
        await momentsVM.loadMomentsForCurrentSource()
        if selectedTab == .posts {
            if currentListQuery.hasActiveFilters {
                // 有筛选时单独拉一次无筛选 total，避免作品数随筛选项抖动
                do {
                    let resp = try await APIService.shared.getMyMomentsAsync(page: 1, limit: 1)
                    postsCount = resp.pagination.total
                } catch {
                    // 保留上次统计
                }
            } else {
                postsCount = momentsVM.totalItems > 0 ? momentsVM.totalItems : momentsVM.moments.count
            }
        }
    }

    @MainActor
    private func refreshAICredits() async {
        guard authViewModel.isAuthenticated else {
            aiCreditsText = L10n.raw("未登录", "Not logged in", lang: languageSettings.current)
            return
        }
        do {
            let status = try await APIService.shared.getAIBillingStatusAsync()
            let remainingFree = max(0, status.free_limit - status.used)
            let totalRemaining = status.credits + remainingFree
            aiCreditsText = "\(totalRemaining)"
        } catch {
            aiCreditsText = L10n.raw("获取失败", "Failed", lang: languageSettings.current)
        }
    }
}

private struct ProfileMomentGridCell: View {
    let moment: Moment
    let themeColor: Color
    var showPrivacyBadge: Bool = false
    @EnvironmentObject private var languageSettings: AppLanguageSettings

    var body: some View {
        GeometryReader { geo in
            let size = CGSize(width: geo.size.width, height: geo.size.width * 4 / 3)
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if moment.isTextOnlyPost {
                        textOnlyCover
                    } else if moment.needsVideoCoverPlaceholder {
                        videoPlaceholderCover
                    } else if let cover = moment.gridCoverURL, let url = URL(string: cover) {
                        SecureAsyncImage(url: url) { image in
                            image
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            Color.black.opacity(0.18)
                                .overlay(ProgressView().tint(.white.opacity(0.7)))
                        }
                    } else {
                        Color.black.opacity(0.25)
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipped()

                VStack {
                    if showPrivacyBadge {
                        HStack {
                            Image(systemName: moment.resolvedVisibility.systemImage)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(5)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                            Spacer()
                        }
                        .padding(6)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        if moment.video_url != nil {
                            Image(systemName: "play.fill")
                                .font(.caption2.bold())
                        }
                        if moment.gridMediaCount > 1 {
                            Image(systemName: "square.on.square")
                                .font(.caption2.bold())
                        }
                        Spacer()
                    }
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .padding(6)
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.black.opacity(0.08))
        }
        .aspectRatio(3 / 4, contentMode: .fit)
    }

    private var textOnlyCover: some View {
        ZStack {
            LinearGradient(
                colors: [themeColor.opacity(0.75), Color.black.opacity(0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(moment.content ?? "")
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .padding(8)
        }
    }

    private var videoPlaceholderCover: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black.opacity(0.55), Color.black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "play.circle.fill")
                .font(.system(size: 36))
                .foregroundColor(.white.opacity(0.9))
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
    @State private var pendingBackgroundCrop: UIImage?
    @State private var showChatBackgroundPicker = false
    @State private var chatBackgroundOpacity: Double = 0.18
    @State private var isLoading = false
    @State private var saveError: String?
    @State private var showSaveError = false
    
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
                            .previewableAvatar(urlString: avatarUrl)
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

                Text(L10n.raw("选图后可裁剪、缩放背景", "Crop and zoom after picking a photo", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(.secondary)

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
        .hidesMainTabBar()
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isLoading {
                    ProgressView()
                } else {
                    Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                        saveProfile()
                    }
                }
            }
        }
        .alert(
            L10n.raw("保存失败", "Save Failed", lang: languageSettings.current),
            isPresented: $showSaveError
        ) {
            Button(L10n.raw("好的", "OK", lang: languageSettings.current)) { saveError = nil }
        } message: {
            Text(saveError ?? L10n.raw("请稍后重试", "Please try again", lang: languageSettings.current))
        }
        .sheet(isPresented: $showImagePicker) {
            ImagePicker(selectedImages: Binding(
                get: { selectedAvatar.map { [$0] } ?? [] },
                set: { selectedAvatar = $0.first }
            ), maxSelection: 1)
        }
        .sheet(isPresented: $showChatBackgroundPicker) {
            ImagePicker(selectedImages: Binding(
                get: { [] },
                set: { images in
                    if let first = images.first {
                        pendingBackgroundCrop = first
                    }
                }
            ), maxSelection: 1)
        }
        .fullScreenCover(item: Binding(
            get: { pendingBackgroundCrop.map { IdentifiedUIImage(image: $0) } },
            set: { pendingBackgroundCrop = $0?.image }
        )) { item in
            AspectCropEditor(
                sourceImage: item.image,
                onCancel: { pendingBackgroundCrop = nil },
                onCrop: { cropped in
                    selectedChatBackground = cropped
                    pendingBackgroundCrop = nil
                }
            )
            .environmentObject(languageSettings)
        }
        .onAppear {
            nickname = authViewModel.currentUser?.nickname ?? ""
            themeColor = authViewModel.currentUser?.theme_color ?? "#07C160"
            chatBackgroundUrl = authViewModel.currentUser?.chat_background ?? ""
            chatBackgroundOpacity = authViewModel.currentUser?.chat_background_opacity ?? 0.18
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
            if let avatar = selectedAvatar {
                guard let imageData = avatar.jpegData(compressionQuality: 0.8) else {
                    saveError = L10n.raw("头像无法处理，请换一张", "Couldn't process avatar. Try another photo.", lang: languageSettings.current)
                    showSaveError = true
                    isLoading = false
                    return
                }
                print("📸 [Profile] 开始上传头像，图片大小: \(imageData.count) bytes")
                do {
                    let uploadResponse = try await APIService.shared.uploadAvatar(imageData: imageData).async()
                    avatarUrl = uploadResponse.url
                    print("📸 [Profile] ✅ 头像上传成功，新URL: \(avatarUrl ?? "nil")")
                } catch {
                    print("📸 [Profile] ❌ 头像上传失败: \(error.localizedDescription)")
                    saveError = L10n.raw("头像上传失败", "Avatar upload failed", lang: languageSettings.current)
                    showSaveError = true
                    isLoading = false
                    return
                }
            }

            // 上传聊天背景（真实上传，不让用户手填 URL）
            if let bg = selectedChatBackground {
                guard let bgData = bg.jpegData(compressionQuality: 0.85) else {
                    saveError = L10n.raw("背景图无法处理，请换一张", "Couldn't process background. Try another photo.", lang: languageSettings.current)
                    showSaveError = true
                    isLoading = false
                    return
                }
                do {
                    let upload = try await APIService.shared.uploadImageAsync(imageData: bgData)
                    backgroundUrl = upload.url
                } catch {
                    saveError = L10n.raw("聊天背景上传失败", "Background upload failed", lang: languageSettings.current)
                    showSaveError = true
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
                let shouldClearBackground = selectedChatBackground == nil && chatBackgroundUrl.isEmpty
                let response = try await APIService.shared.updateProfile(
                    nickname: nickname.isEmpty ? nil : nickname,
                    avatar_url: avatarUrl,
                    theme_color: themeColor,
                    chat_background: backgroundUrl,
                    chat_background_opacity: backgroundOpacity,
                    clearChatBackground: shouldClearBackground
                ).async()
                
                print("📸 [Profile] ✅ 资料更新成功")
                print("📸 [Profile] 返回的用户信息:")
                print("📸 [Profile]   - ID: \(response.user.id)")
                print("📸 [Profile]   - 昵称: \(response.user.nickname ?? "nil")")
                print("📸 [Profile]   - 头像URL: \(response.user.avatar_url ?? "nil")")
                print("📸 [Profile]   - 主题颜色: \(response.user.theme_color ?? "nil")")
                print("📸 [Profile]   - 聊天背景: \(response.user.chat_background ?? "nil")")
                
                print("📸 [Profile] 更新前的 currentUser 头像: \(authViewModel.currentUser?.avatar_url ?? "nil")")
                await MainActor.run {
                    LocalDataCache.shared.save(response.user, forKey: "current_user")
                    authViewModel.currentUser = response.user
                    selectedAvatar = nil
                    selectedChatBackground = nil
                    chatBackgroundUrl = response.user.chat_background ?? ""
                    isLoading = false
                    dismiss()
                }
                print("📸 [Profile] 更新后的 currentUser 头像: \(authViewModel.currentUser?.avatar_url ?? "nil")")
                print("📸 [Profile] 已清除 selectedAvatar")
            } catch {
                print("📸 [Profile] ❌ 资料更新失败: \(error.localizedDescription)")
                await MainActor.run {
                    saveError = L10n.raw("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)", lang: languageSettings.current)
                    showSaveError = true
                    isLoading = false
                }
            }
        }
    }
}

/// 供 fullScreenCover(item:) 使用的 UIImage 包装
private struct IdentifiedUIImage: Identifiable {
    let id = UUID()
    let image: UIImage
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
