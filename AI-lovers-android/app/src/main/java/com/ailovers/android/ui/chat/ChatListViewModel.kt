package com.ailovers.android.ui.chat

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.local.PreferenceManager
import com.ailovers.android.data.model.ChatSession
import com.ailovers.android.data.model.CreateSessionRequest
import com.ailovers.android.data.model.Friend
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class ChatListUiState(
    val loading: Boolean = false,
    val sessions: List<ChatSession> = emptyList(),
    val pinnedIds: List<Int> = emptyList(),
    val mutedIds: Set<Int> = emptySet(),
    val searchText: String = "",
    val error: String? = null
)

class ChatListViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(
        ChatListUiState(
            pinnedIds = PreferenceManager.getPinnedSessionIds(),
            mutedIds = PreferenceManager.getMutedSessionIds()
        )
    )
    val uiState: StateFlow<ChatListUiState> = _uiState.asStateFlow()

    init {
        loadSessions()
    }

    fun loadSessions() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true, error = null)
            val res = api.getChatSessions()
            if (res.isSuccessful) {
                val list = res.body()?.sessions.orEmpty()
                    .filter { it.chat_type == "real" || it.chat_type == "group" }
                _uiState.value = _uiState.value.copy(loading = false, sessions = sortSessions(list))
            } else {
                _uiState.value = _uiState.value.copy(loading = false, error = "加载失败")
            }
        }
    }

    fun updateSearch(text: String) {
        _uiState.value = _uiState.value.copy(searchText = text)
    }

    fun filteredSessions(): List<ChatSession> {
        val state = _uiState.value
        val q = state.searchText.trim().lowercase()
        var list = state.sessions
        if (q.isNotEmpty()) {
            list = list.filter {
                it.displayTitle.lowercase().contains(q) ||
                    (it.target_email?.lowercase()?.contains(q) == true)
            }
        }
        val pinned = state.pinnedIds.mapNotNull { id -> list.find { it.id == id } }
        val unpinned = list.filter { it.id !in state.pinnedIds }
            .sortedByDescending { it.last_message_at ?: "" }
        return pinned + unpinned
    }

    fun togglePin(sessionId: Int) {
        val current = _uiState.value.pinnedIds.toMutableList()
        if (current.contains(sessionId)) current.remove(sessionId) else current.add(sessionId)
        PreferenceManager.savePinnedSessionIds(current)
        _uiState.value = _uiState.value.copy(pinnedIds = current)
    }

    fun toggleMute(sessionId: Int) {
        val current = _uiState.value.mutedIds.toMutableSet()
        if (current.contains(sessionId)) current.remove(sessionId) else current.add(sessionId)
        PreferenceManager.saveMutedSessionIds(current)
        _uiState.value = _uiState.value.copy(mutedIds = current)
    }

    fun isPinned(sessionId: Int) = _uiState.value.pinnedIds.contains(sessionId)
    fun isMuted(sessionId: Int) = _uiState.value.mutedIds.contains(sessionId)

    private fun sortSessions(list: List<ChatSession>): List<ChatSession> {
        val pinned = _uiState.value.pinnedIds.mapNotNull { id -> list.find { it.id == id } }
        val unpinned = list.filter { it.id !in _uiState.value.pinnedIds }
            .sortedByDescending { it.last_message_at ?: "" }
        return pinned + unpinned
    }
}

data class NewChatUiState(
    val loading: Boolean = false,
    val friends: List<Friend> = emptyList(),
    val error: String? = null
)

class NewChatViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(NewChatUiState())
    val uiState: StateFlow<NewChatUiState> = _uiState.asStateFlow()

    init {
        loadFriends()
    }

    fun loadFriends() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true)
            val res = api.getFriends()
            _uiState.value = _uiState.value.copy(
                loading = false,
                friends = res.body()?.friends.orEmpty()
            )
        }
    }

    suspend fun createRealChat(friendId: Int): ChatSession? {
        val res = api.createChatSession(
            CreateSessionRequest(chat_type = "real", target_user_id = friendId, virtual_character_id = null)
        )
        return if (res.isSuccessful) res.body()?.session else null
    }
}
