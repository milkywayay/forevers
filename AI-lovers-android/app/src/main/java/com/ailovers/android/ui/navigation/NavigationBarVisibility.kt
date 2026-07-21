package com.ailovers.android.ui.navigation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.navigation.NavController
import androidx.navigation.compose.currentBackStackEntryAsState

/**
 * 监听 NavHost 深度：在根页面显示主 Tab 底栏，进入次级页面时隐藏。
 */
@Composable
fun NavController.TrackBottomBarVisibility(
    onBottomBarVisibleChange: (Boolean) -> Unit,
    forceHide: Boolean = false
) {
    val currentEntry by currentBackStackEntryAsState()
    LaunchedEffect(currentEntry, forceHide) {
        val atRoot = previousBackStackEntry == null
        onBottomBarVisibleChange(atRoot && !forceHide)
    }
}
