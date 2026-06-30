import SwiftUI
import Combine

struct ChatDetailView: View {
    let session: ChatSession
    @StateObject private var viewModel = ChatDetailViewModel(sessionId: 0)
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) private var dismiss
    @State private var messageText = ""
    @FocusState private var isInputFocused: Bool
    @State private var showAIThinking = false
    @State private var replyingToMessage: Message? = nil
    @State private var showGroupInfo = false
    @State private var showAIConsentSheet = false
    @State private var pendingAIContent: String? = nil
    @StateObject private var voiceRecorder = VoiceRecorder()
    @State private var isVoiceInputMode = false
    @State private var voiceDragCancelled = false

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
                Task { await viewModel.loadMessages() }
            }
            .onReceive(SocketService.shared.$receivedMessage.compactMap { $0 }, perform: handleReceivedMessage)
            .onReceive(SocketService.shared.$typingEvent.compactMap { $0 }, perform: handleTypingEvent)
            .onReceive(SocketService.shared.$recalledMessage.compactMap { $0 }, perform: handleRecalledMessage)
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
        }
        .sheet(isPresented: $showAIConsentSheet) {
            AIConsentSheetView(
                onAgree: {
                    AIConsentManager.setConsentGiven()
                    showAIConsentSheet = false
                    viewModel.needsAIConsentPrompt = false
                    if let content = pendingAIContent {
                        pendingAIContent = nil
                        showAIThinking = true
                        Task {
                            await viewModel.sendAIMessage(
                                content: content,
                                lang: languageSettings.current
                            )
                            await MainActor.run { showAIThinking = false }
                        }
                    }
                    if viewModel.pendingVoiceForAI != nil {
                        showAIThinking = true
                        Task {
                            await viewModel.continueVoiceAIAfterConsent()
                            await MainActor.run { showAIThinking = false }
                        }
                    }
                },
                onDecline: {
                    showAIConsentSheet = false
                    if let content = pendingAIContent {
                        pendingAIContent = nil
                        messageText = content
                    }
                    viewModel.cancelPendingVoiceForAI()
                }
            )
            .environmentObject(languageSettings)
        }
        .sheet(isPresented: $viewModel.showSetRemark) {
            SetRemarkView(session: session, viewModel: viewModel)
                .onDisappear {
                    NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                }
        }
    }

    private var chatMainColumn: some View {
        ZStack {
            VStack(spacing: 0) {
                chatStatusBanners
                messagesScrollView
                chatInputArea
            }

            if voiceRecorder.isRecording {
                VoiceRecordingOverlay(
                    duration: voiceRecorder.recordingDuration,
                    isCancelled: voiceDragCancelled,
                    audioLevels: voiceRecorder.audioLevels,
                    themeColor: themeColor,
                    lang: languageSettings.current
                )
                .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: voiceRecorder.isRecording)
        .animation(.easeInOut(duration: 0.15), value: voiceDragCancelled)
        .sheet(isPresented: $viewModel.showImagePicker) {
            ImagePicker(selectedImages: $viewModel.selectedImages, maxSelection: 9)
        }
        .sheet(isPresented: $viewModel.showVideoPicker) {
            VideoPicker(selectedVideo: $viewModel.selectedVideo)
        }
    }

    @ViewBuilder
    private var chatStatusBanners: some View {
        if isAIChat && !AIConsentManager.hasConsent {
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

        if showAIThinking {
            HStack(spacing: 8) {
                Text(L10n.raw("对方正在输入", "Typing...", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(Color.gray)
                            .frame(width: 4, height: 4)
                            .opacity(0.5)
                            .scaleEffect(viewModel.typingAnimationIndex == index ? 1.5 : 1)
                            .animation(
                                Animation.easeInOut(duration: 0.5)
                                    .repeatForever()
                                    .delay(Double(index) * 0.2),
                                value: viewModel.typingAnimationIndex
                            )
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemBackground))
        }

        if let error = SocketService.shared.connectionError {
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
                        viewModel.needsAIConsentPrompt
                            ? "语音已发送，同意后即可获得 AI 回复"
                            : "使用 AI 功能前请先阅读并同意",
                        viewModel.needsAIConsentPrompt
                            ? "Voice sent. Accept to get an AI reply."
                            : "Review and accept before using AI.",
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
                        ForEach(viewModel.messages) { message in
                            messageRow(for: message)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)

                if let typingUser = viewModel.typingUsers.first {
                    HStack(spacing: 6) {
                        Text(L10n.effectiveLanguage(from: languageSettings.current) == .en ? "\(typingUser.nickname) is typing..." : "\(typingUser.nickname) 正在输入...")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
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
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
                }
            }
            .onChange(of: viewModel.messages.count) { newCount in
                if newCount > 0, let lastMessage = viewModel.messages.last {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }
            .onAppear {
                if let lastMessage = viewModel.messages.last {
                    proxy.scrollTo(lastMessage.id, anchor: .bottom)
                }
            }
        }
        .background(chatBackgroundView)
    }

    private func messageRow(for message: Message) -> some View {
        let isCurrentUser = (message.sender_id == viewModel.currentUserId) && !message.is_ai_generated
        let canRecall = isCurrentUser && !message.is_ai_generated && message.is_recalled != true && session.chatType == .real
        return MessageBubble(
            message: message,
            isCurrentUser: isCurrentUser,
            sentBubbleColor: themeColor,
            onReply: { replyingToMessage = message },
            onRecall: {
                Task { await viewModel.recallMessage(messageId: message.id) }
            },
            canRecall: canRecall
        )
        .id(message.id)
    }

    private var chatInputArea: some View {
        VStack(spacing: 0) {
            if let replyTo = replyingToMessage {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(themeColor)
                        .frame(width: 3)
                    Text(replyTo.content)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button { replyingToMessage = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Color(.systemGray3))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.secondarySystemGroupedBackground))
            }

            if !viewModel.selectedImages.isEmpty || viewModel.selectedVideo != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.selectedImages.indices, id: \.self) { index in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: viewModel.selectedImages[index])
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 64, height: 64)
                                    .clipped()
                                    .cornerRadius(10)
                                Button(action: { viewModel.selectedImages.remove(at: index) }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(.white)
                                        .background(Circle().fill(Color.black.opacity(0.5)))
                                }
                                .offset(x: 4, y: -4)
                            }
                        }
                        if let video = viewModel.selectedVideo {
                            ZStack(alignment: .topTrailing) {
                                VideoThumbnailView(video: video)
                                    .frame(width: 64, height: 64)
                                    .cornerRadius(10)
                                Button(action: { viewModel.selectedVideo = nil }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(.white)
                                        .background(Circle().fill(Color.black.opacity(0.5)))
                                }
                                .offset(x: 4, y: -4)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 80)
            }

            HStack(alignment: .bottom, spacing: 12) {
                Button {
                    isVoiceInputMode.toggle()
                    isInputFocused = false
                } label: {
                    Image(systemName: isVoiceInputMode ? "keyboard" : "mic.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.primary)
                }

                Menu {
                    Button(action: { viewModel.showImagePicker = true }) {
                        Label(L10n.raw("照片", "Photo", lang: languageSettings.current), systemImage: "photo")
                    }
                    Button(action: { viewModel.showVideoPicker = true }) {
                        Label(L10n.raw("视频", "Video", lang: languageSettings.current), systemImage: "video")
                    }
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 22))
                        .foregroundColor(.primary)
                }

                if isVoiceInputMode {
                    voiceHoldButton
                } else {
                    TextField(L10n.raw("消息", "Message...", lang: languageSettings.current), text: $messageText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(.systemGray6))
                        .cornerRadius(20)
                        .lineLimit(1...5)
                        .focused($isInputFocused)
                        .onSubmit { sendMessage() }
                        .onChange(of: messageText) { newValue in
                            if !newValue.isEmpty { viewModel.startTyping() }
                            else { viewModel.stopTyping() }
                        }

                    Button(action: sendMessage) {
                        Image(systemName: viewModel.isSending ? "hourglass" : "paperplane.fill")
                            .font(.system(size: 20))
                            .foregroundColor(canSend ? themeColor : Color(.systemGray3))
                            .rotationEffect(.degrees(viewModel.isSending ? 360 : 0))
                            .animation(viewModel.isSending ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: viewModel.isSending)
                    }
                    .disabled(!canSend || viewModel.isSending)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.systemBackground))
            .overlay(
                Rectangle()
                    .frame(height: 0.5)
                    .foregroundColor(Color(.separator)),
                alignment: .top
            )
        }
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
                HStack(spacing: 8) {
                    if let avatarUrl = session.displayAvatar, let url = URL(string: avatarUrl) {
                        SecureAsyncImage(url: url) { image in
                            image.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Circle().fill(Color(.systemGray5)).frame(width: 28, height: 28)
                        }
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(Color(.systemGray5))
                            .frame(width: 28, height: 28)
                            .overlay(Text(session.displayTitle.prefix(1).uppercased()).font(.caption2).foregroundColor(.secondary))
                    }
                    Text(chatTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
        }

        ToolbarItem(placement: .navigationBarTrailing) {
            Menu {
                if session.chatType == .group {
                    Button(action: { showGroupInfo = true }) {
                        Label(L10n.raw("群聊信息", "Group info", lang: languageSettings.current), systemImage: "person.3")
                    }
                } else {
                    Button(action: { viewModel.showUserInfo = true }) {
                        Label(L10n.raw("查看资料", "View profile", lang: languageSettings.current), systemImage: "person.circle")
                    }
                    if session.chatType == .real {
                        Button(action: { viewModel.showSetRemark = true }) {
                            Label(L10n.raw("设置备注", "Set remark", lang: languageSettings.current), systemImage: "pencil")
                        }
                    }
                }
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 20))
                    .foregroundColor(.primary)
            }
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
        Task {
            await viewModel.loadMessages()
            SocketService.shared.joinSession(session.id)
        }
    }

    private func handleDisappear() {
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
            if !viewModel.messages.contains(where: { $0.id == message.id }) {
                viewModel.messages.append(message)
            }
        }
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
    
    private func sendMessage() {
        // 设置发送状态
        viewModel.isSending = true
        
        Task {
            defer {
                viewModel.isSending = false
            }
            
            let receiverIdForRealChat = self.receiverIdForRealChat

            // 先上传图片/视频
            if !viewModel.selectedImages.isEmpty {
                let images = viewModel.selectedImages
                viewModel.selectedImages = [] // 先清空，避免重复发送
                for image in images {
                    if let imageData = image.jpegData(compressionQuality: 0.8) {
                        do {
                            let uploadResponse = try await APIService.shared.uploadImageAsync(imageData: imageData)
                            await viewModel.sendImageMessage(imageUrl: uploadResponse.url, receiverId: receiverIdForRealChat)
                        } catch {
                            viewModel.errorMessage = L10n.raw("图片上传失败", "Image upload failed", lang: languageSettings.current)
                        }
                    }
                }
            }
            
            if let video = viewModel.selectedVideo {
                let videoToSend = video
                viewModel.selectedVideo = nil // 先清空，避免重复发送
                do {
                    let uploadResponse = try await APIService.shared.uploadVideoAsync(fileURL: videoToSend)
                    await viewModel.sendVideoMessage(videoUrl: uploadResponse.url, receiverId: receiverIdForRealChat)
                } catch {
                    viewModel.errorMessage = L10n.raw("视频上传失败", "Video upload failed", lang: languageSettings.current)
                }
            }
            
            // 发送文本消息
            if !messageText.trimmingCharacters(in: .whitespaces).isEmpty {
                let content = messageText
                let replyId = replyingToMessage?.id
                let isAIChat = self.isAIChat

                if isAIChat && !AIConsentManager.hasConsent {
                    await MainActor.run {
                        pendingAIContent = content
                        messageText = ""
                        replyingToMessage = nil
                        showAIConsentSheet = true
                    }
                    return
                }

                await MainActor.run {
                    messageText = ""
                    replyingToMessage = nil
                }

                if isAIChat {
                    showAIThinking = true
                    await viewModel.sendAIMessage(
                        content: content,
                        lang: languageSettings.current
                    )
                    showAIThinking = false
                } else {
                    await viewModel.sendMessage(content: content, receiverId: receiverIdForRealChat, replyToMessageId: replyId)
                }
            }
        }
    }

    @ViewBuilder
    private var chatBackgroundView: some View {
        ZStack {
            // 默认背景
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(.systemGroupedBackground),
                    Color(.secondarySystemGroupedBackground)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )

            // 用户自定义聊天背景（上传后的 URL）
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

struct MessageBubble: View {
    let message: Message
    let isCurrentUser: Bool
    var sentBubbleColor: Color? = nil
    var onReply: (() -> Void)? = nil
    var onRecall: (() -> Void)? = nil
    var canRecall: Bool = false
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    private let mediaCornerRadius: CGFloat = 14
    @State private var showImagePreview = false
    @State private var showVideoPreview = false
    
    private var hasReplyBlock: Bool {
        (message.reply_to_message_id != nil || message.reply_to_content != nil) && message.is_recalled != true
    }
    
    var body: some View {
        Group {
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: isCurrentUser ? .trailing : .leading, spacing: 0) {
                    // 引用回复块（微信风格：左侧竖线 + 被引用内容预览）
                    if hasReplyBlock {
                        HStack(alignment: .center, spacing: 8) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(isCurrentUser ? Color.white.opacity(0.7) : AppTheme.accentGreen)
                                .frame(width: 3)
                            VStack(alignment: .leading, spacing: 2) {
                                if let name = message.reply_to_sender_name, !name.isEmpty {
                                    Text(name)
                                        .font(AppTheme.Typography.caption)
                                        .foregroundColor(isCurrentUser ? Color.white.opacity(0.9) : AppTheme.accentGreen)
                                }
                                Text(message.reply_to_content ?? message.content)
                                    .font(AppTheme.Typography.caption)
                                    .foregroundColor(isCurrentUser ? Color.white.opacity(0.8) : AppTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .padding(.bottom, 4)
                    }
                    
                    Group {
                        switch message.type {
                        case .image:
                            if let imageUrl = message.file_url, let url = URL(string: imageUrl) {
                                ZStack(alignment: .bottomTrailing) {
                                    AdaptiveRemoteImage(
                                        url: url,
                                        maxSize: CGSize(width: 280, height: 360),
                                        minSize: CGSize(width: 120, height: 120),
                                        cornerRadius: mediaCornerRadius,
                                        backgroundOpacity: 0.03,
                                        onTap: { showImagePreview = true }
                                    )
                                    .fullScreenCover(isPresented: $showImagePreview) {
                                        ChatImagePreviewView(url: url)
                                    }
                                    
                                    // Telegram风格：时间显示在图片右下角
                                    if let timestamp = message.timestamp {
                                        Text(formatTime(timestamp))
                                            .font(.system(size: 11))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.black.opacity(0.4))
                                            .cornerRadius(8)
                                            .padding(6)
                                    }
                                }
                            }
                        case .video:
                            if let videoUrl = message.file_url {
                                ZStack(alignment: .bottomTrailing) {
                                    // 使用可点击播放的组件（原 VideoPlayerView 仅展示，无法播放）
                                    VideoPlayerComponent(
                                        url: videoUrl,
                                        thumbnail: message.thumbnail_url,
                                        enableTapToTogglePlay: true,
                                        onOpenFullScreen: {
                                            showVideoPreview = true
                                        }
                                    )
                                    .frame(maxWidth: 280, maxHeight: 280)
                                    .clipShape(RoundedRectangle(cornerRadius: mediaCornerRadius, style: .continuous))
                                    .fullScreenCover(isPresented: $showVideoPreview) {
                                        if let u = URL(string: videoUrl) {
                                            ChatVideoPreviewView(url: u)
                                        }
                                    }
                                    
                                    if let timestamp = message.timestamp {
                                        Text(formatTime(timestamp))
                                            .font(.system(size: 11))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.black.opacity(0.4))
                                            .cornerRadius(8)
                                            .padding(6)
                                    }
                                }
                            }
                        case .audio:
                            if message.is_recalled == true {
                                bubbleContent(text: nil, isRecalled: true)
                            } else if let audioUrl = message.file_url {
                                AudioMessageBubbleView(
                                    messageId: message.id,
                                    audioUrl: audioUrl,
                                    duration: message.duration,
                                    isCurrentUser: isCurrentUser,
                                    themeColor: sentBubbleColor ?? AppTheme.accentGreen,
                                    lang: languageSettings.current
                                )
                            } else {
                                bubbleContent(text: L10n.raw("[语音]", "[Voice]", lang: languageSettings.current), isRecalled: false)
                            }
                        case .location:
                            bubbleContent(
                                text: message.is_recalled == true ? nil : (message.content.isEmpty ? L10n.raw("[位置]", "[Location]", lang: languageSettings.current) : message.content),
                                isRecalled: message.is_recalled == true
                            )
                        case .file:
                            bubbleContent(
                                text: message.is_recalled == true ? nil : (message.content.isEmpty ? L10n.raw("[文件]", "[File]", lang: languageSettings.current) : message.content),
                                isRecalled: message.is_recalled == true
                            )
                        default:
                            bubbleContent(
                                text: message.is_recalled == true ? nil : message.content,
                                isRecalled: message.is_recalled == true
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .contextMenu {
                    if let onReply = onReply {
                        Button {
                            onReply()
                        } label: {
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
                    if canRecall, let onRecall = onRecall {
                        Button(role: .destructive) {
                            onRecall()
                        } label: {
                            Label(L10n.raw("撤回", "Recall", lang: languageSettings.current), systemImage: "arrow.uturn.backward")
                        }
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: isCurrentUser ? .trailing : .leading).combined(with: .opacity),
                    removal: .opacity
                ))
                .frame(maxWidth: .infinity, alignment: isCurrentUser ? .trailing : .leading)
            }
        }
    }
}

private extension MessageBubble {
    @ViewBuilder
    func bubbleContent(text: String?, isRecalled: Bool) -> some View {
        let displayText = text ?? L10n.raw("[消息已撤回]", "[Recalled]", lang: languageSettings.current)
        HStack(alignment: .bottom, spacing: 6) {
            Text(displayText)
                .font(AppTheme.Typography.body)
                .foregroundColor(isCurrentUser ? .white : AppTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let timestamp = message.timestamp {
                Text(formatTime(timestamp))
                    .font(AppTheme.Typography.caption)
                    .foregroundColor(isCurrentUser ? Color.white.opacity(0.85) : AppTheme.secondaryText)
                    .padding(.leading, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            isCurrentUser ? (sentBubbleColor ?? AppTheme.accentGreen) : Color(.systemGray5)
        )
        .cornerRadius(20)
    }
    
    func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            return formatter.string(from: date)
        } else if calendar.isDateInYesterday(date) {
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            return L10n.raw("昨天 ", "Yesterday ", lang: languageSettings.current) + formatter.string(from: date)
            } else {
                formatter.dateFormat = "MM/dd HH:mm"
                return formatter.string(from: date)
            }
    }
}

struct AudioMessageBubbleView: View {
    let messageId: Int
    let audioUrl: String
    let duration: Int?
    let isCurrentUser: Bool
    let themeColor: Color
    let lang: AppLanguage
    @ObservedObject private var player = AudioMessagePlayer.shared

    private var durationLabel: String {
        let sec = duration ?? 0
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }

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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(isCurrentUser ? themeColor : Color(.systemGray6))
            .cornerRadius(16)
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
        }
    }


