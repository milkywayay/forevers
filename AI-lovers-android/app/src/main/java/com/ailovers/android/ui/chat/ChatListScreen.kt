package com.ailovers.android.ui.chat

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import coil.compose.AsyncImage
import com.ailovers.android.data.model.ChatSession
import com.ailovers.android.data.model.User
import com.ailovers.android.ui.components.PrimaryButton
import com.ailovers.android.ui.navigation.TrackBottomBarVisibility
import com.ailovers.android.ui.components.SearchBar
import com.ailovers.android.ui.components.TypeBadge
import com.ailovers.android.ui.theme.AppTheme
import com.google.gson.Gson
import java.net.URLEncoder
import java.nio.charset.StandardCharsets

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatTabScreen(
    themeColor: Color,
    currentUser: User?,
    onBottomBarVisibleChange: (Boolean) -> Unit = {}
) {
    val navController = rememberNavController()
    val listViewModel: ChatListViewModel = viewModel()
    var showNewChat by remember { mutableStateOf(false) }

    navController.TrackBottomBarVisibility(
        onBottomBarVisibleChange = onBottomBarVisibleChange,
        forceHide = showNewChat
    )

    NavHost(navController = navController, startDestination = "chat_list") {
        composable("chat_list") {
            ChatListContent(
                viewModel = listViewModel,
                themeColor = themeColor,
                onSessionClick = { session ->
                    val json = URLEncoder.encode(Gson().toJson(session), StandardCharsets.UTF_8.toString())
                    navController.navigate("chat_detail?session=$json")
                },
                onNewChat = { showNewChat = true }
            )
        }
        composable(
            route = "chat_detail?session={session}",
            arguments = listOf(navArgument("session") { type = NavType.StringType })
        ) { backStack ->
            val json = backStack.arguments?.getString("session").orEmpty()
            val session = Gson().fromJson(json, ChatSession::class.java)
            ChatDetailScreen(
                session = session,
                themeColor = themeColor,
                onBack = { navController.popBackStack() }
            )
        }
    }

    if (showNewChat) {
        NewChatSheet(
            themeColor = themeColor,
            onDismiss = { showNewChat = false },
            onSessionCreated = { session ->
                showNewChat = false
                listViewModel.loadSessions()
                val json = URLEncoder.encode(Gson().toJson(session), StandardCharsets.UTF_8.toString())
                navController.navigate("chat_detail?session=$json")
            }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ChatListContent(
    viewModel: ChatListViewModel,
    themeColor: Color,
    onSessionClick: (ChatSession) -> Unit,
    onNewChat: () -> Unit
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val sessions = viewModel.filteredSessions()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("聊天", fontWeight = FontWeight.SemiBold) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = AppTheme.cardBackground),
                actions = {
                    IconButton(onClick = onNewChat) {
                        Icon(Icons.Default.Add, contentDescription = "新对话", tint = themeColor)
                    }
                }
            )
        },
        containerColor = AppTheme.background
    ) { padding ->
        Column(modifier = Modifier.padding(padding).fillMaxSize()) {
            SearchBar(
                value = state.searchText,
                onValueChange = viewModel::updateSearch,
                placeholder = "搜索",
                modifier = Modifier.padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.xs),
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, tint = AppTheme.secondaryText) }
            )
            when {
                state.loading && sessions.isEmpty() -> {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = themeColor)
                    }
                }
                sessions.isEmpty() -> {
                    EmptyChatView(themeColor = themeColor, onNewChat = onNewChat)
                }
                else -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.spacedBy(1.dp)
                    ) {
                        items(sessions, key = { it.id }) { session ->
                            ChatSessionRow(
                                session = session,
                                themeColor = themeColor,
                                isPinned = viewModel.isPinned(session.id),
                                onClick = { onSessionClick(session) }
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EmptyChatView(themeColor: Color, onNewChat: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize().padding(AppTheme.Spacing.l),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(
            Icons.Default.ChatBubbleOutline,
            contentDescription = null,
            tint = AppTheme.secondaryText,
            modifier = Modifier.size(64.dp)
        )
        Spacer(Modifier.height(AppTheme.Spacing.m))
        Text("暂无聊天", style = AppTheme.typography.titleMedium)
        Spacer(Modifier.height(AppTheme.Spacing.xs))
        Text("开始一段新对话吧", color = AppTheme.secondaryText)
        Spacer(Modifier.height(AppTheme.Spacing.l))
        PrimaryButton(text = "新建对话", onClick = onNewChat, color = themeColor, modifier = Modifier.padding(horizontal = 48.dp))
    }
}

@Composable
private fun ChatSessionRow(
    session: ChatSession,
    themeColor: Color,
    isPinned: Boolean,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .background(AppTheme.cardBackground)
            .padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.s),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (session.displayAvatar.isNullOrBlank()) {
            Box(
                modifier = Modifier
                    .size(54.dp)
                    .clip(AppTheme.avatarShape)
                    .background(Brush.linearGradient(listOf(themeColor, themeColor.copy(alpha = 0.7f)))),
                contentAlignment = Alignment.Center
            ) {
                Text(session.displayTitle.take(1), color = Color.White, fontWeight = FontWeight.Bold)
            }
        } else {
            AsyncImage(
                model = session.displayAvatar,
                contentDescription = null,
                modifier = Modifier
                    .size(54.dp)
                    .clip(AppTheme.avatarShape)
                    .background(AppTheme.tertiaryBackground)
            )
        }
        Spacer(Modifier.width(AppTheme.Spacing.s))
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    session.displayTitle,
                    style = AppTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                session.typeBadgeLabel?.let {
                    Spacer(Modifier.width(6.dp))
                    TypeBadge(it, themeColor)
                }
                if (isPinned) {
                    Spacer(Modifier.width(6.dp))
                    TypeBadge("置顶", AppTheme.secondaryText)
                }
            }
            Text(
                session.last_message.orEmpty(),
                color = AppTheme.secondaryText,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = AppTheme.typography.bodySmall
            )
        }
        val unread = session.unread_count ?: 0
        if (unread > 0) {
            Box(
                modifier = Modifier
                    .size(22.dp)
                    .clip(CircleShape)
                    .background(themeColor),
                contentAlignment = Alignment.Center
            ) {
                Text("$unread", color = Color.White, style = AppTheme.typography.labelSmall)
            }
        }
    }
}
