package com.ailovers.android.data.model

import android.os.Parcelable
import kotlinx.parcelize.Parcelize

/**
 * 聊天会话响应模型
 */
data class ChatSessionsResponse(
    val sessions: List<ChatSession>
)

/**
 * 单个聊天会话响应模型
 */
data class ChatSessionResponse(
    val session: ChatSession
)

/**
 * 聊天会话模型
 */
@Parcelize
data class ChatSession(
    val id: Int,
    val user_id: Int,
    val chat_type: String, // real, ai_continue, virtual, group
    val target_user_id: Int?,
    val virtual_character_id: Int?,
    val group_id: Int? = null,
    val title: String?,
    val last_message_at: String?,
    val created_at: String,
    val updated_at: String,
    val target_nickname: String? = null,
    val target_avatar: String? = null,
    val target_email: String? = null,
    val virtual_character_name: String? = null,
    val virtual_character_avatar: String? = null,
    val group_name: String? = null,
    val group_avatar: String? = null,
    val last_message: String? = null,
    val unread_count: Int? = null
) : Parcelable {
    val displayTitle: String
        get() {
            if (!title.isNullOrBlank() && title != "新对话") return title
            if (chat_type == "group" && !group_name.isNullOrBlank()) return group_name
            if (chat_type == "virtual" && !virtual_character_name.isNullOrBlank()) return virtual_character_name
            if ((chat_type == "real" || chat_type == "ai_continue") && !target_nickname.isNullOrBlank()) {
                return target_nickname
            }
            return "用户"
        }

    val displayAvatar: String?
        get() = when (chat_type) {
            "group" -> group_avatar
            "virtual" -> virtual_character_avatar
            else -> target_avatar
        }

    val typeBadgeLabel: String?
        get() = when (chat_type) {
            "virtual" -> "虚拟角色"
            "ai_continue" -> "AI续聊"
            "group" -> "群聊"
            else -> null
        }
}

/**
 * 创建聊天会话请求模型
 */
data class CreateSessionRequest(
    val chat_type: String,
    val target_user_id: Int?,
    val virtual_character_id: Int?
)

/**
 * 聊天消息响应模型
 */
data class ChatMessagesResponse(
    val messages: List<Message>,
    val pagination: Pagination
)

/**
 * 单个消息响应模型
 */
data class MessageResponse(
    val message: Message,
    val receiver_session_id: Int?
)

/**
 * 消息模型
 */
data class Message(
    val id: Int,
    val session_id: Int,
    val sender_id: Int,
    val receiver_id: Int?,
    val content: String,
    val message_type: String, // text, image, video, file, audio, location
    val file_url: String?,
    val thumbnail_url: String?,
    val file_size: Int?,
    val duration: Int?,
    val is_ai_generated: Boolean?,
    val is_recalled: Boolean?,
    val reply_to_message_id: Int?,
    val created_at: String,
    
    // 关联数据
    val sender: User?,
    val reply_to_message: Message?
)

/**
 * 发送消息请求模型
 */
data class SendMessageRequest(
    val session_id: Int,
    val content: String,
    val message_type: String,
    val file_url: String?,
    val thumbnail_url: String?,
    val file_size: Int?,
    val duration: Int?,
    val reply_to_message_id: Int?
)

data class GenerateAIReplyRequest(
    val session_id: Int,
    val message: String,
    val reply_to_message_id: Int? = null
)

/**
 * 上传响应模型
 */
data class UploadResponse(
    val url: String,
    val size: Int?,
    val mime_type: String?
)

/**
 * 虚拟角色响应模型
 */
data class VirtualCharactersResponse(
    val characters: List<VirtualCharacter>
)

/**
 * 单个虚拟角色响应模型
 */
data class VirtualCharacterResponse(
    val character: VirtualCharacter
)

/**
 * 虚拟角色模型
 */
data class VirtualCharacter(
    val id: Int,
    val user_id: Int,
    val name: String,
    val avatar_url: String?,
    val personality: String?,
    val background_story: String?,
    val created_at: String,
    val updated_at: String
)

/**
 * 创建虚拟角色请求模型
 */
data class CreateCharacterRequest(
    val name: String,
    val personality: String?,
    val background_story: String?,
    val avatar_url: String?
)

/**
 * 更新虚拟角色请求模型
 */
data class UpdateCharacterRequest(
    val name: String?,
    val personality: String?,
    val background_story: String?,
    val avatar_url: String?
)