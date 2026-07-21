import Foundation

struct TRTCCredentials: Codable, Hashable {
    let sdk_app_id: Int
    let user_id: String
    let user_sig: String
    let room_id: Int
    let str_room_id: String?
    let expire_at: Int?
}

struct CallSessionDTO: Codable, Identifiable, Hashable {
    let id: Int
    let session_id: Int?
    let caller_id: Int?
    let callee_id: Int?
    let media_type: String?
    let channel_name: String?
    let status: String?
}

struct CallInviteResponse: Codable {
    let call: CallSessionDTO
    let trtc: TRTCCredentials
}

struct CallActionResponse: Codable {
    let call: CallSessionDTO?
    let trtc: TRTCCredentials?
    let message: String?
    let status: String?
}

struct CallTokenResponse: Codable {
    let trtc: TRTCCredentials
    let call: CallSessionDTO?
}

struct CallSocketEvent: Codable, Hashable {
    let call_id: Int
    let session_id: Int?
    let media_type: String?
    let channel_name: String?
    let sdk_app_id: Int?
    let caller_id: Int?
    let callee_id: Int?
    let caller_nickname: String?
    let caller_avatar: String?
    let status: String?
    let by_user_id: Int?
    let acceptor_id: Int?
}

struct LiveRoom: Codable, Identifiable, Hashable {
    let id: Int
    let host_user_id: Int
    let title: String
    let channel_name: String?
    let status: String?
    let cover_url: String?
    let viewer_count: Int?
    let guest_user_id: Int?
    let created_at: String?
    let host_nickname: String?
    let host_avatar: String?
}

struct LiveFeedResponse: Codable {
    let rooms: [LiveRoom]
}

struct LiveRoomResponse: Codable {
    let room: LiveRoom
}

struct LiveStartResponse: Codable {
    let room: LiveRoom
    let trtc: TRTCCredentials
}

struct LiveJoinResponse: Codable {
    let room: LiveRoom
    let trtc: TRTCCredentials
    let role: String?
}

struct LiveComment: Codable, Identifiable, Hashable {
    let id: Int
    let live_id: Int
    let user_id: Int
    let content: String
    let created_at: String?
    let nickname: String?
    let avatar_url: String?
}

struct LiveCommentsResponse: Codable {
    let comments: [LiveComment]
}

struct LiveCommentResponse: Codable {
    let comment: LiveComment
}

struct LiveMicEvent: Codable, Hashable {
    let live_id: Int
    let user_id: Int?
    let guest_user_id: Int?
    let host_user_id: Int?
    let nickname: String?
    let avatar_url: String?
    let by_user_id: Int?
    let reason: String?
}

struct LiveSocketEvent: Codable, Hashable {
    let id: Int
    let status: String?
    let host_user_id: Int?
    let title: String?
    let host_nickname: String?
    let host_avatar: String?
    let viewer_count: Int?
}
