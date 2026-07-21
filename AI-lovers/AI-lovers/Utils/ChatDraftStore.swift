import Foundation

/// 聊天输入草稿（按 sessionId 存 UserDefaults）
enum ChatDraftStore {
    private static let prefix = "chat_draft_session_"

    static func save(sessionId: Int, text: String) {
        let key = prefix + "\(sessionId)"
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(text, forKey: key)
        }
    }

    static func load(sessionId: Int) -> String? {
        UserDefaults.standard.string(forKey: prefix + "\(sessionId)")
    }

    static func clear(sessionId: Int) {
        UserDefaults.standard.removeObject(forKey: prefix + "\(sessionId)")
    }
}

/// 会话免打扰本地缓存（与 ChatListViewModel 共用 key）
enum MuteStore {
    static let mutedKey = "chat_muted_session_ids"
    static let aiMutedKey = "ai_chat_muted_session_ids"

    static func isMuted(_ sessionId: Int) -> Bool {
        let chat = UserDefaults.standard.array(forKey: mutedKey) as? [Int] ?? []
        if chat.contains(sessionId) { return true }
        let ai = UserDefaults.standard.array(forKey: aiMutedKey) as? [Int] ?? []
        return ai.contains(sessionId)
    }

    static func setMuted(_ sessionId: Int, muted: Bool, aiChat: Bool = false) {
        let key = aiChat ? aiMutedKey : mutedKey
        var set = Set(UserDefaults.standard.array(forKey: key) as? [Int] ?? [])
        if muted {
            set.insert(sessionId)
        } else {
            set.remove(sessionId)
        }
        UserDefaults.standard.set(Array(set), forKey: key)
    }
}
