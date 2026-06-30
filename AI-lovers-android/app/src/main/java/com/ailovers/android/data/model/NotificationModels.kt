package com.ailovers.android.data.model

data class NotificationsResponse(
    val notifications: List<AppNotification>,
    val unread_count: Int,
    val pagination: Pagination
)

data class AppNotification(
    val id: Int,
    val user_id: Int,
    val type: String,
    val actor_id: Int,
    val moment_id: Int?,
    val comment_id: Int?,
    val is_read: Boolean?,
    val created_at: String,
    val actor_nickname: String?,
    val actor_avatar: String?,
    val moment_content: String?,
    val comment_preview: String?
)

