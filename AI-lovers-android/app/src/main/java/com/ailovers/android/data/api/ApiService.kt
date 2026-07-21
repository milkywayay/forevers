package com.ailovers.android.data.api

import com.ailovers.android.data.model.*
import okhttp3.MultipartBody
import okhttp3.RequestBody
import retrofit2.Response
import retrofit2.http.*

/**
 * API服务接口，定义与后端交互的网络请求
 */
interface ApiService {
    
    // 认证相关 -------------------------------------------------------------------------
    
    @POST(ApiConfig.Endpoints.LOGIN)
    suspend fun login(@Body loginRequest: LoginRequest): Response<LoginResponse>
    
    @POST(ApiConfig.Endpoints.REGISTER)
    suspend fun register(@Body registerRequest: RegisterRequest): Response<RegisterResponse>
    
    @GET(ApiConfig.Endpoints.VERIFY_TOKEN)
    suspend fun verifyToken(): Response<VerifyTokenResponse>
    
    @POST(ApiConfig.Endpoints.FORGOT_PASSWORD)
    suspend fun forgotPassword(@Body forgotPasswordRequest: ForgotPasswordRequest): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.RESET_PASSWORD)
    suspend fun resetPassword(@Body resetPasswordRequest: ResetPasswordRequest): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.VERIFY_CODE)
    suspend fun verifyCode(@Body verifyCodeRequest: VerifyCodeRequest): Response<VerifyCodeResponse>

    @POST(ApiConfig.Endpoints.SEND_CODE)
    suspend fun sendVerificationCode(@Body body: SendCodeRequest): Response<SendCodeResponse>

    @POST(ApiConfig.Endpoints.FORGOT_PASSWORD_SEND_CODE)
    suspend fun sendForgotPasswordCode(@Body body: Map<String, String>): Response<SendCodeResponse>
    
    // 用户相关 -------------------------------------------------------------------------
    
    @GET(ApiConfig.Endpoints.USER_PROFILE)
    suspend fun getUserProfile(): Response<UserProfileResponse>
    
    @PUT(ApiConfig.Endpoints.UPDATE_PROFILE)
    suspend fun updateUserProfile(@Body updateProfileRequest: UpdateProfileRequest): Response<UserProfileResponse>

    @PUT(ApiConfig.Endpoints.UPDATE_DEVICE_TOKEN)
    suspend fun updateDeviceToken(@Body body: Map<String, String>): Response<BaseResponse>
    
    @Multipart
    @POST(ApiConfig.Endpoints.UPLOAD_AVATAR)
    suspend fun uploadAvatar(@Part avatar: MultipartBody.Part): Response<UploadResponse>
    
    // 聊天相关 -------------------------------------------------------------------------
    
    @GET(ApiConfig.Endpoints.CHAT_SESSIONS)
    suspend fun getChatSessions(): Response<ChatSessionsResponse>
    
    @POST(ApiConfig.Endpoints.CHAT_SESSIONS)
    suspend fun createChatSession(@Body createSessionRequest: CreateSessionRequest): Response<ChatSessionResponse>
    
    @GET(ApiConfig.Endpoints.CHAT_SESSION)
    suspend fun getChatSession(@Path("sessionId") sessionId: Int): Response<ChatSessionResponse>
    
    @GET(ApiConfig.Endpoints.CHAT_MESSAGES)
    suspend fun getChatMessages(
        @Query("session_id") sessionId: Int,
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<ChatMessagesResponse>
    
    @POST(ApiConfig.Endpoints.CHAT_MESSAGES)
    suspend fun sendMessage(@Body sendMessageRequest: SendMessageRequest): Response<MessageResponse>

    @POST(ApiConfig.Endpoints.AI_GENERATE_REPLY)
    suspend fun generateAIReply(@Body request: GenerateAIReplyRequest): Response<MessageResponse>
    
    @Multipart
    @POST(ApiConfig.Endpoints.UPLOAD_IMAGE)
    suspend fun uploadImage(@Part image: MultipartBody.Part): Response<UploadResponse>
    
    @Multipart
    @POST(ApiConfig.Endpoints.UPLOAD_VIDEO)
    suspend fun uploadVideo(@Part video: MultipartBody.Part): Response<UploadResponse>
    
    @Multipart
    @POST(ApiConfig.Endpoints.UPLOAD_FILE)
    suspend fun uploadFile(@Part file: MultipartBody.Part): Response<UploadResponse>
    
    // 朋友圈相关 -------------------------------------------------------------------------
    
    @GET(ApiConfig.Endpoints.MOMENTS)
    suspend fun getMoments(
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<MomentsResponse>

    @GET(ApiConfig.Endpoints.MOMENTS_MINE)
    suspend fun getMyMoments(
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<MomentsResponse>

    @GET(ApiConfig.Endpoints.MOMENTS_MY_LIKES)
    suspend fun getMyLikedMoments(
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<MomentsResponse>

    @GET(ApiConfig.Endpoints.MOMENTS_MY_COMMENTS)
    suspend fun getMyCommentedMoments(
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<MomentsResponse>

    @GET(ApiConfig.Endpoints.MOMENTS_USER)
    suspend fun getUserMoments(
        @Path("userId") userId: Int,
        @Query("page") page: Int,
        @Query("limit") limit: Int
    ): Response<MomentsResponse>
    
    @Multipart
    @POST(ApiConfig.Endpoints.MOMENTS)
    suspend fun createMoment(
        @Part("content") content: RequestBody?,
        @Part("location") location: RequestBody?,
        @Part images: List<MultipartBody.Part>?,
        @Part video: MultipartBody.Part?
    ): Response<MomentResponse>
    
    @POST(ApiConfig.Endpoints.MOMENTS)
    suspend fun createMomentWithUrls(@Body createMomentRequest: CreateMomentRequest): Response<MomentResponse>
    
    @DELETE(ApiConfig.Endpoints.MOMENT_DETAIL)
    suspend fun deleteMoment(@Path("momentId") momentId: Int): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.MOMENT_LIKES)
    suspend fun likeMoment(@Path("momentId") momentId: Int): Response<LikeResponse>
    
    @GET(ApiConfig.Endpoints.MOMENT_LIKES)
    suspend fun getMomentLikes(@Path("momentId") momentId: Int): Response<LikesResponse>
    
    @GET(ApiConfig.Endpoints.MOMENT_COMMENTS)
    suspend fun getMomentComments(@Path("momentId") momentId: Int): Response<CommentsResponse>
    
    @POST(ApiConfig.Endpoints.MOMENT_COMMENTS)
    suspend fun commentMoment(@Path("momentId") momentId: Int, @Body commentRequest: CommentRequest): Response<CommentResponse>
    
    @DELETE(ApiConfig.Endpoints.MOMENT_COMMENT)
    suspend fun deleteComment(
        @Path("momentId") momentId: Int,
        @Path("commentId") commentId: Int
    ): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.MOMENT_AI_COMMENT)
    suspend fun generateAIComment(
        @Path("momentId") momentId: Int,
        @Body aiCommentRequest: AICommentRequest
    ): Response<CommentResponse>

    // 通知 -------------------------------------------------------------------------
    @GET(ApiConfig.Endpoints.NOTIFICATIONS)
    suspend fun getNotifications(
        @Query("page") page: Int,
        @Query("limit") limit: Int,
        @Query("unreadOnly") unreadOnly: Boolean = false
    ): Response<NotificationsResponse>

    @POST(ApiConfig.Endpoints.NOTIFICATION_READ)
    suspend fun markNotificationRead(@Path("id") id: Int): Response<BaseResponse>

    @POST(ApiConfig.Endpoints.NOTIFICATIONS_READ_ALL)
    suspend fun markAllNotificationsRead(): Response<BaseResponse>

    // AI 计费 ----------------------------------------------------------------------
    @GET(ApiConfig.Endpoints.AI_BILLING_STATUS)
    suspend fun getAIBillingStatus(): Response<AIBillingStatus>

    @POST(ApiConfig.Endpoints.AI_CREDITS_ADD)
    suspend fun addAICredits(@Body body: Map<String, Int>): Response<AICreditsResponse>

    @GET(ApiConfig.Endpoints.PAYMENT_PRODUCTS)
    suspend fun getPaymentProducts(): Response<PaymentProductsResponse>

    @POST(ApiConfig.Endpoints.PAYMENT_CREATE)
    suspend fun createPaymentOrder(@Body body: CreatePaymentRequest): Response<CreatePaymentResponse>

    @GET(ApiConfig.Endpoints.PAYMENT_ORDER)
    suspend fun getPaymentOrder(@Path("orderNo") orderNo: String): Response<PaymentOrderStatusResponse>
    
    // 好友相关 -------------------------------------------------------------------------
    
    @GET(ApiConfig.Endpoints.FRIENDS)
    suspend fun getFriends(): Response<FriendsResponse>
    
    @GET(ApiConfig.Endpoints.FRIEND_REQUESTS)
    suspend fun getFriendRequests(): Response<FriendRequestsResponse>
    
    @POST(ApiConfig.Endpoints.SEND_FRIEND_REQUEST)
    suspend fun sendFriendRequest(@Body friendRequest: FriendRequestBody): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.ACCEPT_FRIEND_REQUEST)
    suspend fun acceptFriendRequest(@Path("friendId") friendId: Int): Response<BaseResponse>
    
    @POST(ApiConfig.Endpoints.REJECT_FRIEND_REQUEST)
    suspend fun rejectFriendRequest(@Path("friendId") friendId: Int): Response<BaseResponse>
    
    @DELETE(ApiConfig.Endpoints.DELETE_FRIEND)
    suspend fun deleteFriend(@Path("friendId") friendId: Int): Response<BaseResponse>
    
    @GET(ApiConfig.Endpoints.SEARCH_USER)
    suspend fun searchUser(@Query("keyword") keyword: String): Response<SearchUserResponse>
    
    @GET(ApiConfig.Endpoints.DELETED_AI_ENABLED_FRIENDS)
    suspend fun getDeletedAIEnabledFriends(): Response<FriendsResponse>
    
    // 虚拟角色相关 -------------------------------------------------------------------------
    
    @GET(ApiConfig.Endpoints.VIRTUAL_CHARACTERS)
    suspend fun getVirtualCharacters(): Response<VirtualCharactersResponse>
    
    @POST(ApiConfig.Endpoints.VIRTUAL_CHARACTERS)
    suspend fun createVirtualCharacter(@Body createCharacterRequest: CreateCharacterRequest): Response<VirtualCharacterResponse>
    
    @PUT(ApiConfig.Endpoints.VIRTUAL_CHARACTER_DETAIL)
    suspend fun updateVirtualCharacter(
        @Path("characterId") characterId: Int,
        @Body updateCharacterRequest: UpdateCharacterRequest
    ): Response<VirtualCharacterResponse>
    
    @DELETE(ApiConfig.Endpoints.VIRTUAL_CHARACTER_DETAIL)
    suspend fun deleteVirtualCharacter(@Path("characterId") characterId: Int): Response<BaseResponse>
}