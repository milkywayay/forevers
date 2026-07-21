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
    /// 服务端置顶（可选）
    let is_pinned: Bool?
    /// 服务端免打扰（可选）
    let is_muted: Bool?

    enum CodingKeys: String, CodingKey {
        case id, user_id, chat_type, target_user_id, virtual_character_id, group_id
        case title, last_message_at, created_at, updated_at
        case target_nickname, target_avatar, target_email
        case virtual_character_name, virtual_character_avatar
        case group_name, group_avatar, last_message, unread_count
        case is_pinned, is_muted
    }
    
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

    init(
        id: Int,
        user_id: Int,
        chat_type: String,
        target_user_id: Int?,
        virtual_character_id: Int?,
        group_id: Int?,
        title: String?,
        last_message_at: String?,
        created_at: String?,
        updated_at: String?,
        target_nickname: String?,
        target_avatar: String?,
        target_email: String?,
        virtual_character_name: String?,
        virtual_character_avatar: String?,
        group_name: String?,
        group_avatar: String?,
        last_message: String?,
        unread_count: Int?,
        is_pinned: Bool? = nil,
        is_muted: Bool? = nil
    ) {
        self.id = id
        self.user_id = user_id
        self.chat_type = chat_type
        self.target_user_id = target_user_id
        self.virtual_character_id = virtual_character_id
        self.group_id = group_id
        self.title = title
        self.last_message_at = last_message_at
        self.created_at = created_at
        self.updated_at = updated_at
        self.target_nickname = target_nickname
        self.target_avatar = target_avatar
        self.target_email = target_email
        self.virtual_character_name = virtual_character_name
        self.virtual_character_avatar = virtual_character_avatar
        self.group_name = group_name
        self.group_avatar = group_avatar
        self.last_message = last_message
        self.unread_count = unread_count
        self.is_pinned = is_pinned
        self.is_muted = is_muted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        user_id = try c.decode(Int.self, forKey: .user_id)
        chat_type = try c.decode(String.self, forKey: .chat_type)
        target_user_id = try c.decodeIfPresent(Int.self, forKey: .target_user_id)
        virtual_character_id = try c.decodeIfPresent(Int.self, forKey: .virtual_character_id)
        group_id = try c.decodeIfPresent(Int.self, forKey: .group_id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        last_message_at = try c.decodeIfPresent(String.self, forKey: .last_message_at)
        created_at = try c.decodeIfPresent(String.self, forKey: .created_at)
        updated_at = try c.decodeIfPresent(String.self, forKey: .updated_at)
        target_nickname = try c.decodeIfPresent(String.self, forKey: .target_nickname)
        target_avatar = try c.decodeIfPresent(String.self, forKey: .target_avatar)
        target_email = try c.decodeIfPresent(String.self, forKey: .target_email)
        virtual_character_name = try c.decodeIfPresent(String.self, forKey: .virtual_character_name)
        virtual_character_avatar = try c.decodeIfPresent(String.self, forKey: .virtual_character_avatar)
        group_name = try c.decodeIfPresent(String.self, forKey: .group_name)
        group_avatar = try c.decodeIfPresent(String.self, forKey: .group_avatar)
        last_message = try c.decodeIfPresent(String.self, forKey: .last_message)
        unread_count = try c.decodeIfPresent(Int.self, forKey: .unread_count)
        is_pinned = try c.decodeBoolOrIntIfPresent(forKey: .is_pinned)
        is_muted = try c.decodeBoolOrIntIfPresent(forKey: .is_muted)
    }

    /// 复制并覆盖常用字段（列表本地合并用；传入的值原样写入，含 nil）
    func withUpdated(
        lastMessage: String?,
        lastMessageAt: String?,
        unreadCount: Int?,
        isPinned: Bool? = nil,
        isMuted: Bool? = nil
    ) -> ChatSession {
        ChatSession(
            id: id,
            user_id: user_id,
            chat_type: chat_type,
            target_user_id: target_user_id,
            virtual_character_id: virtual_character_id,
            group_id: group_id,
            title: title,
            last_message_at: lastMessageAt,
            created_at: created_at,
            updated_at: updated_at,
            target_nickname: target_nickname,
            target_avatar: target_avatar,
            target_email: target_email,
            virtual_character_name: virtual_character_name,
            virtual_character_avatar: virtual_character_avatar,
            group_name: group_name,
            group_avatar: group_avatar,
            last_message: lastMessage,
            unread_count: unreadCount,
            is_pinned: isPinned ?? is_pinned,
            is_muted: isMuted ?? is_muted
        )
    }
}

struct ChatSessionsResponse: Codable {
    let sessions: [ChatSession]
}
