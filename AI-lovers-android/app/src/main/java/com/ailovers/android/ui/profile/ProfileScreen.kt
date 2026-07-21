package com.ailovers.android.ui.profile

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Handshake
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Policy
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import coil.compose.AsyncImage
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.model.User
import com.ailovers.android.ui.auth.AuthViewModel
import com.ailovers.android.ui.components.SectionHeader
import com.ailovers.android.ui.navigation.TrackBottomBarVisibility
import com.ailovers.android.ui.theme.AppTheme

@Composable
fun ProfileTabScreen(
    authViewModel: AuthViewModel,
    themeColor: Color,
    onBottomBarVisibleChange: (Boolean) -> Unit = {}
) {
    val navController = rememberNavController()
    val user = authViewModel.uiState.collectAsStateWithLifecycle().value.currentUser

    navController.TrackBottomBarVisibility(onBottomBarVisibleChange = onBottomBarVisibleChange)

    NavHost(navController = navController, startDestination = "profile_home") {
        composable("profile_home") {
            ProfileHomeScreen(
                user = user,
                themeColor = themeColor,
                onRecharge = { navController.navigate("recharge") },
                onFriends = { navController.navigate("friends") },
                onEditProfile = { navController.navigate("edit_profile") },
                onLogout = { authViewModel.logout() }
            )
        }
        composable("friends") {
            FriendsScreen(themeColor = themeColor, onBack = { navController.popBackStack() })
        }
        composable("edit_profile") {
            EditProfileScreen(
                user = user,
                themeColor = themeColor,
                onBack = { navController.popBackStack() },
                onSaved = { authViewModel.updateCurrentUser(it) }
            )
        }
        composable("recharge") {
            AIRechargeScreen(themeColor = themeColor, onBack = { navController.popBackStack() })
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProfileHomeScreen(
    user: User?,
    themeColor: Color,
    onRecharge: () -> Unit,
    onFriends: () -> Unit,
    onEditProfile: () -> Unit,
    onLogout: () -> Unit
) {
    var showLogout by remember { mutableStateOf(false) }
    var aiCreditsText by remember { mutableStateOf("…") }
    val context = LocalContext.current

    LaunchedEffect(user?.id) {
        if (user == null) {
            aiCreditsText = "未登录"
            return@LaunchedEffect
        }
        try {
            val res = RetrofitClient.apiService.getAIBillingStatus()
            if (res.isSuccessful) {
                val status = res.body()
                val remainingFree = ((status?.free_limit ?: 0) - (status?.used ?: 0)).coerceAtLeast(0)
                aiCreditsText = "${(status?.credits ?: 0) + remainingFree}"
            } else {
                aiCreditsText = "获取失败"
            }
        } catch (_: Exception) {
            aiCreditsText = "获取失败"
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("我的", fontWeight = FontWeight.SemiBold) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = AppTheme.cardBackground)
            )
        },
        containerColor = AppTheme.background
    ) { padding ->
        LazyColumn(modifier = Modifier.padding(padding).fillMaxSize()) {
            item {
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.s)
                        .clickable(onClick = onEditProfile),
                    shape = AppTheme.cardShape,
                    colors = CardDefaults.cardColors(containerColor = AppTheme.cardBackground)
                ) {
                    Row(
                        modifier = Modifier.padding(AppTheme.Spacing.m),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        AsyncImage(
                            model = user?.avatar_url,
                            contentDescription = null,
                            modifier = Modifier
                                .size(76.dp)
                                .clip(AppTheme.avatarShape)
                                .background(AppTheme.tertiaryBackground)
                        )
                        Spacer(Modifier.width(AppTheme.Spacing.s))
                        Column(Modifier.weight(1f)) {
                            Text(user?.displayName ?: "用户", fontSize = AppTheme.typography.titleLarge.fontSize, fontWeight = FontWeight.SemiBold)
                            Text(user?.email.orEmpty(), color = AppTheme.secondaryText, style = AppTheme.typography.bodySmall)
                            Spacer(Modifier.height(6.dp))
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(themeColor.copy(alpha = 0.12f))
                                    .padding(horizontal = 10.dp, vertical = 5.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.AutoAwesome, contentDescription = null, tint = themeColor, modifier = Modifier.size(14.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("AI 剩余", color = themeColor, style = AppTheme.typography.labelMedium)
                                Spacer(Modifier.width(4.dp))
                                Text(aiCreditsText, color = themeColor, fontWeight = FontWeight.SemiBold, style = AppTheme.typography.labelMedium)
                            }
                        }
                        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = AppTheme.tertiaryText)
                    }
                }
            }
            item { SectionHeader("设置") }
            item { ProfileMenuItem("AI 充值", Icons.Default.CreditCard, Color(0xFFFF3B30), onRecharge) }
            item { ProfileMenuItem("好友", Icons.Default.Handshake, Color(0xFF34C759), onFriends) }
            item { ProfileMenuItem("编辑资料", Icons.Default.Edit, Color(0xFFFF9500), onEditProfile) }
            item {
                ProfileMenuItem("隐私政策", Icons.Default.Policy, Color(0xFF5856D6)) {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://message.cosmicps.com/privacy.html")))
                }
            }
            item { SectionHeader("账户") }
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.xs)
                        .clip(AppTheme.cardShape)
                        .background(AppTheme.cardBackground)
                        .clickable { showLogout = true }
                        .padding(vertical = 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text("退出登录", color = Color(0xFFFF3B30), fontWeight = FontWeight.SemiBold)
                }
            }
            item {
                Column(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text("浮生寰语", color = AppTheme.secondaryText, style = AppTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                    Text("版本 1.0.0", color = AppTheme.tertiaryText, style = AppTheme.typography.labelSmall)
                }
            }
        }
    }

    if (showLogout) {
        AlertDialog(
            onDismissRequest = { showLogout = false },
            title = { Text("退出登录") },
            text = { Text("确定要退出登录吗？") },
            confirmButton = {
                TextButton(onClick = { showLogout = false; onLogout() }) {
                    Text("退出", color = Color(0xFFFF3B30))
                }
            },
            dismissButton = { TextButton(onClick = { showLogout = false }) { Text("取消") } }
        )
    }
}

@Composable
private fun ProfileMenuItem(
    title: String,
    icon: ImageVector,
    iconTint: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = AppTheme.Spacing.m)
            .clip(RoundedCornerShape(0.dp))
            .background(AppTheme.cardBackground)
            .clickable(onClick = onClick)
            .padding(horizontal = AppTheme.Spacing.m, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = iconTint, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(12.dp))
        Text(title, modifier = Modifier.weight(1f), style = AppTheme.typography.bodyLarge)
        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = AppTheme.tertiaryText)
    }
    Divider(color = AppTheme.tertiaryBackground, modifier = Modifier.padding(start = 52.dp))
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FriendsScreen(themeColor: Color, onBack: () -> Unit) {
    val viewModel: FriendsViewModel = viewModel()
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var tab by remember { mutableStateOf(0) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("好友", fontWeight = FontWeight.SemiBold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = AppTheme.cardBackground)
            )
        },
        containerColor = AppTheme.background
    ) { padding ->
        Column(modifier = Modifier.padding(padding)) {
            Row(modifier = Modifier.fillMaxWidth().padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.xs)) {
                TabChip("好友", selected = tab == 0, themeColor = themeColor) { tab = 0 }
                Spacer(Modifier.width(8.dp))
                TabChip("请求 (${state.requests.size})", selected = tab == 1, themeColor = themeColor) { tab = 1 }
            }
            OutlinedTextField(
                value = state.searchKeyword,
                onValueChange = viewModel::search,
                placeholder = { Text("搜索用户") },
                modifier = Modifier.fillMaxWidth().padding(horizontal = AppTheme.Spacing.m, vertical = AppTheme.Spacing.xs),
                shape = AppTheme.searchShape
            )
            if (state.loading) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = themeColor)
                }
            } else if (state.searchResults.isNotEmpty()) {
                LazyColumn {
                    items(state.searchResults, key = { it.id }) { user ->
                        Row(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.Person, contentDescription = null, tint = AppTheme.secondaryText)
                            Spacer(Modifier.width(8.dp))
                            Text(user.displayName, modifier = Modifier.weight(1f))
                            TextButton(onClick = { viewModel.sendRequest(user.id) }) {
                                Text("加好友", color = themeColor)
                            }
                        }
                    }
                }
            } else if (tab == 0) {
                LazyColumn {
                    items(state.friends, key = { it.id }) { friend ->
                        Row(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            AsyncImage(
                                model = friend.avatar_url,
                                contentDescription = null,
                                modifier = Modifier.size(44.dp).clip(CircleShape)
                            )
                            Spacer(Modifier.width(12.dp))
                            Text(friend.nickname ?: friend.email ?: "用户", modifier = Modifier.weight(1f))
                        }
                    }
                }
            } else {
                LazyColumn {
                    items(state.requests, key = { it.id }) { req ->
                        Row(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(req.requester?.displayName ?: "用户", modifier = Modifier.weight(1f))
                            TextButton(onClick = { viewModel.acceptRequest(req.friend_id) }) {
                                Text("接受", color = themeColor)
                            }
                            TextButton(onClick = { viewModel.rejectRequest(req.friend_id) }) {
                                Text("拒绝", color = Color(0xFFFF3B30))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TabChip(text: String, selected: Boolean, themeColor: Color, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (selected) themeColor.copy(alpha = 0.12f) else AppTheme.tertiaryBackground)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp)
    ) {
        Text(text, color = if (selected) themeColor else AppTheme.secondaryText, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditProfileScreen(
    user: User?,
    themeColor: Color,
    onBack: () -> Unit,
    onSaved: (User) -> Unit
) {
    val viewModel: EditProfileViewModel = viewModel()
    val state by viewModel.uiState.collectAsStateWithLifecycle()

    LaunchedEffect(user) { viewModel.load(user) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("编辑资料", fontWeight = FontWeight.SemiBold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = AppTheme.cardBackground)
            )
        },
        containerColor = AppTheme.background
    ) { padding ->
        Column(modifier = Modifier.padding(padding).padding(AppTheme.Spacing.m)) {
            Card(shape = AppTheme.cardShape, colors = CardDefaults.cardColors(containerColor = AppTheme.cardBackground)) {
                Column(modifier = Modifier.padding(AppTheme.Spacing.m)) {
                    OutlinedTextField(
                        value = state.nickname,
                        onValueChange = viewModel::updateNickname,
                        label = { Text("昵称") },
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(12.dp))
                    OutlinedTextField(
                        value = state.themeColor,
                        onValueChange = viewModel::updateThemeColor,
                        label = { Text("主题色（如 #07C160）") },
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }
            Spacer(Modifier.height(20.dp))
            com.ailovers.android.ui.components.PrimaryButton(
                text = "保存",
                onClick = { viewModel.save(onSaved) },
                loading = state.loading,
                color = themeColor
            )
        }
    }
}
