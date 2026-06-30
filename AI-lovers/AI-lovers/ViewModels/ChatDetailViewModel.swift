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
            self?.stopTyping()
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
            guard let self = self else { return }
            self.typingAnimationIndex = (self.typingAnimationIndex + 1) % 3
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
            
            messages = response.messages
            print("📥 [Chat] ✅ 消息已加载到视图，当前消息数: \(messages.count)")
            NotificationCenter.default.post(
                name: NSNotification.Name("SessionOpened"),
                object: nil,
                userInfo: ["sessionId": sessionId]
            )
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
    
    func sendMessage(content: String, receiverId: Int?, replyToMessageId: Int? = nil) async {
        isSending = true
        errorMessage = nil
        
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
            
            // 用服务器返回的消息替换临时消息
            if let index = messages.firstIndex(where: { $0.id < 0 || ($0.content == content && $0.sender_id == currentUserId) }) {
                messages[index] = response.message
            } else {
                messages.append(response.message)
            }
            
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
        } catch {
            errorMessage = L10n.err("发送消息失败：", "Failed to send message: ", error: error)
            print("❌ [ChatViewModel] 发送消息失败: \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("❌ [ChatViewModel] URL错误代码: \(urlError.code.rawValue)")
            }
        }
        
        isSending = false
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
    
    func sendAIMessage(content: String, lang: AppLanguage = L10n.lang) async {
        isSending = true
        defer { isSending = false }

        do {
            // 先把用户消息保存到数据库（AI会话不应写 receiver_id，传 nil）
            print("🤖 [AI] 保存用户消息 → sessionId=\(sessionId)")
            let userResp = try await apiService.sendMessageAsync(
                sessionId: sessionId,
                content: content,
                receiverId: nil
            )
            messages.append(userResp.message)

            // 再调用 AI 生成回复（后端会保存 AI 消息到数据库）
            print("🤖 [AI] 请求生成回复 → sessionId=\(sessionId), msgLen=\(content.count)")
            // 传 replyToMessageId 做幂等：网络断开/超时后重试也不会生成重复 AI 消息
            let aiResp = try await apiService.generateAIReplyAsync(
                sessionId: sessionId,
                message: content,
                replyToMessageId: userResp.message.id,
                lang: L10n.apiLanguageCode(from: lang)
            )
            messages.append(aiResp.message)
            print("🤖 [AI] ✅ 收到AI回复 messageId=\(aiResp.message.id)")
        } catch {
            if let apiError = error as? APIError, apiError.statusCode == 402, apiError.code == "AI_PAYMENT_REQUIRED" {
                errorMessage = nil
                showPaywall = true
                aiBillingStatus = try? await apiService.getAIBillingStatusAsync()
                print("💳 [Billing] 触发付费限制：\(apiError.message)")
                return
            }
            // 常见：iOS 侧请求超时，但服务端可能已经生成并保存了 AI 消息
            if let urlError = error as? URLError, urlError.code == .timedOut || urlError.code == .networkConnectionLost {
                // 避免在 UI 中显式提及“AI”，让体验更像真人聊天
                errorMessage = L10n.raw("网络不稳定，正在同步消息…", "Network unstable, syncing messages…", lang: L10n.lang)
                print("🤖 [AI] ⏱️ timedOut/networkConnectionLost，尝试刷新消息列表")
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await loadMessages()
                // loadMessages 会自行设置 errorMessage；这里清一下，避免一直红条
                if errorMessage == L10n.raw("网络不稳定，正在同步消息…", "Network unstable, syncing messages…", lang: L10n.lang) {
                    errorMessage = nil
                }
            } else {
                // 避免“AI”字样；保持与普通聊天一致的失败提示
                errorMessage = L10n.err("发送失败：", "Send failed: ", error: error)
            }
            print("🤖 [AI] ❌ 生成失败: \(error)")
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
            
            messages.append(response.message)
            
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
            
            messages.append(response.message)
            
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
            messages.append(response.message)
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
