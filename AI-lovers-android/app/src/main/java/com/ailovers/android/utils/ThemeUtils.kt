package com.ailovers.android.utils

import androidx.compose.ui.graphics.Color

object ThemeUtils {
    fun parseColor(hex: String?, fallback: Color = Color(0xFF07C160)): Color {
        if (hex.isNullOrBlank()) return fallback
        val cleaned = hex.trim().removePrefix("#")
        return try {
            when (cleaned.length) {
                6 -> Color(0xFF000000 or cleaned.toLong(16))
                8 -> Color(cleaned.toLong(16))
                else -> fallback
            }
        } catch (_: Exception) {
            fallback
        }
    }
}
