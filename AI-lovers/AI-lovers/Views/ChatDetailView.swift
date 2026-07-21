import SwiftUI
import Combine
import CoreLocation

struct ChatDetailView: View {
    let session: ChatSession
    @StateObject private var viewModel = ChatDetailViewModel(sessionId: 0)
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var messageText = ""
    @State private var isInputFocused = false
    @State private var replyingToMessage: Message? = nil
    @State private var showGroupInfo = false
    @State private var showAIConsentSheet = false
    @State private var pendingAIContent: String? = nil
    @State private var pendingAIReplyId: Int? = nil
    /// AI「正在输入」占位 userId（与真人 typingUsers 共用同一套 UI）
    private let aiTypingPlaceholderUserId = -9_001
    @StateObject private var voiceRecorder = VoiceRecorder()
    @State private var isVoiceInputMode = false
    @State private var voiceDragCancelled = false
    @State private var showEmojiPanel = false
    @State private var showCreateStickerPack = false
    @State private var stickerPanelRefresh = 0
    @State private var showDocumentPicker = false
    @State private var showForwardPicker = false
    @State private var forwardingMessage: Message? = nil
    @State private var mentionCandidates: [GroupMemberInfo] = []
    @State private var showMentionPicker = false
    @StateObject private var locationManager = LocationManager()
    @State private var keyboardHeight: CGFloat = 0
    @State private var showMessageSearch = false
    @State private var highlightMessageId: Int? = nil
    @State private var showReportSheet = false
    @State private var affinityLabel: String?
    @ObservedObject private var socketService = SocketService.shared
    private let chatBottomId = "chatBottom"

    // 计算顶部显示的标题：优先显示备注，其次显示昵称，最后显示账号（微信风格）
    private var chatTitle: String {
        // 优先显示备注，但排除"新对话"这样的默认值
        if let title = session.title, !title.isEmpty, title != L10n.raw("新对话", "New chat", lang: languageSettings.current) {
            return title
        }
        // 真实聊天 / AI续聊：优先显示昵称
        if session.chatType == .real || session.chatType == .aiContinue {
            if let nickname = session.target_nickname, !nickname.isEmpty {
                return nickname
            }
        }
        // 虚拟角色显示名称
        if let virtualName = session.virtual_character_name, !virtualName.isEmpty {
            return virtualName
        }
        return L10n.userFallback
    }
    
    init(session: ChatSession) {
        self.session = session
        _viewModel = StateObject(wrappedValue: ChatDetailViewModel(sessionId: session.id))
    }

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    private var isAIChat: Bool {
        session.chatType == .virtual || session.chatType == .aiContinue
    }

    private var receiverIdForRealChat: Int? {
        session.chatType == .real ? session.target_user_id : nil
    }
    
    private var canSend: Bool {
        !messageText.trimmingCharacters(in: .whitespaces).isEmpty || !viewModel.selectedImages.isEmpty || viewModel.selectedVideo != nil
    }
    
    var body: some View {
        chatDetailRoot
            .onAppear(perform: handleAppear)
            .onDisappear(perform: handleDisappear)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AppDidBecomeActive"))) { _ in
                Task {
                    // 发送中 / 有乐观消息时全量重载会打断输入与键盘
                    guard !viewModel.isSending,
                          !viewModel.messages.contains(where: { $0.id < 0 }) else { return }
                    await viewModel.loadMessages()
                }
            }
            .onReceive(SocketService.shared.$receivedMessage.compactMap { $0 }, perform: handleReceivedMessage)
            .onReceive(SocketService.shared.$typingEvent.compactMap { $0 }, perform: handleTypingEvent)
            .onReceive(SocketService.shared.$recalledMessage.compactMap { $0 }, perform: handleRecalledMessage)
            .onReceive(SocketService.shared.$readReceiptEvent.compactMap { $0 }) { event in
                guard event.sessionId == session.id else { return }
                if event.userId != viewModel.currentUserId {
                    viewModel.peerLastReadMessageId = max(viewModel.peerLastReadMessageId, event.lastReadMessageId)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("GroupRemoved"))) { notification in
                if let groupId = notification.userInfo?["groupId"] as? Int,
                   session.group_id == groupId {
                    dismiss()
                }
            }
            .onChange(of: viewModel.needsAIConsentPrompt) { needsPrompt in
                if needsPrompt {
                    showAIConsentSheet = true
                }
            }
    }

    private var chatDetailRoot: some View {
        chatMainColumn
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $viewModel.showPaywall) {
            AIPaywallView(
                status: viewModel.aiBillingStatus,
                onRefresh: {
                    Task {
                        viewModel.aiBillingStatus = try? await APIService.shared.getAIBillingStatusAsync()
                        if let s = viewModel.aiBillingStatus, s.credits > 0 {
                            viewModel.showPaywall = false
                        }
                    }
                },
                onTestAddCredits: nil
            )
            .environmentObject(authViewModel)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(.systemBackground), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar { chatToolbarContent }
        .sheet(isPresented: $showGroupInfo) {
            NavigationStack {
                GroupInfoView(session: session)
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button(L10n.raw("关闭", "Done", lang: languageSettings.current)) { showGroupInfo = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $viewModel.showUserInfo) {
            ChatUserInfoView(session: session)
                .environmentObject(authViewModel)
                .environmentObject(languageSettings)
                .environmentObject(friendsViewModel)
        }
        .sheet(isPresented: $showAIConsentSheet) {
            AIConsentSheetView(
                onAgree: {
                    AIConsentManager.setConsentGiven()
                    showAIConsentSheet = false
                    viewModel.needsAIConsentPrompt = false
                    if let content = pendingAIContent {
                        pendingAIContent = nil
                        let replyId = pendingAIReplyId
                        pendingAIReplyId = nil
                        Task {
                            await setAITyping(true)
                            await viewModel.sendAIMessage(
                                content: content,
                                replyToMessageId: replyId,
                                lang: languageSettings.current
                            )
                            await setAITyping(false)
                            if let aiMsg = viewModel.messages.last(where: { $0.is_ai_generated }) {
                                maybeAutoSpeakAI(aiMsg)
                            }
                        }
                    }
                    if viewModel.pendingVoiceForAI != nil {
                        Task {
                            await setAITyping(true)
                            await viewModel.continueVoiceAIAfterConsent()
                            await setAITyping(false)
                        }
                    }
                },
                onDecline: {
                    showAIConsentSheet = false
                    if let content = pendingAIContent {
                        pendingAIContent = nil
                        pendingAIReplyId = nil
                        messageText = content
                    }
                    viewModel.cancelPendingVoiceForAI()
                }
            )
            .environmentObject(languageSettings)
        }
        .sheet(isPresented: $viewModel.showSetRemark) {
            SetRemarkView(session: session, viewModel: viewModel)
                .environmentObject(authViewModel)
                .environmentObject(languageSettings)
                .onDisappear {
                    NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                }
        }
        .sheet(isPresented: $showMessageSearch) {
            ChatMessageSearchView(sessionId: session.id) { messageId in
                highlightMessageId = messageId
            }
            .environmentObject(languageSettings)
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(
                targetType: session.chatType == .group ? "group" : "user",
                targetId: session.chatType == .group
                    ? (session.group_id ?? session.id)
                    : (session.target_user_id ?? session.id)
            )
            .environmentObject(languageSettings)
        }
    }

    private var chatMainColumn: some View {
        VStack(spacing: 0) {
            chatStatusBanners
            messagesScrollView
            chatInputArea
        }
        .background(
            chatBackgroundView
                .ignoresSafeArea()
        )
        .animation(.easeInOut(duration: 0.22), value: voiceRecorder.isRecording)
        .animation(.easeInOut(duration: 0.15), value: voiceDragCancelled)
        .sheet(isPresented: $viewModel.showImagePicker) {
            ImagePicker(selectedImages: $viewModel.selectedImages, maxSelection: 9)
        }
        .sheet(isPresented: $viewModel.showVideoPicker) {
            VideoPicker(selectedVideo: $viewModel.selectedVideo)
        }
        .sheet(isPresented: $showCreateStickerPack) {
            CreateStickerPackView(themeColor: themeColor) {
                stickerPanelRefresh += 1
            }
                .environmentObject(languageSettings)
        }
        .sheet(isPresented: $showDocumentPicker) {
            ChatDocumentPicker { url in
                Task { await uploadAndSendFile(url) }
            }
        }
        .sheet(isPresented: $showForwardPicker) {
            ForwardSessionPickerView { target in
                if let msg = forwardingMessage {
                    Task {
                        await viewModel.forwardMessage(msg, toSessionId: target.sessionId, receiverId: target.receiverId)
                    }
                }
                forwardingMessage = nil
            }
            .environmentObject(languageSettings)
        }
        .confirmationDialog(
            L10n.raw("选择要@的成员", "Mention member", lang: languageSettings.current),
            isPresented: $showMentionPicker,
            titleVisibility: .visible
        ) {
            ForEach(mentionCandidates, id: \.user_id) { m in
                Button(m.nickname ?? "User \(m.user_id)") {
                    messageText += (m.nickname ?? "") + " "
                }
            }
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
        }
        .overlay {
            if voiceRecorder.isRecording {
                VoiceRecordingOverlay(
                    duration: voiceRecorder.recordingDuration,
                    isCancelled: voiceDragCancelled,
                    audioLevels: voiceRecorder.audioLevels,
                    themeColor: themeColor,
                    lang: languageSettings.current
                )
            }
        }
    }

    @ViewBuilder
    private var chatStatusBanners: some View {
        // 仅在语音已发送、等待同意时提示；日常不常驻横幅，视觉上更接近好友聊天
        if isAIChat && viewModel.needsAIConsentPrompt {
            aiConsentGuideBanner
        }

        if let err = viewModel.errorMessage, !err.isEmpty {
            Text(err)
                .font(.caption)
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color.red.opacity(0.9))
        }

        if let error = socketService.connectionError {
            VStack {
                Text(L10n.raw("连接错误", "Connection error", lang: languageSettings.current))
                    .font(.headline)
                    .foregroundColor(.white)
                Text(error)
                    .font(.caption)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Button(L10n.raw("重试", "Retry", lang: languageSettings.current)) {
                    if let token = UserDefaults.standard.string(forKey: "auth_token") {
                        SocketService.shared.connect(token: token)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.systemBackground).opacity(0.2))
                .cornerRadius(16)
                .foregroundColor(.white)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(Color.red)
        } else if !socketService.isConnected {
            HStack(spacing: 10) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 14, weight: .semibold))
                Text(L10n.raw("连接已断开，正在重连…", "Disconnected, reconnecting…", lang: languageSettings.current))
                    .font(.caption)
                    .fontWeight(.medium)
                Spacer(minLength: 4)
                Button(L10n.raw("重试", "Retry", lang: languageSettings.current)) {
                    if let token = UserDefaults.standard.string(forKey: "auth_token") {
                        SocketService.shared.connect(token: token)
                    }
                }
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.08))
                .clipShape(Capsule())
            }
            .foregroundColor(Color(red: 0.45, green: 0.35, blue: 0.05))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Color.yellow.opacity(0.55))
        }
    }

    private var aiConsentGuideBanner: some View {
        Button {
            showAIConsentSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "hand.raised.square.fill")
                    .font(.system(size: 20))

                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.raw(
                        "语音已发送，同意后即可获得回复",
                        "Voice sent. Accept to get a reply.",
                        lang: languageSettings.current
                    ))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.leading)

                    Text(L10n.raw("点按此处查看说明并同意", "Tap to review and accept", lang: languageSettings.current))
                        .font(.caption2)
                        .opacity(0.92)
                }

                Spacer(minLength: 4)

                Text(L10n.raw("去同意", "Accept", lang: languageSettings.current))
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.22))
                    .clipShape(Capsule())
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [themeColor, themeColor.opacity(0.85)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        .buttonStyle(.plain)
    }

    private var messagesScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if viewModel.isLoading && viewModel.messages.isEmpty {
                        ProgressView()
                            .padding(.top, 80)
                    } else if viewModel.messages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "message")
                                .font(.system(size: 44))
                                .foregroundColor(Color(.systemGray3))
                            Text(L10n.raw("还没有消息", "No messages yet", lang: languageSettings.current))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                    } else {
                        ForEach(Array(viewModel.messages.enumerated()), id: \.element.id) { index, message in
                            if shouldShowTimeSeparator(at: index) {
                                chatTimeSeparator(timeSeparatorLabel(for: message))
                                    .padding(.top, index == 0 ? 2 : 8)
                                    .padding(.bottom, 2)
                            }
                            if shouldSkipFoldedImageMessage(at: index) {
                                EmptyView()
                            } else if let album = foldedImageAlbum(startingAt: index), album.count >= 2 {
                                imageAlbumRow(messages: album)
                            } else {
                                messageRow(for: message, at: index)
                            }
                        }
                    }

                    if let typingUser = viewModel.typingUsers.first {
                        HStack(spacing: 6) {
                            Text(L10n.effectiveLanguage(from: languageSettings.current) == .en ? "\(typingUser.nickname) is typing..." : "\(typingUser.nickname) 正在输入...")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            typingDots
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id(chatBottomId)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 12 + (showEmojiPanel ? 8 : 0))
            }
            .scrollDismissesKeyboard(.interactively)
            // 点消息区收起键盘；不与输入控件手势冲突
            .onTapGesture { dismissKeyboard() }
            .onChange(of: viewModel.messages.count) { _ in
                scrollChatToBottom(proxy: proxy, animated: true, delay: 0.02)
            }
            .onChange(of: isInputFocused) { focused in
                if focused { scrollChatToBottom(proxy: proxy, animated: true, delay: 0.08) }
            }
            .onChange(of: showEmojiPanel) { show in
                if show { scrollChatToBottom(proxy: proxy, animated: true, delay: 0.08) }
            }
            .onChange(of: keyboardHeight) { height in
                if height > 0 { scrollChatToBottom(proxy: proxy, animated: true, delay: 0.05) }
            }
            .onAppear {
                scrollChatToBottom(proxy: proxy, animated: false, delay: 0.02)
            }
            .onChange(of: highlightMessageId) { messageId in
                guard let messageId else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(messageId, anchor: .center)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        if highlightMessageId == messageId {
                            highlightMessageId = nil
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                if let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                    keyboardHeight = frame.height
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardHeight = 0
            }
        }
    }

    private func scrollChatToBottom(proxy: ScrollViewProxy, animated: Bool, delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if animated {
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo(chatBottomId, anchor: .bottom)
                }
            } else {
                proxy.scrollTo(chatBottomId, anchor: .bottom)
            }
        }
    }

    private var typingDots: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 4, height: 4)
                    .opacity(0.6)
                    .scaleEffect(viewModel.typingAnimationIndex == index ? 1.3 : 1)
                    .animation(
                        Animation.easeInOut(duration: 0.5)
                            .repeatForever()
                            .delay(Double(index) * 0.2),
                        value: viewModel.typingAnimationIndex
                    )
            }
        }
    }

    private func messageRow(for message: Message, at index: Int) -> some View {
        let isCurrentUser = (message.sender_id == viewModel.currentUserId) && !message.is_ai_generated
        let canRecall = isCurrentUser && !message.is_ai_generated && message.is_recalled != true
            && (session.chatType == .real || session.chatType == .virtual || session.chatType == .aiContinue)
        let lastOwnId = viewModel.messages.last(where: {
            $0.sender_id == viewModel.currentUserId && !$0.is_ai_generated && $0.id > 0
        })?.id
        let showRead = session.chatType == .real
            && isCurrentUser
            && message.id > 0
            && message.id == lastOwnId
            && message.id <= viewModel.peerLastReadMessageId
        return MessageBubble(
            message: message,
            isCurrentUser: isCurrentUser,
            sentBubbleColor: themeColor,
            avatarURL: avatarURL(for: message, isCurrentUser: isCurrentUser),
            avatarFallbackName: avatarFallbackName(for: message, isCurrentUser: isCurrentUser),
            isGroupedWithPrevious: isGroupedWithPrevious(at: index),
            sendStatus: isCurrentUser ? viewModel.messageSendStatus[message.id] : nil,
            showReadReceipt: showRead,
            isHighlighted: highlightMessageId == message.id,
            onReply: { replyingToMessage = message },
            onRecall: {
                Task { await viewModel.recallMessage(messageId: message.id) }
            },
            onForward: {
                forwardingMessage = message
                showForwardPicker = true
            },
            onAddSticker: {
                // 不刷新面板 id，避免重建清空；仅在下次打开时 reload
            },
            onRetry: {
                Task { await viewModel.retryFailedMessage(messageId: message.id) }
            },
            canRecall: canRecall
        )
        .id(message.id)
    }

    private func avatarURL(for message: Message, isCurrentUser: Bool) -> String? {
        if isCurrentUser {
            return authViewModel.currentUser?.avatar_url ?? message.sender_avatar
        }
        if session.chatType == .group {
            return message.sender_avatar
        }
        return message.sender_avatar ?? session.displayAvatar
    }

    private func avatarFallbackName(for message: Message, isCurrentUser: Bool) -> String {
        if isCurrentUser {
            return authViewModel.currentUser?.nickname
                ?? authViewModel.currentUser?.email
                ?? L10n.raw("我", "Me", lang: languageSettings.current)
        }
        if session.chatType == .group {
            return message.sender_nickname ?? L10n.userFallback
        }
        return chatTitle
    }

    /// 连续图片消息折叠成宫格：同发送者、间隔 < 90s、未撤回
    private func foldedImageAlbum(startingAt index: Int) -> [Message]? {
        guard viewModel.messages.indices.contains(index) else { return nil }
        let first = viewModel.messages[index]
        guard isFoldableImageMessage(first) else { return nil }
        // 若上一条已可并入本组，则本条不是起点
        if index > 0,
           isFoldableImageMessage(viewModel.messages[index - 1]),
           canFoldImage(viewModel.messages[index - 1], with: first),
           !shouldShowTimeSeparator(at: index) {
            return nil
        }

        var album: [Message] = [first]
        var i = index + 1
        while i < viewModel.messages.count {
            if shouldShowTimeSeparator(at: i) { break }
            let next = viewModel.messages[i]
            guard isFoldableImageMessage(next),
                  canFoldImage(album[album.count - 1], with: next) else { break }
            album.append(next)
            i += 1
            if album.count >= 9 { break }
        }
        return album.count >= 2 ? album : nil
    }

    private func shouldSkipFoldedImageMessage(at index: Int) -> Bool {
        guard viewModel.messages.indices.contains(index),
              isFoldableImageMessage(viewModel.messages[index]),
              index > 0 else { return false }
        // 找到本组起点
        var start = index
        while start > 0 {
            if shouldShowTimeSeparator(at: start) { break }
            let prev = viewModel.messages[start - 1]
            let cur = viewModel.messages[start]
            guard isFoldableImageMessage(prev), canFoldImage(prev, with: cur) else { break }
            start -= 1
        }
        guard start < index else { return false }
        let album = foldedImageAlbum(startingAt: start)
        return album != nil
    }

    private func isFoldableImageMessage(_ message: Message) -> Bool {
        message.type == .image
            && message.is_recalled != true
            && !(message.file_url ?? "").isEmpty
    }

    private func canFoldImage(_ a: Message, with b: Message) -> Bool {
        let aMine = (a.sender_id == viewModel.currentUserId) && !a.is_ai_generated
        let bMine = (b.sender_id == viewModel.currentUserId) && !b.is_ai_generated
        guard aMine == bMine,
              a.sender_id == b.sender_id,
              a.is_ai_generated == b.is_ai_generated else { return false }
        guard let t0 = a.timestamp, let t1 = b.timestamp else { return true }
        return abs(t1.timeIntervalSince(t0)) <= 90
    }

    @ViewBuilder
    private func imageAlbumRow(messages: [Message]) -> some View {
        let first = messages.first
        let isCurrentUser = (first?.sender_id == viewModel.currentUserId) && !(first?.is_ai_generated ?? false)
        let urls = messages.compactMap { $0.file_url }
        let avatarMessage = first ?? messages[0]
        AlbumBubbleHost(
            imageURLs: urls,
            isCurrentUser: isCurrentUser,
            themeColor: themeColor,
            avatarURL: avatarURL(for: avatarMessage, isCurrentUser: isCurrentUser),
            avatarFallbackName: avatarFallbackName(for: avatarMessage, isCurrentUser: isCurrentUser),
            onReply: { if let m = messages.first { replyingToMessage = m } },
            onForward: {
                if let m = messages.first {
                    forwardingMessage = m
                    showForwardPicker = true
                }
            }
        )
        .id("album-\(messages.map(\.id).map(String.init).joined(separator: "-"))")
    }

    /// 超过 5 分钟才插入居中时间；同分钟密集消息不再每条贴时间。
    private func shouldShowTimeSeparator(at index: Int) -> Bool {
        guard viewModel.messages.indices.contains(index),
              let current = viewModel.messages[index].timestamp else { return false }
        if index == 0 { return true }
        guard let prev = viewModel.messages[index - 1].timestamp else { return true }
        return current.timeIntervalSince(prev) > 5 * 60
    }

    private func isGroupedWithPrevious(at index: Int) -> Bool {
        guard index > 0,
              viewModel.messages.indices.contains(index),
              !shouldShowTimeSeparator(at: index) else { return false }
        let cur = viewModel.messages[index]
        let prev = viewModel.messages[index - 1]
        let curMine = (cur.sender_id == viewModel.currentUserId) && !cur.is_ai_generated
        let prevMine = (prev.sender_id == viewModel.currentUserId) && !prev.is_ai_generated
        return curMine == prevMine && cur.sender_id == prev.sender_id && cur.is_ai_generated == prev.is_ai_generated
    }

    private func timeSeparatorLabel(for message: Message) -> String {
        guard let date = message.timestamp else { return "" }
        return DateParsing.chatSeparatorTimeLabel(
            from: date,
            langIsEnglish: L10n.effectiveLanguage(from: languageSettings.current) == .en
        )
    }

    private func chatTimeSeparator(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular))
            .foregroundColor(Color(.systemGray))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color(.systemGray5).opacity(0.92))
            )
            .frame(maxWidth: .infinity)
    }

    private var chatInputArea: some View {
        VStack(spacing: 0) {
            if let replyTo = replyingToMessage {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(themeColor)
                        .frame(width: 3, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.raw("回复", "Reply", lang: languageSettings.current))
                            .font(AppTheme.Typography.caption2)
                            .foregroundColor(themeColor)
                        Text(replyTo.content)
                            .font(AppTheme.Typography.caption)
                            .foregroundColor(AppTheme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button { replyingToMessage = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(AppTheme.tertiaryText)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(AppTheme.secondaryBackground)
            }

            if !viewModel.selectedImages.isEmpty || viewModel.selectedVideo != nil {
                ChatPendingImageGrid(
                    images: $viewModel.selectedImages,
                    videoURL: $viewModel.selectedVideo
                )
            }

            HStack(alignment: .center, spacing: 8) {
                chatInputIconButton(
                    systemName: isVoiceInputMode ? "keyboard" : "mic.fill",
                    action: {
                        isVoiceInputMode.toggle()
                        isInputFocused = false
                    }
                )

                Menu {
                    Button(action: { viewModel.showImagePicker = true }) {
                        Label(L10n.raw("照片", "Photo", lang: languageSettings.current), systemImage: "photo")
                    }
                    Button(action: { viewModel.showVideoPicker = true }) {
                        Label(L10n.raw("视频", "Video", lang: languageSettings.current), systemImage: "video")
                    }
                    Button(action: { showDocumentPicker = true }) {
                        Label(L10n.raw("文件", "File", lang: languageSettings.current), systemImage: "doc")
                    }
                    Button(action: { Task { await sendCurrentLocation() } }) {
                        Label(L10n.raw("位置", "Location", lang: languageSettings.current), systemImage: "location")
                    }
                } label: {
                    chatInputIconLabel(systemName: "plus")
                }

                chatInputIconButton(systemName: showEmojiPanel ? "keyboard" : "face.smiling") {
                    if showEmojiPanel {
                        showEmojiPanel = false
                        isInputFocused = true
                    } else {
                        isInputFocused = false
                        showEmojiPanel = true
                    }
                }

                if isVoiceInputMode {
                    voiceHoldButton
                } else {
                    ChatSendTextView(
                        text: $messageText,
                        placeholder: L10n.raw("消息", "Message...", lang: languageSettings.current),
                        isFocused: Binding(
                            get: { isInputFocused },
                            set: { isInputFocused = $0 }
                        ),
                        minHeight: 34,
                        maxHeight: 96,
                        onSend: sendMessage,
                        onTextChange: { newValue in
                            if !newValue.isEmpty { viewModel.startTyping() }
                            else { viewModel.stopTyping() }
                            maybeTriggerMention(for: newValue)
                        }
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.tertiaryBackground.opacity(0.55))
                    )

                    Button(action: {
                        sendMessage()
                        keepInputFocused()
                    }) {
                        ZStack {
                            Circle()
                                .fill(canSend ? themeColor : AppTheme.tertiaryBackground)
                                .frame(width: 32, height: 32)
                            Image(systemName: viewModel.isSending ? "hourglass" : "arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(canSend ? .white : AppTheme.tertiaryText)
                                .rotationEffect(.degrees(viewModel.isSending ? 360 : 0))
                                .animation(
                                    viewModel.isSending ? .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                                    value: viewModel.isSending
                                )
                        }
                    }
                    .disabled(!canSend || viewModel.isSending)
                    .accessibilityLabel(L10n.raw("发送", "Send", lang: languageSettings.current))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                AppTheme.cardBackground
                    .shadow(color: Color.black.opacity(0.05), radius: 8, y: -1)
                    .ignoresSafeArea(edges: .bottom)
            }

            if showEmojiPanel {
                ChatEmojiPanel(
                    themeColor: themeColor,
                    onInsertEmoji: { emoji in
                        messageText += emoji
                    },
                    onSendSticker: { sticker in
                        Task {
                            await viewModel.sendStickerMessage(sticker: sticker, receiverId: receiverIdForRealChat)
                            // 保持面板打开，避免重建后自定义表情被清空
                        }
                    },
                    onManagePacks: { showCreateStickerPack = true }
                )
                .environmentObject(languageSettings)
                .id(stickerPanelRefresh)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .background(AppTheme.cardBackground.ignoresSafeArea(edges: .bottom))
            }
        }
        .background(AppTheme.cardBackground.ignoresSafeArea(edges: .bottom))
        .animation(.easeInOut(duration: 0.2), value: showEmojiPanel)
    }

    private func sendCurrentLocation() async {
        locationManager.requestOnce()
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        guard let loc = locationManager.currentLocation else {
            viewModel.errorMessage = locationManager.lastError
                ?? L10n.raw("无法获取位置", "Unable to get location", lang: languageSettings.current)
            return
        }
        await viewModel.sendLocationMessage(
            latitude: loc.coordinate.latitude,
            longitude: loc.coordinate.longitude,
            placeName: locationManager.currentPlaceText.isEmpty ? nil : locationManager.currentPlaceText,
            receiverId: receiverIdForRealChat
        )
    }

    private func uploadAndSendFile(_ url: URL) async {
        do {
            let data = try Data(contentsOf: url)
            let name = url.lastPathComponent
            // 复用图片上传通道（通用 multipart）
            let uploaded = try await APIService.shared.uploadImageAsync(
                imageData: data,
                mimeType: "application/octet-stream",
                filename: name
            )
            await viewModel.sendFileMessage(fileUrl: uploaded.url, fileName: name, receiverId: receiverIdForRealChat)
        } catch {
            viewModel.errorMessage = L10n.err("上传文件失败：", "Upload failed: ", error: error)
        }
    }

    private func maybeTriggerMention(for text: String) {
        guard session.chatType == .group, let gid = session.group_id else { return }
        guard text.last == "@" else { return }
        Task {
            do {
                let info = try await APIService.shared.getGroupAsync(groupId: gid)
                mentionCandidates = info.members
                showMentionPicker = !mentionCandidates.isEmpty
            } catch {
                mentionCandidates = []
            }
        }
    }

    private func chatInputIconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            chatInputIconLabel(systemName: systemName)
        }
        .buttonStyle(.plain)
    }

    private func chatInputIconLabel(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .medium))
            .foregroundColor(AppTheme.secondaryText)
            .frame(width: 32, height: 32)
    }

    private var voiceHoldButton: some View {
        Text(voiceRecorder.isRecording
             ? (voiceDragCancelled
                ? L10n.raw("松开取消", "Release to cancel", lang: languageSettings.current)
                : L10n.raw("松开发送", "Release to send", lang: languageSettings.current))
             : L10n.raw("按住 说话", "Hold to talk", lang: languageSettings.current))
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(voiceDragCancelled ? .red : (voiceRecorder.isRecording ? themeColor : .primary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(voiceRecorder.isRecording ? themeColor.opacity(0.12) : Color(.systemGray6))
            .cornerRadius(20)
            .scaleEffect(voiceRecorder.isRecording ? 0.98 : 1)
            .animation(.easeInOut(duration: 0.15), value: voiceRecorder.isRecording)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !voiceRecorder.isRecording {
                            voiceDragCancelled = false
                            try? voiceRecorder.startRecording()
                        }
                        voiceDragCancelled = value.translation.height < -60
                    }
                    .onEnded { _ in
                        let recordedSeconds = voiceRecorder.recordingDuration
                        if voiceDragCancelled || recordedSeconds < 0.5 {
                            voiceRecorder.cancelRecording()
                        } else if let url = voiceRecorder.stopRecording() {
                            let duration = max(1, Int(recordedSeconds))
                            Task {
                                await viewModel.sendVoiceMessage(
                                    fileURL: url,
                                    durationSeconds: duration,
                                    receiverId: receiverIdForRealChat,
                                    isAIChat: isAIChat,
                                    lang: languageSettings.current
                                )
                            }
                        }
                        voiceDragCancelled = false
                    }
            )
    }

    @ToolbarContentBuilder
    private var chatToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button {
                if session.chatType == .group {
                    showGroupInfo = true
                } else {
                    viewModel.showUserInfo = true
                }
            } label: {
                HStack(spacing: 10) {
                    chatToolbarAvatar
                    VStack(alignment: .leading, spacing: 1) {
                        Text(chatTitle)
                            .font(AppTheme.Typography.headline)
                            .foregroundColor(AppTheme.primaryText)
                            .lineLimit(1)
                        Text(toolbarSubtitle)
                            .font(AppTheme.Typography.caption2)
                            .foregroundColor(AppTheme.tertiaryText)
                        if let affinityLabel, session.chatType == .virtual {
                            Text(affinityLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(themeColor)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }

        ToolbarItem(placement: .navigationBarTrailing) {
            HStack(spacing: 12) {
                if session.chatType == .real {
                    Button {
                        Task {
                            await CallCoordinator.shared.startOutgoing(
                                sessionId: session.id,
                                mediaType: "audio",
                                peerName: chatTitle
                            )
                        }
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(themeColor)
                    }
                    Button {
                        Task {
                            await CallCoordinator.shared.startOutgoing(
                                sessionId: session.id,
                                mediaType: "video",
                                peerName: chatTitle
                            )
                        }
                    } label: {
                        Image(systemName: "video.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(themeColor)
                    }
                }
                Menu {
                    Button(action: { showMessageSearch = true }) {
                        Label(L10n.raw("搜索聊天记录", "Search messages", lang: languageSettings.current), systemImage: "magnifyingglass")
                    }
                    if session.chatType == .group {
                        Button(action: { showGroupInfo = true }) {
                            Label(L10n.raw("群聊信息", "Group info", lang: languageSettings.current), systemImage: "person.3")
                        }
                    } else {
                        Button(action: { viewModel.showUserInfo = true }) {
                            Label(L10n.raw("查看资料", "View profile", lang: languageSettings.current), systemImage: "person.circle")
                        }
                        if session.chatType != .group {
                            Button(action: { viewModel.showSetRemark = true }) {
                                Label(L10n.raw("设置备注", "Set remark", lang: languageSettings.current), systemImage: "pencil")
                            }
                        }
                    }
                    Button(action: { showReportSheet = true }) {
                        Label(L10n.raw("举报", "Report", lang: languageSettings.current), systemImage: "exclamationmark.bubble")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(themeColor.opacity(0.9))
                }
            }
        }
    }

    private var toolbarSubtitle: String {
        if session.chatType == .group {
            return L10n.raw("群聊", "Group", lang: languageSettings.current)
        }
        if session.chatType == .real, let targetId = session.target_user_id {
            if socketService.onlineUserIds.contains(targetId) {
                return L10n.raw("在线", "Online", lang: languageSettings.current)
            }
        }
        return L10n.raw("聊天中", "Chat", lang: languageSettings.current)
    }

    @ViewBuilder
    private var chatToolbarAvatar: some View {
        PreviewableAvatar(urlString: session.displayAvatar, activation: .longPress) {
            Group {
                if let avatarUrl = session.displayAvatar, let url = URL(string: avatarUrl) {
                    SecureAsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Circle().fill(themeColor.opacity(0.15))
                    }
                } else {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [themeColor, themeColor.opacity(0.75)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Text(session.displayTitle.prefix(1).uppercased())
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                        )
                }
            }
            .frame(width: 34, height: 34)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5))
            .shadow(color: themeColor.opacity(0.18), radius: 4, y: 2)
        }
    }

    private func handleAppear() {
        print("🔘 [ChatDetailView] onAppear，已进入聊天详情 sessionId=\(session.id)")
        if let userId = authViewModel.currentUser?.id {
            viewModel.setCurrentUserId(userId)
        }
        CurrentSessionManager.shared.setCurrentSession(session.id)
        NotificationCenter.default.post(
            name: NSNotification.Name("SessionOpened"),
            object: nil,
            userInfo: ["sessionId": session.id]
        )
        if messageText.isEmpty, let draft = ChatDraftStore.load(sessionId: session.id) {
            messageText = draft
        }
        Task {
            await viewModel.loadMessages()
            SocketService.shared.joinSession(session.id)
            await viewModel.markSessionReadIfNeeded()
            if session.chatType == .real, let targetId = session.target_user_id {
                if let status = try? await APIService.shared.getOnlineStatusAsync(userIds: [targetId]),
                   let ids = status.online_user_ids {
                    for id in ids { SocketService.shared.onlineUserIds.insert(id) }
                }
            }
            if session.chatType == .virtual, let characterId = session.virtual_character_id {
                await loadAffinity(characterId: characterId)
            }
        }
    }

    private func loadAffinity(characterId: Int) async {
        do {
            let info = try await APIService.shared.getCharacterAffinityAsync(characterId: characterId)
            affinityLabel = L10n.raw("亲密度 Lv.\(info.level)", "Affinity Lv.\(info.level)", lang: languageSettings.current)
            WidgetSharedStore.writeAffinity(
                level: info.level,
                label: info.label,
                characterName: session.virtual_character_name ?? session.displayTitle
            )
        } catch {
            affinityLabel = nil
        }
    }

    private func handleDisappear() {
        AISpeechPlayer.shared.stop()
        ChatDraftStore.save(sessionId: session.id, text: messageText)
        SocketService.shared.leaveSession(session.id)
        CurrentSessionManager.shared.setCurrentSession(nil)
        NotificationCenter.default.post(
            name: NSNotification.Name("SessionOpened"),
            object: nil,
            userInfo: ["sessionId": session.id]
        )
    }

    private func handleReceivedMessage(_ message: Message) {
        print("📲 [ChatDetailView] 收到Socket消息通知: ID=\(message.id), 会话ID=\(message.session_id)")
        guard message.session_id == session.id else { return }
        Task { @MainActor in
            viewModel.upsertMessage(message)
            maybeAutoSpeakAI(message)
        }
    }

    private func maybeAutoSpeakAI(_ message: Message) {
        guard message.is_ai_generated,
              message.type == .text,
              message.is_recalled != true,
              !message.content.isEmpty,
              let characterId = session.virtual_character_id,
              AICharacterSpeechPrefs.isAutoSpeakEnabled(characterId: characterId) else { return }
        AISpeechPlayer.shared.speak(
            text: message.content,
            messageId: message.id,
            language: languageSettings.current
        )
    }

    private func dismissKeyboard() {
        isInputFocused = false
        showEmojiPanel = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func handleTypingEvent(_ typingEvent: (userId: Int, nickname: String, sessionId: Int, isTyping: Bool)) {
        guard typingEvent.sessionId == session.id else { return }
        guard typingEvent.userId != viewModel.currentUserId else { return }
        if typingEvent.isTyping {
            if !viewModel.typingUsers.contains(where: { $0.userId == typingEvent.userId }) {
                viewModel.typingUsers.append((userId: typingEvent.userId, nickname: typingEvent.nickname))
            }
        } else {
            viewModel.typingUsers.removeAll(where: { $0.userId == typingEvent.userId })
        }
    }

    private func handleRecalledMessage(_ event: (messageId: Int, sessionId: Int)) {
        guard event.sessionId == session.id else { return }
        viewModel.markMessageRecalled(messageId: event.messageId)
    }

    /// 发送后强制保持输入焦点（键盘「发送」/箭头按钮共用）
    private func keepInputFocused() {
        showEmojiPanel = false
        isVoiceInputMode = false
        isInputFocused = true
    }
    
    private func sendMessage() {
        guard !viewModel.isSending else { return }

        let trimmed = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasText = !trimmed.isEmpty
        let hasMedia = !viewModel.selectedImages.isEmpty || viewModel.selectedVideo != nil
        guard hasText || hasMedia else { return }

        let replyId = replyingToMessage?.id
        let receiverIdForRealChat = self.receiverIdForRealChat
        let isAIChat = self.isAIChat
        let images = viewModel.selectedImages
        let video = viewModel.selectedVideo

        // 纯文本：立刻清空并保持键盘，避免等网络才反馈
        if hasText {
            messageText = ""
            replyingToMessage = nil
            keepInputFocused()
        } else {
            // 仅媒体：可收起键盘
            dismissKeyboard()
        }

        viewModel.isSending = true

        Task { @MainActor in
            defer { viewModel.isSending = false }

            if !images.isEmpty {
                var remaining: [UIImage] = []
                for image in images {
                    guard let imageData = image.jpegData(compressionQuality: 0.8) else {
                        remaining.append(image)
                        viewModel.errorMessage = L10n.raw("有图片无法处理", "Couldn't process an image", lang: languageSettings.current)
                        continue
                    }
                    do {
                        let uploadResponse = try await APIService.shared.uploadImageAsync(imageData: imageData)
                        await viewModel.sendImageMessage(imageUrl: uploadResponse.url, receiverId: receiverIdForRealChat)
                    } catch {
                        remaining.append(image)
                        viewModel.errorMessage = L10n.raw("图片上传失败", "Image upload failed", lang: languageSettings.current)
                    }
                }
                viewModel.selectedImages = remaining
            }

            if let videoToSend = video {
                do {
                    let uploadResponse = try await APIService.shared.uploadVideoAsync(fileURL: videoToSend)
                    await viewModel.sendVideoMessage(videoUrl: uploadResponse.url, receiverId: receiverIdForRealChat)
                    viewModel.selectedVideo = nil
                } catch {
                    viewModel.errorMessage = L10n.raw("视频上传失败", "Video upload failed", lang: languageSettings.current)
                }
            }

            if hasText {
                if isAIChat && !AIConsentManager.hasConsent {
                    pendingAIContent = trimmed
                    pendingAIReplyId = replyId
                    showAIConsentSheet = true
                    keepInputFocused()
                    return
                }

                if isAIChat {
                    await setAITyping(true)
                    let ok = await viewModel.sendAIMessage(
                        content: trimmed,
                        replyToMessageId: replyId,
                        lang: languageSettings.current
                    )
                    await setAITyping(false)
                    if ok {
                        ChatDraftStore.clear(sessionId: session.id)
                        if let aiMsg = viewModel.messages.last(where: { $0.is_ai_generated }) {
                            maybeAutoSpeakAI(aiMsg)
                        }
                    }
                } else {
                    let ok = await viewModel.sendMessage(
                        content: trimmed,
                        receiverId: receiverIdForRealChat,
                        replyToMessageId: replyId
                    )
                    if ok { ChatDraftStore.clear(sessionId: session.id) }
                }
                keepInputFocused()
            }
        }
    }

    @MainActor
    private func setAITyping(_ typing: Bool) {
        if typing {
            if !viewModel.typingUsers.contains(where: { $0.userId == aiTypingPlaceholderUserId }) {
                viewModel.typingUsers.append((userId: aiTypingPlaceholderUserId, nickname: chatTitle))
            }
        } else {
            viewModel.typingUsers.removeAll(where: { $0.userId == aiTypingPlaceholderUserId })
        }
    }

    @ViewBuilder
    private var chatBackgroundView: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.97, blue: 0.98),
                    AppTheme.background,
                    Color(red: 0.94, green: 0.96, blue: 0.97)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            let opacity = min(max(authViewModel.currentUser?.chat_background_opacity ?? 0.18, 0.0), 1.0)
            if let bg = authViewModel.currentUser?.chat_background,
               !bg.isEmpty,
               let url = URL(string: bg) {
                SecureAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.clear
                }
                .opacity(opacity)
                .blur(radius: 0.2)
                .clipped()
            }
        }
    }
}

/// 聊天气泡旁头像（双方可见，可点预览）
struct ChatBubbleAvatar: View {
    let urlString: String?
    var fallbackName: String = ""
    var accentColor: Color = AppTheme.accentGreen
    var size: CGFloat = 36

    var body: some View {
        PreviewableAvatar(urlString: urlString) {
            Group {
                if let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !raw.isEmpty,
                   let url = URL(string: raw) {
                    SecureAsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        placeholder
                    }
                } else {
                    placeholder
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .accessibilityLabel(L10n.raw("头像", "Avatar", lang: .system))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [accentColor, accentColor.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Text(fallbackName.prefix(1).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundColor(.white)
            }
    }
}

struct MessageBubble: View {
    let message: Message
    let isCurrentUser: Bool
    var sentBubbleColor: Color? = nil
    var avatarURL: String? = nil
    var avatarFallbackName: String = ""
    /// 与上一条同发送者连续，收紧间距与圆角（微信分组感）
    var isGroupedWithPrevious: Bool = false
    var sendStatus: String? = nil
    var showReadReceipt: Bool = false
    var isHighlighted: Bool = false
    var onReply: (() -> Void)? = nil
    var onRecall: (() -> Void)? = nil
    var onForward: (() -> Void)? = nil
    var onAddSticker: (() -> Void)? = nil
    var onRetry: (() -> Void)? = nil
    var canRecall: Bool = false
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    private let mediaCornerRadius: CGFloat = 14
    private let bubbleMaxWidth: CGFloat = UIScreen.main.bounds.width * 0.62
    @State private var showImagePreview = false
    @State private var showVideoPreview = false
    @State private var addStickerToast = false
    
    private var accentColor: Color {
        sentBubbleColor ?? AppTheme.accentGreen
    }
    
    private var hasReplyBlock: Bool {
        // AI 自动回复会用 reply_to 做服务端幂等，不应在气泡里显示「引用」块（否则每条都像引用回复）
        guard !message.is_ai_generated else { return false }
        return (message.reply_to_message_id != nil || message.reply_to_content != nil) && message.is_recalled != true
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isCurrentUser {
                Spacer(minLength: 36)
            } else {
                ChatBubbleAvatar(
                    urlString: avatarURL,
                    fallbackName: avatarFallbackName,
                    accentColor: accentColor
                )
            }

            VStack(alignment: isCurrentUser ? .trailing : .leading, spacing: 3) {
                HStack(alignment: .bottom, spacing: 4) {
                    if isCurrentUser {
                        sendStatusIndicator
                    }
                    messageBody
                        .frame(maxWidth: bubbleMaxWidth, alignment: isCurrentUser ? .trailing : .leading)
                        .contextMenu { messageContextMenu }
                }
                if showReadReceipt {
                    Text(L10n.raw("已读", "Read", lang: languageSettings.current))
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .padding(.trailing, 2)
                }
            }

            if isCurrentUser {
                ChatBubbleAvatar(
                    urlString: avatarURL,
                    fallbackName: avatarFallbackName,
                    accentColor: accentColor
                )
            } else {
                Spacer(minLength: 36)
            }
        }
        .padding(.vertical, 1)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHighlighted ? Color.yellow.opacity(0.28) : Color.clear)
        )
        .animation(.easeInOut(duration: 0.2), value: isHighlighted)
    }

    @ViewBuilder
    private var sendStatusIndicator: some View {
        if sendStatus == "sending" {
            Image(systemName: "clock")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        } else if sendStatus == "failed" {
            Button {
                onRetry?()
            } label: {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var messageBody: some View {
        switch message.type {
        case .image:
            imageBubble
        case .video:
            videoBubble
        case .audio:
            if message.is_recalled == true {
                textBubbleContent(text: nil, isRecalled: true)
            } else if let audioUrl = message.file_url {
                AudioMessageBubbleView(
                    messageId: message.id,
                    audioUrl: audioUrl,
                    duration: message.duration,
                    isCurrentUser: isCurrentUser,
                    themeColor: accentColor,
                    lang: languageSettings.current,
                    isGroupedWithPrevious: isGroupedWithPrevious
                )
            } else {
                textBubbleContent(text: L10n.raw("[语音]", "[Voice]", lang: languageSettings.current), isRecalled: false)
            }
        case .location:
            if message.is_recalled == true {
                textBubbleContent(text: nil, isRecalled: true)
            } else if let payload = ParsedLocationPayload.parse(message.content) {
                LocationMessageCard(payload: payload)
                    .environmentObject(languageSettings)
            } else {
                textBubbleContent(
                    text: message.content.isEmpty ? L10n.raw("[位置]", "[Location]", lang: languageSettings.current) : message.content,
                    isRecalled: false
                )
            }
        case .file:
            textBubbleContent(
                text: message.is_recalled == true ? nil : (message.content.isEmpty ? L10n.raw("[文件]", "[File]", lang: languageSettings.current) : message.content),
                isRecalled: message.is_recalled == true
            )
        case .sticker:
            if message.is_recalled == true {
                textBubbleContent(text: nil, isRecalled: true)
            } else if let urlString = message.file_url {
                Group {
                    if Moment.isGifURL(urlString) {
                        RemoteAnimatedGIFView(url: urlString)
                            .frame(width: 120, height: 120)
                    } else if let url = URL(string: urlString) {
                        SecureAsyncImage(url: url) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            ProgressView()
                        }
                        .frame(width: 120, height: 120)
                    } else {
                        textBubbleContent(text: L10n.raw("[表情]", "[Sticker]", lang: languageSettings.current), isRecalled: false)
                    }
                }
            } else {
                textBubbleContent(text: L10n.raw("[表情]", "[Sticker]", lang: languageSettings.current), isRecalled: false)
            }
        default:
            textBubbleContent(
                text: message.is_recalled == true ? nil : message.content,
                isRecalled: message.is_recalled == true
            )
        }
    }

    @ViewBuilder
    private var imageBubble: some View {
        if let imageUrl = message.file_url, let url = URL(string: imageUrl) {
            AdaptiveRemoteImage(
                url: url,
                maxSize: CGSize(width: 200, height: 260),
                minSize: CGSize(width: 140, height: 140),
                cornerRadius: mediaCornerRadius,
                backgroundOpacity: 0.03,
                onTap: { showImagePreview = true }
            )
            .frame(width: 200, height: 200, alignment: .center)
            .clipped()
            .fullScreenCover(isPresented: $showImagePreview) {
                ChatImagePreviewView(url: url)
            }
        }
    }

    @ViewBuilder
    private var videoBubble: some View {
        if let videoUrl = message.file_url {
            VideoPlayerComponent(
                url: videoUrl,
                thumbnail: message.thumbnail_url,
                enableTapToTogglePlay: true,
                onOpenFullScreen: { showVideoPreview = true }
            )
            .frame(width: 200, height: 260)
            .clipShape(RoundedRectangle(cornerRadius: mediaCornerRadius, style: .continuous))
            .fullScreenCover(isPresented: $showVideoPreview) {
                if let u = URL(string: videoUrl) {
                    ChatVideoPreviewView(url: u)
                }
            }
        }
    }

    @ViewBuilder
    private func textBubbleContent(text: String?, isRecalled: Bool) -> some View {
        let displayText = text ?? L10n.raw("[消息已撤回]", "[Recalled]", lang: languageSettings.current)
        VStack(alignment: .leading, spacing: 6) {
            if hasReplyBlock {
                replyPreview
            }
            Text(displayText)
                .font(.system(size: 16))
                .foregroundColor(isCurrentUser ? .white : AppTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(displayText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, hasReplyBlock ? 10 : 9)
        .background(bubbleBackground)
        .clipShape(bubbleShape)
        .shadow(
            color: Color.black.opacity(isCurrentUser ? 0.06 : 0.03),
            radius: 4,
            y: 1
        )
    }

    private var replyPreview: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(isCurrentUser ? Color.white.opacity(0.85) : accentColor)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                if let name = message.reply_to_sender_name, !name.isEmpty {
                    Text(name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isCurrentUser ? Color.white.opacity(0.95) : accentColor)
                }
                Text(message.reply_to_content ?? message.content)
                    .font(.system(size: 12))
                    .foregroundColor(isCurrentUser ? Color.white.opacity(0.82) : AppTheme.secondaryText)
                    .lineLimit(2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isCurrentUser ? Color.white.opacity(0.14) : Color.black.opacity(0.04))
        )
    }

    private var bubbleBackground: Color {
        isCurrentUser ? accentColor : Color(.systemBackground)
    }

    private var bubbleShape: some Shape {
        let tip: CGFloat = isGroupedWithPrevious ? 14 : 5
        let round: CGFloat = 16
        if isCurrentUser {
            return AnyShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: round,
                    bottomLeadingRadius: round,
                    bottomTrailingRadius: tip,
                    topTrailingRadius: round,
                    style: .continuous
                )
            )
        }
        return AnyShape(
            UnevenRoundedRectangle(
                topLeadingRadius: tip,
                bottomLeadingRadius: round,
                bottomTrailingRadius: round,
                topTrailingRadius: round,
                style: .continuous
            )
        )
    }

    @ViewBuilder
    private var messageContextMenu: some View {
        if let onReply = onReply {
            Button { onReply() } label: {
                Label(L10n.raw("引用回复", "Quote", lang: languageSettings.current), systemImage: "arrowshape.turn.up.left")
            }
        }
        if message.type == .text && message.is_recalled != true {
            Button {
                UIPasteboard.general.string = message.content
            } label: {
                Label(L10n.raw("复制", "Copy", lang: languageSettings.current), systemImage: "doc.on.doc")
            }
        }
        if message.is_ai_generated,
           message.type == .text,
           message.is_recalled != true,
           !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Button {
                AISpeechPlayer.shared.toggle(
                    text: message.content,
                    messageId: message.id,
                    language: languageSettings.current
                )
            } label: {
                Label(L10n.raw("朗读", "Speak", lang: languageSettings.current), systemImage: "speaker.wave.2.fill")
            }
        }
        if let onForward, message.is_recalled != true {
            Button { onForward() } label: {
                Label(L10n.raw("转发", "Forward", lang: languageSettings.current), systemImage: "arrowshape.turn.up.right")
            }
        }
        if message.type == .sticker || message.type == .image,
           message.is_recalled != true,
           message.file_url != nil {
            Button {
                Task { await addStickerFromMessage() }
            } label: {
                Label(
                    L10n.raw("添加到我的表情", "Add to My Stickers", lang: languageSettings.current),
                    systemImage: "heart"
                )
            }
        }
        if canRecall, let onRecall = onRecall {
            Button(role: .destructive) { onRecall() } label: {
                Label(L10n.raw("撤回", "Recall", lang: languageSettings.current), systemImage: "arrow.uturn.backward")
            }
        }
    }

    private func addStickerFromMessage() async {
        guard let url = message.file_url, !url.isEmpty else { return }
        do {
            _ = try await APIService.shared.addCustomStickersAsync(imageUrls: [url])
            onAddSticker?()
        } catch {
            onAddSticker?()
        }
    }
}

private struct AnyShape: Shape {
    private let pathBuilder: (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        pathBuilder = { rect in
            shape.path(in: rect)
        }
    }

    func path(in rect: CGRect) -> Path {
        pathBuilder(rect)
    }
}

struct AudioMessageBubbleView: View {
    let messageId: Int
    let audioUrl: String
    let duration: Int?
    let isCurrentUser: Bool
    let themeColor: Color
    let lang: AppLanguage
    var isGroupedWithPrevious: Bool = false
    @ObservedObject private var player = AudioMessagePlayer.shared

    private var durationLabel: String {
        let sec = duration ?? 0
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }

    private var tipRadius: CGFloat { isGroupedWithPrevious ? 14 : 5 }

    var body: some View {
        Button {
            player.toggle(messageId: messageId, urlString: audioUrl)
        } label: {
            HStack(spacing: 8) {
                if player.loadingMessageId == messageId {
                    ProgressView()
                        .scaleEffect(0.85)
                        .tint(isCurrentUser ? .white : themeColor)
                } else {
                    Image(systemName: player.playingMessageId == messageId ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 22))
                }
                Text(durationLabel)
                    .font(.system(size: 15, weight: .medium))
            }
            .foregroundColor(isCurrentUser ? .white : themeColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isCurrentUser ? themeColor : Color(.systemBackground))
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: isCurrentUser ? 16 : tipRadius,
                    bottomLeadingRadius: 16,
                    bottomTrailingRadius: isCurrentUser ? tipRadius : 16,
                    topTrailingRadius: 16,
                    style: .continuous
                )
            )
            .shadow(color: Color.black.opacity(0.04), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
        .disabled(player.loadingMessageId == messageId)
    }
}

#Preview {
    NavigationStack {
        ChatDetailView(session: ChatSession(
            id: 1,
            user_id: 1,
            chat_type: "real",
            target_user_id: 2,
            virtual_character_id: nil,
            group_id: nil,
            title: "测试对话",
            last_message_at: nil,
            created_at: nil,
            updated_at: nil,
            target_nickname: "测试用户",
            target_avatar: nil,
            target_email: "test@example.com",
            virtual_character_name: nil,
            virtual_character_avatar: nil,
            group_name: nil,
            group_avatar: nil,
            last_message: nil,
            unread_count: nil
        ))
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
        .environmentObject(FriendsViewModel())
    }
}


