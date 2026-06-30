import Foundation

enum MessageType: String, Codable {
    case text = "text"
    case image = "image"
    case video = "video"
    case file = "file"
    case audio = "audio"
    case location = "location"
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
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: created_at) ?? ISO8601DateFormatter().date(from: created_at)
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
}

struct MessagesResponse: Codable {
    let messages: [Message]
    let pagination: Pagination
}

struct Pagination: Codable {
    let page: Int
    let limit: Int
    let total: Int
    let totalPages: Int
}
