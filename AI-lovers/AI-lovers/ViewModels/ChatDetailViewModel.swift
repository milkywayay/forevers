import Foundation
import Combine
import UIKit
import PhotosUI

#if canImport(SocketIO)
import SocketIO
#endif

@MainActor
class ChatDetailViewModel: ObservableObject {
    @Published var messages: [Message] = []
    @Published var isLoading = false
    @Published var isSending = false
    @Published var errorMessage: String?
    @Published var showPaywall: Bool = false
    @Published var aiBillingStatus: AIBillingStatus? = nil
    @Published var selectedImages: [UIImage] = []
    @Published var selectedVideo: URL?
    @Published var showImagePicker = false
    @Published var showVideoPicker = false
    @Published var showUserInfo = false
    @Published var showSetRemark = false
    @Published var isTyping = false
    @Published var typingUsers: [(userId: Int, nickname: String)] = []
    @Published var typingAnimationIndex = 0
    /// 语音已发出但尚未同意 AI 数据共享，需引导用户同意后继续 AI 回复
    @Published var pendingVoiceForAI: PendingVoiceAI? = nil
    @Published var needsAIConsentPrompt = false
    /// 乐观消息发送状态：optimisticId -> sending / failed / sent
    @Published var messageSendStatus: [Int: String] = [:]
    /// 对方已读游标（真实单聊）
    @Published var peerLastReadMessageId: Int = 0
    
    let sessionId: Int
    var currentUserId: Int = 0
    private var typingTimer: Timer?
    private var typingAnimationTimer: Timer?
    
    func setCurrentUserId(_ userId: Int) {
        currentUserId = userId
    }
    
    // 用户开始输入
    func startTyping() {
        guard !isTyping else { return }
        
        isTyping = true
        print("⌨️ [ChatViewModel] 用户开始输入")
        
        #if canImport(SocketIO)
        SocketService.shared.socket?.emit("typing", ["session_id": sessionId])
        #endif
        
        // 设置定时器，5秒后自动停止"正在输入"状态
        typingTimer?.invalidate()
        typingTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.stopTyping()
            }
        }
    }
    
    // 用户停止输入
    func stopTyping() {
        guard isTyping else { return }
        
        isTyping = false
        print("⌨️ [ChatViewModel] 用户停止输入")
        
        #if canImport(SocketIO)
        SocketService.shared.socket?.emit("stop_typing", ["session_id": sessionId])
        #endif
        
        typingTimer?.invalidate()
        typingTimer = nil
    }
    
    private let apiService = APIService.shared
    
    init(sessionId: Int) {
        self.sessionId = sessionId
        
        // 启动"正在输入"动画定时器
        typingAnimationTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.typingAnimationIndex = (self.typingAnimationIndex + 1) % 3
            }
        }
    }
    
    deinit {
        typingAnimationTimer?.invalidate()
        typingTimer?.invalidate()
    }
    
    func loadMessages() async {
        isLoading = true
        errorMessage = nil
        
        print("📥 [Chat] ========== 开始加载消息 ==========")
        print("📥 [Chat] 会话ID: \(sessionId)")
        print("📥 [Chat] 当前用户ID: \(currentUserId)")
        
        do {
            let response = try await apiService.getMessagesAsync(sessionId: sessionId)
            print("📥 [Chat] ✅ 收到响应，消息数量: \(response.messages.count)")
            print("📥 [Chat] 分页信息: 总数=\(response.pagination.total), 当前页=\(response.pagination.page)")
            
            if response.messages.isEmpty {
                print("📥 [Chat] ⚠️ 消息列表为空")
            } else {
                print("📥 [Chat] 第一条消息ID: \(response.messages.first?.id ?? 0)")
                print("📥 [Chat] 最后一条消息ID: \(response.messages.last?.id ?? 0)")
            }
            
            let pendingOptimistic = messages.filter { $0.id < 0 }
            var merged = response.messages
            for item in pendingOptimistic {
                let already = merged.contains {
                    $0.sender_id == item.sender_id
                        && $0.content == item.content
                        && $0.message_type == item.message_type
                }
                if !already {
                    merged.append(item)
                }
            }
            messages = merged
            if let peerRead = response.peer_last_read_message_id {
                peerLastReadMessageId = peerRead
            }
            print("📥 [Chat] ✅ 消息已加载到视图，当前消息数: \(messages.count)")
            NotificationCenter.default.post(
                name: NSNotification.Name("SessionOpened"),
                object: nil,
                userInfo: ["sessionId": sessionId]
            )
            await markSessionReadIfNeeded()
        } catch {
            errorMessage = L10n.err("加载消息失败：", "Failed to load messages: ", error: error)
            print("📥 [Chat] ❌ 加载消息失败: \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("📥 [Chat] URL错误代码: \(urlError.code.rawValue)")
            }
        }
        
        isLoading = false
        print("📥 [Chat] ==========================================")
    }
    
    private var nextOptimisticId: Int = -1

    /// 将当前会话标记已读（取本地最大正 id）
    func markSessionReadIfNeeded() async {
        let lastId = messages.filter { $0.id > 0 }.map(\.id).max() ?? 0
        guard lastId > 0 else { return }
        do {
            _ = try await apiService.markSessionReadAsync(sessionId: sessionId, lastReadMessageId: lastId)
        } catch {
            print("📥 [Chat] mark-read 失败: \(error.localizedDescription)")
        }
    }

    /// 插入或替换消息（去重乐观消息 / Socket 回声）
    func upsertMessage(_ message: Message) {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            messages[index] = message
            return
        }
        // 用服务端消息替换本地乐观消息（负 id）
        if message.sender_id == currentUserId,
           let index = messages.firstIndex(where: {
               $0.id < 0
                   && $0.sender_id == message.sender_id
                   && $0.message_type == message.message_type
                   && $0.content == message.content
           }) {
            let oldId = messages[index].id
            messages[index] = message
            messageSendStatus.removeValue(forKey: oldId)
            messageSendStatus[message.id] = "sent"
            return
        }
        messages.append(message)
    }

    private func makeOptimisticTextMessage(
        content: String,
        receiverId: Int?,
        replyToMessageId: Int?
    ) -> Message {
        nextOptimisticId -= 1
        let replySource = replyToMessageId.flatMap { id in messages.first(where: { $0.id == id }) }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return Message(
            id: nextOptimisticId,
            session_id: sessionId,
            sender_id: currentUserId,
            receiver_id: receiverId,
            content: content,
            message_type: "text",
            is_ai_generated: false,
            reply_to_message_id: replyToMessageId,
            created_at: formatter.string(from: Date()),
            sender_nickname: nil,
            sender_avatar: nil,
            reply_to_content: replySource?.content,
            reply_to_sender_name: replySource?.sender_nickname
        )
    }
    
    @discardableResult
    func sendMessage(content: String, receiverId: Int?, replyToMessageId: Int? = nil) async -> Bool {
        isSending = true
        errorMessage = nil

        let optimistic = makeOptimisticTextMessage(
            content: content,
            receiverId: receiverId,
            replyToMessageId: replyToMessageId
        )
        messages.append(optimistic)
        messageSendStatus[optimistic.id] = "sending"
        
        print("📤 [ChatViewModel] 开始发送消息: \(content), 引用: \(replyToMessageId ?? 0)")
        
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: content,
                receiverId: receiverId,
                replyToMessageId: replyToMessageId
            )
            
            print("📤 [ChatViewModel] ✅ 消息发送成功，ID: \(response.message.id)")
            print("📤 [ChatViewModel] 接收者会话ID: \(response.receiver_session_id ?? 0)")
            
            // 发送成功后顺带上报推送 token（确保后端有 device token 用于推送）
            Task { await PushTokenManager.shared.syncToServerIfPossible() }
            
            upsertMessage(response.message)
            
            // 通知会话列表更新最后一条消息（立即更新，不等待Socket）
            Task { @MainActor in
                NotificationCenter.default.post(
                    name: NSNotification.Name("MessageSent"),
                    object: nil,
                    userInfo: [
                        "sessionId": sessionId,
                        "lastMessage": content,
                        "lastMessageAt": response.message.created_at
                    ]
                )
            }
            
            // 不再通过 Socket emit send_message：后端 HTTP 已向发送方/接收方推送 new_message，再 emit 会导致接收方收到两条（session_id 不同）
            isSending = false
            return true
        } catch {
            // 保留乐观气泡并标记失败，支持重试
            messageSendStatus[optimistic.id] = "failed"
            errorMessage = L10n.err("发送消息失败：", "Failed to send message: ", error: error)
            print("❌ [ChatViewModel] 发送消息失败: \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("❌ [ChatViewModel] URL错误代码: \(urlError.code.rawValue)")
            }
            isSending = false
            return false
        }
    }

    /// 重试失败的乐观消息（无 client_msg_id 时先拉消息去重，避免重复发送）
    func retryFailedMessage(messageId: Int) async {
        guard let msg = messages.first(where: { $0.id == messageId }),
              messageSendStatus[messageId] == "failed" else { return }

        // Remove optimistic failed bubble before resend / reconcile.
        messages.removeAll { $0.id == messageId }
        messageSendStatus.removeValue(forKey: messageId)
        errorMessage = nil

        await loadMessages()
        if messages.contains(where: {
            $0.id > 0
                && $0.sender_id == currentUserId
                && $0.content == msg.content
                && $0.message_type == msg.message_type
                && !$0.is_ai_generated
        }) {
            return
        }

        // Still missing on server — resend with a fresh optimistic bubble.
        nextOptimisticId -= 1
        let retryId = nextOptimisticId
        let optimistic = Message(
            id: retryId,
            session_id: sessionId,
            sender_id: currentUserId,
            receiver_id: msg.receiver_id,
            content: msg.content,
            message_type: msg.message_type,
            file_url: msg.file_url,
            thumbnail_url: msg.thumbnail_url,
            file_size: msg.file_size,
            duration: msg.duration,
            is_ai_generated: msg.is_ai_generated,
            is_recalled: msg.is_recalled,
            reply_to_message_id: msg.reply_to_message_id,
            created_at: msg.created_at,
            sender_nickname: msg.sender_nickname,
            sender_avatar: msg.sender_avatar,
            reply_to_content: msg.reply_to_content,
            reply_to_sender_name: msg.reply_to_sender_name
        )
        messages.append(optimistic)
        messageSendStatus[retryId] = "sending"
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: msg.content,
                messageType: msg.message_type,
                fileUrl: msg.file_url,
                receiverId: msg.receiver_id,
                replyToMessageId: msg.reply_to_message_id,
                duration: msg.duration
            )
            messages.removeAll { $0.id == retryId }
            messageSendStatus.removeValue(forKey: retryId)
            upsertMessage(response.message)
            notifyLastMessage(
                msg.message_type == "text" ? msg.content : L10n.mediaPlaceholder(msg.message_type),
                at: response.message.created_at
            )
        } catch {
            messageSendStatus[retryId] = "failed"
            errorMessage = L10n.err("重试发送失败：", "Retry failed: ", error: error)
        }
    }
    
    /// 撤回消息（仅自己发送的、且未撤回的）
    func recallMessage(messageId: Int) async {
        do {
            _ = try await apiService.recallMessage(sessionId: sessionId, messageId: messageId).async()
            markMessageRecalled(messageId: messageId)
        } catch {
            errorMessage = L10n.raw("撤回失败", "Recall failed", lang: L10n.lang)
        }
    }

    func markMessageRecalled(messageId: Int) {
        messages = messages.map { msg in
            guard msg.id == messageId else { return msg }
            return Message(
                id: msg.id,
                session_id: msg.session_id,
                sender_id: msg.sender_id,
                receiver_id: msg.receiver_id,
                content: msg.content,
                message_type: msg.message_type,
                file_url: msg.file_url,
                thumbnail_url: msg.thumbnail_url,
                file_size: msg.file_size,
                duration: msg.duration,
                is_ai_generated: msg.is_ai_generated,
                is_recalled: true,
                reply_to_message_id: msg.reply_to_message_id,
                created_at: msg.created_at,
                sender_nickname: msg.sender_nickname,
                sender_avatar: msg.sender_avatar,
                reply_to_content: msg.reply_to_content,
                reply_to_sender_name: msg.reply_to_sender_name
            )
        }
    }
    
    @discardableResult
    func sendAIMessage(content: String, replyToMessageId: Int? = nil, lang: AppLanguage = L10n.lang) async -> Bool {
        isSending = true
        defer { isSending = false }

        let optimistic = makeOptimisticTextMessage(
            content: content,
            receiverId: nil,
            replyToMessageId: replyToMessageId
        )
        messages.append(optimistic)
        messageSendStatus[optimistic.id] = "sending"

        do {
            print("🤖 [AI] 保存用户消息 → sessionId=\(sessionId)")
            let userResp = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: content,
                receiverId: nil,
                replyToMessageId: replyToMessageId
            )
            upsertMessage(userResp.message)
            NotificationCenter.default.post(
                name: NSNotification.Name("MessageSent"),
                object: nil,
                userInfo: [
                    "sessionId": sessionId,
                    "lastMessage": content,
                    "lastMessageAt": userResp.message.created_at
                ]
            )

            print("🤖 [AI] 请求生成回复 → sessionId=\(sessionId), msgLen=\(content.count)")
            let aiResp = try await apiService.generateAIReplyAsync(
                sessionId: sessionId,
                message: content,
                replyToMessageId: userResp.message.id,
                lang: L10n.apiLanguageCode(from: lang)
            )
            upsertMessage(aiResp.message)
            NotificationCenter.default.post(
                name: NSNotification.Name("MessageSent"),
                object: nil,
                userInfo: [
                    "sessionId": sessionId,
                    "lastMessage": aiResp.message.content,
                    "lastMessageAt": aiResp.message.created_at
                ]
            )
            print("🤖 [AI] ✅ 收到AI回复 messageId=\(aiResp.message.id)")
            return true
        } catch {
            messageSendStatus[optimistic.id] = "failed"
            if let apiError = error as? APIError, apiError.statusCode == 402, apiError.code == "AI_PAYMENT_REQUIRED" {
                errorMessage = nil
                showPaywall = true
                aiBillingStatus = try? await apiService.getAIBillingStatusAsync()
                print("💳 [Billing] 触发付费限制：\(apiError.message)")
                return false
            }
            if let urlError = error as? URLError, urlError.code == .timedOut || urlError.code == .networkConnectionLost {
                errorMessage = L10n.raw("网络不稳定，正在同步消息…", "Network unstable, syncing messages…", lang: L10n.lang)
                print("🤖 [AI] ⏱️ timedOut/networkConnectionLost，尝试刷新消息列表")
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await loadMessages()
                if errorMessage == L10n.raw("网络不稳定，正在同步消息…", "Network unstable, syncing messages…", lang: L10n.lang) {
                    errorMessage = nil
                }
                return true
            } else {
                errorMessage = L10n.err("发送失败：", "Send failed: ", error: error)
            }
            print("🤖 [AI] ❌ 生成失败: \(error)")
            return false
        }
    }
    
    func sendImageMessage(imageUrl: String, receiverId: Int?) async {
        // 不在这里设置 isSending，由调用方统一管理
        errorMessage = nil
        
        do {
            // 通过API发送图片消息（保存到数据库）
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: L10n.mediaPlaceholder("image"),
                messageType: "image",
                fileUrl: imageUrl,
                receiverId: receiverId
            )
            
            upsertMessage(response.message)
            
            // 通知会话列表更新最后一条消息（立即更新，不等待Socket）
            let messageContent = L10n.mediaPlaceholder("image")
            Task { @MainActor in
                NotificationCenter.default.post(
                    name: NSNotification.Name("MessageSent"),
                    object: nil,
                    userInfo: [
                        "sessionId": sessionId,
                        "lastMessage": messageContent,
                        "lastMessageAt": response.message.created_at
                    ]
                )
            }
            
            // 不再通过 Socket emit send_message：后端 HTTP 已推送 new_message，避免重复
        } catch {
            errorMessage = L10n.err("发送图片失败：", "Failed to send image: ", error: error)
            print("❌ [Chat] 发送图片失败: \(error.localizedDescription)")
        }
    }
    
    func sendVideoMessage(videoUrl: String, receiverId: Int?) async {
        // 不在这里设置 isSending，由调用方统一管理
        errorMessage = nil
        
        do {
            // 通过API发送视频消息（保存到数据库）
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: L10n.mediaPlaceholder("video"),
                messageType: "video",
                fileUrl: videoUrl,
                receiverId: receiverId
            )
            
            upsertMessage(response.message)
            
            // 通知会话列表更新最后一条消息（立即更新，不等待Socket）
            let messageContent = L10n.mediaPlaceholder("video")
            Task { @MainActor in
                NotificationCenter.default.post(
                    name: NSNotification.Name("MessageSent"),
                    object: nil,
                    userInfo: [
                        "sessionId": sessionId,
                        "lastMessage": messageContent,
                        "lastMessageAt": response.message.created_at
                    ]
                )
            }
            
            // 不再通过 Socket emit send_message：后端 HTTP 已推送 new_message，避免重复
        } catch {
            errorMessage = L10n.err("发送视频失败：", "Failed to send video: ", error: error)
            print("❌ [Chat] 发送视频失败: \(error.localizedDescription)")
        }
    }

    func sendAudioMessage(audioUrl: String, durationSeconds: Int, receiverId: Int?) async -> Message? {
        errorMessage = nil
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: L10n.mediaPlaceholder("audio"),
                messageType: "audio",
                fileUrl: audioUrl,
                receiverId: receiverId,
                duration: durationSeconds
            )
            upsertMessage(response.message)
            let messageContent = L10n.mediaPlaceholder("audio")
            NotificationCenter.default.post(
                name: NSNotification.Name("MessageSent"),
                object: nil,
                userInfo: [
                    "sessionId": sessionId,
                    "lastMessage": messageContent,
                    "lastMessageAt": response.message.created_at
                ]
            )
            return response.message
        } catch {
            errorMessage = L10n.err("发送语音失败：", "Failed to send voice: ", error: error)
            return nil
        }
    }

    func sendStickerMessage(sticker: Sticker, receiverId: Int?) async {
        errorMessage = nil
        isSending = true
        defer { isSending = false }
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: "\(sticker.id)",
                messageType: "sticker",
                fileUrl: sticker.image_url,
                receiverId: receiverId
            )
            upsertMessage(response.message)
            notifyLastMessage(L10n.mediaPlaceholder("sticker"), at: response.message.created_at)
        } catch {
            errorMessage = L10n.err("发送表情失败：", "Failed to send sticker: ", error: error)
        }
    }

    func sendLocationMessage(latitude: Double, longitude: Double, placeName: String?, receiverId: Int?) async {
        errorMessage = nil
        isSending = true
        defer { isSending = false }
        let content = ParsedLocationPayload.encode(name: placeName, latitude: latitude, longitude: longitude)
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: content,
                messageType: "location",
                receiverId: receiverId
            )
            upsertMessage(response.message)
            notifyLastMessage(L10n.mediaPlaceholder("location"), at: response.message.created_at)
        } catch {
            errorMessage = L10n.err("发送位置失败：", "Failed to send location: ", error: error)
        }
    }

    func sendFileMessage(fileUrl: String, fileName: String, receiverId: Int?) async {
        errorMessage = nil
        isSending = true
        defer { isSending = false }
        do {
            let response = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: fileName,
                messageType: "file",
                fileUrl: fileUrl,
                receiverId: receiverId
            )
            upsertMessage(response.message)
            notifyLastMessage(L10n.mediaPlaceholder("file"), at: response.message.created_at)
        } catch {
            errorMessage = L10n.err("发送文件失败：", "Failed to send file: ", error: error)
        }
    }

    func forwardMessage(_ message: Message, toSessionId: Int, receiverId: Int?) async {
        do {
            _ = try await apiService.sendMessageAsync(
                sessionId: toSessionId,
                content: message.content,
                messageType: message.message_type,
                fileUrl: message.file_url,
                receiverId: receiverId
            )
        } catch {
            errorMessage = L10n.err("转发失败：", "Forward failed: ", error: error)
        }
    }

    private func notifyLastMessage(_ text: String, at createdAt: String) {
        NotificationCenter.default.post(
            name: NSNotification.Name("MessageSent"),
            object: nil,
            userInfo: [
                "sessionId": sessionId,
                "lastMessage": text,
                "lastMessageAt": createdAt
            ]
        )
    }

    /// 发送语音；AI 会话时尝试识别后触发 AI 文字回复
    func sendVoiceMessage(
        fileURL: URL,
        durationSeconds: Int,
        receiverId: Int?,
        isAIChat: Bool,
        lang: AppLanguage
    ) async {
        isSending = true
        defer { isSending = false }
        do {
            let upload = try await apiService.uploadAudioAsync(fileURL: fileURL)
            _ = await sendAudioMessage(audioUrl: upload.url, durationSeconds: durationSeconds, receiverId: receiverId)

            guard isAIChat else {
                try? FileManager.default.removeItem(at: fileURL)
                return
            }

            if !AIConsentManager.hasConsent {
                pendingVoiceForAI = PendingVoiceAI(
                    fileURL: fileURL,
                    durationSeconds: durationSeconds,
                    receiverId: receiverId,
                    lang: lang
                )
                needsAIConsentPrompt = true
                return
            }

            if let transcript = await SpeechTranscriber.transcribe(fileURL: fileURL, lang: lang), !transcript.isEmpty {
                await sendAIMessage(content: transcript, lang: lang)
            }
            try? FileManager.default.removeItem(at: fileURL)
        } catch {
            errorMessage = L10n.err("发送语音失败：", "Failed to send voice: ", error: error)
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    func continueVoiceAIAfterConsent() async {
        guard let pending = pendingVoiceForAI else { return }
        pendingVoiceForAI = nil
        needsAIConsentPrompt = false
        defer { try? FileManager.default.removeItem(at: pending.fileURL) }
        if let transcript = await SpeechTranscriber.transcribe(fileURL: pending.fileURL, lang: pending.lang), !transcript.isEmpty {
            await sendAIMessage(content: transcript, lang: pending.lang)
        }
    }

    func cancelPendingVoiceForAI() {
        if let pending = pendingVoiceForAI {
            try? FileManager.default.removeItem(at: pending.fileURL)
        }
        pendingVoiceForAI = nil
        needsAIConsentPrompt = false
    }
}

struct PendingVoiceAI {
    let fileURL: URL
    let durationSeconds: Int
    let receiverId: Int?
    let lang: AppLanguage
}
