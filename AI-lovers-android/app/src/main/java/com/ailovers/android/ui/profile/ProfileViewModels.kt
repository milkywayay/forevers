package com.ailovers.android.ui.profile

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.model.Friend
import com.ailovers.android.data.model.FriendRequest
import com.ailovers.android.data.model.FriendRequestBody
import com.ailovers.android.data.model.UpdateProfileRequest
import com.ailovers.android.data.model.User
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class FriendsUiState(
    val loading: Boolean = false,
    val friends: List<Friend> = emptyList(),
    val requests: List<FriendRequest> = emptyList(),
    val searchKeyword: String = "",
    val searchResults: List<User> = emptyList(),
    val error: String? = null
)

class FriendsViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(FriendsUiState())
    val uiState: StateFlow<FriendsUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true)
            val friendsRes = api.getFriends()
            val reqRes = api.getFriendRequests()
            _uiState.value = _uiState.value.copy(
                loading = false,
                friends = friendsRes.body()?.friends.orEmpty(),
                requests = reqRes.body()?.requests.orEmpty()
            )
        }
    }

    fun search(keyword: String) {
        _uiState.value = _uiState.value.copy(searchKeyword = keyword)
        if (keyword.isBlank()) {
            _uiState.value = _uiState.value.copy(searchResults = emptyList())
            return
        }
        viewModelScope.launch {
            val res = api.searchUser(keyword)
            _uiState.value = _uiState.value.copy(searchResults = res.body()?.users.orEmpty())
        }
    }

    fun sendRequest(userId: Int) {
        viewModelScope.launch {
            api.sendFriendRequest(FriendRequestBody(friend_id = userId))
            refresh()
        }
    }

    fun acceptRequest(friendId: Int) {
        viewModelScope.launch {
            api.acceptFriendRequest(friendId)
            refresh()
        }
    }

    fun rejectRequest(friendId: Int) {
        viewModelScope.launch {
            api.rejectFriendRequest(friendId)
            refresh()
        }
    }

    fun deleteFriend(friendId: Int) {
        viewModelScope.launch {
            api.deleteFriend(friendId)
            refresh()
        }
    }
}

data class EditProfileUiState(
    val loading: Boolean = false,
    val nickname: String = "",
    val themeColor: String = "#07C160",
    val saved: Boolean = false
)

class EditProfileViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(EditProfileUiState())
    val uiState: StateFlow<EditProfileUiState> = _uiState.asStateFlow()

    fun load(user: User?) {
        _uiState.value = _uiState.value.copy(
            nickname = user?.nickname.orEmpty(),
            themeColor = user?.theme_color ?: "#07C160"
        )
    }

    fun updateNickname(value: String) {
        _uiState.value = _uiState.value.copy(nickname = value)
    }

    fun updateThemeColor(value: String) {
        _uiState.value = _uiState.value.copy(themeColor = value)
    }

    fun save(onSaved: (User) -> Unit) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true)
            val res = api.updateUserProfile(
                UpdateProfileRequest(
                    nickname = _uiState.value.nickname.ifBlank { null },
                    theme_color = _uiState.value.themeColor,
                    chat_background = null
                )
            )
            if (res.isSuccessful) {
                val profile = res.body()?.user
                if (profile != null) {
                    val user = User(
                        id = profile.id,
                        email = profile.email,
                        nickname = profile.nickname,
                        avatar_url = profile.avatar_url,
                        theme_color = profile.theme_color,
                        chat_background = profile.chat_background
                    )
                    onSaved(user)
                }
            }
            _uiState.value = _uiState.value.copy(loading = false, saved = true)
        }
    }
}
