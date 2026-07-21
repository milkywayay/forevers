package com.ailovers.android.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object AppTheme {
    val accentGreen = Color(0xFF0DA685)
    val accentBlue = Color(0xFF408CF2)
    val background = Color(0xFFF2F2F7)
    val secondaryBackground = Color(0xFFFFFFFF)
    val tertiaryBackground = Color(0xFFE5E5EA)
    val cardBackground = Color(0xFFFFFFFF)
    val primaryText = Color(0xFF000000)
    val secondaryText = Color(0xFF8E8E93)
    val tertiaryText = Color(0xFFAEAEB2)
    val unreadBadge = Color(0xFFFF3B30)
    val onlineIndicator = Color(0xFF34C759)
    val receivedBubble = Color(0xFFE5E5EA)
    val errorText = Color(0xFFFF6B6B)
    val wechatGreen = Color(0xFF07C160)

    val loginGradient = listOf(
        Color(0xFF0F1F2E),
        Color(0xFF1A2E3D),
        Color(0xFF142636)
    )
    val loginGlow1 = Color(0x401F7385)
    val loginGlow2 = Color(0x33145973)
    val logoGradient = listOf(Color(0xFF148C85), Color(0xFF0F6B7A))

    object Spacing {
        val xxs = 4.dp
        val xs = 8.dp
        val s = 14.dp
        val m = 20.dp
        val l = 24.dp
        val xl = 32.dp
    }

    object Radius {
        val s = 10.dp
        val m = 14.dp
        val l = 20.dp
        val xl = 24.dp
        val bubble = 20.dp
        val avatar = 14.dp
        val search = 14.dp
    }

    val cardShape = RoundedCornerShape(Radius.l)
    val searchShape = RoundedCornerShape(Radius.search)
    val bubbleShape = RoundedCornerShape(Radius.bubble)
    val avatarShape = RoundedCornerShape(Radius.avatar)
    val buttonShape = RoundedCornerShape(Radius.l)

    val typography = Typography(
        displayLarge = TextStyle(fontSize = 30.sp, fontWeight = FontWeight.Bold),
        titleLarge = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.Bold),
        titleMedium = TextStyle(fontSize = 18.sp, fontWeight = FontWeight.SemiBold),
        titleSmall = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
        bodyLarge = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.Normal),
        bodyMedium = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Normal),
        bodySmall = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Normal),
        labelLarge = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Normal),
        labelMedium = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal),
        labelSmall = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Normal)
    )
}

@Composable
fun accentColor(themeHex: String?): Color {
    return com.ailovers.android.utils.ThemeUtils.parseColor(themeHex, fallback = AppTheme.accentGreen)
}
