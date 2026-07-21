package com.ailovers.android.utils

/**
 * 常量类，定义应用中使用的常量
 */
object Constants {
    
    // SharedPreferences Keys
    const val PREF_AUTH_TOKEN = "auth_token"
    const val PREF_USER_ID = "user_id"
    const val PREF_IS_LOGGED_IN = "is_logged_in"
    const val PREF_USER_EMAIL = "user_email"
    const val PREF_USER_NICKNAME = "user_nickname"
    const val PREF_USER_AVATAR = "user_avatar"
    const val PREF_USER_JSON = "user_json"
    const val PREF_PINNED_SESSIONS = "chat_pinned_session_ids"
    const val PREF_MUTED_SESSIONS = "chat_muted_session_ids"
    const val PREF_THEME_MODE = "theme_mode"
    const val PREF_THEME_COLOR = "theme_color"
    const val PREF_NOTIFICATION_ENABLED = "notification_enabled"
    const val PREF_DEVICE_ID = "device_id"
    
    // Intent Keys
    const val EXTRA_SESSION_ID = "session_id"
    const val EXTRA_SESSION_TYPE = "session_type"
    const val EXTRA_TARGET_USER_ID = "target_user_id"
    const val EXTRA_CHARACTER_ID = "character_id"
    const val EXTRA_USER_ID = "user_id"
    const val EXTRA_MOMENT_ID = "moment_id"
    
    // Request Codes
    const val REQUEST_IMAGE_PICK = 100
    const val REQUEST_VIDEO_PICK = 101
    const val REQUEST_FILE_PICK = 102
    const val REQUEST_CAMERA = 103
    const val REQUEST_LOCATION = 104
    
    // Notification Channels
    const val CHANNEL_ID_CHAT = "chat_channel"
    const val CHANNEL_ID_FRIEND_REQUEST = "friend_request_channel"
    const val CHANNEL_ID_MOMENT = "moment_channel"
    
    // Socket Events
    const val SOCKET_EVENT_CONNECT = "connect"
    const val SOCKET_EVENT_DISCONNECT = "disconnect"
    const val SOCKET_EVENT_CONNECT_ERROR = "connect_error"
    const val SOCKET_EVENT_MESSAGE = "new_message"
    const val SOCKET_EVENT_NOTIFICATION = "new_notification"
    const val SOCKET_EVENT_USER_ONLINE = "user_online"
    const val SOCKET_EVENT_USER_OFFLINE = "user_offline"
    const val SOCKET_EVENT_TYPING = "typing"
    const val SOCKET_EVENT_STOP_TYPING = "stop_typing"
    const val SOCKET_EVENT_USER_TYPING = "user_typing"
    const val SOCKET_EVENT_JOIN_SESSION = "join_session"
    const val SOCKET_EVENT_LEAVE_SESSION = "leave_session"
    const val SOCKET_EVENT_SEND_MESSAGE = "send_message"
    const val SOCKET_EVENT_TEST_CONNECTION_RESPONSE = "test_connection_response"
    
    // Chat Types
    const val CHAT_TYPE_REAL = "real"
    const val CHAT_TYPE_AI_CONTINUE = "ai_continue"
    const val CHAT_TYPE_VIRTUAL = "virtual"
    
    // Message Types
    const val MESSAGE_TYPE_TEXT = "text"
    const val MESSAGE_TYPE_IMAGE = "image"
    const val MESSAGE_TYPE_VIDEO = "video"
    const val MESSAGE_TYPE_FILE = "file"
    const val MESSAGE_TYPE_AUDIO = "audio"
    const val MESSAGE_TYPE_LOCATION = "location"
    
    // Friendship Status
    const val FRIENDSHIP_STATUS_PENDING = "pending"
    const val FRIENDSHIP_STATUS_ACCEPTED = "accepted"
    const val FRIENDSHIP_STATUS_BLOCKED = "blocked"
    const val FRIENDSHIP_STATUS_DELETED = "deleted"
    
    // Pagination
    const val DEFAULT_PAGE_SIZE = 20
    
    // Timeouts
    const val TYPING_TIMEOUT = 5000L // 5 seconds
    
    // File Paths
    const val FILE_PROVIDER_AUTHORITY = "com.ailovers.android.fileprovider"
    
    // Animation Durations
    const val ANIMATION_DURATION_SHORT = 300L
    const val ANIMATION_DURATION_MEDIUM = 500L
    const val ANIMATION_DURATION_LONG = 800L
}