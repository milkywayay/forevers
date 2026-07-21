package com.ailovers.android.ui.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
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
import com.ailovers.android.data.model.VirtualCharacter
import com.ailovers.android.ui.chat.ChatDetailScreen
import com.ailovers.android.ui.components.PrimaryButton
import com.ailovers.android.ui.navigation.TrackBottomBarVisibility
import com.ailovers.android.ui.components.SectionHeader
import com.ailovers.android.ui.theme.AppTheme
import com.google.gson.Gson
import kotlinx.coroutines.launch
import java.net.URLEncoder
import java.nio.charset.StandardCharsets

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiTabScreen(
    themeColor: Color,
    onBottomBarVisibleChange: (Boolean) -> Unit = {}
) {
    val navController = rememberNavController()
    val viewModel: VirtualCharacterViewModel = viewModel()
    var showCreate by remember { mutableStateOf(false) }

    navController.TrackBottomBarVisibility(
        onBottomBarVisibleChange = onBottomBarVisibleChange,
        forceHide = showCreate
    )

    NavHost(navController = navController, startDestination = "ai_home") {
        composable("ai_home") {
            AiHomeContent(
                viewModel = viewModel,
                themeColor = themeColor,
                onOpenSession = { session ->
                    val json = URLEncoder.encode(Gson().toJson(session), StandardCharsets.UTF_8.toString())
                    navController.navigate("ai_chat?session=$json")
                },
                onCreate = { showCreate = true }
            )
        }
        composable(
            route = "ai_chat?session={session}",
            arguments = listOf(navArgument("session") { type = NavType.StringType })
        ) { backStack ->
            val json = backStack.arguments?.getString("session").orEmpty()
            val session = Gson().fromJson(json, ChatSession::class.java)
            ChatDetailScreen(session = session, themeColor = themeColor, onBack = { navController.popBackStack() })
        }
    }

    if (showCreate) {
        CreateCharacterDialog(
            themeColor = themeColor,
            onDismiss = { showCreate = false },
            onCreate = { name, personality, background ->
                viewModel.createCharacter(name, personality, background) { showCreate = false }
            }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AiHomeContent(
    viewModel: VirtualCharacterViewModel,
    themeColor: Color,
    onOpenSession: (ChatSession) -> Unit,
    onCreate: () -> Unit
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("AI", fontWeight = FontWeight.SemiBold) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = AppTheme.cardBackground)
            )
        },
        floatingActionButton = {
            FloatingActionButton(onClick = onCreate, containerColor = themeColor) {
                Icon(Icons.Default.Add, contentDescription = "创建", tint = Color.White)
            }
        },
        containerColor = AppTheme.background
    ) { padding ->
        if (state.loading && state.characters.isEmpty() && state.continueSessions.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = themeColor)
            }
        } else if (state.characters.isEmpty() && state.continueSessions.isEmpty()) {
            EmptyCharacterView(themeColor = themeColor, onCreate = onCreate, modifier = Modifier.padding(padding))
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(AppTheme.Spacing.m),
                verticalArrangement = Arrangement.spacedBy(AppTheme.Spacing.s)
            ) {
                if (state.continueSessions.isNotEmpty()) {
                    item { SectionHeader("续聊") }
                    items(state.continueSessions, key = { it.id }) { session ->
                        ContinueSessionRow(session = session, onClick = { onOpenSession(session) })
                    }
                }
                item { SectionHeader("虚拟角色") }
                if (state.characters.isEmpty()) {
                    item {
                        Text("还没有虚拟角色，点击右下角创建", color = AppTheme.secondaryText)
                    }
                } else {
                    item {
                        LazyVerticalGrid(
                            columns = GridCells.Fixed(2),
                            horizontalArrangement = Arrangement.spacedBy(AppTheme.Spacing.s),
                            verticalArrangement = Arrangement.spacedBy(AppTheme.Spacing.s),
                            modifier = Modifier.height(((state.characters.size + 1) / 2 * 190).coerceAtLeast(190).dp)
                        ) {
                            items(state.characters, key = { it.id }) { character ->
                                CharacterCard(
                                    character = character,
                                    onOpen = {
                                        scope.launch {
                                            viewModel.openCharacterChat(character.id)?.let(onOpenSession)
                                        }
                                    },
                                    onDelete = { viewModel.deleteCharacter(character.id) }
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EmptyCharacterView(themeColor: Color, onCreate: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier.fillMaxSize().padding(AppTheme.Spacing.l),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(Icons.Default.AutoAwesome, contentDescription = null, tint = AppTheme.secondaryText, modifier = Modifier.size(56.dp))
        Spacer(Modifier.height(AppTheme.Spacing.m))
        Text("还没有虚拟角色", style = AppTheme.typography.titleMedium)
        Spacer(Modifier.height(AppTheme.Spacing.xs))
        Text("创建你的 AI 伙伴开始聊天", color = AppTheme.secondaryText)
        Spacer(Modifier.height(AppTheme.Spacing.l))
        PrimaryButton(text = "创建角色", onClick = onCreate, color = themeColor, modifier = Modifier.padding(horizontal = 48.dp))
    }
}

@Composable
private fun ContinueSessionRow(session: ChatSession, onClick: () -> Unit) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(6.dp, AppTheme.cardShape)
            .clickable(onClick = onClick),
        shape = AppTheme.cardShape,
        colors = CardDefaults.cardColors(containerColor = AppTheme.cardBackground)
    ) {
        Row(modifier = Modifier.padding(AppTheme.Spacing.s), verticalAlignment = Alignment.CenterVertically) {
            AsyncImage(
                model = session.displayAvatar,
                contentDescription = null,
                modifier = Modifier.size(48.dp).clip(AppTheme.avatarShape)
            )
            Spacer(Modifier.size(AppTheme.Spacing.s))
            Column(Modifier.weight(1f)) {
                Text(session.displayTitle, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(session.last_message.orEmpty(), color = AppTheme.secondaryText, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun CharacterCard(
    character: VirtualCharacter,
    onOpen: () -> Unit,
    onDelete: () -> Unit
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(6.dp, AppTheme.cardShape)
            .clickable(onClick = onOpen),
        shape = AppTheme.cardShape,
        colors = CardDefaults.cardColors(containerColor = AppTheme.cardBackground)
    ) {
        Box {
            Column(modifier = Modifier.padding(AppTheme.Spacing.m), horizontalAlignment = Alignment.CenterHorizontally) {
                AsyncImage(
                    model = character.avatar_url,
                    contentDescription = null,
                    modifier = Modifier.size(80.dp).clip(CircleShape).background(AppTheme.tertiaryBackground)
                )
                Spacer(Modifier.height(AppTheme.Spacing.xs))
                Text(character.name, fontWeight = FontWeight.Bold, maxLines = 1)
                Text(character.personality.orEmpty(), color = AppTheme.secondaryText, maxLines = 2, overflow = TextOverflow.Ellipsis, style = AppTheme.typography.bodySmall)
            }
            IconButton(onClick = onDelete, modifier = Modifier.align(Alignment.TopEnd)) {
                Icon(Icons.Default.Close, contentDescription = "删除", tint = AppTheme.secondaryText)
            }
        }
    }
}

@Composable
private fun CreateCharacterDialog(
    themeColor: Color,
    onDismiss: () -> Unit,
    onCreate: (String, String?, String?) -> Unit
) {
    var name by remember { mutableStateOf("") }
    var personality by remember { mutableStateOf("") }
    var background by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("创建虚拟角色", fontWeight = FontWeight.SemiBold) },
        text = {
            Column {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("角色名称") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = personality, onValueChange = { personality = it }, label = { Text("性格") }, modifier = Modifier.fillMaxWidth())
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = background, onValueChange = { background = it }, label = { Text("背景故事") }, modifier = Modifier.fillMaxWidth())
            }
        },
        confirmButton = {
            TextButton(enabled = name.isNotBlank(), onClick = { onCreate(name, personality.ifBlank { null }, background.ifBlank { null }) }) {
                Text("创建", color = themeColor, fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } }
    )
}
