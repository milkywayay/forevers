package com.ailovers.android.ui.profile

import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.ailovers.android.data.api.RetrofitClient
import com.ailovers.android.data.model.CreatePaymentRequest
import com.ailovers.android.data.model.PaymentChannels
import com.ailovers.android.data.model.PaymentProduct
import com.ailovers.android.payment.PaymentManager
import com.ailovers.android.ui.theme.AppTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

data class RechargeUiState(
    val loading: Boolean = false,
    val products: List<PaymentProduct> = emptyList(),
    val channels: PaymentChannels = PaymentChannels(false, false),
    val paying: String? = null,
    val error: String? = null
)

class AIRechargeViewModel : ViewModel() {
    private val api = RetrofitClient.apiService
    private val _state = kotlinx.coroutines.flow.MutableStateFlow(RechargeUiState(loading = true))
    val state = _state

    init { load() }

    fun load() {
        viewModelScope.launch {
            _state.value = _state.value.copy(loading = true, error = null)
            val res = api.getPaymentProducts()
            if (res.isSuccessful) {
                val body = res.body()
                _state.value = _state.value.copy(
                    loading = false,
                    products = body?.products.orEmpty(),
                    channels = body?.channels ?: PaymentChannels(false, false)
                )
            } else {
                _state.value = _state.value.copy(loading = false, error = "加载失败")
            }
        }
    }

    suspend fun createAndPay(
        activity: android.app.Activity,
        productId: String,
        channel: String
    ): Pair<Boolean, String> {
        _state.value = _state.value.copy(paying = "$channel|$productId")
        try {
            val res = api.createPaymentOrder(CreatePaymentRequest(productId, channel, "android"))
            if (!res.isSuccessful) return false to (res.errorBody()?.string() ?: "下单失败")
            val body = res.body() ?: return false to "下单失败"
            if (channel == "wechat") {
                val wx = body.wechat ?: return false to "微信参数缺失"
                PaymentManager.initWeChat(activity, wx.appid)
                if (!PaymentManager.payWeChat(wx)) return false to "无法调起微信支付"
            } else {
                val ali = body.alipay ?: return false to "支付宝参数缺失"
                val result = PaymentManager.payAlipay(activity, ali.order_string)
                val status = result["resultStatus"]
                if (status != "9000") return false to "支付宝支付未完成"
            }
            repeat(12) {
                delay(2000)
                val q = api.getPaymentOrder(body.order_no)
                if (q.isSuccessful && q.body()?.order?.status == "paid") {
                    val credits = q.body()?.credits ?: 0
                    return true to "支付成功，当前剩余 $credits 次"
                }
            }
            return false to "支付处理中，请稍后刷新"
        } finally {
            _state.value = _state.value.copy(paying = null)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AIRechargeScreen(themeColor: Color, onBack: () -> Unit) {
    val viewModel: AIRechargeViewModel = viewModel()
    val state = viewModel.state.collectAsStateWithLifecycleCompat()
    val context = LocalContext.current
    val activity = context as? android.app.Activity
    val scope = rememberCoroutineScope()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("AI 充值", fontWeight = FontWeight.SemiBold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.Filled.ArrowBack, contentDescription = "返回")
                    }
                }
            )
        },
        containerColor = AppTheme.background
    ) { padding ->
        when {
            state.loading -> {
                Column(Modifier.fillMaxSize().padding(padding), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                    CircularProgressIndicator(color = themeColor)
                }
            }
            state.products.isEmpty() -> {
                Column(Modifier.fillMaxSize().padding(padding), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                    Text(state.error ?: "暂无可用套餐，请确认后端已配置支付")
                }
            }
            else -> {
                LazyColumn(Modifier.padding(padding).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    item {
                        Text("购买后自动发放 AI 聊天次数", color = AppTheme.secondaryText)
                    }
                    items(state.products, key = { it.product_id }) { product ->
                        Card(
                            shape = AppTheme.cardShape,
                            colors = CardDefaults.cardColors(containerColor = AppTheme.cardBackground),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(Modifier.padding(16.dp)) {
                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text(product.title, fontWeight = FontWeight.Bold, style = AppTheme.typography.titleMedium)
                                    Text(String.format("¥%.2f", product.price_cny), color = AppTheme.secondaryText)
                                }
                                Text("${product.credits} 次", color = AppTheme.secondaryText, style = AppTheme.typography.bodySmall)
                                Spacer(Modifier.height(12.dp))
                                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    if (state.channels.wechat) {
                                        Button(
                                            onClick = {
                                                if (activity == null) return@Button
                                                scope.launch {
                                                    val (_, msg) = viewModel.createAndPay(activity, product.product_id, "wechat")
                                                    Toast.makeText(context, msg, Toast.LENGTH_LONG).show()
                                                }
                                            },
                                            enabled = state.paying == null,
                                            modifier = Modifier.weight(1f),
                                            colors = ButtonDefaults.buttonColors(containerColor = AppTheme.wechatGreen),
                                            shape = AppTheme.buttonShape
                                        ) { Text("微信支付") }
                                    }
                                    if (state.channels.alipay) {
                                        OutlinedButton(
                                            onClick = {
                                                if (activity == null) return@OutlinedButton
                                                scope.launch {
                                                    val (_, msg) = viewModel.createAndPay(activity, product.product_id, "alipay")
                                                    Toast.makeText(context, msg, Toast.LENGTH_LONG).show()
                                                }
                                            },
                                            enabled = state.paying == null,
                                            modifier = Modifier.weight(1f),
                                            shape = AppTheme.buttonShape
                                        ) { Text("支付宝") }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun <T> kotlinx.coroutines.flow.StateFlow<T>.collectAsStateWithLifecycleCompat(): T {
    val initial = value
    val state = remember { mutableStateOf(initial) }
    LaunchedEffect(this) {
        collect { state.value = it }
    }
    return state.value
}
