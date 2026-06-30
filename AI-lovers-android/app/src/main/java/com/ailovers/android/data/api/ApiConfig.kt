package com.ailovers.android.data.api

import android.content.Context
import android.content.SharedPreferences
import com.ailovers.android.BuildConfig

/**
 * API配置类，包含API相关的常量
 */
object ApiConfig {
    // ============================================
    // SSH连接配置
    // ============================================
    // SSH服务器信息（用于SSH隧道或直接连接）
    const val SSH_HOST = "82.156.87.57"
    const val SSH_USER = "root"
    const val SSH_PORT = 22
    const val SSH_PATH = "/www/wwwroot/message.cosmicps.com"
    
    // SSH连接选项
    const val SSH_STRICT_HOST_KEY_CHECKING = false  // 开发环境可设为false
    const val SSH_CONNECT_TIMEOUT = 30
    
    // ============================================
    // API服务器配置
    // ============================================
    // 生产环境URL
    const val BASE_URL = "https://message.cosmicps.com/api/"
    const val SOCKET_URL = "https://message.cosmicps.com"
    
    // 开发环境URL（通过SSH隧道时使用）
    const val DEV_BASE_URL = "http://localhost:3000/api/"
    const val DEV_SOCKET_URL = "http://localhost:3000"
    
    // 当前使用的URL（根据环境自动切换）
    fun getCurrentBaseURL(context: Context? = null): String {
        // 检查是否使用SSH隧道模式
        if (BuildConfig.DEBUG && context != null) {
            val prefs: SharedPreferences = context.getSharedPreferences("app_config", Context.MODE_PRIVATE)
            if (prefs.getBoolean("use_ssh_tunnel", false)) {
                return DEV_BASE_URL
            }
        }
        return BASE_URL
    }
    
    fun getCurrentSocketURL(context: Context? = null): String {
        if (BuildConfig.DEBUG && context != null) {
            val prefs: SharedPreferences = context.getSharedPreferences("app_config", Context.MODE_PRIVATE)
            if (prefs.getBoolean("use_ssh_tunnel", false)) {
                return DEV_SOCKET_URL
            }
        }
        return SOCKET_URL
    }
    
    /**
     * 构建SSH连接命令字符串（用于调试和文档）
     */
    fun buildSSHCommand(): String {
        var cmd = "ssh"
        
        if (SSH_PORT != 22) {
            cmd += " -p $SSH_PORT"
        }
        
        if (!SSH_STRICT_HOST_KEY_CHECKING) {
            cmd += " -o StrictHostKeyChecking=no"
        }
        
        if (SSH_CONNECT_TIMEOUT > 0) {
            cmd += " -o ConnectTimeout=$SSH_CONNECT_TIMEOUT"
        }
        
        cmd += " $SSH_USER@$SSH_HOST"
        
        return cmd
    }
    
    /**
     * 构建SSH隧道命令字符串（用于本地开发）
     * @param localPort 本地端口
     * @param remoteHost 远程主机（通常是127.0.0.1）
     * @param remotePort 远程端口
     */
    fun buildSSHTunnelCommand(
        localPort: Int = 3000,
        remoteHost: String = "127.0.0.1",
        remotePort: Int = 3001
    ): String {
        var cmd = buildSSHCommand()
        cmd += " -L $localPort:$remoteHost:$remotePort -N"
        return cmd
    }
    
    // API超时时间（秒）
    const val CONNECT_TIMEOUT = 30L
    const val READ_TIMEOUT = 30L
    const val WRITE_TIMEOUT = 30L
    
    // API路径
    object Endpoints {
        // 认证相关
        const val LOGIN = "auth/login"
        const val REGISTER = "auth/register"
        const val VERIFY_TOKEN = "auth/verify-token"
        const val FORGOT_PASSWORD = "auth/forgot-password"
        const val RESET_PASSWORD = "auth/reset-password"
        const val VERIFY_CODE = "auth/verify-code"
        
        // 用户相关
        const val USER_PROFILE = "user/profile"
        const val UPDATE_PROFILE = "user/profile"
        const val UPDATE_DEVICE_TOKEN = "user/device-token"
        const val UPLOAD_AVATAR = "upload/avatar"
        
        // 聊天相关
        const val CHAT_SESSIONS = "chat/sessions"
        const val CHAT_MESSAGES = "chat/messages"
        const val CHAT_SESSION = "chat/sessions/{sessionId}"
        const val UPLOAD_IMAGE = "upload/image"
        const val UPLOAD_VIDEO = "upload/video"
        const val UPLOAD_FILE = "upload/file"
        
        // 朋友圈相关
        const val MOMENTS = "moments"
        const val MOMENTS_MINE = "moments/mine"
        const val MOMENTS_MY_LIKES = "moments/my-likes"
        const val MOMENTS_MY_COMMENTS = "moments/my-comments"
        const val MOMENTS_USER = "moments/user/{userId}"
        const val MOMENT_DETAIL = "moments/{momentId}"
        const val MOMENT_LIKES = "moments/{momentId}/like"
        const val MOMENT_COMMENTS = "moments/{momentId}/comments"
        const val MOMENT_COMMENT = "moments/{momentId}/comments/{commentId}"
        const val MOMENT_AI_COMMENT = "moments/{momentId}/ai-comment"

        // 通知
        const val NOTIFICATIONS = "notifications"
        const val NOTIFICATION_READ = "notifications/{id}/read"
        const val NOTIFICATIONS_READ_ALL = "notifications/read-all"
        
        // 好友相关
        const val FRIENDS = "friendship/list"
        const val FRIEND_REQUESTS = "friendship/requests"
        const val SEND_FRIEND_REQUEST = "friendship/request"
        const val ACCEPT_FRIEND_REQUEST = "friendship/accept/{friendId}"
        const val REJECT_FRIEND_REQUEST = "friendship/reject/{friendId}"
        const val DELETE_FRIEND = "friendship/{friendId}"
        const val SEARCH_USER = "user/search"
        const val DELETED_AI_ENABLED_FRIENDS = "friendship/deleted-ai-enabled"
        
        // 虚拟角色相关
        const val VIRTUAL_CHARACTERS = "ai/virtual-characters"
        const val VIRTUAL_CHARACTER_DETAIL = "ai/virtual-characters/{characterId}"

        // AI 计费
        const val AI_BILLING_STATUS = "ai/billing-status"
        const val AI_CREDITS_ADD = "ai/credits/add"
    }
    
    // API响应码
    object ResponseCode {
        const val SUCCESS = 200
        const val CREATED = 201
        const val BAD_REQUEST = 400
        const val UNAUTHORIZED = 401
        const val FORBIDDEN = 403
        const val NOT_FOUND = 404
        const val INTERNAL_SERVER_ERROR = 500
    }
}