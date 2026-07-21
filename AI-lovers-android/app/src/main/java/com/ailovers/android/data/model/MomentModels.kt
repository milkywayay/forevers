package com.ailovers.android.data.model

/**
 * 朋友圈响应模型
 */
data class MomentsResponse(
    val moments: List<Moment>,
    val pagination: Pagination
)

/**
 * 单个朋友圈响应模型
 */
data class MomentResponse(
    val moment: Moment
)

/**
 * 朋友圈模型
 */
data class Moment(
    val id: Int,
    val user_id: Int,
    val content: String?,
    val images: List<String>?,
    val video_url: String?,
    val video_thumbnail: String?,
    val location: String?,
    val created_at: String,
    val updated_at: String,
    
    // 关联数据
    val nickname: String?,
    val avatar_url: String?,
    val like_count: Int?,
    val comment_count: Int?,
    val is_liked: Int? = null
) {
    val liked: Boolean
        get() = is_liked == 1
}

/**
 * 创建朋友圈请求模型
 */
data class CreateMomentRequest(
    val content: String?,
    val images: List<String>?,
    val video_url: String?,
    val video_thumbnail: String?,
    val location: String?
)

/**
 * 点赞响应模型
 */
data class LikeResponse(
    val message: String,
    val liked: Boolean
)

/**
 * 点赞列表响应模型
 */
data class LikesResponse(
    val likes: List<Like>
)

/**
 * 点赞模型
 */
data class Like(
    val id: Int,
    val moment_id: Int,
    val user_id: Int,
    val is_ai: Boolean?,
    val ai_friend_id: Int?,
    val created_at: String,
    
    // 关联数据
    val nickname: String?,
    val avatar_url: String?,
    val is_friend: Boolean?
)

/**
 * 评论列表响应模型
 */
data class CommentsResponse(
    val comments: List<Comment>
)

/**
 * 单个评论响应模型
 */
data class CommentResponse(
    val comment: Comment
)

/**
 * 评论模型
 */
data class Comment(
    val id: Int,
    val moment_id: Int,
    val user_id: Int,
    val content: String,
    val is_ai: Boolean?,
    val ai_friend_id: Int?,
    val reply_to_comment_id: Int?,
    val created_at: String,
    
    // 关联数据
    val nickname: String?,
    val avatar_url: String?,
    val reply_to_nickname: String?,
    val reply_to_user_id: Int?,
    val is_friend: Boolean?
)

/**
 * 评论请求模型
 */
data class CommentRequest(
    val content: String,
    val reply_to_comment_id: Int?
)

/**
 * AI评论请求模型
 */
data class AICommentRequest(
    val friend_id: Int
)

/**
 * 分页模型
 */
data class Pagination(
    val page: Int,
    val limit: Int,
    val total: Int,
    val totalPages: Int
)