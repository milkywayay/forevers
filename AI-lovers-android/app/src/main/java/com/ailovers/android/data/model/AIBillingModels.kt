package com.ailovers.android.data.model

data class AIBillingStatus(
    val free_limit: Int,
    val used: Int,
    val credits: Int,
    val price_cny: Double
)

data class AICreditsResponse(
    val message: String,
    val credits: Int?
)

