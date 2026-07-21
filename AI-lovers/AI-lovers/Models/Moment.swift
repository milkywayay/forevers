import Foundation

enum MomentVisibility: String, Codable, CaseIterable, Identifiable {
    case friends
    case `public`
    case `private`
    case friendsExcept = "friends_except"

    var id: String { rawValue }

    /// 发布/编辑可选的微信式选项
    static var selectableCases: [MomentVisibility] {
        [.public, .friends, .private, .friendsExcept]
    }

    var labelZh: String {
        switch self {
        case .friends: return "仅好友可见"
        case .public: return "所有人可见"
        case .private: return "仅自己可见"
        case .friendsExcept: return "不给谁看"
        }
    }

    var labelEn: String {
        switch self {
        case .friends: return "Friends only"
        case .public: return "Everyone"
        case .private: return "Only me"
        case .friendsExcept: return "Hide from…"
        }
    }

    func label(lang: AppLanguage) -> String {
        L10n.effectiveLanguage(from: lang) == .en ? labelEn : labelZh
    }

    var systemImage: String {
        switch self {
        case .public: return "globe"
        case .friends: return "person.2"
        case .private: return "lock.fill"
        case .friendsExcept: return "person.badge.minus"
        }
    }

    /// 兼容未知枚举值，避免整条 Moment 解码失败
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = MomentVisibility(rawValue: raw) ?? .friends
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum MomentContentTypeFilter: String, Codable, CaseIterable, Identifiable {
    case all
    case video
    case image
    case text

    var id: String { rawValue }

    func label(lang: AppLanguage) -> String {
        switch self {
        case .all: return L10n.raw("全部", "All", lang: lang)
        case .video: return L10n.raw("视频", "Video", lang: lang)
        case .image: return L10n.raw("图片", "Photos", lang: lang)
        case .text: return L10n.raw("文字", "Text", lang: lang)
        }
    }
}

enum MomentVisibilityFilter: String, CaseIterable, Identifiable {
    case all
    case `public`
    case friends
    case `private`
    case friendsExcept = "friends_except"

    var id: String { rawValue }

    var apiValue: String? {
        self == .all ? nil : rawValue
    }

    func label(lang: AppLanguage) -> String {
        switch self {
        case .all: return L10n.raw("全部", "All", lang: lang)
        case .public: return MomentVisibility.public.label(lang: lang)
        case .friends: return MomentVisibility.friends.label(lang: lang)
        case .private: return MomentVisibility.private.label(lang: lang)
        case .friendsExcept: return MomentVisibility.friendsExcept.label(lang: lang)
        }
    }
}

struct MomentsListQuery: Equatable {
    var visibility: MomentVisibilityFilter = .all
    var contentType: MomentContentTypeFilter = .all

    var hasActiveFilters: Bool {
        visibility != .all || contentType != .all
    }
}

struct Moment: Codable, Identifiable {
    let id: Int
    let user_id: Int
    let content: String?
    let images: [String]?
    let video_url: String?
    let video_thumbnail: String?
    let location: String?
    var visibility: MomentVisibility?
    let created_at: String
    var excepted_user_ids: [Int]?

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

    var resolvedVisibility: MomentVisibility {
        visibility ?? .friends
    }
}

extension Moment {
    enum CodingKeys: String, CodingKey {
        case id, user_id, content, images, video_url, video_thumbnail, location, visibility, created_at
        case excepted_user_ids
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
        visibility = try c.decodeIfPresent(MomentVisibility.self, forKey: .visibility) ?? .friends
        created_at = try c.decode(String.self, forKey: .created_at)
        excepted_user_ids = try c.decodeIfPresent([Int].self, forKey: .excepted_user_ids)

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
        try c.encodeIfPresent(visibility, forKey: .visibility)
        try c.encode(created_at, forKey: .created_at)
        try c.encodeIfPresent(excepted_user_ids, forKey: .excepted_user_ids)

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
        return reply_to_comment_id != nil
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
    let status: String
    let ai_comment_enabled: Bool?
    let created_at: String

    let friend_user_id: Int?
    let nickname: String?
    let avatar_url: String?
    let email: String?

    /// 对方用户 ID（统一取值，避免误传关系记录 ID）
    var peerUserId: Int { friend_user_id ?? friend_id }
}

extension Friendship {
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
    let requests: [Friendship]?
    let incoming: [Friendship]?
    let outgoing: [Friendship]?
    var incomingList: [Friendship] { incoming ?? requests ?? [] }
    var outgoingList: [Friendship] { outgoing ?? [] }
}

struct FriendRequestsCountResponse: Codable {
    let incoming: Int
}

struct FriendshipStatusResponse: Codable {
    let is_self: Bool?
    let status: String
    let direction: String?
    let can_request: Bool?
}
