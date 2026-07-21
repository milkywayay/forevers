package com.ailovers.android.ui.chat

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import coil.compose.AsyncImage
import com.ailovers.android.data.model.ChatSession
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewChatSheet(
    themeColor: Color,
    onDismiss: () -> Unit,
    onSessionCreated: (ChatSession) -> Unit
) {
    val viewModel: NewChatViewModel = viewModel()
    val state = viewModel.uiState.collectAsStateWithLifecycle().value
    val scope = rememberCoroutineScope()

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.padding(16.dp)) {
            Text("选择好友开始聊天", modifier = Modifier.padding(bottom = 12.dp))
            if (state.loading) {
                CircularProgressIndicator(color = themeColor, modifier = Modifier.align(Alignment.CenterHorizontally))
            } else if (state.friends.isEmpty()) {
                Text("暂无好友，请先在「我的」中添加好友", color = Color.Gray)
            } else {
                LazyColumn {
                    items(state.friends, key = { it.id }) { friend ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    scope.launch {
                                        val session = viewModel.createRealChat(friend.friend_user_id ?: friend.friend_id)
                                        if (session != null) onSessionCreated(session)
                                    }
                                }
                                .padding(vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            AsyncImage(
                                model = friend.avatar_url,
                                contentDescription = null,
                                modifier = Modifier.size(40.dp).clip(CircleShape)
                            )
                            Spacer(Modifier.width(12.dp))
                            Text(friend.nickname ?: friend.email ?: "用户")
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
