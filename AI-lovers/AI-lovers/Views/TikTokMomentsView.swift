import SwiftUI
import Combine

private enum TikTokFeedItem: Identifiable {
    case live(LiveRoom)
    case moment(Moment)

    var id: String {
        switch self {
        case .live(let r): return "live-\(r.id)"
        case .moment(let m): return "moment-\(m.id)"
        }
    }
}

struct TikTokMomentsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @StateObject private var viewModel = MomentsViewModel()

    var source: MomentsListSource = .user(userId: -1)
    var listQuery: MomentsListQuery = MomentsListQuery()
    var initialMomentId: Int? = nil
    /// 发布入口已迁到「我」页；动态流默认不再显示发布按钮
    var showPostButton: Bool = false
    /// 主 Tab 动态流注入直播；个人主页浏览时关闭
    var includeLiveRooms: Bool = true

    @State private var currentIndex = 0
    @State private var muted = true
    @State private var danmakuEnabled = true
    @State private var showPostMoment = false
    @State private var didApplyInitialIndex = false
    @State private var manageMoment: Moment? = nil
    @State private var liveRooms: [LiveRoom] = []
    @State private var openLiveRoom: LiveRoom? = nil

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    private var feedItems: [TikTokFeedItem] {
        let lives = includeLiveRooms ? liveRooms.map { TikTokFeedItem.live($0) } : []
        let moments = viewModel.moments.map { TikTokFeedItem.moment($0) }
        return lives + moments
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if viewModel.isLoading && feedItems.isEmpty {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else if feedItems.isEmpty {
                emptyState
            } else {
                GeometryReader { geo in
                    TabView(selection: $currentIndex) {
                        ForEach(Array(feedItems.enumerated()), id: \.element.id) { index, item in
                            Group {
                                switch item {
                                case .live(let room):
                                    LiveFeedCard(room: room, themeColor: themeColor) {
                                        openLiveRoom = room
                                    }
                                case .moment(let moment):
                                    TikTokMomentPage(
                                        moment: moment,
                                        isActive: currentIndex == index,
                                        comments: viewModel.comments(for: moment.id),
                                        muted: muted,
                                        danmakuEnabled: danmakuEnabled,
                                        themeColor: themeColor,
                                        userId: viewModel.currentUserId,
                                        onToggleMute: { muted.toggle() },
                                        onToggleDanmaku: { danmakuEnabled.toggle() },
                                        onToggleLike: {
                                            Task { await viewModel.toggleLike(momentId: moment.id) }
                                        },
                                        onSendDanmaku: { text in
                                            await viewModel.postComment(momentId: moment.id, content: text)
                                        },
                                        onManage: moment.user_id == viewModel.currentUserId
                                            ? { manageMoment = moment }
                                            : nil
                                    )
                                }
                            }
                            .rotationEffect(.degrees(-90))
                            .frame(width: geo.size.width, height: geo.size.height)
                            .tag(index)
                        }
                    }
                    .frame(width: geo.size.height, height: geo.size.width)
                    .rotationEffect(.degrees(90), anchor: .topLeading)
                    .offset(x: geo.size.width)
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: currentIndex) { index in
                        guard feedItems.indices.contains(index) else { return }
                        if case .moment(let moment) = feedItems[index] {
                            Task {
                                await viewModel.loadComments(momentId: moment.id)
                                let momentCount = viewModel.moments.count
                                let liveCount = includeLiveRooms ? liveRooms.count : 0
                                if index == liveCount + momentCount - 1 {
                                    await viewModel.loadMoreMoments()
                                }
                            }
                        }
                    }
                    .onChange(of: feedItems.count) { _ in
                        applyInitialIndexIfNeeded()
                        if currentIndex >= feedItems.count {
                            currentIndex = max(0, feedItems.count - 1)
                        }
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if let err = viewModel.errorMessage, !err.isEmpty {
                Text(err)
                    .font(.footnote)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.red.opacity(0.85))
                    .clipShape(Capsule())
                    .padding(.top, 56)
                    .onTapGesture { viewModel.errorMessage = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.errorMessage)
        .sheet(isPresented: $showPostMoment) {
            PostMomentView(viewModel: viewModel)
                .environmentObject(languageSettings)
                .environmentObject(friendsViewModel)
        }
        .sheet(item: $manageMoment) { moment in
            MomentManageSheet(
                moment: moment,
                friendsViewModel: friendsViewModel,
                momentsViewModel: viewModel,
                onDeleted: {
                    if currentIndex >= feedItems.count {
                        currentIndex = max(0, feedItems.count - 1)
                    }
                }
            )
            .environmentObject(languageSettings)
        }
        .fullScreenCover(item: $openLiveRoom) { room in
            LiveAudienceView(room: room)
                .environmentObject(languageSettings)
                .environmentObject(authViewModel)
        }
        .onReceive(SocketService.shared.$liveStartedEvent.compactMap { $0 }) { room in
            guard includeLiveRooms else { return }
            if !liveRooms.contains(where: { $0.id == room.id }) {
                liveRooms.insert(room, at: 0)
            }
        }
        .onReceive(SocketService.shared.$liveEndedEvent.compactMap { $0 }) { event in
            liveRooms.removeAll { $0.id == event.id }
            if openLiveRoom?.id == event.id {
                openLiveRoom = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenLiveInMoments"))) { note in
            guard includeLiveRooms, let liveId = note.userInfo?["liveId"] as? Int else { return }
            Task { await openLiveById(liveId) }
        }
        .task {
            viewModel.setListSource(source)
            viewModel.setListQuery(listQuery)
            async let momentsLoad: Void = viewModel.loadMomentsForCurrentSource()
            async let livesLoad: Void = loadLives()
            _ = await (momentsLoad, livesLoad)
            applyInitialIndexIfNeeded()
            if case .moment(let first) = feedItems.first {
                await viewModel.loadComments(momentId: first.id)
            }
        }
    }

    private func loadLives() async {
        guard includeLiveRooms else {
            liveRooms = []
            return
        }
        do {
            liveRooms = try await APIService.shared.getLiveFeedAsync().rooms
        } catch {
            liveRooms = []
        }
    }

    private func openLiveById(_ liveId: Int) async {
        if let existing = liveRooms.first(where: { $0.id == liveId }) {
            openLiveRoom = existing
            return
        }
        do {
            let room = try await APIService.shared.getLiveRoomAsync(roomId: liveId).room
            openLiveRoom = room
        } catch {
            viewModel.errorMessage = L10n.err("打开直播失败：", "Open live failed: ", error: error)
        }
    }

    private func applyInitialIndexIfNeeded() {
        guard !didApplyInitialIndex, let targetId = initialMomentId else { return }
        if let index = feedItems.firstIndex(where: {
            if case .moment(let m) = $0 { return m.id == targetId }
            return false
        }) {
            currentIndex = index
            didApplyInitialIndex = true
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Text(L10n.raw("暂无动态", "No moments yet", lang: languageSettings.current))
                .font(AppTheme.Typography.title3)
                .foregroundColor(.white)
            Text(L10n.raw("去「我」页右上角发布", "Post from Me tab (top right)", lang: languageSettings.current))
                .font(AppTheme.Typography.subheadline)
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }
}

private struct LiveFeedCard: View {
    let room: LiveRoom
    let themeColor: Color
    var onEnter: () -> Void
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [themeColor.opacity(0.9), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                Text("LIVE")
                    .font(.system(size: 14, weight: .black))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.red))

                Text(room.title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Text("@\(room.host_nickname ?? L10n.userFallback)")
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.9))

                Text(L10n.raw("\(room.viewer_count ?? 0) 人在看", "\(room.viewer_count ?? 0) watching", lang: languageSettings.current))
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.7))

                Button(action: onEnter) {
                    Text(L10n.raw("进入直播间", "Enter live", lang: languageSettings.current))
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
    }
}

private struct TikTokMomentPage: View {
    let moment: Moment
    let isActive: Bool
    let comments: [MomentComment]
    let muted: Bool
    let danmakuEnabled: Bool
    let themeColor: Color
    let userId: Int
    let onToggleMute: () -> Void
    let onToggleDanmaku: () -> Void
    let onToggleLike: () -> Void
    let onSendDanmaku: (String) async -> Bool
    var onManage: (() -> Void)? = nil

    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @EnvironmentObject private var authViewModel: AuthViewModel
    @EnvironmentObject private var friendsViewModel: FriendsViewModel

    @State private var input = ""
    @State private var showComments = false
    @State private var showAuthorProfile = false
    @State private var isFavorited = false
    @State private var mediaIndex = 0
    @State private var sharePayload: MomentSharePayload? = nil

    private var slides: [MomentMediaSlide] {
        moment.mediaSlides
    }

    private var currentSlideIsVideo: Bool {
        guard slides.indices.contains(mediaIndex) else { return false }
        return slides[mediaIndex].isVideo
    }

    private var isOwner: Bool {
        moment.user_id == userId
    }

    private var commentTexts: [String] {
        comments.map { "\($0.nickname ?? L10n.userFallback): \($0.content)" }
    }

    var body: some View {
        ZStack {
            if slides.isEmpty {
                textOnlyBackground
            } else {
                MomentMediaCarousel(
                    slides: slides,
                    isActive: isActive,
                    isMuted: muted,
                    currentIndex: $mediaIndex
                )
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.65)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            DanmakuOverlay(texts: commentTexts, enabled: danmakuEnabled && isActive)

            VStack {
                HStack {
                    Text(L10n.appName(lang: languageSettings.current))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    if isOwner, let onManage {
                        circleButton(systemName: "ellipsis", action: onManage)
                    }
                    circleButton(
                        systemName: danmakuEnabled
                            ? "bubble.left.and.bubble.right.fill"
                            : "bubble.left.and.bubble.right",
                        action: onToggleDanmaku
                    )
                    if currentSlideIsVideo {
                        circleButton(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill", action: onToggleMute)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("@\(moment.nickname ?? L10n.userFallback)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)

                        if isOwner {
                            HStack(spacing: 4) {
                                Image(systemName: moment.resolvedVisibility.systemImage)
                                Text(moment.visibilityBadge(lang: languageSettings.current))
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.35))
                            .clipShape(Capsule())
                        }

                        if let content = moment.content, !content.isEmpty {
                            Text(content)
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                                .lineLimit(3)
                        }

                        if let location = moment.location, !location.isEmpty {
                            if let payload = ParsedLocationPayload.parse(location) {
                                LocationMessageCard(payload: payload, compact: true)
                                    .environmentObject(languageSettings)
                            } else {
                                Label(location, systemImage: "location.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(.white)
                            }
                        }

                        HStack(spacing: 8) {
                            TextField(
                                L10n.raw("发条弹幕…", "Add a comment…", lang: languageSettings.current),
                                text: $input
                            )
                                .textFieldStyle(.plain)
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Capsule())

                            Button {
                                let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !text.isEmpty else { return }
                                Task {
                                    let ok = await onSendDanmaku(text)
                                    if ok { input = "" }
                                }
                            } label: {
                                Image(systemName: "paperplane.fill")
                                    .foregroundColor(.white)
                            }
                            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }

                    VStack(spacing: 14) {
                        Button {
                            if moment.user_id != userId {
                                showAuthorProfile = true
                            }
                        } label: {
                            avatarView
                        }
                        .buttonStyle(.plain)
                        .disabled(moment.user_id == userId)

                        sideAction(
                            systemName: moment.is_liked == true ? "heart.fill" : "heart",
                            label: "\(moment.like_count ?? 0)",
                            tint: moment.is_liked == true ? .red : .white,
                            action: onToggleLike
                        )
                        sideAction(
                            systemName: isFavorited ? "bookmark.fill" : "bookmark",
                            label: L10n.raw("收藏", "Save", lang: languageSettings.current),
                            tint: isFavorited ? themeColor : .white
                        ) {
                            MomentFavoritesStore.toggle(moment.id, userId: userId)
                            isFavorited.toggle()
                        }
                        sideAction(
                            systemName: "bubble.right.fill",
                            label: "\(moment.comment_count ?? 0)",
                            tint: .white
                        ) {
                            showComments = true
                        }
                        sideAction(systemName: "square.and.arrow.up", label: L10n.raw("分享", "Share", lang: languageSettings.current), tint: .white) {
                            sharePayload = MomentSharePayload(moment: moment, quotedComment: nil)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .onAppear {
            isFavorited = MomentFavoritesStore.isFavorited(moment.id, userId: userId)
        }
        .onChange(of: isActive) { active in
            if !active { mediaIndex = 0 }
        }
        .sheet(isPresented: $showComments) {
            TikTokCommentsSheet(
                comments: comments,
                themeColor: themeColor,
                currentUserId: userId,
                onSend: onSendDanmaku,
                onShareComment: { comment in
                    showComments = false
                    sharePayload = MomentSharePayload(moment: moment, quotedComment: comment)
                }
            )
            .environmentObject(authViewModel)
            .environmentObject(languageSettings)
        }
        .sheet(item: $sharePayload) { payload in
            MomentShareToFriendsSheet(payload: payload)
                .environmentObject(languageSettings)
        }
        .sheet(isPresented: $showAuthorProfile) {
            OtherUserProfileSheet(userId: moment.user_id)
                .environmentObject(authViewModel)
                .environmentObject(languageSettings)
                .environmentObject(friendsViewModel)
        }
    }

    private var textOnlyBackground: some View {
        ZStack {
            LinearGradient(
                colors: [themeColor.opacity(0.85), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if let content = moment.content, !content.isEmpty {
                Text(content)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .lineLimit(8)
            }
        }
    }

    @ViewBuilder
    private var avatarView: some View {
        ZStack(alignment: .bottom) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            themeColor.opacity(0.95),
                            Color.white.opacity(0.95),
                            Color.pink.opacity(0.85)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 52, height: 52)
                .shadow(color: .black.opacity(0.35), radius: 5, y: 2)

            Group {
                if let avatar = moment.avatar_url, let url = URL(string: avatar) {
                    SecureAsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Circle().fill(Color.gray.opacity(0.45))
                    }
                } else {
                    Circle().fill(Color.gray.opacity(0.45))
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
            .padding(.bottom, 4)

            if moment.user_id != userId {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .black))
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(themeColor)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    .offset(y: 7)
            }
        }
        .frame(width: 56, height: 62)
    }

    private func circleButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func sideAction(
        systemName: String,
        label: String,
        tint: Color,
        action: @escaping () -> Void = {}
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemName)
                    .font(.system(size: 24))
                    .foregroundColor(tint)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundColor(.white)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct TikTokCommentsSheet: View {
    let comments: [MomentComment]
    let themeColor: Color
    let currentUserId: Int
    let onSend: (String) async -> Bool
    var onShareComment: ((MomentComment) -> Void)? = nil

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) private var dismiss
    @FocusState private var inputFocused: Bool
    @State private var input = ""

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 36, height: 4)
                .padding(.top, 8)

            HStack {
                Text(headerTitle)
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(AppTheme.primaryText)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(AppTheme.tertiaryText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()

            Group {
                if comments.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 44))
                            .foregroundColor(AppTheme.tertiaryText)
                        Text(L10n.raw("暂无评论", "No comments yet", lang: languageSettings.current))
                            .font(AppTheme.Typography.headline)
                            .foregroundColor(AppTheme.secondaryText)
                        Text(L10n.raw("来发表第一条评论吧", "Be the first to comment", lang: languageSettings.current))
                            .font(AppTheme.Typography.subheadline)
                            .foregroundColor(AppTheme.tertiaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 40)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(comments) { comment in
                                CommentRow(
                                    comment: comment,
                                    currentUserId: currentUserId,
                                    onReply: { },
                                    onLongPress: { }
                                )
                                .padding(.horizontal, AppTheme.spacingS)
                                .padding(.vertical, 6)
                                .contextMenu {
                                    if let onShareComment {
                                        Button {
                                            onShareComment(comment)
                                        } label: {
                                            Label(
                                                L10n.raw("引用并分享", "Quote & Share", lang: languageSettings.current),
                                                systemImage: "square.and.arrow.up"
                                            )
                                        }
                                    }
                                }

                                if comment.id != comments.last?.id {
                                    Divider()
                                        .padding(.leading, 52)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .background(AppTheme.secondaryBackground)

            Divider()

            HStack(spacing: 10) {
                TextField(
                    L10n.raw("写评论…", "Write a comment…", lang: languageSettings.current),
                    text: $input
                )
                .focused($inputFocused)
                .font(AppTheme.Typography.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.cornerRadiusXL, style: .continuous)
                        .fill(AppTheme.tertiaryBackground)
                )

                Button {
                    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    Task {
                        let ok = await onSend(text)
                        if ok {
                            input = ""
                            inputFocused = false
                        }
                    }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      ? AppTheme.tertiaryText.opacity(0.35)
                                      : themeColor)
                        )
                }
                .buttonStyle(.plain)
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, AppTheme.padding)
            .padding(.vertical, 12)
            .background(AppTheme.cardBackground)
        }
        .background(AppTheme.secondaryBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private var headerTitle: String {
        if comments.isEmpty {
            return L10n.raw("评论", "Comments", lang: languageSettings.current)
        }
        return L10n.raw("评论 \(comments.count)", "Comments \(comments.count)", lang: languageSettings.current)
    }
}

#Preview {
    TikTokMomentsView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
