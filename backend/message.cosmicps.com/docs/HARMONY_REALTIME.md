# 鸿蒙客户端实时通道

## 推荐：复用 Socket.IO

鸿蒙（纯血）客户端可与 iOS/Android 共用同一套实时通道，**无需单独实现推送厂商 SDK 即可完成在线收消息**：

| 项 | 说明 |
|---|---|
| 协议 | Socket.IO（引擎：HTTP long-polling / WebSocket） |
| 路径 | 默认 `/socket.io`（环境变量 `SOCKET_IO_PATH`） |
| 鉴权 | JWT：`handshake.auth.token` 或 `query.token` |
| 房间 | `user_{userId}` |
| 典型事件 | `new_message`、打字状态等（见 `socket/socketHandler.js`） |

Nginx 需透传 Upgrade / Connection，并将 `/socket.io`（或自定义路径）反代到 Node。

## 设备推送令牌

锁屏/后台推送（华为推送等）为可选能力。客户端登录后调用：

```http
PUT /api/user/device-token
Authorization: Bearer <JWT>
Content-Type: application/json

{ "harmony_device_token": "<push-token>" }
```

亦兼容字段名 `ohos_push_token`（服务端写入同一列 `users.harmony_device_token`）。可与 `apns_device_token` 同请求只更新提供的字段。

## 标准 WebSocket 预留

`services/harmonyWsGateway.js` 为预留入口（当前 `enabled: false`）。若未来需原生 WS 而不走 Socket.IO，可在 `server.js` 中挂载独立路径（勿与 Socket.IO 争用同一 upgrade 路径）。当前计划注释见 `server.js`。
