package com.ailovers.android.ui.ai

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.model.ChatSession
import com.ailovers.android.data.model.CreateCharacterRequest
import com.ailovers.android.data.model.CreateSessionRequest
import com.ailovers.android.data.model.VirtualCharacter
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class VirtualCharacterUiState(
    val loading: Boolean = false,
    val characters: List<VirtualCharacter> = emptyList(),
    val continueSessions: List<ChatSession> = emptyList(),
    val error: String? = null
)

class VirtualCharacterViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(VirtualCharacterUiState(loading = true))
    val uiState: StateFlow<VirtualCharacterUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true, error = null)
            val charsRes = api.getVirtualCharacters()
            val sessionsRes = api.getChatSessions()
            val continueSessions = sessionsRes.body()?.sessions.orEmpty()
                .filter { it.chat_type == "ai_continue" }
            _uiState.value = _uiState.value.copy(
                loading = false,
                characters = charsRes.body()?.characters.orEmpty(),
                continueSessions = continueSessions
            )
        }
    }

    suspend fun openCharacterChat(characterId: Int): ChatSession? {
        val res = api.createChatSession(
            CreateSessionRequest(chat_type = "virtual", target_user_id = null, virtual_character_id = characterId)
        )
        return if (res.isSuccessful) res.body()?.session else null
    }

    fun createCharacter(name: String, personality: String?, background: String?, onDone: () -> Unit) {
        viewModelScope.launch {
            val res = api.createVirtualCharacter(
                CreateCharacterRequest(name = name, personality = personality, background_story = background, avatar_url = null)
            )
            if (res.isSuccessful) {
                refresh()
                onDone()
            }
        }
    }

    fun deleteCharacter(characterId: Int) {
        viewModelScope.launch {
            api.deleteVirtualCharacter(characterId)
            refresh()
        }
    }
}
