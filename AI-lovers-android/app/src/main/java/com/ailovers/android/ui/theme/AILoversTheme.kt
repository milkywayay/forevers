package com.ailovers.android.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val LightColors = lightColorScheme(
    primary = AppTheme.accentGreen,
    onPrimary = Color.White,
    background = AppTheme.background,
    onBackground = AppTheme.primaryText,
    surface = AppTheme.cardBackground,
    onSurface = AppTheme.primaryText,
    surfaceVariant = AppTheme.tertiaryBackground,
    onSurfaceVariant = AppTheme.secondaryText,
    outline = AppTheme.tertiaryBackground
)

@Composable
fun AILoversTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = LightColors,
        typography = AppTheme.typography,
        content = content
    )
}
