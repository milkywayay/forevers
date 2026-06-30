import Foundation
import Combine
import UIKit

#if canImport(SocketIO)
import SocketIO
#endif

class SocketService: ObservableObject {
    static let shared = SocketService()

    @Published var isConnected = false
    @Published var receivedMessage: Message?
    @Published var receivedNotification: AppNotification?
    @Published var recalledMessage: (messageId: Int, sessionId: Int)?
    @Published var removedGroupId: Int?
    @Published var invitedGroupSessionId: Int?
    @Published var connectionError: String?
    @Published var typingEvent: (userId: Int, nickname: String, sessionId: Int, isTyping: Bool)?

    private var token: String?

    #if canImport(SocketIO)
    private var manager: SocketManager?
    var socket: SocketIOClient?
    #endif

    init() {}

    func connect(token: String) {
        self.token = token
        self.connectionError = nil

        #if canImport(SocketIO)
        print("🔌 [Socket] 开始连接Socket.IO服务器")
        print("🔌 [Socket] 目标URL: \(APIConfig.currentSocketURL)")
        print("🔌 [Socket] Token长度: \(token.count)")
        
        if manager == nil {
            var config: SocketIOClientConfiguration = [
                .log(true),
                .compress,
                .secure(APIConfig.currentSocketURL.hasPrefix("https")),
                .path("/socket.io"),
                .extraHeaders(["Authorization": "Bearer \(token)"])
            ]
            
            #if DEBUG
            // 开发/调试：证书未修复前临时放行 TLS（长期正确解是修复服务器证书覆盖 message.cosmicps.com）
            if APIConfig.currentSocketURL.hasPrefix("https") {
                config.insert(.forcePolling(true))
                config.insert(.selfSigned(true))
                config.insert(.sessionDelegate(APIService.shared))
            }
            #endif

            manager = SocketManager(socketURL: URL(string: APIConfig.currentSocketURL)!, config: config)
            socket = manager?.defaultSocket

            socket?.on(clientEvent: .connect) { [weak self] _, _ in
                print("🔌 [Socket] ✅ 连接成功")
                self?.isConnected = true
                self?.connectionError = nil
                
                // 连接成功后，打印一些调试信息
                print("🔌 [Socket] 连接详情:")
                print("🔌 [Socket] - Socket ID: \(self?.socket?.sid ?? "未知")")
                print("🔌 [Socket] - 当前命名空间: \(self?.socket?.nsp ?? "/")")
                print("🔌 [Socket] - 连接状态: \(self?.socket?.status.rawValue ?? -1)")
                
                // 发送一个测试事件
                self?.socket?.emit("test_connection", ["message": "测试连接"])
            }

            socket?.on(clientEvent: .disconnect) { [weak self] data, _ in
                print("🔌 [Socket] ❌ 连接断开")
                print("🔌 [Socket] 断开原因: \(data)")
                self?.isConnected = false
            }
            
            socket?.on(clientEvent: .error) { [weak self] data, _ in
                print("🔌 [Socket] ❌ 连接错误: \(data)")
                if let error = data.first as? String {
                    self?.connectionError = "Socket连接错误: \(error)"
                } else if let error = data.first as? [String: Any], let message = error["message"] as? String {
                    self?.connectionError = "Socket连接错误: \(message)"
                } else {
                    self?.connectionError = "Socket连接错误"
                }
            }
            
            socket?.on(clientEvent: .statusChange) { [weak self] data, _ in
                print("🔌 [Socket] 状态变更: \(data)")
            }
            
            socket?.on(clientEvent: .reconnect) { [weak self] _, _ in
                print("🔌 [Socket] 正在重新连接...")
            }
            
            socket?.on(clientEvent: .reconnectAttempt) { [weak self] data, _ in
                if let attempt = data.first as? Int {
                    print("🔌 [Socket] 重连尝试 #\(attempt)")
                }
            }

            socket?.on("new_message") { [weak self] data, _ in
                guard let self = self else { return }
                if let dict = data.first as? [String: Any] {
                    if let message = self.decodeMessage(from: dict) {
                        // 关键日志：收到新消息
                        print("📩 [Socket] 收到消息: ID=\(message.id), sessionId=\(message.session_id), from=\(message.sender_id)")
                        
                        // 在主线程更新，确保 UI 能响应；随后清空以便下一条消息能再次触发 @Published
                        DispatchQueue.main.async {
                            self.receivedMessage = message
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                self.receivedMessage = nil
                            }
                        }
                    
                    // 发送本地通知（如果应用不在前台或不在当前会话）
                    Task { @MainActor in
                        // 检查是否是当前用户发送的消息
                        let currentUserId = CurrentUserManager.shared.currentUserId
                        if let userId = currentUserId, message.sender_id == userId {
                            return
                        }
                        
                        // 检查是否在当前会话
                        let currentSessionId = CurrentSessionManager.shared.currentSessionId
                        if currentSessionId == message.session_id {
                            return
                        }

                        // 仅在前台且已注册 APNs 时跳过本地通知（避免与远程推送重复）；
                        // 后台/未激活时一律发本地通知，因应用挂起后收不到 Socket，若服务端未发 APNs 则用户收不到任何提醒。
                        let appState = UIApplication.shared.applicationState
                        if appState == .active,
                           let token = PushTokenManager.shared.tokenString, !token.isEmpty {
                            return
                        }
                        
                        // 获取会话信息，以便获取备注
                        var senderDisplayName = message.sender_nickname ?? L10n.raw("有人", "Someone", lang: L10n.lang)
                        
                        do {
                            // 尝试获取会话信息，以获取备注
                            let sessionResponse = try await APIService.shared.getChatSessionAsync(sessionId: message.session_id)
                            let session = sessionResponse.session
                            
                            // 优先使用备注，无备注才使用昵称
                            if let title = session.title, !title.isEmpty, title != L10n.raw("新对话", "New chat", lang: L10n.lang) {
                                senderDisplayName = title
                            }
                        } catch {
                            // 获取失败时使用昵称
                        }
                        
                        // 准备通知内容
                        let notificationTitle = senderDisplayName
                        let notificationBody: String
                        
                        switch message.type {
                        case .text:
                            notificationBody = message.content
                        case .image:
                            notificationBody = L10n.mediaPlaceholder("image")
                        case .video:
                            notificationBody = L10n.mediaPlaceholder("video")
                        case .audio:
                            notificationBody = L10n.mediaPlaceholder("audio")
                        case .file:
                            notificationBody = L10n.mediaPlaceholder("file")
                        case .location:
                            notificationBody = L10n.mediaPlaceholder("location")
                        }
                        
                        let useSound = appState == .background || appState == .inactive
                        
                        // 发送通知
                        NotificationService.shared.sendMessageNotification(
                            title: notificationTitle,
                            body: notificationBody,
                            sessionId: message.session_id,
                            senderId: message.sender_id,
                            messageId: message.id,
                            sound: useSound,
                            currentSessionId: currentSessionId
                        )
                    }
                    } else {
                        print("🔌 [Socket] ❌ new_message解码失败，字典: \(dict)")
                    }
                } else {
                    print("🔌 [Socket] ❌ new_message数据格式错误: \(data)")
                }
            }
            
            // 用户在线状态监听
            socket?.on("user_online") { _, _ in }
            socket?.on("user_offline") { _, _ in }
            
            // 用户输入状态监听
            socket?.on("user_typing") { [weak self] data, _ in
                if let typingData = data.first as? [String: Any],
                   let userId = typingData["userId"] as? Int,
                   let nickname = typingData["nickname"] as? String,
                   let isTyping = typingData["isTyping"] as? Bool,
                   let sessionId = typingData["session_id"] as? Int {
                    self?.typingEvent = (userId: userId, nickname: nickname, sessionId: sessionId, isTyping: isTyping)
                }
            }

            socket?.on("friend_request") { data, _ in
                guard let dict = data.first as? [String: Any],
                      let requesterId = dict["requester_id"] as? Int else { return }
                let nickname = dict["requester_nickname"] as? String ?? L10n.raw("有人", "Someone", lang: L10n.lang)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: NSNotification.Name("FriendRequestReceived"),
                        object: nil
                    )
                    NotificationService.shared.sendFriendRequestNotification(
                        title: L10n.raw("好友请求", "Friend request", lang: L10n.lang),
                        body: L10n.raw("\(nickname) 请求添加你为好友", "\(nickname) sent you a friend request", lang: L10n.lang),
                        friendId: requesterId
                    )
                }
            }

            socket?.on("friend_request_accepted") { data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let accepterId = dict["accepter_id"] as? Int ?? dict["accepterId"] as? Int
                let nickname = dict["accepter_nickname"] as? String ?? L10n.raw("有人", "Someone", lang: L10n.lang)
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: NSNotification.Name("OpenFriendsList"), object: nil)
                    if let accepterId {
                        NotificationService.shared.sendFriendAcceptedNotification(
                            title: L10n.raw("好友请求已通过", "Friend request accepted", lang: L10n.lang),
                            body: L10n.raw("\(nickname) 已通过你的好友请求", "\(nickname) accepted your friend request", lang: L10n.lang),
                            accepterId: accepterId
                        )
                    }
                }
            }

            socket?.on("group_member_removed") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let groupId = dict["group_id"] as? Int ?? dict["groupId"] as? Int
                DispatchQueue.main.async {
                    self?.removedGroupId = groupId
                    NotificationCenter.default.post(
                        name: NSNotification.Name("GroupRemoved"),
                        object: nil,
                        userInfo: groupId != nil ? ["groupId": groupId!] : nil
                    )
                }
            }

            socket?.on("group_invited") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let sessionId = dict["session_id"] as? Int
                let groupName = dict["group_name"] as? String ?? L10n.raw("群聊", "Group", lang: L10n.lang)
                DispatchQueue.main.async {
                    self?.invitedGroupSessionId = sessionId
                    NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                    if let sessionId {
                        NotificationCenter.default.post(
                            name: NSNotification.Name("OpenChatSession"),
                            object: nil,
                            userInfo: ["sessionId": sessionId]
                        )
                    }
                    NotificationService.shared.sendLocalNotification(
                        title: L10n.raw("群聊邀请", "Group invite", lang: L10n.lang),
                        body: L10n.raw("你已被邀请加入「\(groupName)」", "You were invited to \"\(groupName)\"", lang: L10n.lang),
                        userInfo: ["type": "group_invited", "session_id": sessionId as Any]
                    )
                }
            }

            socket?.on("message_recalled") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let messageId = dict["message_id"] as? Int,
                      let sessionId = dict["session_id"] as? Int else { return }
                DispatchQueue.main.async {
                    self?.recalledMessage = (messageId: messageId, sessionId: sessionId)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self?.recalledMessage = nil
                    }
                }
            }

            // 站内通知（朋友圈点赞/评论）
            socket?.on("new_notification") { [weak self] data, _ in
                guard let self else { return }
                guard let dict = data.first as? [String: Any] else { return }
                guard let raw = try? JSONSerialization.data(withJSONObject: dict, options: []) else { return }
                let decoder = JSONDecoder()
                if let n = try? decoder.decode(AppNotification.self, from: raw) {
                    self.receivedNotification = n
                    
                    // 发送本地通知
                    Task { @MainActor in
                        let actorName = n.actor_nickname ?? L10n.raw("有人", "Someone", lang: L10n.lang)
                        let title: String
                        let body: String
                        
                        switch n.type {
                        case "moment_like":
                            title = L10n.raw("朋友圈", "Moments", lang: L10n.lang)
                            body = L10n.toastMomentLike(lang: L10n.lang, name: actorName)
                        case "moment_comment":
                            title = L10n.raw("朋友圈", "Moments", lang: L10n.lang)
                            body = n.comment_preview ?? L10n.toastMomentComment(lang: L10n.lang, name: actorName)
                        case "moment_ai_comment":
                            title = L10n.raw("朋友圈", "Moments", lang: L10n.lang)
                            body = n.comment_preview ?? L10n.raw("\(actorName) 发表了 AI 评论", "\(actorName) left an AI comment", lang: L10n.lang)
                        default:
                            title = L10n.raw("新通知", "Notification", lang: L10n.lang)
                            body = L10n.raw("\(actorName) 发送了通知", "\(actorName) sent a notification", lang: L10n.lang)
                        }
                        
                        if let momentId = n.moment_id {
                            NotificationService.shared.sendMomentNotification(
                                title: title,
                                body: body,
                                type: n.type,
                                momentId: momentId,
                                actorId: n.actor_id
                            )
                        }
                    }
                }
            }
        }

        print("🔌 [Socket] 正在连接...")
        socket?.connect(withPayload: ["token": token])
        #else
        print("🔌 [Socket] ⚠️ SocketIO库未导入，无法使用实时聊天功能")
        isConnected = false
        connectionError = "Socket.IO库未导入，请在Swift Package Manager中添加Socket.IO-Client-Swift依赖"
        #endif
    }

    func disconnect() {
        #if canImport(SocketIO)
        print("🔌 [Socket] 断开连接")
        socket?.disconnect()
        #endif
        isConnected = false
    }

    func sendMessage(message: Message) {
        #if canImport(SocketIO)
        print("🔌 [Socket] 发送消息: ID=\(message.id), 会话ID=\(message.session_id), 接收者ID=\(message.receiver_id ?? 0)")
        let receiverAny: Any = message.receiver_id ?? NSNull()
        socket?.emit("send_message", [
            "session_id": message.session_id,
            "receiver_id": receiverAny,
            "message_id": message.id
        ])
        #else
        print("🔌 [Socket] ⚠️ 无法发送消息，SocketIO库未导入")
        #endif
    }

    func joinSession(_ sessionId: Int) {
        #if canImport(SocketIO)
        print("🔌 [Socket] 加入会话: \(sessionId)")
        socket?.emit("join_session", sessionId)
        #endif
    }

    func leaveSession(_ sessionId: Int) {
        #if canImport(SocketIO)
        print("🔌 [Socket] 离开会话: \(sessionId)")
        socket?.emit("leave_session", sessionId)
        #endif
    }

    private func decodeMessage(from dict: [String: Any]) -> Message? {
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: []) else {
            return nil
        }
        let decoder = JSONDecoder()
        return try? decoder.decode(Message.self, from: data)
    }
}
