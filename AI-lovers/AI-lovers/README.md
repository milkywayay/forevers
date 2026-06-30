# AI-lovers iOS应用

## 项目结构

```
AI-lovers/
├── AILoversApp.swift          # 应用入口
├── Models/                    # 数据模型
│   ├── User.swift
│   ├── ChatSession.swift
│   ├── Message.swift
│   └── VirtualCharacter.swift
├── Views/                     # 视图
│   ├── MainTabView.swift      # 主标签页（聊天、AI、我的）
│   ├── LoginView.swift        # 登录/注册
│   ├── ChatListView.swift     # 聊天列表
│   ├── ChatDetailView.swift   # 聊天详情
│   ├── VirtualCharacterView.swift  # AI虚拟角色
│   ├── ProfileView.swift      # 我的信息
│   └── NewChatView.swift      # 新建聊天
├── ViewModels/                # 视图模型
│   ├── AuthViewModel.swift
│   ├── ChatListViewModel.swift
│   ├── ChatDetailViewModel.swift
│   ├── VirtualCharacterViewModel.swift
│   └── NewChatViewModel.swift
└── Services/                  # 网络服务
    ├── APIConfig.swift
    ├── APIService.swift
    └── SocketService.swift
```

## 功能特性

- ✅ 邮箱登录/注册
- ✅ 真实聊天（实时消息）
- ✅ AI续聊（基于历史记录）
- ✅ 虚拟聊天对象（自定义AI角色）
- ✅ 美观的现代化UI设计

## 三个主要标签页

1. **聊天** - 真实聊天和AI续聊
2. **AI** - 虚拟角色管理
3. **我的** - 用户信息和设置

## 技术栈

- SwiftUI
- Combine
- URLSession
- Socket.IO-Client-Swift (需要添加)

## 配置

在 `Services/APIConfig.swift` 中配置后端API地址：
- baseURL: https://message.cosmicps.com/api
- socketURL: https://message.cosmicps.com

## 安装依赖

在Xcode中通过 Swift Package Manager 添加：
- Socket.IO-Client-Swift: https://github.com/socketio/socket.io-client-swift

## 使用说明

1. 在Xcode中创建新的iOS项目
2. 将 `AI-lovers/` 目录下的所有文件添加到项目
3. 添加 Socket.IO 依赖
4. 配置API地址（如需要）
5. 运行项目
