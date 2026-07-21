package com.ailovers.android.payment

import android.app.Activity
import com.alipay.sdk.app.PayTask
import com.ailovers.android.data.model.WeChatAppPayParams
import com.tencent.mm.opensdk.modelpay.PayReq
import com.tencent.mm.opensdk.openapi.IWXAPI
import com.tencent.mm.opensdk.openapi.WXAPIFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

object PaymentManager {
    var wechatAppId: String = ""
    private var wxApi: IWXAPI? = null

    fun initWeChat(activity: Activity, appId: String) {
        wechatAppId = appId
        if (appId.isBlank()) return
        wxApi = WXAPIFactory.createWXAPI(activity, appId, true)
        wxApi?.registerApp(appId)
    }

    fun payWeChat(params: WeChatAppPayParams): Boolean {
        val api = wxApi ?: return false
        val req = PayReq().apply {
            appId = params.appid
            partnerId = params.partnerid
            prepayId = params.prepayid
            packageValue = params.packageValue
            nonceStr = params.noncestr
            timeStamp = params.timestamp
            sign = params.sign
        }
        return api.sendReq(req)
    }

    suspend fun payAlipay(activity: Activity, orderString: String): Map<String, String> {
        return withContext(Dispatchers.IO) {
            val task = PayTask(activity)
            @Suppress("DEPRECATION")
            task.payV2(orderString, true)
        }
    }
}
