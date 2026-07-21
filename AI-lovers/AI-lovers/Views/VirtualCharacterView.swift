import SwiftUI
import Combine

struct VirtualCharacterView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Binding var hideTabBar: Bool
    var isTabActive: Bool
    @StateObject private var characterViewModel = VirtualCharacterViewModel()
    @StateObject private var sessionsViewModel = AIChatSessionsViewModel()
    @State private var showCreateOptions = false
    @State private var showCreateCharacter = false
    @State private var showCreateContinue = false
    @State private var showCharacterPicker = false
    @State private var sessionErrorMessage: String?
    @State private var characterToDelete: VirtualCharacter?
    @State private var characterToEdit: VirtualCharacter?
    @State private var searchText = ""
    @State private var path: [ChatSession] = []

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

    private var filteredSessions: [ChatSession] {
        let text = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        var list = sessionsViewModel.sessions
        if !text.isEmpty {
            list = list.filter { $0.displayTitle.lowercased().contains(text) }
        }
        let pinned = sessionsViewModel.pinnedSessionIds.compactMap { id in list.first(where: { $0.id == id }) }
        let unpinned = list.filter { !sessionsViewModel.pinnedSessionIds.contains($0.id) }
            .sorted { ($0.last_message_at ?? "") > ($1.last_message_at ?? "") }
        return pinned + unpinned
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if (sessionsViewModel.isLoading && sessionsViewModel.sessions.isEmpty)
                    && (characterViewModel.isLoading && characterViewModel.characters.isEmpty) {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if sessionsViewModel.sessions.isEmpty {
                    recommendedCharactersContent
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
                                        isPinned: sessionsViewModel.isPinned(session.id),
                                        isMuted: sessionsViewModel.isMuted(session.id),
                                        showTypeBadge: false
                                    )
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(AppTheme.cardBackground)
                                .listRowInsets(EdgeInsets(top: 6, leading: AppTheme.padding, bottom: 6, trailing: AppTheme.padding))
                                .listRowSeparator(.visible)
                                .contextMenu {
                                    Button {
                                        sessionsViewModel.togglePin(sessionId: session.id)
                                    } label: {
                                        Label(
                                            sessionsViewModel.isPinned(session.id)
                                                ? L10n.raw("取消置顶", "Unpin", lang: languageSettings.current)
                                                : L10n.raw("置顶", "Pin", lang: languageSettings.current),
                                            systemImage: sessionsViewModel.isPinned(session.id) ? "pin.slash" : "pin"
                                        )
                                    }
                                    Button {
                                        sessionsViewModel.toggleMute(sessionId: session.id)
                                    } label: {
                                        Label(
                                            sessionsViewModel.isMuted(session.id)
                                                ? L10n.raw("取消免打扰", "Unmute", lang: languageSettings.current)
                                                : L10n.raw("免打扰", "Mute", lang: languageSettings.current),
                                            systemImage: sessionsViewModel.isMuted(session.id) ? "bell.fill" : "bell.slash"
                                        )
                                    }
                                }
                                .id("\(session.id)-\(session.unread_count ?? 0)-\(session.last_message ?? "")-\(session.last_message_at ?? "")-\(sessionsViewModel.isPinned(session.id))-\(sessionsViewModel.isMuted(session.id))")
                            }
                            .onDelete(perform: deleteSessions)
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(AppTheme.cardBackground)
                        .refreshable {
                            await sessionsViewModel.loadSessions()
                            await characterViewModel.loadCharacters()
                        }
                    }
                    .background(AppTheme.background)
                }
            }
            .background(AppTheme.background)
            .navigationTitle(L10n.t(.titleAI, lang: languageSettings.current))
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
                isPushed: !path.isEmpty
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showCreateOptions = true }) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(themeColor)
                            .frame(width: 28, height: 28, alignment: .center)
                            .contentShape(Rectangle())
                    }
                }
            }
            .confirmationDialog(
                L10n.raw("开始新对话", "New chat", lang: languageSettings.current),
                isPresented: $showCreateOptions,
                titleVisibility: .visible
            ) {
                Button(L10n.raw("选择虚拟角色", "Choose character", lang: languageSettings.current)) {
                    showCharacterPicker = true
                }
                Button(L10n.raw("创建虚拟角色", "Create character", lang: languageSettings.current)) {
                    showCreateCharacter = true
                }
                Button(L10n.raw("创建续聊（模仿好友）", "Continue chat (imitate friend)", lang: languageSettings.current)) {
                    showCreateContinue = true
                }
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
            }
            .sheet(isPresented: $showCreateCharacter) {
                CreateCharacterView(themeColor: themeColor)
                    .onDisappear {
                        Task {
                            await characterViewModel.loadCharacters()
                            await sessionsViewModel.loadSessions()
                        }
                    }
            }
            .sheet(isPresented: $showCreateContinue) {
                CreateAIContinueSessionView { session in
                    path.append(session)
                    sessionsViewModel.upsert(session)
                }
            }
            .sheet(isPresented: $showCharacterPicker) {
                AICharacterPickerSheet(
                    characters: characterViewModel.characters,
                    themeColor: themeColor,
                    isLoading: characterViewModel.isLoading,
                    onSelect: { character in
                        showCharacterPicker = false
                        Task { await openSession(for: character) }
                    },
                    onDelete: { character in
                        characterToDelete = character
                    },
                    onEdit: { character in
                        characterToEdit = character
                    },
                    onCreate: {
                        showCharacterPicker = false
                        showCreateCharacter = true
                    }
                )
                .environmentObject(languageSettings)
                .onAppear {
                    Task { await characterViewModel.loadCharacters() }
                }
            }
            .sheet(item: $characterToEdit) { character in
                EditVirtualCharacterView(
                    characterId: character.id,
                    initialName: character.name,
                    initialPersonality: character.personality ?? "",
                    initialBackground: character.background_story ?? "",
                    initialAvatarURL: character.avatar_url ?? "",
                    themeColor: themeColor
                ) { _ in
                    Task { await characterViewModel.loadCharacters() }
                }
                .environmentObject(languageSettings)
            }
            .onAppear {
                Task {
                    await sessionsViewModel.loadSessions()
                    await characterViewModel.loadCharacters()
                    await openPendingDeepLinkIfNeeded()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AppDidBecomeActive"))) { _ in
                Task { await sessionsViewModel.loadSessions() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSessionFromPush"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    let chatType = notification.userInfo?["chatType"] as? String
                        ?? notification.userInfo?["chat_type"] as? String
                    PendingDeepLinkStore.store(sessionId: sessionId, chatType: chatType)
                }
                // Only consume when this is (or might be) an AI session.
                let maybeAI = PendingDeepLinkStore.isAIChatType || PendingDeepLinkStore.pendingChatType == nil
                guard maybeAI else { return }
                Task { await openPendingDeepLinkIfNeeded() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SessionUpdated"))) { _ in
                Task { await sessionsViewModel.loadSessions() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("MessageSent"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int,
                   let lastMessage = notification.userInfo?["lastMessage"] as? String,
                   let lastMessageAt = notification.userInfo?["lastMessageAt"] as? String {
                    Task { @MainActor in
                        let updated = sessionsViewModel.updateSessionLastMessage(
                            sessionId: sessionId,
                            lastMessage: lastMessage,
                            lastMessageAt: lastMessageAt,
                            incrementUnread: false
                        )
                        if !updated {
                            await sessionsViewModel.loadSessions()
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SessionOpened"))) { notification in
                if let sessionId = notification.userInfo?["sessionId"] as? Int {
                    Task { @MainActor in
                        sessionsViewModel.clearUnreadCount(sessionId: sessionId)
                    }
                }
            }
            .onReceive(SocketService.shared.$receivedMessage.compactMap { $0 }) { message in
                let messageContent: String
                switch message.type {
                case .text: messageContent = message.content
                case .image: messageContent = L10n.mediaPlaceholder("image")
                case .video: messageContent = L10n.mediaPlaceholder("video")
                case .audio: messageContent = L10n.mediaPlaceholder("audio")
                case .file: messageContent = L10n.mediaPlaceholder("file")
                case .location: messageContent = L10n.mediaPlaceholder("location")
                case .sticker: messageContent = L10n.mediaPlaceholder("sticker")
                }

                let currentUserId = CurrentUserManager.shared.currentUserId
                let currentSessionId = CurrentSessionManager.shared.currentSessionId
                let isCurrentUserMessage = currentUserId != nil && message.sender_id == currentUserId
                let isCurrentSession = currentSessionId == message.session_id
                let shouldIncrementUnread = !isCurrentUserMessage && !isCurrentSession

                Task { @MainActor in
                    let updated = sessionsViewModel.updateSessionLastMessage(
                        sessionId: message.session_id,
                        lastMessage: messageContent,
                        lastMessageAt: message.created_at,
                        incrementUnread: shouldIncrementUnread
                    )
                    if !updated && !isCurrentUserMessage {
                        await sessionsViewModel.loadSessions()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenCreateCharacter"))) { _ in
                showCreateCharacter = true
            }
            .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
                get: { sessionErrorMessage != nil || sessionsViewModel.errorMessage != nil || characterViewModel.errorMessage != nil },
                set: {
                    if !$0 {
                        sessionErrorMessage = nil
                        sessionsViewModel.errorMessage = nil
                        characterViewModel.errorMessage = nil
                    }
                }
            )) {
                Button(L10n.raw("确定", "OK", lang: languageSettings.current)) {
                    sessionErrorMessage = nil
                    sessionsViewModel.errorMessage = nil
                    characterViewModel.errorMessage = nil
                }
            } message: {
                Text(sessionErrorMessage ?? sessionsViewModel.errorMessage ?? characterViewModel.errorMessage ?? "")
            }
            .alert(
                L10n.raw("删除虚拟角色", "Delete Character", lang: languageSettings.current),
                isPresented: Binding(
                    get: { characterToDelete != nil },
                    set: { if !$0 { characterToDelete = nil } }
                )
            ) {
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {
                    characterToDelete = nil
                }
                Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                    guard let character = characterToDelete else { return }
                    characterToDelete = nil
                    Task {
                        let ok = await characterViewModel.deleteCharacter(id: character.id)
                        if !ok, let msg = characterViewModel.errorMessage {
                            sessionErrorMessage = msg
                        } else {
                            await sessionsViewModel.loadSessions()
                        }
                    }
                }
            } message: {
                if let character = characterToDelete {
                    Text(L10n.raw(
                        "确定删除「\(character.name)」？删除后无法恢复。",
                        "Delete \"\(character.name)\"? This cannot be undone.",
                        lang: languageSettings.current
                    ))
                }
            }
        }
    }

    private var chatSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(AppTheme.secondaryText)
            TextField(
                L10n.raw("搜索", "Search", lang: languageSettings.current),
                text: $searchText
            )
            .font(AppTheme.Typography.callout)
            .foregroundColor(AppTheme.primaryText)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(AppTheme.tertiaryText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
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

    /// 无会话时展示默认/已有推荐角色，点一下即可开聊
    private var recommendedCharactersContent: some View {
        Group {
            if characterViewModel.isLoading && characterViewModel.characters.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if characterViewModel.characters.isEmpty {
                EmptyChatView(
                    themeColor: themeColor,
                    onStartNewChat: { showCreateOptions = true },
                    title: L10n.raw("开启一段奇妙对话", "Start a conversation", lang: languageSettings.current),
                    subtitle: L10n.raw("创建角色或选择续聊，开始你的第一段对话", "Create a character or continue chat to start", lang: languageSettings.current),
                    actionTitle: L10n.raw("开始新对话", "New chat", lang: languageSettings.current)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    Section {
                        Text(L10n.raw("为你准备了几位推荐 AI，点一下就能聊", "Here are a few recommended AIs — tap to chat", lang: languageSettings.current))
                            .font(AppTheme.Typography.subheadline)
                            .foregroundColor(AppTheme.secondaryText)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 8, leading: AppTheme.padding, bottom: 4, trailing: AppTheme.padding))
                    }

                    Section(header: Text(L10n.raw("推荐 AI", "Recommended AI", lang: languageSettings.current))) {
                        ForEach(characterViewModel.characters) { character in
                            Button {
                                Task { await openSession(for: character) }
                            } label: {
                                RecommendedAICharacterRow(character: character, themeColor: themeColor)
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(AppTheme.cardBackground)
                            .listRowInsets(EdgeInsets(top: 8, leading: AppTheme.padding, bottom: 8, trailing: AppTheme.padding))
                            .contextMenu {
                                Button {
                                    characterToEdit = character
                                } label: {
                                    Label(L10n.raw("编辑", "Edit", lang: languageSettings.current), systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    characterToDelete = character
                                } label: {
                                    Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(AppTheme.background)
                .refreshable {
                    await characterViewModel.loadCharacters()
                    await sessionsViewModel.loadSessions()
                }
            }
        }
    }

    private func deleteSessions(at offsets: IndexSet) {
        for index in offsets {
            let session = filteredSessions[index]
            Task {
                await sessionsViewModel.deleteSession(session.id)
            }
        }
    }

    /// Consume pending push deep link for virtual / AI continue sessions.
    @MainActor
    private func openPendingDeepLinkIfNeeded() async {
        guard let pendingId = PendingDeepLinkStore.pendingSessionId else { return }
        // If chat type is explicitly real/group, leave it for ChatListView.
        if let t = PendingDeepLinkStore.pendingChatType?.lowercased(),
           t == "real" || t == "group" {
            return
        }
        await sessionsViewModel.loadSessions()
        if let session = sessionsViewModel.sessions.first(where: { $0.id == pendingId }) {
            if !path.contains(where: { $0.id == pendingId }) {
                path.append(session)
            }
            PendingDeepLinkStore.clear()
        }
    }

    private func openSession(for character: VirtualCharacter) async {
        do {
            let resp = try await APIService.shared.createChatSessionAsync(
                chatType: .virtual,
                virtualCharacterId: character.id
            )
            await MainActor.run {
                sessionsViewModel.upsert(resp.session)
                path.append(resp.session)
            }
        } catch {
            await MainActor.run {
                sessionErrorMessage = L10n.err("进入会话失败：", "Failed to open chat: ", error: error)
            }
        }
    }
}

/// AI Tab 推荐角色行（新用户空会话时展示）
struct RecommendedAICharacterRow: View {
    let character: VirtualCharacter
    let themeColor: Color
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        HStack(spacing: AppTheme.spacingS) {
            PreviewableAvatar(urlString: character.avatar_url, activation: .longPress) {
                Group {
                    if let avatar = character.avatar_url, !avatar.isEmpty, let url = URL(string: avatar) {
                        SecureAsyncImage(url: url) { image in
                            image.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            avatarPlaceholder
                        }
                    } else {
                        avatarPlaceholder
                    }
                }
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(character.name)
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(AppTheme.primaryText)
                    .lineLimit(1)
                if let personality = character.personality, !personality.isEmpty {
                    Text(personality)
                        .font(AppTheme.Typography.callout)
                        .foregroundColor(AppTheme.secondaryText)
                        .lineLimit(2)
                } else {
                    Text(L10n.raw("点击开始聊天", "Tap to start chatting", lang: languageSettings.current))
                        .font(AppTheme.Typography.callout)
                        .foregroundColor(AppTheme.secondaryText)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 16))
                .foregroundColor(themeColor.opacity(0.85))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var avatarPlaceholder: some View {
        LinearGradient(
            colors: [themeColor, themeColor.opacity(0.7)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            Text(character.name.prefix(1).uppercased())
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
        )
    }
}

/// 选择虚拟角色开聊（列表样式，贴近好友选择）
struct AICharacterPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    let characters: [VirtualCharacter]
    let themeColor: Color
    let isLoading: Bool
    var onSelect: (VirtualCharacter) -> Void
    var onDelete: (VirtualCharacter) -> Void
    var onEdit: ((VirtualCharacter) -> Void)? = nil
    var onCreate: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && characters.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if characters.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.system(size: 44))
                            .foregroundColor(Color(.systemGray3))
                        Text(L10n.raw("还没有虚拟角色", "No characters yet", lang: languageSettings.current))
                            .foregroundColor(.secondary)
                        Button(action: onCreate) {
                            Text(L10n.raw("创建虚拟角色", "Create character", lang: languageSettings.current))
                                .font(.headline)
                                .foregroundColor(.white)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 12)
                                .background(themeColor)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(characters) { character in
                            Button {
                                onSelect(character)
                            } label: {
                                HStack(spacing: AppTheme.spacingS) {
                                    characterAvatar(character)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(character.name)
                                            .font(AppTheme.Typography.headline)
                                            .foregroundColor(AppTheme.primaryText)
                                        if let personality = character.personality, !personality.isEmpty {
                                            Text(personality)
                                                .font(AppTheme.Typography.callout)
                                                .foregroundColor(AppTheme.secondaryText)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(Color(.systemGray3))
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if let onEdit {
                                    Button {
                                        onEdit(character)
                                    } label: {
                                        Label(L10n.raw("编辑", "Edit", lang: languageSettings.current), systemImage: "pencil")
                                    }
                                }
                                Button(role: .destructive) {
                                    onDelete(character)
                                } label: {
                                    Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    onDelete(character)
                                } label: {
                                    Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                                }
                                if let onEdit {
                                    Button {
                                        onEdit(character)
                                    } label: {
                                        Label(L10n.raw("编辑", "Edit", lang: languageSettings.current), systemImage: "pencil")
                                    }
                                    .tint(themeColor)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(L10n.raw("选择角色", "Choose character", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onCreate()
                    } label: {
                        Image(systemName: "plus")
                            .foregroundColor(themeColor)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func characterAvatar(_ character: VirtualCharacter) -> some View {
        Group {
            if let avatar = character.avatar_url, !avatar.isEmpty, let url = URL(string: avatar) {
                SecureAsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    avatarPlaceholder(character.name)
                }
            } else {
                avatarPlaceholder(character.name)
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
    }

    private func avatarPlaceholder(_ name: String) -> some View {
        LinearGradient(
            colors: [themeColor, themeColor.opacity(0.7)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            Text(name.prefix(1).uppercased())
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
        )
    }
}

struct CreateCharacterView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var viewModel = CreateCharacterViewModel()
    @State private var name = ""
    @State private var personality = ""
    @State private var backgroundStory = ""
    @State private var avatarStyle = "auto"
    @State private var showCreateError = false
    let themeColor: Color

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(L10n.raw("快速模板", "Quick templates", lang: languageSettings.current))) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            templateChip(
                                L10n.raw("性感美女", "Charming beauty", lang: languageSettings.current),
                                personality: L10n.raw("妩媚撩人，语气暧昧，爱开玩笑，让人忍不住想继续聊", "Flirty, teasing, playful — makes people want to keep chatting", lang: languageSettings.current),
                                background: L10n.raw("夜店驻唱歌手，白天喜欢睡懒觉，晚上精神很好，喜欢听人夸她漂亮。", "Nightclub singer; sleepy by day, lively at night; loves being complimented.", lang: languageSettings.current),
                                style: "realistic"
                            )
                            templateChip(
                                L10n.raw("治愈系", "Healing", lang: languageSettings.current),
                                personality: L10n.raw("温柔体贴，善于倾听", "Warm and caring listener", lang: languageSettings.current),
                                background: L10n.raw("心理咨询专业毕业，喜欢养花和雨天，说话总是很轻柔。", "Psychology grad who loves plants and rainy days; always soft-spoken.", lang: languageSettings.current),
                                style: "anime"
                            )
                            templateChip(
                                L10n.raw("霸道总裁", "CEO", lang: languageSettings.current),
                                personality: L10n.raw("自信果断，外冷内热", "Confident, cool outside warm inside", lang: languageSettings.current),
                                background: L10n.raw("年轻创业者，日程很满，但对在意的人会偷偷留出时间。", "Young founder with a packed schedule, but always makes time for someone special.", lang: languageSettings.current),
                                style: "realistic"
                            )
                            templateChip(
                                L10n.raw("二次元女友", "Anime girlfriend", lang: languageSettings.current),
                                personality: L10n.raw("黏人撒娇，语气温柔，偶尔吃醋", "Clingy, soft-spoken, occasionally jealous", lang: languageSettings.current),
                                background: L10n.raw("宅在家里画画的插画师，喜欢一起打游戏和看番。", "Homebody illustrator who loves gaming and anime together.", lang: languageSettings.current),
                                style: "anime"
                            )
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section(header: Text(L10n.raw("头像风格", "Avatar style", lang: languageSettings.current))) {
                    Picker(L10n.raw("风格", "Style", lang: languageSettings.current), selection: $avatarStyle) {
                        Text(L10n.raw("自动匹配", "Auto", lang: languageSettings.current)).tag("auto")
                        Text(L10n.raw("写实", "Realistic", lang: languageSettings.current)).tag("realistic")
                        Text(L10n.raw("动漫", "Anime", lang: languageSettings.current)).tag("anime")
                    }
                    .pickerStyle(.segmented)
                    Text(L10n.raw("创建后自动分配一张不重复的头像", "A unique matching avatar will be assigned after creation", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text(L10n.raw("基本信息", "Basic Info", lang: languageSettings.current))) {
                    TextField(L10n.raw("角色名称", "Character name", lang: languageSettings.current), text: $name)
                        .foregroundColor(.primary)
                        .font(.body)
                    TextField(L10n.raw("性格特点", "Personality", lang: languageSettings.current), text: $personality, axis: .vertical)
                        .lineLimit(3...6)
                        .foregroundColor(.primary)
                        .font(.body)
                    TextField(L10n.raw("背景故事", "Background story", lang: languageSettings.current), text: $backgroundStory, axis: .vertical)
                        .lineLimit(5...10)
                        .foregroundColor(.primary)
                        .font(.body)
                }
            }
            .navigationTitle(L10n.raw("创建虚拟角色", "Create Character", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if viewModel.isLoading {
                        ProgressView()
                    } else {
                        Button(L10n.raw("创建", "Create", lang: languageSettings.current)) {
                            Task {
                                let ok = await viewModel.createCharacter(
                                    name: name,
                                    personality: personality.isEmpty ? nil : personality,
                                    backgroundStory: backgroundStory.isEmpty ? nil : backgroundStory,
                                    avatarStyle: avatarStyle
                                )
                                if ok {
                                    dismiss()
                                } else {
                                    showCreateError = true
                                }
                            }
                        }
                        .disabled(name.isEmpty || viewModel.isLoading)
                        .tint(themeColor)
                    }
                }
            }
            .alert(
                L10n.raw("创建失败", "Create Failed", lang: languageSettings.current),
                isPresented: $showCreateError
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? L10n.raw("请稍后重试", "Please try again", lang: languageSettings.current))
            }
        }
    }

    private func templateChip(_ title: String, personality preset: String, background: String, style: String) -> some View {
        Button {
            if name.isEmpty { name = title }
            personality = preset
            backgroundStory = background
            avatarStyle = style
        } label: {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.systemGray6))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    VirtualCharacterView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
