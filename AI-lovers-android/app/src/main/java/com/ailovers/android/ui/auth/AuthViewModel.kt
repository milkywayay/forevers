package com.ailovers.android.ui.auth

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.ailovers.android.AILoversApp
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.api.ServerRegionRouter
import com.ailovers.android.data.local.PreferenceManager
import com.ailovers.android.data.model.LoginRequest
import com.ailovers.android.data.model.RegisterRequest
import com.ailovers.android.data.model.SendCodeRequest
import com.ailovers.android.data.model.User
import com.ailovers.android.data.socket.SocketManager
import com.ailovers.android.utils.Constants
import com.google.gson.Gson
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.Locale
import kotlinx.coroutines.launch

data class AuthUiState(
    val isAuthenticated: Boolean = false,
    val isLoading: Boolean = false,
    val currentUser: User? = null,
    val errorMessage: String? = null,
    val codeSent: Boolean = false,
    val codeCountdown: Int = 0,
    val devCode: String? = null
)

class AuthViewModel : ViewModel() {
    private val api get() = RetrofitClient.apiService
    private val gson = Gson()
    private var countdownJob: Job? = null

    private val _uiState = MutableStateFlow(AuthUiState())
    val uiState: StateFlow<AuthUiState> = _uiState.asStateFlow()

    init {
        ServerRegionRouter.current(AILoversApp.instance)
        checkAuthStatus()
    }

    private fun checkAuthStatus() {
        val token = PreferenceManager.getString(Constants.PREF_AUTH_TOKEN, "")
        if (token.isBlank()) return
        restoreCachedUser()
        verifyToken()
    }

    private fun restoreCachedUser() {
        val cached = PreferenceManager.getUserJson()
        if (cached.isBlank()) return
        runCatching {
            val user = gson.fromJson(cached, User::class.java)
            _uiState.value = _uiState.value.copy(isAuthenticated = true, currentUser = user)
        }
    }

    fun verifyToken() {
        viewModelScope.launch {
            val token = PreferenceManager.getString(Constants.PREF_AUTH_TOKEN, "")
            if (token.isBlank()) {
                _uiState.value = AuthUiState()
                return@launch
            }
            restoreCachedUser()
            _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
            try {
                val res = api.verifyToken()
                if (res.isSuccessful) {
                    val body = res.body()
                    val user = body?.user
                    if (body?.valid == true && user != null) {
                        saveUser(user)
                        SocketManager.getInstance().init()
                        SocketManager.getInstance().connect(token)
                        _uiState.value = _uiState.value.copy(
                            isAuthenticated = true,
                            isLoading = false,
                            currentUser = user
                        )
                    } else if (_uiState.value.currentUser != null) {
                        _uiState.value = _uiState.value.copy(isAuthenticated = true, isLoading = false)
                    } else {
                        logout()
                    }
                } else if (res.code() == 401 || res.code() == 403) {
                    logout()
                } else {
                    _uiState.value = _uiState.value.copy(
                        isAuthenticated = _uiState.value.currentUser != null,
                        isLoading = false
                    )
                }
            } catch (_: Exception) {
                _uiState.value = _uiState.value.copy(
                    isAuthenticated = _uiState.value.currentUser != null,
                    isLoading = false
                )
            }
        }
    }

    fun login(email: String, password: String) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
            val res = api.login(LoginRequest(email.trim(), password))
            if (res.isSuccessful) {
                val body = res.body()!!
                PreferenceManager.saveLoginState(body.token, body.user.id)
                saveUser(body.user)
                SocketManager.getInstance().init()
                SocketManager.getInstance().connect(body.token)
                _uiState.value = _uiState.value.copy(
                    isAuthenticated = true,
                    isLoading = false,
                    currentUser = body.user
                )
            } else {
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = res.errorBody()?.string() ?: "登录失败"
                )
            }
        }
    }

    fun register(email: String, password: String, nickname: String, code: String) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
            val res = api.register(
                RegisterRequest(
                    email = email.trim(),
                    password = password,
                    nickname = nickname.ifBlank { email.substringBefore("@") },
                    verification_code = code.trim()
                )
            )
            if (res.isSuccessful) {
                val body = res.body()!!
                PreferenceManager.saveLoginState(body.token, body.user.id)
                saveUser(body.user)
                SocketManager.getInstance().init()
                SocketManager.getInstance().connect(body.token)
                _uiState.value = _uiState.value.copy(
                    isAuthenticated = true,
                    isLoading = false,
                    currentUser = body.user
                )
            } else {
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = res.errorBody()?.string() ?: "注册失败"
                )
            }
        }
    }

    fun sendVerificationCode(email: String) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
            val lang = if (Locale.getDefault().language.startsWith("zh")) "zh" else "en"
            val res = api.sendVerificationCode(
                SendCodeRequest(email = email.trim(), lang = lang)
            )
            if (res.isSuccessful) {
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    codeSent = true,
                    devCode = res.body()?.code
                )
                startCountdown()
            } else {
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = "验证码发送失败"
                )
            }
        }
    }

    private fun startCountdown() {
        countdownJob?.cancel()
        countdownJob = viewModelScope.launch {
            for (i in 60 downTo 0) {
                _uiState.value = _uiState.value.copy(codeCountdown = i)
                delay(1000)
            }
        }
    }

    fun logout() {
        SocketManager.getInstance().disconnect()
        PreferenceManager.clearLoginState()
        ServerRegionRouter.resetToDeviceRegion(AILoversApp.instance)
        RetrofitClient.reset()
        _uiState.value = AuthUiState()
    }

    fun updateCurrentUser(user: User) {
        saveUser(user)
        _uiState.value = _uiState.value.copy(currentUser = user)
    }

    private fun saveUser(user: User) {
        PreferenceManager.putInt(Constants.PREF_USER_ID, user.id)
        PreferenceManager.putString(Constants.PREF_USER_EMAIL, user.email ?: "")
        PreferenceManager.putString(Constants.PREF_USER_NICKNAME, user.nickname ?: "")
        PreferenceManager.putString(Constants.PREF_USER_AVATAR, user.avatar_url ?: "")
        PreferenceManager.putString(Constants.PREF_THEME_COLOR, user.theme_color ?: "#07C160")
        PreferenceManager.saveUserJson(gson.toJson(user))
    }
}
