### 文档说明

- **文档名称**：浮生系列 iOS 应用技术文档（总）  
- **覆盖范围（3 个 iOS 应用）**：  
  - `AI-lovers`（主应用，统一账号 & 多应用入口）  
  - `RuanZhuAssistant`（浮生寰代助手）  
  - `Membership`（会员/商家管理应用）

---

## 一、整体架构概览

- **统一账号体系**
  - 三个 App 通过统一后端账号体系打通：核心账号在后端服务维护（`message.cosmicps.com` 等）。
  - 主应用 `AI-lovers` 作为统一入口，通过 URL Scheme 与其他 App（如浮生寰员/浮生寰代等）进行授权联动。

- **统一后端与网络配置**
  - 后端基础配置集中在主应用 `AI-lovers` 的 `APIConfig` 中：
    - 生产 API：`https://message.cosmicps.com/api`
    - 生产 Socket：`https://message.cosmicps.com`
    - 开发模式支持通过 SSH 隧道连接本地端口：
      - `devBaseURL = http://localhost:3000/api`
      - `devSocketURL = http://localhost:3000`
    - 通过 `UserDefaults.standard.bool(forKey: "use_ssh_tunnel")` 切换是否走隧道。

- **统一技术栈**
  - 全部采用 **Swift + SwiftUI**。
  - 状态管理主要依赖：
    - `@StateObject` / `@EnvironmentObject` 注入 ViewModel。
    - ViewModel 负责业务逻辑与网络请求（如 `AuthViewModel`, `ChatListViewModel`, `NotificationsViewModel` 等）。
  - 网络层使用 `URLSession`/自定义 `APIService`（见 `AI-lovers/Services`），即时通讯通过 `SocketService`。

---

## 二、AI-lovers（主应用）

### 2.1 启动与根视图结构

- 入口文件：`AILoversApp.swift`

```markdown
@main
struct AILoversApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var languageSettings = AppLanguageSettings()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showMemAuthSheet = false
    @State private var showRuanzhuAuthSheet = false
    ...
}
```

- **根路由逻辑**
  - 若 `authViewModel.isAuthenticated == true`：
    - 显示 `MainTabView()`，作为主功能 Tab 容器（聊天、Moment、通知、个人中心等）。
  - 否则：
    - 显示 `LoginView()` 执行登录。

- **应用生命周期集成**
  - `onChange(of: scenePhase)`：
    - App 激活时，如用户已登录：
      - 调用 `PushTokenManager.shared.syncToServerIfPossible()` 同步推送 Token。
      - 发送通知 `AppDidBecomeActive` 通知会话/消息刷新，防止后台漏收 Socket 时前台列表不更新。

### 2.2 语言与国际化

- 使用 `AppLanguageSettings` 管理当前语言：
  - 使用 `.environmentObject(languageSettings)` 将语言设置注入整个视图树。
  - 使用 `.environment(\.locale, languageSettings.current.locale)` 驱动 SwiftUI 本地化。
  - 通过 `.id(languageSettings.current.rawValue)` 强制视图在语言切换时刷新。

### 2.3 外部授权与多 App 联动

- `AILoversApp` 中定义了两个 Sheet：
  - `MemAuthView()`：用于与 Membership/浮生寰员相关授权。
  - `FushengAuthView(callbackScheme: "ruanzhu", appDisplayName: "浮生寰代")`：
    - 用于与 `RuanZhuAssistant` / 浮生寰代应用链接。
- URL Scheme 处理：

```markdown
.onOpenURL { url in
    if url.scheme == "forevers", url.host == "auth" {
        if url.query?.contains("callback=mem") == true {
            showMemAuthSheet = true
        } else if url.query?.contains("callback=ruanzhu") == true {
            showRuanzhuAuthSheet = true
        }
    }
}
```

- **说明**：  
  - `forevers://auth?...` 为统一账号回调 Scheme。  
  - 通过 `callback=mem` / `callback=ruanzhu` 区分跳转目标 Sheet，实现一号多应用的授权透传。

### 2.4 网络层与配置

- 核心配置文件：`APIConfig.swift`
  - 统一管理：
    - 生产/开发 Base URL；
    - Socket URL；
    - SSH 隧道命令生成（`buildSSHCommand`, `buildSSHTunnelCommand`）。
  - 通过条件编译 `#if DEBUG` 控制开发环境与生产环境切换逻辑。

- 核心服务类（示例）：
  - `APIService.swift`：基础 REST 调用，封装 GET/POST、错误解析（`APIError`）。
  - 扩展文件：
    - `APIService+Push.swift`：推送相关接口。
    - `APIService+IAP.swift`：内购相关接口。
    - `APIService+Moments.swift`：动态圈/Moments 相关接口。
    - `APIService+Notifications.swift`：通知与未读数。
    - `APIService+AIBilling.swift`：AI 计费等。
  - 实时服务：
    - `SocketService.swift`：与后端长连接（聊天、通知）交互。
  - 本地辅助服务：
    - `ImageCacheService.swift`：图片缓存。
    - `LocalDataCache.swift`：本地数据缓存。
    - `PushTokenManager.swift`：推送 Token 管理。
    - `LocationManager.swift`：位置信息采集（若有）。

### 2.5 数据模型与视图模型

- **数据模型（Models）**：
  - `User`, `VirtualCharacter`, `ChatSession`, `Message`
  - `Moment`, `AppNotification`, `AIBilling`, `IAPModels`, `APIError` 等。
  - `DecodingHelpers` 用于统一 JSON 解码细节（日期、默认值等）。

- **视图模型（ViewModels）**：
  - `AuthViewModel`：注册、登录、token 管理。
  - `ChatListViewModel`, `ChatDetailViewModel`：会话列表与会话详情。
  - `FriendsViewModel`：好友/关注关系。
  - `MomentsViewModel`：动态列表、点赞、评论。
  - `NotificationsViewModel`：通知流与未读数。
  - `VirtualCharacterViewModel`：虚拟人格/AI 角色管理。
  - `AccountManager`, `CurrentUserManager`, `CurrentSessionManager`：当前用户、会话管理。

### 2.6 UI 层与导航

- **根 Tab 结构**：`MainTabView`
  - Tab 项典型包括：聊天列表、动态/Moments、通知、我的。
- **主要页面组件（Views）**：
  - 认证相关：`LoginView`, `ForgotPasswordView`, `MemAuthView`, `FushengAuthView`。
  - 聊天场景：`ChatListView`, `ChatDetailView`, `ChatUserInfoView`, `ChatMediaPreviewView`, `CreateGroupView`, `CreateAIContinueSessionView`。
  - 社交圈：`MomentsView`, `MomentsListView`, `MyMomentsHubView`, `MomentLikesView`。
  - 通知与设置：`NotificationsView`, `NotificationSettingsView`, `AccountManagementView`, `ProfileView`。
  - 通用组件：`AdaptiveRemoteImage`, `SecureAsyncImage`, `ZoomableImageView`, `CameraPicker`, `VideoPicker`, `VideoPlayerComponent` 等。
- **UI 主题**：`AppTheme.swift` 提供颜色、字体、暗色/浅色模式等统一样式。

---

## 三、RuanZhuAssistant（浮生寰代助手）

### 3.1 入口与核心职责

- 入口：`RuanZhuAssistantApp.swift`

```markdown
@main
struct RuanZhuAssistantApp: App {
    @StateObject private var auth = RuanZhuAuthViewModel()

    init() {
        NSLog("🚀 [App] 浮生寰代 启动")
        AuthLogger.log("========== App 启动 ==========")
        AuthLogger.log("首次读取后端地址: \(AppConfig.backendBaseURL.absoluteString)")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(auth)
                .onOpenURL { url in
                    handleAuthCallback(url: url)
                }
        }
    }
}
```

- **角色定位**：
  - 面向代理/运营人员的工作台应用。
  - 和主应用共享统一账号/授权体系（通过 token 互信）。

### 3.2 授权回调与统一账号

- `handleAuthCallback(url:)`：

```markdown
guard url.scheme == "ruanzhu", url.host == "auth" else { return }
let comp = URLComponents(url: url, resolvingAgainstBaseURL: false)
guard let token = comp?.queryItems?.first(where: { $0.name == "token" })?.value?.removingPercentEncoding, !token.isEmpty else { return }
Task { await auth.loginFusheng(token: token) }
```

- **说明**：
  - Scheme：`ruanzhu://auth?token=xxx`
  - 来自统一的浮生授权中心（例如由 `AI-lovers` 调起网页/App 完成授权后回跳）。
  - 拿到 `token` 后交给 `RuanZhuAuthViewModel` 进行登录流程。

### 3.3 主要模块（示例）

- `AppConfig.swift`：与主后端地址对齐的配置。
- `RuanZhuAuthViewModel`：登录状态、token 管理。
- `HomeView`, `MySubmissionsView`, `AgencyFormView`, `SettingsView`, `PrivacyPolicyView`, `ExampleDocuments` 等：
  - `HomeView`：整体概览、常用入口。
  - `MySubmissionsView`：查看/管理已提交材料。
  - `AgencyFormView`：代理申请/审核表单。
  - `SettingsView`：设置界面。
  - `PrivacyPolicyView`：隐私协议展示。
  - `ExampleDocuments`：示例文档展示。

---

## 四、Membership（会员/商家应用）

### 4.1 入口与职责

- 入口：`MembershipApp.swift`

```markdown
@main
struct MembershipApp: App {
    @StateObject private var auth = AuthViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(auth)
        }
    }
}
```

- **应用定位**：
  - 面向会员/商户的管理端或权益管理 App。
  - 和主应用在账号、会员信息、交易记录等方面联动。

### 4.2 主要结构（示例）

- `MembershipApp.swift`：App 入口。
- `ContentView.swift` / `Views/MainView.swift` / `Views/MainTabsView.swift`：
  - 根容器视图与 Tab 布局。
- 认证与用户：
  - `ViewModels/AuthViewModel.swift`：登录、注册、会话状态。
  - `Views/LoginView.swift`、`Views/MyInfoView.swift`：登录界面及个人信息页。
- 商家/门店：
  - `Models/Merchant.swift`, `mem/mem/Models/Merchant.swift`：商户数据结构。
  - `Views/StoreDetailView.swift`, `Views/MemberDetailView.swift`：门店、会员详情页。
- 网络层：
  - `APIConfig.swift`：与 Membership 后端服务对应的配置。
  - `MembershipAPIService.swift`：封装会员相关 API 请求。
- UI 主题：
  - `mem/mem/UI/AppTheme.swift`：颜色、字体等主题设置。

---

## 五、环境与部署配置

### 5.1 环境区分

- **开发环境**
  - 通过 SSH 隧道访问后端：
    - 示例命令（见 `APIConfig.buildSSHTunnelCommand`）：
      - `ssh -L 3000:127.0.0.1:3001 root@101.42.255.122 -o StrictHostKeyChecking=no -o ConnectTimeout=30 -N`
  - App 内设置：
    - `UserDefaults.standard.set(true, forKey: "use_ssh_tunnel")` 可强制走 `devBaseURL` 与 `devSocketURL`。

- **生产环境**
  - 直接访问 HTTPS 接口：
    - `baseURL = "https://message.cosmicps.com/api"`
    - `socketURL = "https://message.cosmicps.com"`

### 5.2 关键配置项一览（以 AI-lovers 为例）

- `APIConfig.sshHost`, `sshUser`, `sshPort`, `sshPath`：后端服务器信息。
- `APIConfig.baseURL` / `socketURL`：生产 API/Socket。
- `APIConfig.devBaseURL` / `devSocketURL`：本地开发。
- `APIConfig.buildSSHCommand()` / `buildSSHTunnelCommand()`：文档用命令拼装。

---

## 六、后端技术栈概览

### 6.1 技术选型

- **语言与框架**
  - **Python 3**
  - **FastAPI**：主 Web 框架，负责 REST API、静态页面与 H5 应用路由。
  - **Uvicorn[standard]**：ASGI 服务器，用于生产/开发环境运行 FastAPI。

- **数据持久化**
  - **SQLAlchemy 2.x**：ORM 层，统一管理模型和数据库迁移逻辑。
  - **MySQL**（通过 `PyMySQL` 连接）：
    - 生产环境主数据库。
    - 代码中对 `submissions.type` 等列有自动迁移（扩展 ENUM）逻辑。
  - **SQLite**：
    - 本地/轻量环境使用。
    - 启动时通过 `PRAGMA table_info` 检测旧表结构，自动重建或补列（如 `users.email`, `verification_codes.used`, `submissions.user_id` 等），避免「服务器繁忙」类错误。

- **配置与数据模型**
  - **Pydantic 2.x**：请求/响应模型校验。
  - **pydantic-settings**：从环境变量/配置文件加载后端配置（如 `database_url`, `app_name`）。

- **认证与安全**
  - **PyJWT**：JWT 令牌签发与校验，支撑统一登录态。
  - **bcrypt**：用户密码哈希与校验。
  - **email-validator**：邮箱字段格式验证。
  - **cryptography**：加解密与安全相关辅助能力。

- **网络与 I/O**
  - **httpx**：后端调用外部 HTTP 服务（如 AI 服务、第三方接口）。
  - **aiofiles**：异步文件读写（上传/静态资源处理）。
  - **python-multipart**：表单与多部分上传解析（文件上传接口）。

- **Web 基础设施**
  - **Starlette**（FastAPI 底层）：
    - `CORSMiddleware`：跨域设置，允许 iOS/Android/H5 客户端访问。
    - `StaticFiles`：挂载静态目录（如 `/h5`、下载页、隐私政策页等）。
  - 自定义中间件与全局异常处理：
    - HTTP 请求日志（方法、路径、状态码、耗时）。
    - 全局异常捕获，统一返回中文 JSON 错误结构，避免客户端看到 `Internal Server Error`。

### 6.2 与前端（iOS/H5）协同方式

- 提供统一的 REST 接口与 WebSocket（通过 `socketURL`）：
  - iOS 端通过 `APIService` / `SocketService` 访问。
  - H5 端通过 `/h5` 路由部署，与移动端功能基本对齐。
- 关键协同点：
  - **统一账号**：登录/注册/验证码等接口由 `auth_routes` 负责，iOS 与 H5 共用。
  - **下载与引导页面**：`/support`, `/privacy`, `/download`, `/downloads/app-release.apk` 等路由由 FastAPI 提供，供 App 内外部浏览器访问。

---

## 七、安全与隐私

- **Token 安全**
  - 授权回调中的 `token` 仅通过 Scheme 传输一次，立刻交给 `AuthViewModel` 处理并持久化到安全存储（通常为 Keychain）。
  - URL 回调函数对 Scheme/Host 严格校验，避免误处理非法 Scheme。

- **网络安全**
  - 生产环境强制 HTTPS。
  - 开发阶段允许关闭 `StrictHostKeyChecking` 以便调试；生产环境应开启主机校验并限制外部 SSH 访问。

- **隐私合规**
  - `RuanZhuAssistant` 中的 `PrivacyPolicyView` 提供协议展示，确保用户在使用前可见且易于访问。
  - 涉及定位、推送、相册/相机等权限的模块（`LocationManager`, `CameraPicker`, `VideoPicker` 等）应在 `Info.plist` 声明用途描述。

---

## 八、扩展与维护建议

- **新增子应用接入统一账号**
  - 复用 `AI-lovers` 中的回调方案：
    - 约定新 Scheme，如 `newapp://auth?token=xxx`。
    - 在主应用中增加新的 Sheet 或跳转逻辑（类似 `MemAuthView`/`FushengAuthView`）。
    - 新 App 中实现 `handleAuthCallback(url:)`，将 token 交给自身 `AuthViewModel`。

- **统一配置中心**
  - 建议将三端共用的后端配置抽象为一个共享 Swift Package（或子模块），避免重复维护 `APIConfig`。
  - 对公共模型（如 `User`、`Membership`）同样可抽到共享层。

- **文档与自动生成**
  - 当前技术文档为手工整理，可进一步：
    - 用注释约定接口文档格式；
    - 借助脚本从 Swift 文件中解析出 Model/Service/Router，自动生成更细的 API 与数据结构文档。

