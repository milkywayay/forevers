# 微信 / 支付宝 App 支付接入说明

浮生寰语 iOS、Android 与后端已打通「创建订单 → 调起支付 → 异步回调 → 轮询确认 → 发放 AI 次数」流程。上线前需完成商户配置与真机联调。

## 1. 后端环境变量

在服务器 `/www/wwwroot/message.cosmicps.com/.env` 中补充（参考 `env.example`）：

```bash
# 商品（product_id 与客户端一致）
PAYMENT_PRODUCTS_JSON={"credits100":{"title":"AI 聊天 100 次","credits":100,"price_cny":9.9},"credits1000":{"title":"AI 聊天 1000 次","credits":1000,"price_cny":79.9}}
PAYMENT_NOTIFY_BASE_URL=https://message.cosmicps.com

# 微信支付 API v3（App 支付）
WECHAT_PAY_APP_ID=wxXXXXXXXX
WECHAT_PAY_MCH_ID=XXXXXXXX
WECHAT_PAY_API_V3_KEY=32位APIv3密钥
WECHAT_PAY_SERIAL_NO=商户API证书序列号
WECHAT_PAY_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----"

# 支付宝 App 支付
ALIPAY_APP_ID=20XXXXXXXX
ALIPAY_PRIVATE_KEY="-----BEGIN RSA PRIVATE KEY-----\n...\n-----END RSA PRIVATE KEY-----"
ALIPAY_PUBLIC_KEY="-----BEGIN PUBLIC KEY-----\n...\n-----END PUBLIC KEY-----"
```

配置后重启：

```bash
ssh root@82.156.87.57 "cd /www/wwwroot/message.cosmicps.com && bash start.sh"
```

`payment_orders` 表会在服务启动时由 `initDatabase` 自动创建。

## 2. API 一览

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/payment/products` | 套餐列表 + 渠道是否可用（需登录） |
| POST | `/api/payment/create` | body: `{ product_id, channel: "wechat"\|"alipay", platform: "ios"\|"android" }` |
| GET | `/api/payment/orders/:orderNo` | 轮询订单状态 |
| POST | `/api/payment/wechat/notify` | 微信支付回调 |
| POST | `/api/payment/alipay/notify` | 支付宝回调 |

支付成功后写入 `payment_orders` 并增加 `user_ai_credits`。

## 3. iOS

### 3.1 集成 SDK（需手动）

1. 下载 [WechatOpenSDK](https://developers.weixin.qq.com/doc/oplatform/Mobile_App/Access_Guide/iOS.html) 并加入 Xcode Target。
2. 下载 [AlipaySDK-iOS](https://opendocs.alipay.com/open/02no45) 并加入 Target。
3. `Info.plist` 已配置 `weixin` / `alipay` 查询 scheme；微信还需增加 URL Scheme：`wx{WECHAT_PAY_APP_ID}`。
4. 支付宝回调 scheme 使用 `forevers`（见 `AILoversApp.swift`）。

代码入口：

- 充值页：`AI-lovers/Views/AIRechargeView.swift`
- 桥接：`Utils/WeChatPayBridge.swift`、`Utils/AlipayBridge.swift`
- 轮询：`Utils/PaymentCoordinator.swift`

未链接 SDK 时，充值页仍可使用 Apple IAP；微信/支付宝按钮在 `channels` 为 false 时隐藏。

### 3.2 App Store 说明

数字内容在 App Store 分发时，通常需使用 IAP。微信/支付宝适合国内独立分发或企业包场景，提审前请自行评估合规策略。

## 4. Android

Gradle 已引入：

- `com.tencent.mm.opensdk:wechat-sdk-android`
- `com.alipay.sdk:alipaysdk-android`

关键文件：

- `payment/PaymentManager.kt` — 调起支付
- `wxapi/WXPayEntryActivity.kt` — 微信回调（包名须为 `{applicationId}.wxapi`）
- `ui/profile/AIRechargeScreen.kt` — 充值 UI
- `ProfileScreen.kt` — 「AI 充值」入口

`AndroidManifest.xml` 已声明 `queries` 与 `WXPayEntryActivity`。

## 5. 联调步骤

1. 登录 App，进入「我的 → AI 充值」。
2. 选择套餐，点「微信支付」或「支付宝」。
3. 完成支付后 App 轮询订单；状态为 `paid` 即到账。
4. 可在管理后台或 `GET /api/ai/credits` 核对次数。

## 6. 生产注意事项

- `wechatPay.js` 中微信回调验签为简化实现，上线前应补全平台证书验签。
- 回调 URL 须公网可达：`https://message.cosmicps.com/api/payment/wechat/notify` 与 `.../alipay/notify`。
- 微信商户平台、支付宝开放平台需配置 App 包名 / Bundle ID 与签名。
