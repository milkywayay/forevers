# Retrofit / Gson
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.ailovers.android.data.model.** { *; }
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# OkHttp
-dontwarn okhttp3.**
-dontwarn okio.**

# 微信 / 支付宝 SDK
-keep class com.tencent.mm.opensdk.** { *; }
-keep class com.alipay.** { *; }
-dontwarn com.alipay.**

# Socket.IO
-keep class io.socket.** { *; }
-dontwarn io.socket.**

# Coroutines
-dontwarn kotlinx.coroutines.**
