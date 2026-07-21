package com.ailovers.android.ui.moments

import android.content.Intent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.BookmarkBorder
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.VolumeOff
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material.icons.filled.Waves
import androidx.compose.material.icons.outlined.Favorite
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import coil.compose.AsyncImage
import com.ailovers.android.R
import com.ailovers.android.data.model.Comment
import com.ailovers.android.data.model.Moment
import com.ailovers.android.data.model.MomentMediaSlide
import com.ailovers.android.data.model.feedMediaSlides
import com.ailovers.android.data.model.hasFeedMedia
import com.ailovers.android.ui.theme.AppTheme
import kotlinx.coroutines.delay
import kotlin.math.roundToInt
import kotlin.random.Random

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TikTokMomentsScreen(
    themeColor: Color,
    viewModel: TikTokMomentsViewModel = viewModel()
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var muted by remember { mutableStateOf(true) }
    var danmakuEnabled by remember { mutableStateOf(true) }
    val moments = state.moments
    val pagerState = rememberPagerState(pageCount = { moments.size.coerceAtLeast(1) })

    LaunchedEffect(pagerState.currentPage, moments) {
        if (moments.isNotEmpty()) {
            val current = moments[pagerState.currentPage.coerceAtMost(moments.lastIndex)]
            viewModel.preloadComments(current.id)
            viewModel.loadMoreIfNeeded(current.id)
            val nextIndex = (pagerState.currentPage + 1).coerceAtMost(moments.lastIndex)
            if (nextIndex != pagerState.currentPage) {
                viewModel.preloadComments(moments[nextIndex].id)
            }
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(Color.Black)) {
        when {
            state.loading && moments.isEmpty() -> {
                CircularProgressIndicator(modifier = Modifier.align(Alignment.Center), color = Color.White)
            }
            moments.isEmpty() -> {
                Column(modifier = Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("暂无动态", color = Color.White, style = AppTheme.typography.titleMedium)
                    Spacer(modifier = Modifier.height(12.dp))
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(Color.White)
                            .clickable { /* TODO: publish */ }
                            .padding(horizontal = 20.dp, vertical = 10.dp)
                    ) {
                        Text("发布动态", color = Color.Black, fontWeight = FontWeight.SemiBold)
                    }
                }
            }
            else -> {
                VerticalPager(
                    state = pagerState,
                    beyondBoundsPageCount = 0,
                    modifier = Modifier.fillMaxSize()
                ) { page ->
                    val moment = moments[page]
                    TikTokMomentPage(
                        moment = moment,
                        isActive = pagerState.currentPage == page,
                        comments = state.commentsByMoment[moment.id].orEmpty(),
                        commentTexts = state.commentsByMoment[moment.id].orEmpty().map { "${it.nickname ?: "用户"}: ${it.content}" },
                        muted = muted,
                        danmakuEnabled = danmakuEnabled,
                        themeColor = themeColor,
                        onToggleMute = { muted = !muted },
                        onToggleDanmaku = { danmakuEnabled = !danmakuEnabled },
                        onToggleLike = { viewModel.toggleLike(moment) },
                        onSendDanmaku = { viewModel.sendDanmaku(moment.id, it) },
                        onSendComment = { viewModel.sendDanmaku(moment.id, it) },
                        userId = viewModel.userId
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
private fun TikTokMomentPage(
    moment: Moment,
    isActive: Boolean,
    comments: List<Comment>,
    commentTexts: List<String>,
    muted: Boolean,
    danmakuEnabled: Boolean,
    themeColor: Color,
    onToggleMute: () -> Unit,
    onToggleDanmaku: () -> Unit,
    onToggleLike: () -> Unit,
    onSendDanmaku: (String) -> Unit,
    onSendComment: (String) -> Unit,
    userId: Int
) {
    val context = LocalContext.current
    var input by remember { mutableStateOf("") }
    var showComments by remember { mutableStateOf(false) }
    val slides = remember(moment.id, moment.video_url, moment.images) { moment.feedMediaSlides() }
    val mediaPagerState = rememberPagerState(pageCount = { slides.size.coerceAtLeast(1) })
    val isFav = remember(moment.id, userId) { mutableStateOf(MomentFavoritesStore.isFavorited(moment.id, userId)) }
    val currentSlideIsVideo = slides.getOrNull(mediaPagerState.currentPage)?.isVideo == true

    LaunchedEffect(isActive) {
        if (!isActive) mediaPagerState.scrollToPage(0)
    }

    Box(modifier = Modifier.fillMaxSize().background(Color.Black)) {
        if (slides.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize().background(Color.Black))
        } else if (slides.size == 1) {
            MomentMediaSlideContent(
                slide = slides.first(),
                isActive = isActive,
                isMuted = muted
            )
        } else {
            HorizontalPager(
                state = mediaPagerState,
                modifier = Modifier.fillMaxSize()
            ) { page ->
                MomentMediaSlideContent(
                    slide = slides[page],
                    isActive = isActive && mediaPagerState.currentPage == page,
                    isMuted = muted
                )
            }
        }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(Color.Transparent, Color(0xAA000000)),
                        startY = 0f
                    )
                )
        )
        DanmakuOverlay(texts = commentTexts, enabled = danmakuEnabled && isActive)

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 12.dp, vertical = 8.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("浮生寰语", color = Color.White, fontWeight = FontWeight.SemiBold)
                Spacer(modifier = Modifier.weight(1f))
                SmallCircleButton(icon = Icons.Default.Waves, onClick = onToggleDanmaku)
                Spacer(modifier = Modifier.width(8.dp))
                if (currentSlideIsVideo) {
                    SmallCircleButton(
                        icon = if (muted) Icons.Default.VolumeOff else Icons.Default.VolumeUp,
                        onClick = onToggleMute
                    )
                }
            }
            Spacer(modifier = Modifier.weight(1f))
            Row(verticalAlignment = Alignment.Bottom) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("@${moment.nickname ?: "用户"}", color = Color.White, fontWeight = FontWeight.Bold)
                    if (!moment.content.isNullOrBlank()) {
                        Text(
                            text = moment.content,
                            color = Color.White,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    if (!moment.location.isNullOrBlank()) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.LocationOn, contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                            Spacer(modifier = Modifier.width(4.dp))
                            Text(moment.location, color = Color.White, fontSize = 12.sp)
                        }
                    }
                    Spacer(modifier = Modifier.height(8.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(999.dp))
                                .background(Color(0x55000000))
                        ) {
                            OutlinedTextField(
                                value = input,
                                onValueChange = { input = it },
                                placeholder = { Text("发条弹幕…", color = Color.White.copy(0.6f)) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                                colors = androidx.compose.material3.OutlinedTextFieldDefaults.colors(
                                    focusedTextColor = Color.White,
                                    unfocusedTextColor = Color.White,
                                    focusedBorderColor = Color.Transparent,
                                    unfocusedBorderColor = Color.Transparent,
                                    focusedContainerColor = Color.Transparent,
                                    unfocusedContainerColor = Color.Transparent
                                )
                            )
                        }
                        IconButton(
                            enabled = input.isNotBlank(),
                            onClick = {
                                onSendDanmaku(input.trim())
                                input = ""
                            }
                        ) {
                            Icon(Icons.Default.Send, contentDescription = stringResource(id = R.string.send), tint = Color.White)
                        }
                    }
                }
                Spacer(modifier = Modifier.width(10.dp))
                Column(verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    AsyncImage(
                        model = moment.avatar_url,
                        contentDescription = null,
                        modifier = Modifier.size(44.dp).clip(CircleShape)
                    )
                    SideActionButton(
                        icon = if (moment.liked) Icons.Rounded.Favorite else Icons.Outlined.Favorite,
                        label = "${moment.like_count ?: 0}",
                        tint = if (moment.liked) Color.Red else Color.White,
                        onClick = onToggleLike
                    )
                    SideActionButton(
                        icon = if (isFav.value) Icons.Default.Bookmark else Icons.Default.BookmarkBorder,
                        label = "收藏",
                        tint = if (isFav.value) themeColor else Color.White,
                        onClick = {
                            MomentFavoritesStore.toggle(moment.id, userId)
                            isFav.value = !isFav.value
                        }
                    )
                    SideActionButton(icon = Icons.Default.ChatBubble, label = "${moment.comment_count ?: 0}", onClick = { showComments = true })
                    SideActionButton(
                        icon = Icons.Default.Share,
                        label = "分享",
                        onClick = {
                            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, moment.content ?: "分享了一条视频")
                            }
                            context.startActivity(Intent.createChooser(shareIntent, "分享"))
                        }
                    )
                }
            }
        }
    }

    if (showComments) {
        MomentCommentsSheet(
            momentId = moment.id,
            comments = comments,
            themeColor = themeColor,
            onDismiss = { showComments = false },
            onSend = onSendComment
        )
    }
}

@Composable
private fun SideActionButton(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, tint: Color = Color.White, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        IconButton(onClick = onClick) {
            Icon(icon, contentDescription = label, tint = tint)
        }
        Text(text = label, color = Color.White, style = MaterialTheme.typography.labelSmall)
    }
}

@Composable
private fun SmallCircleButton(icon: androidx.compose.ui.graphics.vector.ImageVector, onClick: () -> Unit) {
    IconButton(
        onClick = onClick,
        modifier = Modifier
            .size(36.dp)
            .clip(CircleShape)
            .background(Color(0x55000000))
    ) {
        Icon(icon, contentDescription = null, tint = Color.White)
    }
}

@Composable
private fun MomentMediaSlideContent(slide: MomentMediaSlide, isActive: Boolean, isMuted: Boolean) {
    when (slide) {
        is MomentMediaSlide.Video -> {
            FullscreenLoopingVideoPlayer(url = slide.url, isActive = isActive, isMuted = isMuted)
        }
        is MomentMediaSlide.Image -> {
            AsyncImage(
                model = slide.url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        }
        is MomentMediaSlide.Gif -> {
            AsyncImage(
                model = slide.url,
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize()
            )
        }
    }
}

@Composable
private fun FullscreenLoopingVideoPlayer(url: String, isActive: Boolean, isMuted: Boolean) {
    if (url.isBlank()) {
        Box(modifier = Modifier.fillMaxSize().background(Color.Black))
        return
    }

    val context = LocalContext.current
    val player = remember(url) {
        ExoPlayer.Builder(context).build().apply {
            repeatMode = Player.REPEAT_MODE_ONE
            setMediaItem(MediaItem.fromUri(url))
            prepare()
        }
    }

    LaunchedEffect(isActive, isMuted) {
        player.volume = if (isMuted) 0f else 1f
        if (isActive) player.play() else player.pause()
    }

    androidx.compose.ui.viewinterop.AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { ctx ->
            PlayerView(ctx).apply {
                useController = false
                this.player = player
            }
        },
        update = { it.player = player }
    )

    DisposableEffect(player) {
        onDispose { player.release() }
    }
}

private data class DanmakuItem(val id: Long, val text: String, val lane: Int, val speedMs: Int)

@Composable
private fun DanmakuOverlay(texts: List<String>, enabled: Boolean) {
    val active = remember { mutableStateListOf<DanmakuItem>() }
    val lanes = 8
    LaunchedEffect(enabled, texts) {
        active.clear()
        if (!enabled) return@LaunchedEffect
        while (true) {
            val sample = texts.filter { it.isNotBlank() }
            if (sample.isNotEmpty()) {
                active += DanmakuItem(
                    id = System.currentTimeMillis() + Random.nextInt(),
                    text = sample.random(),
                    lane = Random.nextInt(lanes),
                    speedMs = Random.nextInt(4800, 7600)
                )
                if (active.size > 50) active.removeFirst()
            }
            delay(900)
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        active.forEach { item ->
            DanmakuText(
                text = item.text,
                lane = item.lane,
                speedMs = item.speedMs,
                onDone = { active.remove(item) }
            )
        }
    }
}

@Composable
private fun DanmakuText(text: String, lane: Int, speedMs: Int, onDone: () -> Unit) {
    val x = remember { Animatable(1200f) }
    LaunchedEffect(text, lane, speedMs) {
        x.snapTo(1200f)
        x.animateTo(-300f, animationSpec = tween(durationMillis = speedMs, easing = LinearEasing))
        onDone()
    }
    Text(
        text = text,
        color = Color.White,
        maxLines = 1,
        modifier = Modifier
            .offset { IntOffset(x.value.roundToInt(), 120 + lane * 34) }
            .clip(RoundedCornerShape(999.dp))
            .background(Color(0x33000000))
            .padding(horizontal = 8.dp, vertical = 4.dp)
    )
}
