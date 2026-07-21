package com.ailovers.android.ui.auth

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ailovers.android.ui.components.GlassTextField
import com.ailovers.android.ui.components.PrimaryButton
import com.ailovers.android.ui.theme.AppTheme

@Composable
fun LoginScreen(viewModel: AuthViewModel) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var nickname by remember { mutableStateOf("") }
    var verificationCode by remember { mutableStateOf("") }
    var isRegisterMode by remember { mutableStateOf(false) }
    var showPassword by remember { mutableStateOf(false) }
    var agreedPrivacy by remember { mutableStateOf(false) }
    val context = LocalContext.current

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Brush.linearGradient(AppTheme.loginGradient))
    ) {
        Box(
            modifier = Modifier
                .size(440.dp)
                .offset(x = (-120).dp, y = (-180).dp)
                .blur(60.dp)
                .background(AppTheme.loginGlow1, CircleShape)
        )
        Box(
            modifier = Modifier
                .size(360.dp)
                .align(Alignment.BottomEnd)
                .offset(x = 40.dp, y = 80.dp)
                .blur(50.dp)
                .background(AppTheme.loginGlow2, CircleShape)
        )

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = AppTheme.Spacing.l, vertical = AppTheme.Spacing.xl),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(modifier = Modifier.height(40.dp))
            Box(
                modifier = Modifier
                    .size(88.dp)
                    .shadow(16.dp, CircleShape, ambientColor = AppTheme.accentGreen.copy(0.4f))
                    .clip(CircleShape)
                    .background(Brush.linearGradient(AppTheme.logoGradient)),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Default.Favorite, contentDescription = null, tint = Color.White, modifier = Modifier.size(42.dp))
            }
            Spacer(modifier = Modifier.height(20.dp))
            Text("浮生寰语", color = Color.White, fontSize = 30.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
            Text(
                if (isRegisterMode) "创建新账户" else "欢迎回来",
                color = Color.White.copy(alpha = 0.72f),
                style = AppTheme.typography.bodySmall
            )
            Spacer(modifier = Modifier.height(AppTheme.Spacing.xl))

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(AppTheme.Radius.l))
                    .background(Color.White.copy(alpha = 0.08f))
                    .padding(AppTheme.Spacing.l),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                GlassTextField(value = email, onValueChange = { email = it }, label = "邮箱")
                Spacer(modifier = Modifier.height(AppTheme.Spacing.s))
                if (isRegisterMode) {
                    GlassTextField(value = nickname, onValueChange = { nickname = it }, label = "昵称（可选）")
                    Spacer(modifier = Modifier.height(AppTheme.Spacing.s))
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        GlassTextField(
                            value = verificationCode,
                            onValueChange = { verificationCode = it },
                            label = "验证码",
                            modifier = Modifier.weight(1f)
                        )
                        TextButton(
                            enabled = state.codeCountdown == 0 && email.isNotBlank(),
                            onClick = { viewModel.sendVerificationCode(email) }
                        ) {
                            Text(
                                if (state.codeCountdown > 0) "${state.codeCountdown}s" else "发送",
                                color = AppTheme.accentGreen
                            )
                        }
                    }
                    state.devCode?.let {
                        Text("开发验证码: $it", color = Color(0xFFFFD60A).copy(alpha = 0.85f), style = AppTheme.typography.labelMedium)
                    }
                    Spacer(modifier = Modifier.height(AppTheme.Spacing.s))
                }
                GlassTextField(
                    value = password,
                    onValueChange = { password = it },
                    label = "密码",
                    visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                    trailingIcon = {
                        IconButton(onClick = { showPassword = !showPassword }) {
                            Icon(
                                if (showPassword) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                                contentDescription = null,
                                tint = AppTheme.secondaryText
                            )
                        }
                    }
                )
                Spacer(modifier = Modifier.height(AppTheme.Spacing.m))

                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Checkbox(
                        checked = agreedPrivacy,
                        onCheckedChange = { agreedPrivacy = it },
                        colors = CheckboxDefaults.colors(checkedColor = AppTheme.accentGreen)
                    )
                    Text("我已阅读并同意", color = Color.White.copy(alpha = 0.85f), style = AppTheme.typography.labelLarge)
                    TextButton(onClick = {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://message.cosmicps.com/privacy.html")))
                    }) {
                        Text("隐私政策", color = AppTheme.accentGreen)
                    }
                }

                state.errorMessage?.let {
                    Text(it, color = AppTheme.errorText, modifier = Modifier.padding(vertical = AppTheme.Spacing.xs))
                }

                PrimaryButton(
                    text = if (isRegisterMode) "注册" else "登录",
                    onClick = {
                        if (isRegisterMode) {
                            viewModel.register(email, password, nickname, verificationCode)
                        } else {
                            viewModel.login(email, password)
                        }
                    },
                    enabled = agreedPrivacy && email.isNotBlank() && password.length >= 6 &&
                        (!isRegisterMode || verificationCode.isNotBlank()),
                    loading = state.isLoading,
                    color = AppTheme.accentGreen
                )
            }

            TextButton(onClick = { isRegisterMode = !isRegisterMode }) {
                Text(
                    if (isRegisterMode) "已有账号？去登录" else "没有账号？去注册",
                    color = Color.White.copy(alpha = 0.9f)
                )
            }
        }
    }
}
