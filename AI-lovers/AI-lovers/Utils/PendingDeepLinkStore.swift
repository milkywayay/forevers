import Foundation

/// Holds push deep-link targets until ChatList / AI session list is mounted (cold start safe).
enum PendingDeepLinkStore {
    private static let sessionIdKey = "pending_deep_link_session_id"
    private static let chatTypeKey = "pending_deep_link_chat_type"

    static var pendingSessionId: Int? {
        get {
            let v = UserDefaults.standard.integer(forKey: sessionIdKey)
            return v > 0 ? v : nil
        }
        set {
            if let newValue, newValue > 0 {
                UserDefaults.standard.set(newValue, forKey: sessionIdKey)
            } else {
                UserDefaults.standard.removeObject(forKey: sessionIdKey)
            }
        }
    }

    static var pendingChatType: String? {
        get { UserDefaults.standard.string(forKey: chatTypeKey) }
        set {
            if let newValue, !newValue.isEmpty {
                UserDefaults.standard.set(newValue, forKey: chatTypeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: chatTypeKey)
            }
        }
    }

    static func store(sessionId: Int, chatType: String? = nil) {
        pendingSessionId = sessionId
        pendingChatType = chatType
    }

    /// Returns and clears the pending deep link, if any.
    @discardableResult
    static func consume() -> (sessionId: Int, chatType: String?)? {
        guard let id = pendingSessionId else { return nil }
        let type = pendingChatType
        clear()
        return (id, type)
    }

    static func clear() {
        pendingSessionId = nil
        pendingChatType = nil
    }

    static var isAIChatType: Bool {
        guard let t = pendingChatType?.lowercased() else { return false }
        return t == "virtual" || t == "ai_continue" || t == "ai"
    }
}
