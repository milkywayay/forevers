package com.ailovers.android.data.api

import android.content.Context
import android.content.SharedPreferences
import com.ailovers.android.BuildConfig
import java.util.Locale
import java.util.TimeZone

/**
 * 后端区域：中国大陆 → 国内机；其余 → 硅谷机。
 */
enum class ServerRegion(val id: String) {
    CHINA("china"),
    SILICON_VALLEY("siliconValley");

    val baseURL: String
        get() = when (this) {
            CHINA -> "https://message.cosmicps.com/api/"
            SILICON_VALLEY -> "https://43.162.95.109/api/"
        }

    val socketURL: String
        get() = when (this) {
            CHINA -> "https://message.cosmicps.com"
            SILICON_VALLEY -> "https://43.162.95.109"
        }

    companion object {
        fun fromId(id: String?): ServerRegion? = entries.find { it.id == id }
    }
}

object ServerRegionRouter {
    private const val PREFS = "app_config"
    private const val KEY = "preferred_server_region"

    fun current(context: Context): ServerRegion {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val saved = ServerRegion.fromId(prefs.getString(KEY, null))
        if (saved != null) return saved
        val detected = detectFromDevice()
        prefs.edit().putString(KEY, detected.id).apply()
        return detected
    }

    fun setRegion(context: Context, region: ServerRegion) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, region.id)
            .apply()
    }

    fun resetToDeviceRegion(context: Context) {
        setRegion(context, detectFromDevice())
    }

    fun detectFromDevice(): ServerRegion {
        val country = Locale.getDefault().country.uppercase(Locale.US)
        if (country == "CN") return ServerRegion.CHINA

        val tz = TimeZone.getDefault().id
        val chinaZones = setOf(
            "Asia/Shanghai", "Asia/Chongqing", "Asia/Harbin",
            "Asia/Urumqi", "Asia/Kashgar", "PRC"
        )
        if (tz in chinaZones) return ServerRegion.CHINA

        val lang = Locale.getDefault().language
        if (lang == "zh") {
            val overseas = listOf("America/", "Europe/", "Australia/", "Pacific/", "Africa/", "Atlantic/")
            if (overseas.none { tz.startsWith(it) }) return ServerRegion.CHINA
        }
        return ServerRegion.SILICON_VALLEY
    }
}

/**
 * API配置类，包含API相关的常量
 */
object ApiConfig {
    const val SSH_HOST = "82.156.87.57"
    const val SSH_HOST_NA = "43.162.95.109"
    const val SSH_USER = "root"
    const val SSH_PORT = 22
    const val SSH_PATH = "/www/wwwroot/message.cosmicps.com"

    const val SSH_STRICT_HOST_KEY_CHECKING = false
    const val SSH_CONNECT_TIMEOUT = 30

    const val BASE_URL = "https://message.cosmicps.com/api/"
    const val SOCKET_URL = "https://message.cosmicps.com"

    const val DEV_BASE_URL = "http://localhost:3000/api/"
    const val DEV_SOCKET_URL = "http://localhost:3000"

    fun getCurrentBaseURL(context: Context? = null): String {
        if (BuildConfig.DEBUG && context != null) {
            val prefs: SharedPreferences = context.getSharedPreferences("app_config", Context.MODE_PRIVATE)
            if (prefs.getBoolean("use_ssh_tunnel", false)) {
                return DEV_BASE_URL
            }
        }
        return if (context != null) {
            ServerRegionRouter.current(context).baseURL
        } else {
            BASE_URL
        }
    }

    fun getCurrentSocketURL(context: Context? = null): String {
        if (BuildConfig.DEBUG && context != null) {
            val prefs: SharedPreferences = context.getSharedPreferences("app_config", Context.MODE_PRIVATE)
            if (prefs.getBoolean("use_ssh_tunnel", false)) {
                return DEV_SOCKET_URL
            }
        }
        return if (context != null) {
            ServerRegionRouter.current(context).socketURL
        } else {
            SOCKET_URL
        }
    }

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

    fun buildSSHTunnelCommand(
        localPort: Int = 3000,
        remoteHost: String = "127.0.0.1",
        remotePort: Int = 3001
    ): String {
        var cmd = buildSSHCommand()
        cmd += " -L $localPort:$remoteHost:$remotePort -N"
        return cmd
    }

    const val CONNECT_TIMEOUT = 30L
    const val READ_TIMEOUT = 30L
    const val WRITE_TIMEOUT = 30L

    object Endpoints {
        const val LOGIN = "auth/login"
        const val REGISTER = "auth/register"
        const val VERIFY_TOKEN = "auth/verify"
        const val FORGOT_PASSWORD = "auth/forgot-password"
        const val RESET_PASSWORD = "auth/reset-password"
        const val VERIFY_CODE = "auth/verify-code"
        const val SEND_CODE = "auth/send-code"
        const val FORGOT_PASSWORD_SEND_CODE = "auth/forgot-password/send-code"

        const val USER_PROFILE = "user/profile"
        const val UPDATE_PROFILE = "user/profile"
        const val UPDATE_DEVICE_TOKEN = "user/device-token"
        const val UPLOAD_AVATAR = "upload/avatar"

        const val CHAT_SESSIONS = "chat/sessions"
        const val CHAT_MESSAGES = "chat/messages"
        const val CHAT_SESSION = "chat/sessions/{sessionId}"
        const val UPLOAD_IMAGE = "upload/image"
        const val UPLOAD_VIDEO = "upload/video"
        const val UPLOAD_FILE = "upload/file"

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

        const val NOTIFICATIONS = "notifications"
        const val NOTIFICATION_READ = "notifications/{id}/read"
        const val NOTIFICATIONS_READ_ALL = "notifications/read-all"

        const val FRIENDS = "friendship/list"
        const val FRIEND_REQUESTS = "friendship/requests"
        const val SEND_FRIEND_REQUEST = "friendship/request"
        const val ACCEPT_FRIEND_REQUEST = "friendship/accept/{friendId}"
        const val REJECT_FRIEND_REQUEST = "friendship/reject/{friendId}"
        const val DELETE_FRIEND = "friendship/{friendId}"
        const val SEARCH_USER = "user/search"
        const val DELETED_AI_ENABLED_FRIENDS = "friendship/deleted-ai-enabled"

        const val VIRTUAL_CHARACTERS = "ai/virtual-characters"
        const val VIRTUAL_CHARACTER_DETAIL = "ai/virtual-characters/{characterId}"

        const val AI_BILLING_STATUS = "ai/billing-status"
        const val AI_CREDITS_ADD = "ai/credits/add"
        const val AI_GENERATE_REPLY = "ai/generate-reply"

        const val PAYMENT_PRODUCTS = "payment/products"
        const val PAYMENT_CREATE = "payment/create"
        const val PAYMENT_ORDER = "payment/orders/{orderNo}"
    }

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
