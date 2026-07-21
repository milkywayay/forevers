import SwiftUI
import Combine

struct ChatListView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Binding var hideTabBar: Bool
    var isTabActive: Bool
    @StateObject private var viewModel = ChatListViewModel()
    @State private var showNewChat = false
    @State private var searchText = ""
    /// iOS16: 用 NavigationStack(path:) + navigationDestination(for:)
    @State private var path: [ChatSession] = []
    @State private var pendingSessionId: Int? = nil

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    init(
        hideTabBar: Binding<Bool> = .constant(false),
        isTabActive: Bool = true
    ) {
        self._hideTabBar = hideTabBar
        self.isTabActive = isTabActive
    }
    
    /// 根据搜索框过滤，并按置顶优先、时间排序
    private var filteredSessions: [ChatSession] {
        let text = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        var list = viewModel.sessions
        if !text.isEmpty {
            list = list.filter {
                $0.displayTitle.lowercased().contains(text)
                    || ($0.target_email?.lowercased().contains(text) == true)
            }
        }
        // 置顶在前（按置顶顺序），其余按最后消息时间倒序
        let pinned = viewModel.pinnedSessionIds.compactMap { id in list.first(where: { $0.id == id }) }
        let unpinned = list.filter { !viewModel.pinnedSessionIds.contains($0.id) }
            .sorted { (a, b) in
                let at = a.last_message_at ?? ""
                let bt = b.last_message_at ?? ""
                return at > bt
            }
        return pinned + unpinned
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if viewModel.isLoading && viewModel.sessions.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.sessions.isEmpty {
                    EmptyChatView(themeColor: themeColor, onStartNewChat: { showNewChat = true })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        chatSearchBar
                            .padding(.horizontal, AppTheme.spacingS)
                            .padding(.top, AppTheme.spacingXS)
                            .padding(.bottom, 10)

                        List {
                            ForEach(filteredSessions) { session in
                                Button {
                                    path.append(session)
                                } label: {
                                    ChatSessionRow(
                                        session: session,
                                        themeColor: themeColor,
                                        isPinned: viewModel.isPinned(session.id),
                                        isMuted: viewModel.isMuted(session.id)
                                    )
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(AppTheme.cardBackground)
                                .listRowInsets(EdgeInsets(top: 6, leading: AppTheme.padding, bottom: 6, trailing: AppTheme.padding))
                                .listRowSeparator(.visible)
                                .contextMenu {
                                    Button {
                                        viewModel.togglePin(sessionId: session.id)
                                    } label: {
                                        Label(
                                            viewModel.isPinned(session.id)
                                                ? L10n.raw("取消置顶", "Unpin", lang: languageSettings.current)
                                                : L10n.raw("置顶", "Pin", lang: languageSettings.current),
                                            systemImage: viewModel.isPinned(session.id) ? "pin.slash" : "pin"
                                        )
                                    }
                                    Button {
                                        viewModel.toggleMute(sessionId: session.id)
                                    } label: {
                                        Label(
                                            viewModel.isMuted(session.id)
                                                ? L10n.raw("取消免打扰", "Unmute", lang: languageSettings.current)
                                                : L10n.raw("免打扰", "Mute", lang: languageSettings.current),
                                            systemImage: viewModel.isMuted(session.id) ? "bell.fill" : "bell.slash"
                                        )
                                    }
                                }
                                .id("\(session.id)-\(session.unread_count ?? 0)-\(session.last_message ?? "")-\(session.last_message_at ?? "")-\(viewModel.isPinned(session.id))-\(viewModel.isMuted(session.id))")
                            }
                            .onDelete(perform: deleteSessions)
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(AppTheme.cardBackground)
                        .refreshable {
                            await viewModel.loadSessions()
                        }
                    }
                    .background(AppTheme.background)
                }
            }
            .background(AppTheme.background)
            .navigationTitle(L10n.t(.titleChats, lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ChatSession.self) { session in
                ChatDetailView(session: session)
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .hidesMainTabBar()
            }
            .syncTabBarVisibility(
                hideTabBar: $hideTabBar,
                isActive: isTabActive,
                isPushed: !path.isEmpty || showNewChat
            )
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink {
                        LiveFeedView()
                            .environmentObject(authViewModel)
                            .environmentObject(languageSettings)
                    } label: {
                        Image(systemName: "video.badge.waveform")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(themeColor)
                            .frame(width: 28, height: 28, alignment: .center)
                            .contentShape(Rectangle())
                    }
                    Button(action: { showNewChat = true }) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(themeColor)
                            .frame(width: 28, height: 28, alignment: .center)
                            .contentShape(Rectangle())
                    }
                }
            }
            .sheet(isPresented: $showNewChat) {
                NewChatView()
                    .onDisappear {
                        // 关闭时刷新会话列表
                        Task {
                            await viewModel.loadSessions()
                        }
                    }
            }
            .onAppear {
                Task {
                    await viewModel.loadSessions()
                    await openPendingDeepLinkIfNeeded()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AppDidBecomeActive"))) { _ in
                // 从后台回到前台时刷新会话列表，确保模拟器/真机在后台期间收到的新消息能显示
                Task {
                    await viewModel.loadSessions()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SessionUpdated"))) { _ in
                // 当会话更新时（如备注保存），刷新会话列表
                Task {
                    await viewModel.loadSessions()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("GroupRemoved"))) { notification in
                if let groupId = notification.userInfo?["groupId"] as? Int {
                    path.removeAll { $0.group_id == groupId }
                    Task { await viewModel.loadSessions() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("MessageSent"))) { notification in
                // 当发送消息时，实时更新会话列表的最后一条消息
                if let sessionId = notification.userInfo?["sessionId"] as? Int,
                   let lastMessage = notification.userInfo?["lastMessage"] as? String,
                   let lastMessageAt = notification.userInfo?["lastMessageAt"] as? String {
                    print("📋 [发送消息] sessionId=\(sessionId), 消息=\(lastMessage.prefix(20))")
                    
                    Task { @MainActor in
                        // 发送消息不增加未读数量，保持原有未读数量
                        let updated = viewModel.updateSessionLastMessage(
                            sessionId: sessionId,
                            lastMessage: lastMessage,
                            lastMessageAt: lastMessageAt,
                            incrementUnread: false
                        )
                        
                        // 如果会话不存在，刷新列表（新建的会话）
                        if !updated {
                            await viewModel.loadSessions()
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SessionOpened"))) { notification in
                // 当打开会话时，清除未读数量
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    print("📂 [打开会话] sessionId=\(sessionId)")
                    Task { @MainActor in
                        viewModel.clearUnreadCount(sessionId: sessionId)
                    }
                }
            }
            .onReceive(SocketService.shared.$receivedMessage.compactMap { $0 }) { message in
                // 实时更新会话列表的最后一条消息，无需重新加载整个列表
                let messageContent: String
                switch message.type {
                case .text:
                    messageContent = message.content
                case .image:
                    messageContent = L10n.mediaPlaceholder("image")
                case .video:
                    messageContent = L10n.mediaPlaceholder("video")
                case .audio:
                    messageContent = L10n.mediaPlaceholder("audio")
                case .file:
                    messageContent = L10n.mediaPlaceholder("file")
                case .location:
                    messageContent = L10n.mediaPlaceholder("location")
                case .sticker:
                    messageContent = L10n.mediaPlaceholder("sticker")
                }
                
                // 判断是否需要增加未读数量
                let currentUserId = CurrentUserManager.shared.currentUserId
                let currentSessionId = CurrentSessionManager.shared.currentSessionId
                let isCurrentUserMessage = currentUserId != nil && message.sender_id == currentUserId
                let isCurrentSession = currentSessionId == message.session_id
                
                // 决定是否增加未读数量
                // 只有当消息不是当前用户发送的，且不在当前会话时，才增加未读
                let shouldIncrementUnread = !isCurrentUserMessage && !isCurrentSession
                
                // 关键日志：接收消息和未读提醒
                print("📩 [收到消息] sessionId=\(message.session_id), from=\(message.sender_id), 当前会话=\(currentSessionId ?? -1), 增加未读=\(shouldIncrementUnread)")
                
                // 在主线程上更新会话的最后一条消息、时间和未读数量
                Task { @MainActor in
                    let updated = viewModel.updateSessionLastMessage(
                        sessionId: message.session_id,
                        lastMessage: messageContent,
                        lastMessageAt: message.created_at,
                        incrementUnread: shouldIncrementUnread
                    )
                    
                    // 如果会话不存在且消息是发给当前用户的，可能是新会话，刷新列表
                    if !updated && !isCurrentUserMessage {
                        print("🔄 [新会话] 会话不存在，刷新列表获取新会话")
                        await viewModel.loadSessions()
                    }
                    
                    // 如果通知要求打开这个会话，则打开
                    if let pendingId = pendingSessionId, pendingId == message.session_id {
                        if let session = viewModel.sessions.first(where: { $0.id == pendingId }) {
                            path.append(session)
                            pendingSessionId = nil
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenChatSession"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    // 先刷新会话列表，然后打开
                    pendingSessionId = sessionId
                    Task {
                        await viewModel.loadSessions()
                        if let session = viewModel.sessions.first(where: { $0.id == sessionId }) {
                            path.append(session)
                            pendingSessionId = nil
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSessionFromPush"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    let chatType = notification.userInfo?["chatType"] as? String
                        ?? notification.userInfo?["chat_type"] as? String
                    PendingDeepLinkStore.store(sessionId: sessionId, chatType: chatType)
                    // AI sessions live on another tab — skip if known AI type.
                    if PendingDeepLinkStore.isAIChatType { return }
                    Task { await openPendingDeepLinkIfNeeded() }
                } else {
                    Task { await openPendingDeepLinkIfNeeded() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ReplyToMessage"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    pendingSessionId = sessionId
                    Task {
                        await viewModel.loadSessions()
                        if let session = viewModel.sessions.first(where: { $0.id == sessionId }) {
                            path.append(session)
                            pendingSessionId = nil
                        }
                    }
                }
            }
        }
    }

    private var chatSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)

            TextField(
                L10n.raw("搜索会话", "Search chats", lang: languageSettings.current),
                text: $searchText
            )
            .font(AppTheme.Typography.callout)
            .foregroundStyle(AppTheme.primaryText)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(AppTheme.tertiaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.raw("清除搜索", "Clear search", lang: languageSettings.current))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color(.separator).opacity(0.28), lineWidth: 0.5)
        }
    }
    
    private func deleteSessions(at offsets: IndexSet) {
        for index in offsets {
            let session = filteredSessions[index]
            Task {
                await viewModel.deleteSession(session.id)
            }
        }
    }

    /// Consume pending push deep link for real/group chats.
    @MainActor
    private func openPendingDeepLinkIfNeeded() async {
        guard let pendingId = PendingDeepLinkStore.pendingSessionId else { return }
        if PendingDeepLinkStore.isAIChatType { return }
        await viewModel.loadSessions()
        if let session = viewModel.sessions.first(where: { $0.id == pendingId }) {
            if !path.contains(where: { $0.id == pendingId }) {
                path.append(session)
            }
            PendingDeepLinkStore.clear()
            pendingSessionId = nil
        } else {
            // Keep pending for a later refresh; also try local pendingSessionId path.
            pendingSessionId = pendingId
        }
    }
}

struct ChatSessionRow: View {
    let session: ChatSession
    let themeColor: Color
    var isPinned: Bool = false
    var isMuted: Bool = false
    /// AI 列表可隐藏类型标签，视觉上更接近好友聊天
    var showTypeBadge: Bool = true
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    var body: some View {
        HStack(spacing: AppTheme.spacingS) {
            // 置顶图钉（仅置顶时显示）
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 12))
                    .foregroundColor(themeColor)
            }
            
            // 头像（微信/QQ 风格圆角，可点预览）
            PreviewableAvatar(urlString: session.displayAvatar, activation: .longPress) {
                ZStack {
                    if let avatar = session.displayAvatar, !avatar.isEmpty, let url = URL(string: avatar) {
                        SecureAsyncImage(url: url) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            defaultAvatar
                        }
                    } else {
                        defaultAvatar
                    }
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                        .stroke(Color(.separator).opacity(0.25), lineWidth: 0.5)
                )
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(session.displayTitle)
                        .font(AppTheme.Typography.headline)
                        .foregroundColor(AppTheme.primaryText)

                    if showTypeBadge, let icon = session.typeBadgeIcon, let label = session.typeBadgeLabel {
                        HStack(spacing: 3) {
                            Image(systemName: icon)
                                .font(.system(size: 10, weight: .semibold))
                            Text(label)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(themeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(themeColor.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    
                    Spacer()
                    
                    if let lastMessageAt = session.last_message_at {
                        Text(formatTime(lastMessageAt))
                            .font(AppTheme.Typography.footnote)
                            .foregroundColor(AppTheme.secondaryText)
                    }
                }
                
                HStack(alignment: .center) {
                    if let lastMessage = session.last_message {
                        Text(lastMessage)
                            .font(AppTheme.Typography.callout)
                            .foregroundColor(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 4) {
                        if isMuted {
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 12))
                                .foregroundColor(AppTheme.secondaryText)
                        }
                        if let unreadCount = session.unread_count, unreadCount > 0 {
                            Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                                .font(AppTheme.Typography.caption2)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(isMuted ? AppTheme.secondaryText : AppTheme.unreadBadge)
                                .clipShape(Capsule())
                                .minimumScaleFactor(0.7)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
    
    private var defaultAvatar: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                themeColor,
                themeColor.opacity(0.7)
            ]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            Text(session.displayTitle.prefix(1).uppercased())
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
        )
    }
    
    private func formatTime(_ timeString: String) -> String {
        DateParsing.chatListTimeLabel(
            from: timeString,
            langIsEnglish: L10n.effectiveLanguage(from: languageSettings.current) == .en
        )
    }
}

struct EmptyChatView: View {
    @EnvironmentObject var languageSettings: AppLanguageSettings
    var themeColor: Color = AppTheme.accentGreen
    var onStartNewChat: (() -> Void)? = nil
    var title: String? = nil
    var subtitle: String? = nil
    var actionTitle: String? = nil
    
    var body: some View {
        VStack(spacing: AppTheme.spacingXL) {
            ZStack {
                Circle()
                    .fill(themeColor.opacity(0.08))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "message.and.waveform.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [themeColor, themeColor.opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            
            VStack(spacing: AppTheme.spacingXS) {
                Text(title ?? L10n.raw("开启一段奇妙对话", "Start a conversation", lang: languageSettings.current))
                    .font(AppTheme.Typography.title3)
                    .foregroundColor(AppTheme.primaryText)
                
                Text(subtitle ?? L10n.raw("在这里与好友畅聊", "Chat with friends here", lang: languageSettings.current))
                    .font(AppTheme.Typography.subheadline)
                    .foregroundColor(AppTheme.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 40)
            
            if let onStart = onStartNewChat {
                Button(action: onStart) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                        Text(actionTitle ?? L10n.raw("开始新对话", "New chat", lang: languageSettings.current))
                    }
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                            .fill(themeColor)
                    )
                    .shadow(color: themeColor.opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .padding(.bottom, 50)
    }
}

#Preview {
    ChatListView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
