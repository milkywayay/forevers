# 浮生寰语 / VanishWord — HarmonyOS NEXT

纯血鸿蒙客户端（ArkTS / Stage 模型），对接生产 API：`https://message.cosmicps.com/api`。

**BundleName：** `com.milkyway.forevers.harmony`

---

## 你现在需要做的事（约 20–40 分钟，需人工登录华为账号）

本地代码、网络层、四大 Tab、统一底栏图标都已就绪；**只有「调试签名」和「模拟器镜像」必须你在本机用华为账号完成**——这两样无法代你登录生成。

### 官网入口

| 用途 | 网址 |
|------|------|
| 华为开发者联盟（注册/登录） | https://developer.huawei.com/consumer/cn/ |
| 实名认证（个人开发者） | https://developer.huawei.com/consumer/cn/doc/start/registration-and-verification-0000001053628148 |
| AppGallery Connect（应用管理，可选） | https://developer.huawei.com/consumer/cn/service/josp/agc/index.html |
| DevEco Studio 下载 | https://developer.huawei.com/consumer/cn/deveco-studio/ |
| 签名与调试说明 | https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-signing |
| 模拟器使用说明 | https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-guidelines |
| HarmonyOS 应用开发入门 | https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/start-overview |

本机已安装：`/Applications/DevEco-Studio.app`（SDK API 24 / 6.1.1）。

---

### 步骤 1：登录华为账号

1. 打开 [开发者联盟](https://developer.huawei.com/consumer/cn/) 注册并登录。
2. 完成**个人实名认证**（未实名通常无法自动签发调试证书）。
3. 打开 DevEco Studio → 右上角头像 / **File → Settings → Accounts**（或 **Huawei**）→ 用同一账号登录。

### 步骤 2：打开工程并自动签名

1. DevEco：**File → Open** → 选择本仓库目录  
   `AI-lovers-full/AI-lovers-harmony`
2. **File → Project Structure… → Project → Signing Configs**
3. 勾选 **Automatically generate signature**（自动生成签名）
4. 设备类型选 **Phone**，确认 bundleName 为 `com.milkyway.forevers.harmony`
5. **Apply → OK**  
   DevEco 会写入 `.p12` / `.cer` / `.p7b`，并改写 `build-profile.json5` 的 `signingConfigs`（密码字段已加密，**不要提交到 git**）

官方文档：[配置签名信息](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-signing)

### 步骤 3：下载并启动 Phone 模拟器

1. DevEco 菜单 **Tools → Device Manager**（设备管理器）
2. 在 **Emulator** 页下载 **Phone / HarmonyOS 6.1.1(24)**（镜像很大，需稳定网络与磁盘空间）
3. 下载完成后点击启动模拟器

命令行备选（同样很大）：

```bash
/Applications/DevEco-Studio.app/Contents/tools/emulator/Emulator \
  -install -deviceType Phone -osVersion "HarmonyOS 6.1.1(24)" -force
```

官方文档：[使用模拟器](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-guidelines)

### 步骤 4：运行 App

1. 顶部设备下拉选刚启动的 Phone 模拟器（或已连接的鸿蒙真机）
2. 点绿色 **Run**（或 **Build → Build Hap(s)/APP(s) → Build Hap(s)**）
3. 成功时产物应为 `entry/build/default/outputs/default/entry-default-signed.hap`  
   （当前仓库里若只有 `entry-default-unsigned.hap`，说明签名尚未生效）

### 步骤 5：做完后告诉我一声

你完成签名 + 模拟器能 Run 之后回复「鸿蒙能跑了」，我会继续把 iOS 已有能力往鸿蒙对齐（动态隐私筛选、通知、个人页等）。

---

## 命令行构建（签名配好之后）

```bash
cd AI-lovers-harmony
./scripts/build-debug.sh
```

若已把证书拷到 `.signing/material/`：

```bash
cp scripts/signing.env.example .signing/signing.env
# 编辑 .signing/signing.env 填密码
./scripts/apply-local-signing.sh
./scripts/build-debug.sh
```

`.signing/`、证书、密码均已 gitignore，不要提交。

## 结构

```
entry/src/main/ets/
  common/ network/ model/ repository/ viewmodel/
  pages/  components/ entryability/
```

## 说明

- 支付 SDK / Push Kit 凭据未配置时，充值页仅创建服务端订单用于联调。
- 实时通道见 `SocketClient.ets`。
- 底栏图标已与 iOS/Android 统一（`resources/base/media/tab_*.png`）。
