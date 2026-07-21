package com.ailovers.android.data.socket

import androidx.lifecycle.LiveData
import androidx.lifecycle.MutableLiveData
import com.ailovers.android.AILoversApp
import com.ailovers.android.data.api.ApiConfig
import com.ailovers.android.data.model.AppNotification
import com.ailovers.android.data.model.Message
import com.ailovers.android.utils.Constants
import io.socket.client.IO
import io.socket.client.Manager
import io.socket.client.Socket
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import org.json.JSONObject
import timber.log.Timber
import java.net.URISyntaxException

/**
 * Socket.IO管理类，用于处理实时通信
 */
class SocketManager private constructor() {

    private var socket: Socket? = null
    private var currentSessionId: Int? = null

    private val _isConnected = MutableLiveData<Boolean>(false)
    val isConnected: LiveData<Boolean> = _isConnected

    private val _connectionError = MutableLiveData<String?>(null)
    val connectionError: LiveData<String?> = _connectionError

    private val _receivedMessage = MutableLiveData<Message?>()
    val receivedMessage: LiveData<Message?> = _receivedMessage

    private val _messageFlow = MutableSharedFlow<Message>(extraBufferCapacity = 32)
    val messageFlow: SharedFlow<Message> = _messageFlow.asSharedFlow()

    private val _receivedNotification = MutableLiveData<AppNotification?>()
    val receivedNotification: LiveData<AppNotification?> = _receivedNotification

    private val _userOnlineStatus = MutableLiveData<Pair<Int, Boolean>>()
    val userOnlineStatus: LiveData<Pair<Int, Boolean>> = _userOnlineStatus

    private val _typingStatus = MutableLiveData<Triple<Int, String?, Boolean>>()
    val typingStatus: LiveData<Triple<Int, String?, Boolean>> = _typingStatus

    private fun socketBaseUrl(): String = ApiConfig.getCurrentSocketURL(AILoversApp.instance)

    fun init() {
        try {
            val options = IO.Options().apply {
                forceNew = true
                reconnection = true
                reconnectionAttempts = 10
                reconnectionDelay = 1000
                timeout = 10000
            }
            socket = IO.socket(socketBaseUrl(), options)
            setupSocketListeners()
            Timber.d("Socket初始化成功 url=%s", socketBaseUrl())
        } catch (e: URISyntaxException) {
            Timber.e(e, "Socket初始化失败")
            _connectionError.postValue("Socket初始化失败: ${e.message}")
        }
    }

    fun connect(token: String) {
        try {
            socket?.off()
            socket?.disconnect()
            val options = IO.Options().apply {
                forceNew = true
                reconnection = true
                reconnectionAttempts = 10
                reconnectionDelay = 1000
                timeout = 10000
                extraHeaders = mapOf("Authorization" to listOf("Bearer $token"))
                auth = mapOf("token" to token)
            }
            val url = socketBaseUrl()
            socket = IO.socket(url, options)
            setupSocketListeners()
            socket?.connect()
            Timber.d("开始连接Socket url=%s", url)
        } catch (e: URISyntaxException) {
            Timber.e(e, "Socket连接失败")
            _connectionError.postValue("Socket连接失败: ${e.message}")
        }
    }

    fun disconnect() {
        currentSessionId = null
        socket?.disconnect()
    }

    fun joinSession(sessionId: Int) {
        currentSessionId = sessionId
        socket?.emit(Constants.SOCKET_EVENT_JOIN_SESSION, sessionId)
        Timber.d("加入会话: $sessionId")
    }

    fun leaveSession(sessionId: Int) {
        socket?.emit(Constants.SOCKET_EVENT_LEAVE_SESSION, sessionId)
        if (currentSessionId == sessionId) currentSessionId = null
        Timber.d("离开会话: $sessionId")
    }

    private fun parseMessage(json: JSONObject): Message? {
        return try {
            Message(
                id = json.getInt("id"),
                session_id = json.getInt("session_id"),
                sender_id = json.getInt("sender_id"),
                receiver_id = json.optInt("receiver_id").takeIf { json.has("receiver_id") && !json.isNull("receiver_id") },
                content = json.optString("content", ""),
                message_type = json.optString("message_type", "text"),
                file_url = json.optString("file_url").takeIf { it.isNotEmpty() },
                thumbnail_url = json.optString("thumbnail_url").takeIf { it.isNotEmpty() },
                file_size = json.optInt("file_size").takeIf { json.has("file_size") && !json.isNull("file_size") },
                duration = json.optInt("duration").takeIf { json.has("duration") && !json.isNull("duration") },
                is_ai_generated = json.optBoolean("is_ai_generated", false),
                is_recalled = json.optBoolean("is_recalled", false),
                reply_to_message_id = json.optInt("reply_to_message_id").takeIf {
                    json.has("reply_to_message_id") && !json.isNull("reply_to_message_id")
                },
                created_at = json.optString("created_at", ""),
                sender = null,
                reply_to_message = null
            )
        } catch (e: Exception) {
            Timber.e(e, "解析消息失败: $json")
            null
        }
    }

    private fun setupSocketListeners() {
        socket?.let { socket ->
            socket.on(Socket.EVENT_CONNECT) {
                Timber.d("Socket连接成功")
                _isConnected.postValue(true)
                _connectionError.postValue(null)
                currentSessionId?.let { joinSession(it) }
            }

            socket.on(Socket.EVENT_DISCONNECT) { args ->
                val reason = if (args.isNotEmpty()) args[0].toString() else "未知原因"
                Timber.d("Socket断开连接: $reason")
                _isConnected.postValue(false)
            }

            socket.on(Socket.EVENT_CONNECT_ERROR) { args ->
                val error = if (args.isNotEmpty()) args[0].toString() else "未知错误"
                Timber.e("Socket连接错误: $error")
                _isConnected.postValue(false)
                _connectionError.postValue("连接错误: $error")
            }

            socket.on(Manager.EVENT_RECONNECT) {
                Timber.d("Socket重连成功")
                _isConnected.postValue(true)
                _connectionError.postValue(null)
                currentSessionId?.let { joinSession(it) }
            }

            socket.on(Constants.SOCKET_EVENT_MESSAGE) { args ->
                try {
                    if (args.isNotEmpty() && args[0] is JSONObject) {
                        val jsonObject = args[0] as JSONObject
                        Timber.d("收到消息: $jsonObject")
                        parseMessage(jsonObject)?.let { msg ->
                            _receivedMessage.postValue(msg)
                            _messageFlow.tryEmit(msg)
                        }
                    }
                } catch (e: Exception) {
                    Timber.e(e, "解析消息失败")
                }
            }

            socket.on(Constants.SOCKET_EVENT_NOTIFICATION) { args ->
                try {
                    if (args.isNotEmpty() && args[0] is JSONObject) {
                        val o = args[0] as JSONObject
                        val n = AppNotification(
                            id = o.optInt("id"),
                            user_id = o.optInt("user_id"),
                            type = o.optString("type"),
                            actor_id = o.optInt("actor_id"),
                            moment_id = if (o.has("moment_id")) o.optInt("moment_id") else null,
                            comment_id = if (o.has("comment_id")) o.optInt("comment_id") else null,
                            is_read = if (o.has("is_read")) o.optBoolean("is_read") else null,
                            created_at = o.optString("created_at"),
                            actor_nickname = o.optString("actor_nickname"),
                            actor_avatar = o.optString("actor_avatar"),
                            moment_content = o.optString("moment_content"),
                            comment_preview = o.optString("comment_preview")
                        )
                        _receivedNotification.postValue(n)
                    }
                } catch (e: Exception) {
                    Timber.e(e, "解析通知失败")
                }
            }

            socket.on(Constants.SOCKET_EVENT_USER_ONLINE) { args ->
                try {
                    if (args.isNotEmpty() && args[0] is JSONObject) {
                        val o = args[0] as JSONObject
                        _userOnlineStatus.postValue(Pair(o.optInt("userId"), true))
                    }
                } catch (e: Exception) {
                    Timber.e(e, "解析用户在线状态失败")
                }
            }

            socket.on(Constants.SOCKET_EVENT_USER_OFFLINE) { args ->
                try {
                    if (args.isNotEmpty() && args[0] is JSONObject) {
                        val o = args[0] as JSONObject
                        _userOnlineStatus.postValue(Pair(o.optInt("userId"), false))
                    }
                } catch (e: Exception) {
                    Timber.e(e, "解析用户离线状态失败")
                }
            }

            socket.on(Constants.SOCKET_EVENT_USER_TYPING) { args ->
                try {
                    if (args.isNotEmpty() && args[0] is JSONObject) {
                        val o = args[0] as JSONObject
                        _typingStatus.postValue(
                            Triple(
                                o.optInt("userId"),
                                o.optString("nickname"),
                                o.optBoolean("isTyping")
                            )
                        )
                    }
                } catch (e: Exception) {
                    Timber.e(e, "解析用户输入状态失败")
                }
            }
        }
    }

    /** 消息应通过 HTTP API 发送；此方法仅用于转发已入库消息（带 message_id） */
    fun relayMessage(sessionId: Int, messageId: Int, receiverId: Int?) {
        val data = JSONObject().apply {
            put("session_id", sessionId)
            put("message_id", messageId)
            receiverId?.let { put("receiver_id", it) }
        }
        socket?.emit(Constants.SOCKET_EVENT_SEND_MESSAGE, data)
    }

    fun sendTypingStatus(sessionId: Int, isTyping: Boolean) {
        val data = JSONObject().apply { put("session_id", sessionId) }
        if (isTyping) {
            socket?.emit(Constants.SOCKET_EVENT_TYPING, data)
        } else {
            socket?.emit(Constants.SOCKET_EVENT_STOP_TYPING, data)
        }
    }

    fun getSocket(): Socket? = socket

    companion object {
        @Volatile
        private var instance: SocketManager? = null

        fun getInstance(): SocketManager = instance ?: synchronized(this) {
            instance ?: SocketManager().also { instance = it }
        }
    }
}
