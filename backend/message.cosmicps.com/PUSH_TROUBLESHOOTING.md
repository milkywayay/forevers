# 后台/未打开时收不到消息弹窗 — 排查说明

要像微信一样在** App 在后台或完全未打开**时也能收到系统通知弹窗，必须走 **APNs（苹果推送）**，只靠 Socket 做不到。

---

## 模拟器与真机互发：后台有消息、到真机就没有了

**现象**：模拟器和真机互发消息时，在后台时有消息（或模拟器上能看到），但到真机就没有了。

**原因分两种：**

1. **真机在后台时根本没收到推送**
   - **iOS 模拟器不支持 APNs**，无法在模拟器上收到系统级推送。若“接收方”是模拟器，不会弹通知。
   - 若“接收方”是真机且 App 在后台：必须靠 **APNs** 才能弹窗。若服务端未配置 APNs、或真机未上报 device token，就不会发推送，真机在后台就收不到。
   - **处理**：按下面第 1～6 步配置服务端 APNs、数据库字段，并在真机上打开 App、允许通知，让真机上报 device token。

2. **真机收到推送或从后台切回前台后，会话/聊天里看不到新消息**
   - 后台时 Socket 会断，新消息不会通过 Socket 推过来；若没收到 APNs 或用户没点通知，列表/聊天不会自动更新。
   - **处理**：客户端已在「从后台回到前台」时自动刷新会话列表和当前聊天消息（`AppDidBecomeActive`），重新拉服务端数据。请确保使用最新版 App；若仍不刷新，检查是否在登录态下触发了 `scenePhase == .active`。

---

## 1. 服务器必须配置 APNs 环境变量

在服务器项目目录的 **`.env`** 里增加（值按你的 Apple 开发者账号和 App 填写）：

```bash
# 与 Xcode 里 App 的 Bundle ID 完全一致，例如 com.xxx.AILovers
APNS_BUNDLE_ID=你的BundleId

# 在 Apple Developer -> Certificates, Identifiers & Profiles -> Keys 里创建的 Key 的 ID
APNS_KEY_ID=XXXXXXXXXX

# Team ID（Apple Developer 账号页或 Membership 里）
APNS_TEAM_ID=XXXXXXXXXX

# 该 Key 下载的 .p8 文件内容做 base64 后的字符串（一行）
# 本地执行: base64 -i AuthKey_xxxxx.p8 | tr -d '\n' 然后填到这里
APNS_P8_BASE64=一串base64

# 开发/TestFlight 用 false，上架 App Store 后用 true
APNS_PRODUCTION=false
```

**少配或配错任一都会导致不发送推送**，后端日志里会出现 `apns_not_configured` 或具体错误。

## 2. 数据库要有推送字段

在服务器上执行一次：

```bash
cd /www/wwwroot/message.cosmicps.com
node scripts/add_apns_device_token_column.js
```

确认 `users` 表存在 `apns_device_token` 列。

## 3. 接收方设备必须上报过 device token

- 接收消息的那台设备要**至少打开过一次 App 并登录**。
- 系统弹窗要**允许通知**（设置 -> 你的 App -> 通知 -> 允许通知）。
- 这样 App 会向服务器上报 `apns_device_token`；没上报则后端日志会看到 `no_device_token`。

## 4. 在服务器上做一次推送配置检查

部署后 SSH 到服务器执行：

```bash
cd /www/wwwroot/message.cosmicps.com
node scripts/check_push_setup.js
```

会输出：APNs 是否已配置、`users.apns_device_token` 是否存在、以及最近用户是否有 device token。

## 5. 看发消息时的后端日志

发一条消息后，在服务器上：

```bash
cd /www/wwwroot/message.cosmicps.com
tail -100 nohup.out
```

关注是否出现：

- `📡 [APNs] 未发送: 未配置 ...` → 按第 1 步补全并核对 `.env`。
- `📡 [APNs] 未发送: 接收方未上报 device token` → 接收方设备打开 App、允许通知并重新登录一次。
- `📡 [APNs] 发送失败: [...]` → 多为 P8/Key/Team/Bundle ID 配错，或 **APNS_PRODUCTION** 与当前安装包不一致（开发包用 `false`，上架包用 `true`）。
- `📡 [APNs] 已发送:` → 推送已发出，若仍无弹窗，多半是系统/用户关闭了该 App 通知或勿扰等。

## 6. iOS 端确认

- Xcode 里 Target -> Signing & Capabilities 已添加 **Push Notifications**。
- 真机或 TestFlight 安装的包，与服务器上的 **APNS_PRODUCTION** 一致（开发/TestFlight = false，商店包 = true）。

按以上顺序排查后，再发消息看 `nohup.out` 里具体是哪一步未通过即可定位问题。
