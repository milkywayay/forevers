package com.ailovers.android.ui.moments

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.local.PreferenceManager
import com.ailovers.android.data.model.Comment
import com.ailovers.android.data.model.CommentRequest
import com.ailovers.android.data.model.Moment
import com.ailovers.android.data.model.hasFeedMedia
import com.ailovers.android.utils.Constants
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

data class TikTokMomentsUiState(
    val loading: Boolean = false,
    val moments: List<Moment> = emptyList(),
    val page: Int = 1,
    val hasMore: Boolean = true,
    val commentsByMoment: Map<Int, List<Comment>> = emptyMap()
)

class TikTokMomentsViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _uiState = MutableStateFlow(TikTokMomentsUiState(loading = true))
    val uiState: StateFlow<TikTokMomentsUiState> = _uiState.asStateFlow()

    val userId: Int
        get() = PreferenceManager.getInt(Constants.PREF_USER_ID, 0)

    init {
        loadMoments()
    }

    fun loadMoments() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true)
            try {
                val res = api.getMoments(page = 1, limit = 15)
                if (res.isSuccessful) {
                    val body = res.body()
                    val list = body?.moments.orEmpty()
                        .filter { it.hasFeedMedia() }
                    _uiState.value = _uiState.value.copy(
                        loading = false,
                        moments = list,
                        page = 1,
                        hasMore = (body?.pagination?.page ?: 1) < (body?.pagination?.totalPages ?: 1)
                    )
                } else {
                    _uiState.value = _uiState.value.copy(loading = false)
                }
            } catch (_: Exception) {
                _uiState.value = _uiState.value.copy(loading = false)
            }
        }
    }

    fun loadMoreIfNeeded(momentId: Int) {
        val state = _uiState.value
        if (state.loading || !state.hasMore || state.moments.lastOrNull()?.id != momentId) return
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(loading = true)
            val nextPage = state.page + 1
            val res = api.getMoments(page = nextPage, limit = 15)
            if (res.isSuccessful) {
                val body = res.body()
                val newList = body?.moments.orEmpty().filter { it.hasFeedMedia() }
                _uiState.value = _uiState.value.copy(
                    loading = false,
                    page = nextPage,
                    moments = state.moments + newList,
                    hasMore = (body?.pagination?.page ?: nextPage) < (body?.pagination?.totalPages ?: nextPage)
                )
            } else {
                _uiState.value = _uiState.value.copy(loading = false)
            }
        }
    }

    fun preloadComments(momentId: Int) {
        if (_uiState.value.commentsByMoment[momentId]?.isNotEmpty() == true) return
        viewModelScope.launch {
            val res = api.getMomentComments(momentId)
            if (res.isSuccessful) {
                val comments = res.body()?.comments.orEmpty()
                _uiState.value = _uiState.value.copy(
                    commentsByMoment = _uiState.value.commentsByMoment + (momentId to comments)
                )
            }
        }
    }

    fun sendDanmaku(momentId: Int, text: String) {
        if (text.isBlank()) return
        viewModelScope.launch {
            val res = api.commentMoment(momentId, CommentRequest(content = text, reply_to_comment_id = null))
            if (res.isSuccessful) {
                val comment = res.body()?.comment
                if (comment != null) {
                    val current = _uiState.value.commentsByMoment[momentId].orEmpty()
                    _uiState.value = _uiState.value.copy(
                        commentsByMoment = _uiState.value.commentsByMoment + (momentId to (current + comment))
                    )
                } else {
                    preloadComments(momentId)
                }
            }
        }
    }

    fun toggleLike(moment: Moment) {
        viewModelScope.launch {
            val res = api.likeMoment(moment.id)
            if (!res.isSuccessful) return@launch
            val liked = res.body()?.liked ?: !moment.liked
            val updated = _uiState.value.moments.map {
                if (it.id == moment.id) {
                    it.copy(
                        is_liked = if (liked) 1 else 0,
                        like_count = (it.like_count ?: 0) + if (liked) 1 else -1
                    )
                } else {
                    it
                }
            }
            _uiState.value = _uiState.value.copy(moments = updated)
        }
    }
}
