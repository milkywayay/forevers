package com.ailovers.android.ui.main

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ailovers.android.R
import com.ailovers.android.ui.ai.AiTabScreen
import com.ailovers.android.ui.auth.AuthViewModel
import com.ailovers.android.ui.chat.ChatTabScreen
import com.ailovers.android.ui.moments.TikTokMomentsScreen
import com.ailovers.android.ui.profile.ProfileTabScreen
import com.ailovers.android.ui.theme.accentColor

@Composable
fun MainScreen(authViewModel: AuthViewModel) {
    var selectedTab by remember { mutableIntStateOf(0) }
    val tabResetTokens = remember { mutableStateListOf(0, 0, 0, 0) }
    var chatBottomBarVisible by remember { mutableStateOf(true) }
    var aiBottomBarVisible by remember { mutableStateOf(true) }
    var profileBottomBarVisible by remember { mutableStateOf(true) }
    val authState by authViewModel.uiState.collectAsStateWithLifecycle()
    val themeColor = accentColor(authState.currentUser?.theme_color)

    val showBottomBar = when (selectedTab) {
        0 -> chatBottomBarVisible
        1 -> true
        2 -> aiBottomBarVisible
        3 -> profileBottomBarVisible
        else -> true
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            if (showBottomBar) {
                val labels = listOf(
                    stringResource(id = R.string.tab_chat),
                    stringResource(id = R.string.tab_moments_video),
                    stringResource(id = R.string.tab_ai),
                    stringResource(id = R.string.tab_profile)
                )
                val icons = listOf(
                    R.drawable.ic_tab_chats,
                    R.drawable.ic_tab_moments,
                    R.drawable.ic_tab_ai,
                    R.drawable.ic_tab_profile
                )
                val isVideoTab = selectedTab == 1
                val barColor = if (isVideoTab) Color.Black else MaterialTheme.colorScheme.surface
                val inactiveColor = if (isVideoTab) {
                    Color.White.copy(alpha = 0.68f)
                } else {
                    MaterialTheme.colorScheme.onSurfaceVariant
                }

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .background(barColor)
                ) {
                    HorizontalDivider(
                        thickness = 0.5.dp,
                        color = if (isVideoTab) Color.White.copy(alpha = 0.14f)
                        else MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.7f)
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(56.dp)
                            .padding(horizontal = 8.dp)
                    ) {
                        labels.forEachIndexed { idx, label ->
                            FlatTabItem(
                                modifier = Modifier.weight(1f),
                                selected = selectedTab == idx,
                                label = label,
                                iconRes = icons[idx],
                                themeColor = themeColor,
                                inactiveColor = inactiveColor,
                                onClick = {
                                    tabResetTokens[idx] = tabResetTokens[idx] + 1
                                    selectedTab = idx
                                    when (idx) {
                                        0 -> chatBottomBarVisible = true
                                        2 -> aiBottomBarVisible = true
                                        3 -> profileBottomBarVisible = true
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
    ) { padding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            key(selectedTab, tabResetTokens[selectedTab]) {
                when (selectedTab) {
                    0 -> ChatTabScreen(
                        themeColor = themeColor,
                        currentUser = authState.currentUser,
                        onBottomBarVisibleChange = { chatBottomBarVisible = it }
                    )
                    1 -> TikTokMomentsScreen(themeColor = themeColor)
                    2 -> AiTabScreen(
                        themeColor = themeColor,
                        onBottomBarVisibleChange = { aiBottomBarVisible = it }
                    )
                    3 -> ProfileTabScreen(
                        authViewModel = authViewModel,
                        themeColor = themeColor,
                        onBottomBarVisibleChange = { profileBottomBarVisible = it }
                    )
                }
            }
        }
    }
}

@Composable
private fun FlatTabItem(
    modifier: Modifier = Modifier,
    selected: Boolean,
    label: String,
    iconRes: Int,
    themeColor: Color,
    inactiveColor: Color,
    onClick: () -> Unit
) {
    Column(
        modifier = modifier
            .height(56.dp)
            .clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(
            painter = painterResource(id = iconRes),
            contentDescription = label,
            modifier = Modifier.size(22.dp),
            tint = if (selected) themeColor else inactiveColor
        )
        Text(
            text = label,
            color = if (selected) themeColor else inactiveColor,
            fontSize = 10.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1
        )
    }
}
