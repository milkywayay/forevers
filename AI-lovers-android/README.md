# AI-lovers Android

AI-lovers Android是一款基于Android平台的聊天应用，支持实时聊天、AI续聊、虚拟角色聊天、朋友圈等功能。

## 功能特点

- **实时聊天**：支持文字、图片、视频、文件、语音等多种消息类型
- **AI续聊**：利用AI技术模拟好友聊天风格，实现自动回复
- **虚拟角色**：创建自定义虚拟角色，与其进行聊天互动
- **朋友圈**：发布动态、点赞、评论、AI评论等社交功能
- **好友管理**：添加好友、删除好友、备注等功能

## 技术栈

- **语言**：Kotlin
- **架构**：MVVM (Model-View-ViewModel)
- **网络**：Retrofit, OkHttp
- **实时通信**：Socket.IO
- **异步处理**：Coroutines
- **图片加载**：Glide
- **本地存储**：Room, SharedPreferences
- **依赖注入**：Hilt (计划中)
- **UI组件**：Material Components, ConstraintLayout
- **导航**：Navigation Component

## 项目结构

```
app/
├── src/
│   ├── main/
│   │   ├── java/com/ailovers/android/
│   │   │   ├── data/
│   │   │   │   ├── api/          # API相关类
│   │   │   │   ├── local/        # 本地存储相关类
│   │   │   │   ├── model/        # 数据模型
│   │   │   │   ├── repository/   # 数据仓库
│   │   │   │   └── socket/       # Socket.IO相关类
│   │   │   ├── ui/
│   │   │   │   ├── auth/         # 认证相关UI
│   │   │   │   ├── chat/         # 聊天相关UI
│   │   │   │   ├── contacts/     # 联系人相关UI
│   │   │   │   ├── moments/      # 朋友圈相关UI
│   │   │   │   ├── profile/      # 个人资料相关UI
│   │   │   │   ├── base/         # 基础UI组件
│   │   │   │   ├── main/         # 主界面
│   │   │   │   └── splash/       # 启动页
│   │   │   ├── utils/            # 工具类
│   │   │   └── AILoversApp.kt    # 应用入口
│   │   ├── res/                  # 资源文件
│   │   └── AndroidManifest.xml   # 应用清单
│   └── test/                     # 测试代码
├── build.gradle                  # 模块级构建配置
└── proguard-rules.pro            # ProGuard规则
```

## 开发环境

- Android Studio Arctic Fox 或更高版本
- Gradle 7.0 或更高版本
- Android SDK 33 或更高版本
- Kotlin 1.8.0 或更高版本

## 构建与运行

1. 克隆项目到本地：
   ```
   git clone https://github.com/your-username/AI-lovers-android.git
   ```

2. 在Android Studio中打开项目

3. 配置API端点：
   - 打开 `app/src/main/java/com/ailovers/android/data/api/ApiConfig.kt`
   - 修改 `BASE_URL` 和 `SOCKET_URL` 为你的服务器地址

4. 构建并运行项目

## 接口文档

API接口文档请参考：[API文档](https://github.com/your-username/AI-lovers/blob/main/API-DOCS.md)

## 贡献指南

1. Fork项目
2. 创建功能分支：`git checkout -b feature/your-feature-name`
3. 提交更改：`git commit -m 'Add some feature'`
4. 推送到分支：`git push origin feature/your-feature-name`
5. 提交Pull Request

## 许可证

[MIT](LICENSE)