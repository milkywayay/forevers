# AI聊天应用后端API

## 项目简介

这是一个基于 Node.js + Express + Socket.io 的聊天应用后端，支持：
- 真实聊天（实时消息）
- AI续聊（基于历史记录）
- 虚拟聊天对象（自定义AI角色）

## 技术栈

- Node.js + Express
- Socket.io (WebSocket实时通信)
- MySQL (数据库)
- JWT (身份认证)
- OpenAI API (AI聊天)

## 快速开始

### 1. 安装依赖

```bash
npm install
```

### 2. 配置环境变量

复制 `env.example` 为 `.env` 并填写配置：

```bash
cp env.example .env
```

主要配置项：
- `DB_HOST`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`: MySQL数据库配置
- `JWT_SECRET`: JWT密钥（生产环境请使用强密钥）
- `OPENAI_API_KEY`: OpenAI API密钥（用于AI聊天功能）

### 3. 初始化数据库

数据库表会在首次启动时自动创建。

**群聊功能**：需手动执行迁移脚本以创建群表并扩展会话表：

```bash
mysql -u your_user -p message_db < scripts/add_group_chat.sql
```

### 4. 启动服务

```bash
# 开发模式（自动重启）
npm run dev

# 生产模式
npm start
```

服务默认运行在 `http://localhost:3000`

## API文档

### 认证相关

#### 注册
```
POST /api/auth/register
Body: { email, password, nickname? }
```

#### 登录
```
POST /api/auth/login
Body: { email, password }
```

#### 验证Token
```
GET /api/auth/verify
Headers: Authorization: Bearer <token>
```

### 用户相关

#### 获取用户信息
```
GET /api/user/profile
Headers: Authorization: Bearer <token>
```

#### 更新用户信息
```
PUT /api/user/profile
Headers: Authorization: Bearer <token>
Body: { nickname?, avatar_url? }
```

#### 搜索用户
```
GET /api/user/search?q=<query>
Headers: Authorization: Bearer <token>
```

### 聊天相关

#### 获取会话列表
```
GET /api/chat/sessions
Headers: Authorization: Bearer <token>
```

#### 创建会话
```
POST /api/chat/sessions
Headers: Authorization: Bearer <token>
Body: { 
  chat_type: "real" | "ai_continue" | "virtual",
  target_user_id?: number,
  virtual_character_id?: number,
  title?: string
}
```

#### 获取消息
```
GET /api/chat/sessions/:sessionId/messages?page=1&limit=50
Headers: Authorization: Bearer <token>
```

#### 删除会话
```
DELETE /api/chat/sessions/:sessionId
Headers: Authorization: Bearer <token>
```

### AI相关

#### 获取虚拟角色列表
```
GET /api/ai/virtual-characters
Headers: Authorization: Bearer <token>
```

#### 创建虚拟角色
```
POST /api/ai/virtual-characters
Headers: Authorization: Bearer <token>
Body: { name, avatar_url?, personality?, background_story? }
```

#### 生成AI回复
```
POST /api/ai/generate-reply
Headers: Authorization: Bearer <token>
Body: { session_id, message }
```

## WebSocket事件

### 客户端发送

- `send_message`: 发送消息
  ```json
  { "session_id": 1, "content": "消息内容", "receiver_id": 2 }
  ```
- `join_session`: 加入会话房间
- `leave_session`: 离开会话房间
- `typing`: 正在输入
- `stop_typing`: 停止输入

### 服务器发送

- `message_sent`: 消息发送确认
- `new_message`: 新消息
- `user_typing`: 用户输入状态
- `user_online`: 用户上线
- `user_offline`: 用户下线

## 部署

### 使用PM2

```bash
npm install -g pm2
pm2 start server.js --name message-api
pm2 save
pm2 startup
```

### 使用Docker

```bash
docker build -t message-api .
docker run -p 3000:3000 --env-file .env message-api
```

## 注意事项

1. 生产环境请修改 `JWT_SECRET` 为强密钥
2. 确保MySQL数据库已创建
3. OpenAI API需要有效的API密钥
4. 建议使用HTTPS部署
5. 配置适当的CORS策略
