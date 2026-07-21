package com.ailovers.android.ui.chat

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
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
import coil.compose.AsyncImage
import com.ailovers.android.data.model.ChatSession
import com.ailovers.android.data.model.Message
import com.ailovers.android.ui.theme.AppTheme

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatDetailScreen(session: ChatSession, themeColor: Color, onBack: () -> Unit) {
    val viewModel: ChatDetailViewModel = viewModel(key = "chat_${session.id}") {
        ChatDetailViewModel(session.id, session.chat_type)
    }
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var input by remember { mutableStateOf("") }
    val canSend = input.trim().isNotEmpty() && !state.sending

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        ChatAvatar(
                            title = session.displayTitle,
                            avatarUrl = session.displayAvatar,
                            themeColor = themeColor
                        )
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(
                                session.displayTitle,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                "聊天中",
                                style = AppTheme.typography.labelSmall,
                                color = AppTheme.tertiaryText
                            )
                        }
                    }
                },
                actions = {
                    IconButton(onClick = { }) {
                        Icon(
                            Icons.Default.MoreVert,
                            contentDescription = "更多",
                            tint = themeColor.copy(alpha = 0.9f)
                        )
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = AppTheme.cardBackground
                )
            )
        },
        containerColor = Color.Transparent,
        bottomBar = {
            Column {
                state.error?.let { error ->
                    Text(
                        error,
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(Color(0xFFE53935))
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        color = Color.White,
                        style = AppTheme.typography.labelMedium
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .shadow(12.dp, spotColor = Color.Black.copy(alpha = 0.06f))
                        .background(AppTheme.cardBackground)
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.Bottom
                ) {
                    CircleIconButton(Icons.Default.Mic, "语音")
                    Spacer(Modifier.width(8.dp))
                    CircleIconButton(Icons.Default.Add, "更多")
                    Spacer(Modifier.width(8.dp))
                    OutlinedTextField(
                        value = input,
                        onValueChange = { input = it },
                        placeholder = { Text("消息", color = AppTheme.secondaryText) },
                        modifier = Modifier.weight(1f),
                        minLines = 1,
                        maxLines = 5,
                        shape = RoundedCornerShape(22.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = AppTheme.cardBackground,
                            unfocusedContainerColor = AppTheme.cardBackground,
                            focusedBorderColor = AppTheme.tertiaryBackground,
                            unfocusedBorderColor = AppTheme.tertiaryBackground
                        )
                    )
                    Spacer(Modifier.width(8.dp))
                    IconButton(
                        onClick = {
                            viewModel.sendMessage(input)
                            input = ""
                        },
                        enabled = canSend,
                        modifier = Modifier
                            .size(40.dp)
                            .background(
                                if (canSend) themeColor else AppTheme.tertiaryBackground,
                                CircleShape
                            )
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.Send,
                            contentDescription = "发送",
                            tint = if (canSend) Color.White else AppTheme.tertiaryText,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }
            }
        }
    ) { padding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            Color(0xFFF5F7FA),
                            AppTheme.background,
                            Color(0xFFF0F4F7)
                        )
                    )
                )
        ) {
            when {
                state.loading && state.messages.isEmpty() -> {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = themeColor)
                    }
                }
                state.messages.isEmpty() -> {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Text("还没有消息", color = AppTheme.secondaryText)
                    }
                }
                else -> {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        items(state.messages, key = { it.id }) { message ->
                            ChatMessageBubble(
                                message = message,
                                isMine = viewModel.isMine(message),
                                themeColor = themeColor
                            )
                        }
                        if (state.peerTyping) {
                            item(key = "typing") {
                                Row(
                                    modifier = Modifier.padding(start = 4.dp, bottom = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        "${session.displayTitle} 正在输入…",
                                        style = AppTheme.typography.labelMedium,
                                        color = AppTheme.secondaryText
                                    )
                                }
                            }
                        }
                        item { Spacer(Modifier.height(8.dp)) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ChatAvatar(title: String, avatarUrl: String?, themeColor: Color) {
    if (!avatarUrl.isNullOrBlank()) {
        AsyncImage(
            model = avatarUrl,
            contentDescription = title,
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
        )
    } else {
        Box(
            modifier = Modifier
                .size(34.dp)
                .background(
                    Brush.linearGradient(listOf(themeColor, themeColor.copy(alpha = 0.75f))),
                    CircleShape
                ),
            contentAlignment = Alignment.Center
        ) {
            Text(
                title.take(1).uppercase(),
                color = Color.White,
                fontWeight = FontWeight.Bold,
                style = AppTheme.typography.labelLarge
            )
        }
    }
}

@Composable
private fun CircleIconButton(icon: androidx.compose.ui.graphics.vector.ImageVector, desc: String) {
    Box(
        modifier = Modifier
            .size(36.dp)
            .background(AppTheme.tertiaryBackground.copy(alpha = 0.65f), CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = desc, tint = AppTheme.secondaryText, modifier = Modifier.size(20.dp))
    }
}

@Composable
private fun ChatMessageBubble(message: Message, isMine: Boolean, themeColor: Color) {
    val bubbleColor = if (isMine) themeColor else AppTheme.receivedBubble
    val textColor = if (isMine) Color.White else AppTheme.primaryText
    val shape = if (isMine) {
        RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp, bottomStart = 18.dp, bottomEnd = 6.dp)
    } else {
        RoundedCornerShape(topStart = 6.dp, topEnd = 18.dp, bottomStart = 18.dp, bottomEnd = 18.dp)
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = if (isMine) Arrangement.End else Arrangement.Start
    ) {
        Column(
            horizontalAlignment = if (isMine) Alignment.End else Alignment.Start,
            modifier = Modifier.widthIn(max = 280.dp)
        ) {
            Box(
                modifier = Modifier
                    .shadow(if (isMine) 8.dp else 4.dp, shape, clip = false)
                    .background(bubbleColor, shape)
                    .padding(horizontal = 14.dp, vertical = 11.dp)
            ) {
                Text(message.content, color = textColor, style = AppTheme.typography.bodyLarge)
            }
        }
    }
}
