import Foundation
import Combine

/// 好友请求红点：未读 = 对方发来的数量 - 上次进入「请求」Tab 时看到的数量（参考微信）
@MainActor
final class FriendRequestUnreadManager: ObservableObject {
    static let shared = FriendRequestUnreadManager()
    
    @Published private(set) var unreadCount: Int = 0
    @Published private(set) var incomingCount: Int = 0
    
    /// 按当前登录用户隔离，避免换号后红点错乱
    private var lastSeenKey: String {
        let uid = CurrentUserManager.shared.currentUserId.map(String.init) ?? "guest"
        return "friend_request_last_seen_incoming_count_\(uid)"
    }
    private var lastSeenIncoming: Int {
        get { UserDefaults.standard.integer(forKey: lastSeenKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastSeenKey) }
    }
    
    private init() {
        unreadCount = max(0, incomingCount - lastSeenIncoming)
    }

    /// 登出/切换账号时重置内存中的计数（lastSeen 已按用户隔离存储）
    func reset() {
        incomingCount = 0
        unreadCount = 0
    }
    
    /// 设置当前「对方发来的」请求数量（由 FriendsViewModel 在拉取列表后调用）
    func setIncomingCount(_ count: Int) {
        incomingCount = count
        unreadCount = max(0, count - lastSeenIncoming)
    }
    
    /// 用户进入「请求」Tab 时调用，视为已读
    func markAsSeen() {
        lastSeenIncoming = incomingCount
        unreadCount = 0
    }
}
