import Foundation

enum MessageType: String, Codable {
    case text = "text"
    case image = "image"
    case video = "video"
    case file = "file"
    case audio = "audio"
    case location = "location"
    case sticker = "sticker"
}

struct Message: Codable, Identifiable {
    let id: Int
    let session_id: Int
    let sender_id: Int
    let receiver_id: Int?
    let content: String
    let message_type: String
    let file_url: String?
    let thumbnail_url: String?
    let file_size: Int?
    let duration: Int? // 视频/音频时长（秒）
    let is_ai_generated: Bool
    let is_recalled: Bool?
    let reply_to_message_id: Int?
    let created_at: String
    
    // 关联数据
    let sender_nickname: String?
    let sender_avatar: String?
    let reply_to_content: String?
    let reply_to_sender_name: String?
    
    var type: MessageType {
        MessageType(rawValue: message_type) ?? .text
    }
    
    var timestamp: Date? {
        DateParsing.date(from: created_at)
    }
    
    // 初始化方法（用于创建临时消息）
    init(id: Int, session_id: Int, sender_id: Int, receiver_id: Int?, content: String, message_type: String, file_url: String? = nil, thumbnail_url: String? = nil, file_size: Int? = nil, duration: Int? = nil, is_ai_generated: Bool, is_recalled: Bool? = nil, reply_to_message_id: Int? = nil, created_at: String, sender_nickname: String?, sender_avatar: String?, reply_to_content: String? = nil, reply_to_sender_name: String? = nil) {
        self.id = id
        self.session_id = session_id
        self.sender_id = sender_id
        self.receiver_id = receiver_id
        self.content = content
        self.message_type = message_type
        self.file_url = file_url
        self.thumbnail_url = thumbnail_url
        self.file_size = file_size
        self.duration = duration
        self.is_ai_generated = is_ai_generated
        self.is_recalled = is_recalled
        self.reply_to_message_id = reply_to_message_id
        self.created_at = created_at
        self.sender_nickname = sender_nickname
        self.sender_avatar = sender_avatar
        self.reply_to_content = reply_to_content
        self.reply_to_sender_name = reply_to_sender_name
    }

    enum CodingKeys: String, CodingKey {
        case id, session_id, sender_id, receiver_id, content, message_type
        case file_url, thumbnail_url, file_size, duration
        case is_ai_generated, is_recalled, reply_to_message_id, created_at
        case sender_nickname, sender_avatar, reply_to_content, reply_to_sender_name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        session_id = try c.decode(Int.self, forKey: .session_id)
        sender_id = try c.decode(Int.self, forKey: .sender_id)
        receiver_id = try c.decodeIfPresent(Int.self, forKey: .receiver_id)
        content = try c.decode(String.self, forKey: .content)
        message_type = try c.decode(String.self, forKey: .message_type)
        file_url = try c.decodeIfPresent(String.self, forKey: .file_url)
        thumbnail_url = try c.decodeIfPresent(String.self, forKey: .thumbnail_url)
        file_size = try c.decodeIfPresent(Int.self, forKey: .file_size)
        duration = try c.decodeIfPresent(Int.self, forKey: .duration)
        is_ai_generated = try c.decodeBoolOrInt(forKey: .is_ai_generated)
        is_recalled = try c.decodeBoolOrIntIfPresent(forKey: .is_recalled)
        reply_to_message_id = try c.decodeIfPresent(Int.self, forKey: .reply_to_message_id)
        created_at = try c.decode(String.self, forKey: .created_at)
        sender_nickname = try c.decodeIfPresent(String.self, forKey: .sender_nickname)
        sender_avatar = try c.decodeIfPresent(String.self, forKey: .sender_avatar)
        reply_to_content = try c.decodeIfPresent(String.self, forKey: .reply_to_content)
        reply_to_sender_name = try c.decodeIfPresent(String.self, forKey: .reply_to_sender_name)
    }
}

struct MessagesResponse: Codable {
    let messages: [Message]
    let pagination: Pagination
    /// 对方已读到的最大消息 ID（真实单聊；后端可选返回）
    let peer_last_read_message_id: Int?

    enum CodingKeys: String, CodingKey {
        case messages, pagination, peer_last_read_message_id
    }

    init(messages: [Message], pagination: Pagination, peer_last_read_message_id: Int? = nil) {
        self.messages = messages
        self.pagination = pagination
        self.peer_last_read_message_id = peer_last_read_message_id
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        messages = try c.decode([Message].self, forKey: .messages)
        pagination = try c.decode(Pagination.self, forKey: .pagination)
        peer_last_read_message_id = try c.decodeIfPresent(Int.self, forKey: .peer_last_read_message_id)
    }
}

struct MessageSearchResponse: Codable {
    let messages: [Message]
}

struct MarkReadResponse: Codable {
    let message: String?
    let last_read_message_id: Int?
}

struct ReportResponse: Codable {
    let message: String?
}

struct OnlineStatusResponse: Codable {
    let online_user_ids: [Int]?
}

struct Pagination: Codable {
    let page: Int
    let limit: Int
    let total: Int
    let totalPages: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        page = (try? c.decodeIfPresent(Int.self, forKey: .page)) ?? 1
        limit = (try? c.decodeIfPresent(Int.self, forKey: .limit)) ?? 20
        total = (try? c.decodeIfPresent(Int.self, forKey: .total)) ?? 0
        totalPages = (try? c.decodeIfPresent(Int.self, forKey: .totalPages)) ?? 1
    }

    init(page: Int, limit: Int, total: Int, totalPages: Int) {
        self.page = page
        self.limit = limit
        self.total = total
        self.totalPages = totalPages
    }
}
