package com.ailovers.android.data.api

import com.ailovers.android.AILoversApp
import com.ailovers.android.data.local.PreferenceManager
import com.ailovers.android.utils.Constants
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import java.util.concurrent.TimeUnit

/**
 * Retrofit客户端：baseUrl 跟随 [ServerRegionRouter] 当前节点。
 */
object RetrofitClient {

    @Volatile
    private var boundRegionId: String? = null

    @Volatile
    private var retrofit: Retrofit? = null

    @Volatile
    private var cachedApi: ApiService? = null

    private val authInterceptor = Interceptor { chain ->
        val token = PreferenceManager.getString(Constants.PREF_AUTH_TOKEN, "")
        val request = chain.request().newBuilder()

        if (token.isNotEmpty()) {
            request.addHeader("Authorization", "Bearer $token")
        }

        chain.proceed(request.build())
    }

    private val loggingInterceptor = HttpLoggingInterceptor().apply {
        level = HttpLoggingInterceptor.Level.BODY
    }

    private val okHttpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .addInterceptor(authInterceptor)
            .addInterceptor(loggingInterceptor)
            .connectTimeout(ApiConfig.CONNECT_TIMEOUT, TimeUnit.SECONDS)
            .readTimeout(ApiConfig.READ_TIMEOUT, TimeUnit.SECONDS)
            .writeTimeout(ApiConfig.WRITE_TIMEOUT, TimeUnit.SECONDS)
            .hostnameVerifier { hostname, _ ->
                hostname == "message.cosmicps.com" ||
                    hostname == "43.162.95.109" ||
                    hostname == "82.156.87.57" ||
                    hostname.endsWith(".cosmicps.com") ||
                    hostname.endsWith(".myqcloud.com")
            }
            .build()
    }

    val apiService: ApiService
        get() = synchronized(this) {
            val ctx = AILoversApp.instance
            val region = ServerRegionRouter.current(ctx)
            if (cachedApi == null || boundRegionId != region.id) {
                boundRegionId = region.id
                retrofit = Retrofit.Builder()
                    .baseUrl(region.baseURL)
                    .client(okHttpClient)
                    .addConverterFactory(GsonConverterFactory.create())
                    .build()
                cachedApi = retrofit!!.create(ApiService::class.java)
            }
            cachedApi!!
        }

    /** 登出或强制切区后调用，下次访问重建客户端 */
    fun reset() {
        synchronized(this) {
            boundRegionId = null
            retrofit = null
            cachedApi = null
        }
    }
}
