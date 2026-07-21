package com.ailovers.android.wxapi

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import com.ailovers.android.payment.PaymentManager
import com.tencent.mm.opensdk.constants.ConstantsAPI
import com.tencent.mm.opensdk.modelbase.BaseReq
import com.tencent.mm.opensdk.modelbase.BaseResp
import com.tencent.mm.opensdk.openapi.IWXAPI
import com.tencent.mm.opensdk.openapi.IWXAPIEventHandler
import com.tencent.mm.opensdk.openapi.WXAPIFactory

class WXPayEntryActivity : Activity(), IWXAPIEventHandler {
    private lateinit var api: IWXAPI

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        api = WXAPIFactory.createWXAPI(this, PaymentManager.wechatAppId, false)
        api.handleIntent(intent, this)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        api.handleIntent(intent, this)
    }

    override fun onReq(req: BaseReq?) {}

    override fun onResp(resp: BaseResp?) {
        if (resp?.type == ConstantsAPI.COMMAND_PAY_BY_WX) {
            sendBroadcast(Intent(ACTION_WECHAT_PAY_RESULT).putExtra("errCode", resp.errCode))
        }
        finish()
    }

    companion object {
        const val ACTION_WECHAT_PAY_RESULT = "com.ailovers.android.WECHAT_PAY_RESULT"
    }
}
