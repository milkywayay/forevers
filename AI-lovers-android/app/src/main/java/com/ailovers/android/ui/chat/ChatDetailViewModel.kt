package com.ailovers.android.ui.chat

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.local.PreferenceManager
import com.ailovers.android.data.model.GenerateAIReplyRequest
import com.ailovers.android.data.model.Message
import com.ailovers.android.data.model.SendMessageRequest
import com.ailovers.android.data.socket.SocketManager
import com.ailovers.android.utils.Constants
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class ChatDetailUiState(
    val loading: Boolean = false,
    val messages: List<Message> = emptyList(),
    val error: String? = null,
    val sending: Boolean = false,
    val peerTyping: Boolean = false
)

class ChatDetailViewModel(
    private val sessionId: Int,
    private val chatType: String
) : ViewModel() {
    private val api = RetrofitClient.apiService
    private val currentUserId = PreferenceManager.getInt(Constants.PREF_USER_ID, 0)
    private val isAIChat = chatType == Constants.CHAT_TYPE_VIRTUAL || chatType == Constants.CHAT_TYPE_AI_CONTINUE
    private val _uiState = MutableStateFlow(ChatDetailUiState(loading = true))
    val uiState: StateFlow<ChatDetailUiState> = _uiState.asStateFlow()

    init {
        SocketManager.getInstance().joinSession(sessionId)
        loadMessages()
        viewModelScope.launch {
            SocketManager.getInstance().messageFlow.collect { msg ->
                if (msg.session_id == sessionId) appendMessage(msg)
            }
        }
    }

    fun loadMessages() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true, error = null)
            val res = api.getChatMessages(sessionId = sessionId, page = 1, limit = 50)
            if (res.isSuccessful) {
                val list = res.body()?.messages.orEmpty().sortedBy { it.created_at }
                _uiState.value = _uiState.value.copy(loading = false, messages = list)
            } else {
                _uiState.value = _uiState.value.copy(loading = false, error = "加载消息失败")
            }
        }
    }

    fun sendMessage(content: String) {
        val text = content.trim()
        if (text.isBlank()) return
        if (isAIChat) {
            sendAIMessage(text)
        } else {
            sendRegularMessage(text)
        }
    }

    private fun sendRegularMessage(text: String) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(sending = true, error = null)
            val res = api.sendMessage(
                SendMessageRequest(
                    session_id = sessionId,
                    content = text,
                    message_type = Constants.MESSAGE_TYPE_TEXT,
                    file_url = null,
                    thumbnail_url = null,
                    file_size = null,
                    duration = null,
                    reply_to_message_id = null
                )
            )
            if (res.isSuccessful) {
                res.body()?.message?.let { appendMessage(it) }
            } else {
                _uiState.value = _uiState.value.copy(error = "发送失败")
            }
            _uiState.value = _uiState.value.copy(sending = false)
        }
    }

    private fun sendAIMessage(text: String) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(sending = true, peerTyping = true, error = null)
            try {
                val userRes = api.sendMessage(
                    SendMessageRequest(
                        session_id = sessionId,
                        content = text,
                        message_type = Constants.MESSAGE_TYPE_TEXT,
                        file_url = null,
                        thumbnail_url = null,
                        file_size = null,
                        duration = null,
                        reply_to_message_id = null
                    )
                )
                if (!userRes.isSuccessful) {
                    _uiState.value = _uiState.value.copy(
                        sending = false,
                        peerTyping = false,
                        error = "发送失败"
                    )
                    return@launch
                }
                userRes.body()?.message?.let { appendMessage(it) }

                val replyId = userRes.body()?.message?.id
                val aiRes = api.generateAIReply(
                    GenerateAIReplyRequest(
                        session_id = sessionId,
                        message = text,
                        reply_to_message_id = replyId
                    )
                )
                if (aiRes.isSuccessful) {
                    aiRes.body()?.message?.let { appendMessage(it) }
                } else {
                    _uiState.value = _uiState.value.copy(error = "回复同步中，请稍后刷新")
                    loadMessages()
                }
            } catch (_: Exception) {
                _uiState.value = _uiState.value.copy(error = "网络不稳定，正在同步消息…")
                loadMessages()
            } finally {
                _uiState.value = _uiState.value.copy(sending = false, peerTyping = false)
            }
        }
    }

    private fun appendMessage(message: Message) {
        val current = _uiState.value.messages.toMutableList()
        if (current.none { it.id == message.id }) {
            current.add(message)
            _uiState.value = _uiState.value.copy(messages = current.sortedBy { it.created_at })
        }
    }

    fun isMine(message: Message): Boolean {
        return message.sender_id == currentUserId && message.is_ai_generated != true
    }

    override fun onCleared() {
        SocketManager.getInstance().leaveSession(sessionId)
        super.onCleared()
    }
}
