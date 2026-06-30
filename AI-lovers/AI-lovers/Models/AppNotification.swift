import Foundation

/// 站内通知（朋友圈点赞/评论等）
/// 注意：避免与 Foundation.Notification 冲突，这里用 AppNotification 命名
struct AppNotification: Codable, Identifiable {
    let id: Int
    let user_id: Int
    let type: String // moment_like | moment_comment | moment_ai_comment
    let actor_id: Int
    let moment_id: Int?
    let comment_id: Int?
    let is_read: Bool?
    let created_at: String

    // 关联展示字段（后端 JOIN 补充）
    let actor_nickname: String?
    let actor_avatar: String?
    let moment_content: String?
    let comment_preview: String?

    var timestamp: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: created_at) ?? ISO8601DateFormatter().date(from: created_at)
    }
}

struct NotificationsResponse: Codable {
    let notifications: [AppNotification]
    let unread_count: Int
    let pagination: Pagination
}

