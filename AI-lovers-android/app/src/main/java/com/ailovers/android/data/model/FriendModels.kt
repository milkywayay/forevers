package com.ailovers.android.data.model

/**
 * 好友列表响应模型
 */
data class FriendsResponse(
    val friends: List<Friend>
)

/**
 * 好友请求列表响应模型
 */
data class FriendRequestsResponse(
    val requests: List<FriendRequest>
)

/**
 * 好友模型
 */
data class Friend(
    val id: Int,
    val user_id: Int,
    val friend_id: Int,
    val status: String, // pending, accepted, blocked, deleted
    val ai_comment_enabled: Boolean?,
    val created_at: String,
    
    // 关联数据
    val friend_user_id: Int?,
    val nickname: String?,
    val avatar_url: String?,
    val email: String?,
    val remark: String?
)

/**
 * 好友请求模型
 */
data class FriendRequest(
    val id: Int,
    val user_id: Int,
    val friend_id: Int,
    val status: String,
    val created_at: String,
    
    // 关联数据
    val requester: User?
)

/**
 * 发送好友请求模型
 */
data class FriendRequestBody(
    val friend_id: Int
)

/**
 * 搜索用户响应模型
 */
data class SearchUserResponse(
    val users: List<User>
)

/**
 * 设置备注请求模型
 */
data class SetRemarkRequest(
    val remark: String
)