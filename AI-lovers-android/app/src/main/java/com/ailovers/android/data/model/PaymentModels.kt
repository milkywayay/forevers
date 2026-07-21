package com.ailovers.android.data.model

import com.google.gson.annotations.SerializedName

data class PaymentProduct(
    val product_id: String,
    val title: String,
    val credits: Int,
    val price_cny: Double
)

data class PaymentChannels(
    val wechat: Boolean,
    val alipay: Boolean
)

data class PaymentProductsResponse(
    val products: List<PaymentProduct>,
    val channels: PaymentChannels
)

data class CreatePaymentRequest(
    val product_id: String,
    val channel: String,
    val platform: String = "android"
)

data class WeChatAppPayParams(
    val appid: String,
    val partnerid: String,
    val prepayid: String,
    @SerializedName("package") val packageValue: String,
    val noncestr: String,
    val timestamp: String,
    val sign: String
)

data class AlipayAppPayParams(
    val order_string: String
)

data class CreatePaymentResponse(
    val order_no: String,
    val channel: String,
    val product: PaymentProduct,
    val wechat: WeChatAppPayParams?,
    val alipay: AlipayAppPayParams?
)

data class PaymentOrder(
    val order_no: String,
    val channel: String,
    val product_id: String,
    val title: String,
    val amount_cny: Double,
    val credits: Int,
    val status: String,
    val trade_no: String?,
    val paid_at: String?,
    val created_at: String?
)

data class PaymentOrderStatusResponse(
    val order: PaymentOrder,
    val credits: Int
)
