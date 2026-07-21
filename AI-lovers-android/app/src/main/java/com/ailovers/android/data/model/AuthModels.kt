package com.ailovers.android.data.model

/**
 * 基础响应模型
 */
data class BaseResponse(
    val message: String
)

/**
 * 登录请求模型
 */
data class LoginRequest(
    val email: String,
    val password: String
)

/**
 * 登录响应模型
 */
data class LoginResponse(
    val message: String,
    val token: String,
    val user: User
)

/**
 * 注册请求模型
 */
data class RegisterRequest(
    val email: String,
    val password: String,
    val nickname: String,
    val verification_code: String
)

/**
 * 注册响应模型
 */
data class RegisterResponse(
    val message: String,
    val token: String,
    val user: User
)

/**
 * 验证码请求模型
 */
data class VerifyCodeRequest(
    val email: String,
    val code: String
)

/**
 * 验证码响应模型
 */
data class VerifyCodeResponse(
    val message: String,
    val verified: Boolean
)

data class SendCodeRequest(
    val email: String?,
    val phone: String? = null,
    val type: String = "email",
    val lang: String? = null
)

data class SendCodeResponse(
    val message: String,
    val code: String? = null
)

/**
 * 忘记密码请求模型
 */
data class ForgotPasswordRequest(
    val email: String
)

/**
 * 重置密码请求模型
 */
data class ResetPasswordRequest(
    val email: String,
    val code: String,
    val new_password: String
)

/**
 * 验证令牌响应模型
 */
data class VerifyTokenResponse(
    val message: String? = null,
    val valid: Boolean = false,
    val user: User? = null
)

/**
 * 用户模型
 */
data class User(
    val id: Int,
    val email: String?,
    val nickname: String?,
    val avatar_url: String?,
    val theme_color: String? = null,
    val chat_background: String? = null,
    val chat_background_opacity: Double? = null,
    val created_at: String? = null
) {
    val displayName: String
        get() = nickname?.takeIf { it.isNotBlank() }
            ?: email?.substringBefore("@")?.takeIf { it.isNotBlank() }
            ?: "用户"
}

/**
 * 用户资料响应模型
 */
data class UserProfileResponse(
    val user: UserProfile
)

/**
 * 用户资料模型
 */
data class UserProfile(
    val id: Int,
    val email: String,
    val nickname: String?,
    val avatar_url: String?,
    val theme_color: String?,
    val chat_background: String?,
    val created_at: String
)

/**
 * 更新用户资料请求模型
 */
data class UpdateProfileRequest(
    val nickname: String?,
    val theme_color: String?,
    val chat_background: String?
)