import Foundation

enum ChatType: String, Codable {
    case real = "real"
    case aiContinue = "ai_continue"
    case virtual = "virtual"
    case group = "group"
}

struct ChatSession: Codable, Identifiable, Hashable {
    static func == (lhs: ChatSession, rhs: ChatSession) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    let id: Int
    let user_id: Int
    let chat_type: String
    let target_user_id: Int?
    let virtual_character_id: Int?
    let group_id: Int?
    let title: String?
    let last_message_at: String?
    let created_at: String?
    let updated_at: String?
    
    // 关联数据
    let target_nickname: String?
    let target_avatar: String?
    let target_email: String?
    let virtual_character_name: String?
    let virtual_character_avatar: String?
    let group_name: String?
    let group_avatar: String?
    let last_message: String?
    let unread_count: Int?
    
    var displayTitle: String {
        if let title = title, !title.isEmpty, title != "新对话" {
            return title
        }
        if chat_type == "group", let name = group_name, !name.isEmpty {
            return name
        }
        if chat_type == "virtual", let name = virtual_character_name {
            return name
        }
        if chat_type == "real" || chat_type == "ai_continue", let name = target_nickname, !name.isEmpty {
            return name
        }
        return "用户"
    }
    
    var displayAvatar: String? {
        if chat_type == "group" { return group_avatar }
        if chat_type == "virtual" { return virtual_character_avatar }
        return target_avatar
    }
    
    var chatType: ChatType {
        ChatType(rawValue: chat_type) ?? .real
    }

    /// 会话类型标签（聊天列表展示）
    var typeBadgeLabel: String? {
        switch chatType {
        case .virtual:
            return L10n.raw("虚拟角色", "Character", lang: L10n.lang)
        case .aiContinue:
            return L10n.raw("AI续聊", "AI Continue", lang: L10n.lang)
        case .group:
            return L10n.raw("群聊", "Group", lang: L10n.lang)
        default:
            return nil
        }
    }

    var typeBadgeIcon: String? {
        switch chatType {
        case .virtual: return "sparkles"
        case .aiContinue: return "arrow.triangle.branch"
        case .group: return "person.3.fill"
        default: return nil
        }
    }
}

struct ChatSessionsResponse: Codable {
    let sessions: [ChatSession]
}
