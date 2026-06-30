import Foundation

struct Moment: Codable, Identifiable {
    let id: Int
    let user_id: Int
    let content: String?
    let images: [String]? // JSON数组解析为字符串数组
    let video_url: String?
    let video_thumbnail: String?
    let location: String?
    let created_at: String
    
    // 关联数据
    let nickname: String?
    let avatar_url: String?
    var like_count: Int?
    var comment_count: Int?
    var is_liked: Bool?
    
    var timestamp: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: created_at) ?? ISO8601DateFormatter().date(from: created_at)
    }
}

extension Moment {
    enum CodingKeys: String, CodingKey {
        case id, user_id, content, images, video_url, video_thumbnail, location, created_at
        case nickname, avatar_url, like_count, comment_count, is_liked
    }
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        user_id = try c.decode(Int.self, forKey: .user_id)
        content = try c.decodeIfPresent(String.self, forKey: .content)
        images = try c.decodeIfPresent([String].self, forKey: .images)
        video_url = try c.decodeIfPresent(String.self, forKey: .video_url)
        video_thumbnail = try c.decodeIfPresent(String.self, forKey: .video_thumbnail)
        location = try c.decodeIfPresent(String.self, forKey: .location)
        created_at = try c.decode(String.self, forKey: .created_at)
        
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        like_count = try c.decodeIfPresent(Int.self, forKey: .like_count)
        comment_count = try c.decodeIfPresent(Int.self, forKey: .comment_count)
        is_liked = try c.decodeBoolOrIntIfPresent(forKey: .is_liked)
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(user_id, forKey: .user_id)
        try c.encodeIfPresent(content, forKey: .content)
        try c.encodeIfPresent(images, forKey: .images)
        try c.encodeIfPresent(video_url, forKey: .video_url)
        try c.encodeIfPresent(video_thumbnail, forKey: .video_thumbnail)
        try c.encodeIfPresent(location, forKey: .location)
        try c.encode(created_at, forKey: .created_at)
        
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatar_url, forKey: .avatar_url)
        try c.encodeIfPresent(like_count, forKey: .like_count)
        try c.encodeIfPresent(comment_count, forKey: .comment_count)
        try c.encodeIfPresent(is_liked, forKey: .is_liked)
    }
}

struct MomentComment: Codable, Identifiable {
    let id: Int
    let moment_id: Int
    let user_id: Int
    let content: String
    let is_ai: Bool?
    let ai_friend_id: Int?
    let reply_to_comment_id: Int?
    let created_at: String
    
    // 关联数据
    let nickname: String?
    let avatar_url: String?
    let reply_to_nickname: String?
    let reply_to_user_id: Int?
    let is_friend: Bool?
    
    var timestamp: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: created_at) ?? ISO8601DateFormatter().date(from: created_at)
    }
    
    var isReply: Bool {
        return reply_to_comment_id != nil && reply_to_nickname != nil
    }
}

extension MomentComment {
    enum CodingKeys: String, CodingKey {
        case id, moment_id, user_id, content, is_ai, ai_friend_id, reply_to_comment_id, created_at
        case nickname, avatar_url, reply_to_nickname, reply_to_user_id, is_friend
    }
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        moment_id = try c.decode(Int.self, forKey: .moment_id)
        user_id = try c.decode(Int.self, forKey: .user_id)
        content = try c.decode(String.self, forKey: .content)
        is_ai = try c.decodeBoolOrIntIfPresent(forKey: .is_ai)
        ai_friend_id = try c.decodeIfPresent(Int.self, forKey: .ai_friend_id)
        reply_to_comment_id = try c.decodeIfPresent(Int.self, forKey: .reply_to_comment_id)
        created_at = try c.decode(String.self, forKey: .created_at)
        
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        reply_to_nickname = try c.decodeIfPresent(String.self, forKey: .reply_to_nickname)
        reply_to_user_id = try c.decodeIfPresent(Int.self, forKey: .reply_to_user_id)
        is_friend = try c.decodeBoolOrIntIfPresent(forKey: .is_friend)
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(moment_id, forKey: .moment_id)
        try c.encode(user_id, forKey: .user_id)
        try c.encode(content, forKey: .content)
        try c.encodeIfPresent(is_ai, forKey: .is_ai)
        try c.encodeIfPresent(ai_friend_id, forKey: .ai_friend_id)
        try c.encodeIfPresent(reply_to_comment_id, forKey: .reply_to_comment_id)
        try c.encode(created_at, forKey: .created_at)
        
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatar_url, forKey: .avatar_url)
        try c.encodeIfPresent(reply_to_nickname, forKey: .reply_to_nickname)
        try c.encodeIfPresent(reply_to_user_id, forKey: .reply_to_user_id)
        try c.encodeIfPresent(is_friend, forKey: .is_friend)
    }
}

struct MomentsResponse: Codable {
    let moments: [Moment]
    let pagination: Pagination
}

struct MomentCommentsResponse: Codable {
    let comments: [MomentComment]
}

struct Friendship: Codable, Identifiable {
    let id: Int
    let user_id: Int
    let friend_id: Int
    let status: String // pending, accepted, blocked, deleted
    let ai_comment_enabled: Bool?
    let created_at: String
    
    // 关联数据
    let friend_user_id: Int?
    let nickname: String?
    let avatar_url: String?
    let email: String?
}

extension Friendship {
    /// 对方发来的请求中，对方的 user id
    var requesterUserId: Int { friend_user_id ?? user_id }

    enum CodingKeys: String, CodingKey {
        case id, user_id, friend_id, status, ai_comment_enabled, created_at
        case friend_user_id, nickname, avatar_url, email
    }
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        user_id = try c.decode(Int.self, forKey: .user_id)
        friend_id = try c.decode(Int.self, forKey: .friend_id)
        status = try c.decode(String.self, forKey: .status)
        ai_comment_enabled = try c.decodeBoolOrIntIfPresent(forKey: .ai_comment_enabled)
        created_at = try c.decode(String.self, forKey: .created_at)
        
        friend_user_id = try c.decodeIfPresent(Int.self, forKey: .friend_user_id)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        email = try c.decodeIfPresent(String.self, forKey: .email)
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(user_id, forKey: .user_id)
        try c.encode(friend_id, forKey: .friend_id)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(ai_comment_enabled, forKey: .ai_comment_enabled)
        try c.encode(created_at, forKey: .created_at)
        
        try c.encodeIfPresent(friend_user_id, forKey: .friend_user_id)
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatar_url, forKey: .avatar_url)
        try c.encodeIfPresent(email, forKey: .email)
    }
}

struct FriendshipsResponse: Codable {
    let friends: [Friendship]
}

struct FriendRequestsResponse: Codable {
    /// 兼容旧接口；新接口同时返回 incoming / outgoing
    let requests: [Friendship]?
    let incoming: [Friendship]?
    let outgoing: [Friendship]?
    var incomingList: [Friendship] { incoming ?? requests ?? [] }
    var outgoingList: [Friendship] { outgoing ?? [] }
}

struct FriendRequestsCountResponse: Codable {
    let incoming: Int
}
