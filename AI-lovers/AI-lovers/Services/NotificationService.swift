import Foundation
import UserNotifications
import UIKit

/// 统一的通知服务管理器
@MainActor
class NotificationService: NSObject {
    static let shared = NotificationService()
    
    /// 同一会话在短时间内的通知去重，避免同一条消息触发两条通知（如后端曾发两条 session_id 不同的事件）
    private var lastMessageNotificationTimeBySession: [Int: Date] = [:]
    private let messageNotificationDedupeInterval: TimeInterval = 2.0
    
    private var notificationSettings: NotificationSettings {
        get {
            if let data = UserDefaults.standard.data(forKey: "notification_settings"),
               let settings = try? JSONDecoder().decode(NotificationSettings.self, from: data) {
                return settings
            }
            return NotificationSettings() // 默认全部开启
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: "notification_settings")
            }
        }
    }
    
    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }
    
    // MARK: - 权限管理
    
    /// 请求通知权限
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            print("🔔 [NotificationService] 通知权限请求结果: \(granted)")
            if granted {
                await MainActor.run {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
            return granted
        } catch {
            print("🔔 [NotificationService] 请求通知权限失败: \(error.localizedDescription)")
            return false
        }
    }
    
    /// 检查通知权限状态
    func checkAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }
    
    // MARK: - 本地通知
    
    /// 发送新消息通知（带对方头像）
    func sendMessageNotification(
        title: String,
        body: String,
        sessionId: Int,
        senderId: Int,
        messageId: Int,
        avatarURL: String? = nil,
        sound: Bool = true,
        currentSessionId: Int? = nil
    ) {
        guard notificationSettings.messageNotifications else {
            print("🔔 [NotificationService] 消息通知已关闭")
            return
        }

        if MuteStore.isMuted(sessionId) {
            print("🔔 [NotificationService] 会话已免打扰，跳过通知 sessionId=\(sessionId)")
            return
        }
        
        if let currentId = currentSessionId, currentId == sessionId {
            print("🔔 [NotificationService] 消息属于当前会话，不发送通知")
            return
        }
        
        let now = Date()
        if let last = lastMessageNotificationTimeBySession[sessionId], now.timeIntervalSince(last) < messageNotificationDedupeInterval {
            print("🔔 [NotificationService] 跳过重复通知 sessionId=\(sessionId)")
            return
        }
        lastMessageNotificationTimeBySession[sessionId] = now
        
        if UIApplication.shared.applicationState == .active {
            print("🔔 [NotificationService] 应用在前台，发送静音通知")
        }

        let badge = UIApplication.shared.applicationIconBadgeNumber + 1
        Task { @MainActor in
            let content = await MessageNotificationPresenter.buildMessageContent(
                title: title,
                body: body,
                sessionId: sessionId,
                senderId: senderId,
                messageId: messageId,
                avatarURL: avatarURL,
                sound: sound,
                badge: badge
            )
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
            let request = UNNotificationRequest(
                identifier: "message_\(messageId)_\(Date().timeIntervalSince1970)",
                content: content,
                trigger: trigger
            )
            do {
                try await UNUserNotificationCenter.current().add(request)
                print("🔔 [NotificationService] ✅ 消息通知已发送: \(title) avatar=\(avatarURL != nil)")
            } catch {
                print("🔔 [NotificationService] 发送消息通知失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 发送朋友圈通知
    func sendMomentNotification(
        title: String,
        body: String,
        type: String, // moment_like, moment_comment
        momentId: Int,
        actorId: Int,
        sound: Bool = true
    ) {
        guard notificationSettings.momentNotifications else {
            print("🔔 [NotificationService] 朋友圈通知已关闭")
            return
        }
        
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound ? .default : nil
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        content.categoryIdentifier = "MOMENT"
        
        // 添加用户信息
        content.userInfo = [
            "type": type,
            "momentId": momentId,
            "actorId": actorId
        ]
        
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "moment_\(type)_\(momentId)_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("🔔 [NotificationService] 发送朋友圈通知失败: \(error.localizedDescription)")
            } else {
                print("🔔 [NotificationService] ✅ 朋友圈通知已发送: \(title)")
            }
        }
    }

    /// 好友开播通知
    func sendLiveNotification(
        title: String,
        body: String,
        liveId: Int,
        hostId: Int,
        sound: Bool = true
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound ? .default : nil
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        content.categoryIdentifier = "LIVE"
        content.userInfo = [
            "type": "friend_live",
            "liveId": liveId,
            "live_id": liveId,
            "hostId": hostId,
            "actorId": hostId
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "live_\(liveId)_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("🔔 [NotificationService] 直播通知失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 发送好友请求通知
    func sendFriendRequestNotification(
        title: String,
        body: String,
        friendId: Int,
        sound: Bool = true
    ) {
        guard notificationSettings.friendRequestNotifications else {
            return
        }
        
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound ? .default : nil
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        content.categoryIdentifier = "FRIEND_REQUEST"
        
        content.userInfo = [
            "type": "friend_request",
            "friendId": friendId,
            "requester_id": friendId
        ]
        
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "friend_request_\(friendId)_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("🔔 [NotificationService] 发送好友请求通知失败: \(error.localizedDescription)")
            }
        }
    }

    /// 发送好友通过通知（前台 Socket 补发）
    func sendFriendAcceptedNotification(
        title: String,
        body: String,
        accepterId: Int,
        sound: Bool = true
    ) {
        guard notificationSettings.friendRequestNotifications else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound ? .default : nil
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        content.categoryIdentifier = "FRIEND_ACCEPTED"
        content.userInfo = [
            "type": "friend_request_accepted",
            "accepter_id": accepterId,
            "accepterId": accepterId,
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "friend_accepted_\(accepterId)_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    /// 通用本地通知
    func sendLocalNotification(title: String, body: String, userInfo: [AnyHashable: Any] = [:]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = userInfo
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "local_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }
    
    // MARK: - 角标管理
    
    /// 更新应用角标数量
    func updateBadge(count: Int) {
        DispatchQueue.main.async {
            UIApplication.shared.applicationIconBadgeNumber = count
            WidgetSharedStore.writeUnreadCount(count)
            print("🔔 [NotificationService] 角标已更新: \(count)")
        }
    }
    
    /// 清除角标
    func clearBadge() {
        updateBadge(count: 0)
    }
    
    // MARK: - 通知设置
    
    /// 更新通知设置
    func updateSettings(_ settings: NotificationSettings) {
        notificationSettings = settings
        print("🔔 [NotificationService] 通知设置已更新: \(settings)")
    }
    
    /// 获取当前通知设置
    func getSettings() -> NotificationSettings {
        return notificationSettings
    }
    
    // MARK: - 通知分类和操作
    
    /// 注册通知分类和操作
    func registerNotificationCategories() {
        // 消息通知操作
        let replyAction = UNTextInputNotificationAction(
            identifier: "REPLY",
            title: L10n.raw("回复", "Reply", lang: L10n.lang),
            options: [],
            textInputButtonTitle: L10n.raw("发送", "Send", lang: L10n.lang),
            textInputPlaceholder: L10n.raw("输入回复...", "Type a reply…", lang: L10n.lang)
        )
        
        let messageCategory = UNNotificationCategory(
            identifier: "MESSAGE",
            actions: [replyAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        
        // 朋友圈通知操作
        let viewMomentAction = UNNotificationAction(
            identifier: "VIEW_MOMENT",
            title: L10n.raw("查看", "View", lang: L10n.lang),
            options: [.foreground]
        )
        
        let momentCategory = UNNotificationCategory(
            identifier: "MOMENT",
            actions: [viewMomentAction],
            intentIdentifiers: [],
            options: []
        )
        
        // 好友请求操作
        let acceptAction = UNNotificationAction(
            identifier: "ACCEPT_FRIEND",
            title: L10n.raw("接受", "Accept", lang: L10n.lang),
            options: []
        )
        
        let rejectAction = UNNotificationAction(
            identifier: "REJECT_FRIEND",
            title: L10n.raw("拒绝", "Reject", lang: L10n.lang),
            options: [.destructive]
        )
        
        let friendRequestCategory = UNNotificationCategory(
            identifier: "FRIEND_REQUEST",
            actions: [acceptAction, rejectAction],
            intentIdentifiers: [],
            options: []
        )

        let friendAcceptedCategory = UNNotificationCategory(
            identifier: "FRIEND_ACCEPTED",
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        
        UNUserNotificationCenter.current().setNotificationCategories([
            messageCategory,
            momentCategory,
            friendRequestCategory,
            friendAcceptedCategory
        ])
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension NotificationService: UNUserNotificationCenterDelegate {
    /// 前台收到通知时的处理
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        if let sessionId = Self.extractSessionId(from: userInfo), MuteStore.isMuted(sessionId) {
            print("🔔 [NotificationService] 前台免打扰，不展示横幅 sessionId=\(sessionId)")
            completionHandler([])
            return
        }
        // 即使在前台也显示通知
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .sound, .badge, .list])
        } else {
            completionHandler([.alert, .sound, .badge])
        }
    }
    
    /// 用户点击通知时的处理
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let type = userInfo["type"] as? String ?? ""
        
        print("🔔 [NotificationService] 用户点击通知: type=\(type), userInfo=\(userInfo)")
        
        // 处理通知操作
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            // 用户点击通知本身
            handleNotificationTap(userInfo: userInfo)
        } else {
            // 用户点击了通知操作按钮
            handleNotificationAction(actionIdentifier: response.actionIdentifier, userInfo: userInfo)
        }
        
        completionHandler()
    }
    
    /// 处理通知点击
    private func handleNotificationTap(userInfo: [AnyHashable: Any]) {
        let type = (userInfo["type"] as? String)
            ?? (userInfo["payload"] as? [AnyHashable: Any])?["type"] as? String
        guard let type else { return }
        
        switch type {
        case "message":
            if let sessionId = Self.extractSessionId(from: userInfo) {
                let chatType = Self.extractChatType(from: userInfo)
                PendingDeepLinkStore.store(sessionId: sessionId, chatType: chatType)
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenSessionFromPush"),
                    object: nil,
                    userInfo: [
                        "sessionId": sessionId,
                        "chatType": chatType as Any
                    ]
                )
            }
            
        case "moment_like", "moment_comment", "moment_ai_comment", "moment_comment_reply", "new_moment":
            if let momentId = Self.extractMomentId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenMoment"),
                    object: nil,
                    userInfo: ["momentId": momentId]
                )
            }
            
        case "friend_request":
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenFriendRequests"),
                object: nil
            )
            
        case "friend_request_accepted":
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenFriendsList"),
                object: nil
            )
            
        case "group_removed":
            if let groupId = Self.extractGroupId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("GroupRemoved"),
                    object: nil,
                    userInfo: ["groupId": groupId]
                )
            }
            
        case "group_invited":
            if let sessionId = Self.extractSessionId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenChatSession"),
                    object: nil,
                    userInfo: ["sessionId": sessionId]
                )
            }

        case "friend_live":
            if let liveId = Self.extractLiveId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenLive"),
                    object: nil,
                    userInfo: ["liveId": liveId]
                )
            }
            
        default:
            break
        }
    }
    
    /// 处理通知操作
    private func handleNotificationAction(actionIdentifier: String, userInfo: [AnyHashable: Any]) {
        switch actionIdentifier {
        case "REPLY":
            if let sessionId = Self.extractSessionId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("ReplyToMessage"),
                    object: nil,
                    userInfo: ["sessionId": sessionId]
                )
            }
            
        case "VIEW_MOMENT":
            if let momentId = Self.extractMomentId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenMoment"),
                    object: nil,
                    userInfo: ["momentId": momentId]
                )
            }
            
        case "ACCEPT_FRIEND":
            if let friendId = Self.extractFriendId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("AcceptFriendRequest"),
                    object: nil,
                    userInfo: ["friendId": friendId]
                )
            }
            
        case "REJECT_FRIEND":
            if let friendId = Self.extractFriendId(from: userInfo) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("RejectFriendRequest"),
                    object: nil,
                    userInfo: ["friendId": friendId]
                )
            }
            
        default:
            break
        }
    }

    private static func parseIntValue(_ value: Any?) -> Int? {
        guard let value else { return nil }
        if let i = value as? Int { return i }
        if let n = value as? NSNumber { return n.intValue }
        if let s = value as? String, let i = Int(s) { return i }
        return nil
    }

    static func extractSessionId(from userInfo: [AnyHashable: Any]) -> Int? {
        if let id = parseIntValue(userInfo["sessionId"]) { return id }
        if let id = parseIntValue(userInfo["session_id"]) { return id }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let id = parseIntValue(payload["sessionId"]) { return id }
            if let id = parseIntValue(payload["session_id"]) { return id }
        }
        return nil
    }

    static func extractChatType(from userInfo: [AnyHashable: Any]) -> String? {
        if let s = userInfo["chatType"] as? String, !s.isEmpty { return s }
        if let s = userInfo["chat_type"] as? String, !s.isEmpty { return s }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let s = payload["chatType"] as? String, !s.isEmpty { return s }
            if let s = payload["chat_type"] as? String, !s.isEmpty { return s }
        }
        return nil
    }

    static func extractMomentId(from userInfo: [AnyHashable: Any]) -> Int? {
        if let id = parseIntValue(userInfo["momentId"]) { return id }
        if let id = parseIntValue(userInfo["moment_id"]) { return id }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let id = parseIntValue(payload["momentId"]) { return id }
            if let id = parseIntValue(payload["moment_id"]) { return id }
        }
        return nil
    }

    /// 兼容解析好友 ID：后端推送字段为 requester_id，旧字段为 friendId；值可能是 Int/NSNumber/String
    static func extractFriendId(from userInfo: [AnyHashable: Any]) -> Int? {
        if let id = parseIntValue(userInfo["requester_id"]) { return id }
        if let id = parseIntValue(userInfo["friendId"]) { return id }
        if let id = parseIntValue(userInfo["accepter_id"]) { return id }
        if let id = parseIntValue(userInfo["accepterId"]) { return id }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let id = parseIntValue(payload["requester_id"]) { return id }
            if let id = parseIntValue(payload["friendId"]) { return id }
            if let id = parseIntValue(payload["accepter_id"]) { return id }
            if let id = parseIntValue(payload["accepterId"]) { return id }
        }
        return nil
    }

    static func extractGroupId(from userInfo: [AnyHashable: Any]) -> Int? {
        if let id = parseIntValue(userInfo["group_id"]) { return id }
        if let id = parseIntValue(userInfo["groupId"]) { return id }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let id = parseIntValue(payload["group_id"]) { return id }
            if let id = parseIntValue(payload["groupId"]) { return id }
        }
        return nil
    }

    static func extractLiveId(from userInfo: [AnyHashable: Any]) -> Int? {
        if let id = parseIntValue(userInfo["liveId"]) { return id }
        if let id = parseIntValue(userInfo["live_id"]) { return id }
        if let payload = userInfo["payload"] as? [AnyHashable: Any] {
            if let id = parseIntValue(payload["liveId"]) { return id }
            if let id = parseIntValue(payload["live_id"]) { return id }
        }
        return nil
    }
}

// MARK: - 通知设置模型

struct NotificationSettings: Codable {
    var messageNotifications: Bool = true
    var momentNotifications: Bool = true
    var friendRequestNotifications: Bool = true
    var soundEnabled: Bool = true
    var badgeEnabled: Bool = true
    
    init() {
        // 默认全部开启
    }
}
