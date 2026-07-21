package com.ailovers.android.ui.moments

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.ailovers.android.data.model.Comment
import com.ailovers.android.ui.theme.AppTheme
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MomentCommentsSheet(
    momentId: Int,
    comments: List<Comment>,
    themeColor: Color,
    onDismiss: () -> Unit,
    onSend: (String) -> Unit,
    sheetState: SheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false)
) {
    var input by remember { mutableStateOf("") }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = AppTheme.secondaryBackground,
        dragHandle = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Spacer(modifier = Modifier.height(8.dp))
                Box(
                    modifier = Modifier
                        .width(36.dp)
                        .height(4.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(AppTheme.tertiaryText.copy(alpha = 0.35f))
                )
                Spacer(modifier = Modifier.height(12.dp))
                Text(
                    text = if (comments.isEmpty()) "评论" else "评论 ${comments.size}",
                    style = AppTheme.typography.titleSmall,
                    color = AppTheme.primaryText
                )
                Spacer(modifier = Modifier.height(4.dp))
            }
        }
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .imePadding()
        ) {
            if (comments.isEmpty()) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 24.dp, vertical = 40.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Icon(
                        imageVector = Icons.Outlined.ChatBubbleOutline,
                        contentDescription = null,
                        tint = AppTheme.tertiaryText,
                        modifier = Modifier.size(44.dp)
                    )
                    Text("暂无评论", style = AppTheme.typography.titleSmall, color = AppTheme.secondaryText)
                    Text("来发表第一条评论吧", style = AppTheme.typography.bodySmall, color = AppTheme.tertiaryText)
                }
            } else {
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(320.dp)
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    items(comments, key = { it.id }) { comment ->
                        CommentRow(comment = comment, themeColor = themeColor)
                    }
                }
            }

            HorizontalDivider(color = AppTheme.tertiaryBackground)

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextField(
                    value = input,
                    onValueChange = { input = it },
                    placeholder = {
                        Text("写评论…", color = AppTheme.tertiaryText, style = AppTheme.typography.bodyMedium)
                    },
                    singleLine = true,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(999.dp))
                        .background(AppTheme.tertiaryBackground),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = AppTheme.tertiaryBackground,
                        unfocusedContainerColor = AppTheme.tertiaryBackground,
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                        disabledIndicatorColor = Color.Transparent,
                        cursorColor = themeColor,
                        focusedTextColor = AppTheme.primaryText,
                        unfocusedTextColor = AppTheme.primaryText
                    ),
                    textStyle = AppTheme.typography.bodyMedium
                )
                Spacer(modifier = Modifier.width(8.dp))
                IconButton(
                    enabled = input.isNotBlank(),
                    onClick = {
                        onSend(input.trim())
                        input = ""
                    },
                    modifier = Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(if (input.isNotBlank()) themeColor else AppTheme.tertiaryBackground)
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.Send,
                        contentDescription = "发送",
                        tint = if (input.isNotBlank()) Color.White else AppTheme.tertiaryText
                    )
                }
            }
        }
    }
}

@Composable
private fun CommentRow(comment: Comment, themeColor: Color) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        AsyncImage(
            model = comment.avatar_url,
            contentDescription = null,
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(AppTheme.tertiaryBackground)
        )
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = comment.nickname ?: "用户",
                    style = AppTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    color = themeColor,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (comment.is_ai == true) {
                    Spacer(modifier = Modifier.width(6.dp))
                    BadgeChip(text = "AI", background = Color(0x339C27B0), foreground = Color(0xFF9C27B0))
                }
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = formatCommentTime(comment.created_at),
                    style = AppTheme.typography.labelSmall,
                    color = AppTheme.tertiaryText
                )
            }
            if (!comment.reply_to_nickname.isNullOrBlank()) {
                Text(
                    text = "回复 ${comment.reply_to_nickname}",
                    style = AppTheme.typography.labelSmall,
                    color = AppTheme.tertiaryText,
                    modifier = Modifier.padding(top = 2.dp)
                )
            }
            Text(
                text = comment.content,
                style = AppTheme.typography.bodyMedium,
                color = AppTheme.primaryText,
                modifier = Modifier.padding(top = 4.dp)
            )
        }
    }
}

@Composable
private fun BadgeChip(text: String, background: Color, foreground: Color) {
    Text(
        text = text,
        fontSize = 10.sp,
        color = foreground,
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(background)
            .padding(horizontal = 5.dp, vertical = 2.dp)
    )
}

private fun formatCommentTime(raw: String): String {
    return runCatching {
        val instant = Instant.parse(raw)
        val now = Instant.now()
        val minutes = ChronoUnit.MINUTES.between(instant, now)
        when {
            minutes < 1 -> "刚刚"
            minutes < 60 -> "${minutes}分钟前"
            minutes < 24 * 60 -> "${minutes / 60}小时前"
            else -> DateTimeFormatter.ofPattern("MM-dd HH:mm")
                .withZone(ZoneId.systemDefault())
                .format(instant)
        }
    }.getOrDefault(raw.take(16))
}
