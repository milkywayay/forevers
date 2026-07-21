/**
 * HarmonyOS / 纯血鸿蒙实时通道说明（预留网关，非完整推送厂商 SDK）。
 *
 * 客户端现状（推荐）：
 * - 直接使用现有 Socket.IO（HTTP long-polling + WebSocket 升级）。
 * - 路径与 iOS/Android 相同：process.env.SOCKET_IO_PATH || '/socket.io'
 * - 鉴权：handshake.auth.token 或 query.token = JWT（见 socket/socketHandler.js）
 * - 房间：连接后加入 user_{userId}，事件如 new_message / typing 等与现客户端一致。
 *
 * 鸿蒙原生侧：
 * - 若使用 @ohos 网络栈对接 Socket.IO，优先启用 websocket，失败时可回落 polling。
 * - 设备推送令牌通过 PUT /api/user/device-token 上报
 *   { harmony_device_token } 或 { ohos_push_token }（二者等价，落库 harmony_device_token）。
 *
 * 未来可选：
 * - 在本模块挂载标准 WebSocket（非 Socket.IO）供无法使用 engine.io 的环境；
 * - 当前默认不启动；由 server.js 注释说明，避免与 Socket.IO 争抢同一 upgrade 路径。
 *
 * Usage (future):
 *   const { attachHarmonyWsGateway } = require('./services/harmonyWsGateway');
 *   // attachHarmonyWsGateway(server, { path: '/ws/harmony' });
 */

'use strict';

/**
 * @param {import('http').Server} _server
 * @param {{ path?: string }} [_opts]
 * @returns {{ enabled: false, reason: string }}
 */
function attachHarmonyWsGateway(_server, _opts = {}) {
  // 有意不实现：生产路径仍以 Socket.IO 为准。保留 API 形状便于后续扩展。
  return {
    enabled: false,
    reason: 'Use Socket.IO (polling/websocket). Native WS gateway not enabled.'
  };
}

module.exports = {
  attachHarmonyWsGateway
};
