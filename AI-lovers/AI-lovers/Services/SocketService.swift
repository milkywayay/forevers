import Foundation
import Combine
import UIKit

#if canImport(SocketIO)
import SocketIO
#endif

/// Parse Int from Socket.IO payloads (Int / NSNumber / String).
func intValue(_ any: Any?) -> Int? {
    if let i = any as? Int { return i }
    if let n = any as? NSNumber { return n.intValue }
    if let s = any as? String { return Int(s) }
    return nil
}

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
    /// 已读回执：sessionId, 已读用户 userId, lastReadMessageId
    @Published var readReceiptEvent: (sessionId: Int, userId: Int, lastReadMessageId: Int)?
    /// 当前在线用户集合
    @Published var onlineUserIds: Set<Int> = []
    /// 好友发布了新动态（用于列表刷新/角标）
    @Published var newMomentEvent: (momentId: Int, userId: Int, nickname: String?)?
    @Published var callInviteEvent: CallSocketEvent?
    @Published var callAcceptedEvent: CallSocketEvent?
    @Published var callRejectedEvent: CallSocketEvent?
    @Published var callEndedEvent: CallSocketEvent?
    @Published var liveStartedEvent: LiveRoom?
    @Published var liveEndedEvent: LiveSocketEvent?
    @Published var liveCommentEvent: LiveComment?
    @Published var liveMicRequestEvent: LiveMicEvent?
    @Published var liveMicAcceptEvent: LiveMicEvent?
    @Published var liveMicRejectEvent: LiveMicEvent?
    @Published var liveMicEndEvent: LiveMicEvent?

    static let didReceiveNewMoment = Notification.Name("SocketDidReceiveNewMoment")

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
        let socketURLString = APIConfig.currentSocketURL
        print("🔌 [Socket] 开始连接Socket.IO服务器")
        print("🔌 [Socket] 目标URL: \(socketURLString) region=\(APIConfig.activeRegion.rawValue)")
        print("🔌 [Socket] Token长度: \(token.count)")

        guard let socketURL = URL(string: socketURLString) else {
            connectionError = "Socket URL 无效"
            return
        }

        // token 或节点变化时必须重建，否则 Authorization / 主机仍指向旧服
        let needsRebuild: Bool = {
            guard let manager else { return true }
            if manager.socketURL.absoluteString != socketURL.absoluteString { return true }
            return false
        }()
        if needsRebuild {
            socket?.removeAllHandlers()
            socket?.disconnect()
            manager?.disconnect()
            manager = nil
            socket = nil
            isConnected = false
        }
        
        if manager == nil {
            var config: SocketIOClientConfiguration = [
                .log(true),
                .compress,
                .secure(socketURLString.hasPrefix("https")),
                .path("/socket.io"),
                .extraHeaders(["Authorization": "Bearer \(token)"]),
                // 硅谷机目前为 IP + 证书主机名不匹配；国内偶发证书链问题也走同一信任路径
                .sessionDelegate(APIService.shared)
            ]

            if socketURLString.hasPrefix("https"), APIConfig.activeRegion == .siliconValley {
                config.insert(.selfSigned(true))
            }

            manager = SocketManager(socketURL: socketURL, config: config)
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
                        case .sticker:
                            notificationBody = L10n.mediaPlaceholder("sticker")
                        }
                        
                        let useSound = appState == .background || appState == .inactive
                        
                        // 发送通知
                        NotificationService.shared.sendMessageNotification(
                            title: notificationTitle,
                            body: notificationBody,
                            sessionId: message.session_id,
                            senderId: message.sender_id,
                            messageId: message.id,
                            avatarURL: message.sender_avatar,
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
            socket?.on("user_online") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let userId = intValue(dict["userId"]) ?? intValue(dict["user_id"])
                guard let userId else { return }
                DispatchQueue.main.async {
                    self?.onlineUserIds.insert(userId)
                }
            }
            socket?.on("user_offline") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let userId = intValue(dict["userId"]) ?? intValue(dict["user_id"])
                guard let userId else { return }
                DispatchQueue.main.async {
                    self?.onlineUserIds.remove(userId)
                }
            }

            socket?.on("message_read") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any] else { return }
                let sessionId = intValue(dict["session_id"]) ?? intValue(dict["sessionId"])
                let userId = intValue(dict["user_id"]) ?? intValue(dict["userId"])
                let lastRead = intValue(dict["last_read_message_id"])
                    ?? intValue(dict["lastReadMessageId"])
                guard let sessionId, let userId, let lastRead else { return }
                DispatchQueue.main.async {
                    self?.readReceiptEvent = (sessionId: sessionId, userId: userId, lastReadMessageId: lastRead)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self?.readReceiptEvent = nil
                    }
                }
            }

            let decodeCall: ([String: Any]) -> CallSocketEvent? = { dict in
                guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return nil }
                return try? JSONDecoder().decode(CallSocketEvent.self, from: data)
            }
            socket?.on("call_invite") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any], let event = decodeCall(dict) else { return }
                DispatchQueue.main.async {
                    self?.callInviteEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.callInviteEvent = nil }
                }
            }
            socket?.on("call_accepted") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any], let event = decodeCall(dict) else { return }
                DispatchQueue.main.async {
                    self?.callAcceptedEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.callAcceptedEvent = nil }
                }
            }
            socket?.on("call_rejected") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any], let event = decodeCall(dict) else { return }
                DispatchQueue.main.async {
                    self?.callRejectedEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.callRejectedEvent = nil }
                }
            }
            socket?.on("call_ended") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any], let event = decodeCall(dict) else { return }
                DispatchQueue.main.async {
                    self?.callEndedEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.callEndedEvent = nil }
                }
            }
            socket?.on("live_started") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let room = try? JSONDecoder().decode(LiveRoom.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveStartedEvent = room
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveStartedEvent = nil }
                    let name = room.host_nickname ?? L10n.raw("好友", "Friend", lang: L10n.lang)
                    NotificationService.shared.sendLiveNotification(
                        title: L10n.raw("直播提醒", "Live", lang: L10n.lang),
                        body: L10n.raw("\(name) 开播了：\(room.title)", "\(name) is live: \(room.title)", lang: L10n.lang),
                        liveId: room.id,
                        hostId: room.host_user_id
                    )
                    NotificationCenter.default.post(
                        name: NSNotification.Name("FriendLiveStarted"),
                        object: nil,
                        userInfo: ["liveId": room.id]
                    )
                }
            }
            socket?.on("live_ended") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let event = try? JSONDecoder().decode(LiveSocketEvent.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveEndedEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveEndedEvent = nil }
                }
            }
            socket?.on("live_comment") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let comment = try? JSONDecoder().decode(LiveComment.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveCommentEvent = comment
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveCommentEvent = nil }
                }
            }
            socket?.on("live_mic_request") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let event = try? JSONDecoder().decode(LiveMicEvent.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveMicRequestEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveMicRequestEvent = nil }
                }
            }
            socket?.on("live_mic_accept") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let event = try? JSONDecoder().decode(LiveMicEvent.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveMicAcceptEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveMicAcceptEvent = nil }
                }
            }
            socket?.on("live_mic_reject") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let event = try? JSONDecoder().decode(LiveMicEvent.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveMicRejectEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveMicRejectEvent = nil }
                }
            }
            socket?.on("live_mic_end") { [weak self] data, _ in
                guard let dict = data.first as? [String: Any],
                      let raw = try? JSONSerialization.data(withJSONObject: dict),
                      let event = try? JSONDecoder().decode(LiveMicEvent.self, from: raw) else { return }
                DispatchQueue.main.async {
                    self?.liveMicEndEvent = event
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.liveMicEndEvent = nil }
                }
            }
            
            // 用户输入状态监听
            socket?.on("user_typing") { [weak self] data, _ in
                if let typingData = data.first as? [String: Any],
                   let userId = intValue(typingData["userId"]) ?? intValue(typingData["user_id"]),
                   let nickname = typingData["nickname"] as? String,
                   let sessionId = intValue(typingData["session_id"]) ?? intValue(typingData["sessionId"]) {
                    let isTyping = (typingData["isTyping"] as? Bool)
                        ?? ((typingData["is_typing"] as? Bool))
                        ?? true
                    self?.typingEvent = (userId: userId, nickname: nickname, sessionId: sessionId, isTyping: isTyping)
                }
            }

            socket?.on("friend_request") { data, _ in
                guard let dict = data.first as? [String: Any],
                      let requesterId = intValue(dict["requester_id"]) ?? intValue(dict["requesterId"]) else { return }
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
                let accepterId = intValue(dict["accepter_id"]) ?? intValue(dict["accepterId"])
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
                let groupId = intValue(dict["group_id"]) ?? intValue(dict["groupId"])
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
                let sessionId = intValue(dict["session_id"]) ?? intValue(dict["sessionId"])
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
                      let messageId = intValue(dict["message_id"]) ?? intValue(dict["messageId"]),
                      let sessionId = intValue(dict["session_id"]) ?? intValue(dict["sessionId"]) else { return }
                DispatchQueue.main.async {
                    self?.recalledMessage = (messageId: messageId, sessionId: sessionId)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self?.recalledMessage = nil
                    }
                }
            }

            // 好友发布新动态：刷新动态流（横幅由 new_notification 统一处理）
            socket?.on("new_moment") { [weak self] data, _ in
                guard let self else { return }
                guard let dict = data.first as? [String: Any] else { return }
                let momentId = dict["moment_id"] as? Int ?? -1
                let userId = dict["user_id"] as? Int ?? -1
                let nickname = dict["nickname"] as? String
                DispatchQueue.main.async {
                    self.newMomentEvent = (momentId: momentId, userId: userId, nickname: nickname)
                    NotificationCenter.default.post(
                        name: SocketService.didReceiveNewMoment,
                        object: nil,
                        userInfo: ["moment_id": momentId, "user_id": userId]
                    )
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
                        case "moment_comment_reply":
                            title = L10n.raw("朋友圈", "Moments", lang: L10n.lang)
                            body = L10n.raw("\(actorName) 回复了你的评论", "\(actorName) replied to your comment", lang: L10n.lang)
                        case "new_moment":
                            title = L10n.raw("朋友圈", "Moments", lang: L10n.lang)
                            if let preview = n.comment_preview, !preview.isEmpty {
                                body = "\(actorName)：\(preview)"
                            } else {
                                body = L10n.raw("\(actorName) 发布了新动态", "\(actorName) posted a new moment", lang: L10n.lang)
                            }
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
        socket?.removeAllHandlers()
        socket?.disconnect()
        manager?.disconnect()
        manager = nil
        socket = nil
        #endif
        isConnected = false
        token = nil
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

    func joinLive(_ liveId: Int) {
        #if canImport(SocketIO)
        socket?.emit("join_live", liveId)
        #endif
    }

    func leaveLive(_ liveId: Int) {
        #if canImport(SocketIO)
        socket?.emit("leave_live", liveId)
        #endif
    }

    func emitLiveMicRequest(liveId: Int) {
        #if canImport(SocketIO)
        socket?.emit("live_mic_request", ["live_id": liveId])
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
