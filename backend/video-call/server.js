/**
 * WebRTC 信令服务
 * 用于视频通话的 offer/answer/ice 交换，需与 TURN 服务器配合使用。
 */
const http = require('http');
const express = require('express');
const { WebSocketServer } = require('ws');

const app = express();
app.use(express.json());

const PORT = process.env.VIDEO_SIGNAL_PORT || 9090;

// 房间: roomId -> Set<ws>
const rooms = new Map();
// ws -> { userId, roomId }
const peers = new Map();

const server = http.createServer(app);

const wss = new WebSocketServer({ server, path: '/ws' });

wss.on('connection', (ws, req) => {
  let userId = null;
  let roomId = null;

  ws.on('message', (raw) => {
    try {
      const msg = JSON.parse(raw.toString());
      switch (msg.type) {
        case 'join':
          userId = msg.userId;
          roomId = msg.roomId || `room-${msg.roomId}`;
          if (!rooms.has(roomId)) rooms.set(roomId, new Set());
          rooms.get(roomId).add(ws);
          peers.set(ws, { userId, roomId });
          broadcastToRoom(roomId, { type: 'user-joined', userId }, ws);
          break;
        case 'offer':
        case 'answer':
        case 'ice':
          if (roomId) broadcastToRoom(roomId, msg, ws);
          break;
        case 'leave':
          leaveRoom(ws);
          break;
        default:
          break;
      }
    } catch (e) {
      console.error('message error', e);
    }
  });

  ws.on('close', () => leaveRoom(ws));
});

function leaveRoom(ws) {
  const p = peers.get(ws);
  if (p && rooms.has(p.roomId)) {
    rooms.get(p.roomId).delete(ws);
    broadcastToRoom(p.roomId, { type: 'user-left', userId: p.userId }, null);
    if (rooms.get(p.roomId).size === 0) rooms.delete(p.roomId);
  }
  peers.delete(ws);
}

function broadcastToRoom(roomId, msg, excludeWs) {
  const set = rooms.get(roomId);
  if (!set) return;
  const data = JSON.stringify(msg);
  set.forEach((s) => {
    if (s !== excludeWs && s.readyState === 1) s.send(data);
  });
}

// 健康检查
app.get('/health', (_, res) => res.json({ ok: true, service: 'video-signaling' }));

server.listen(PORT, '0.0.0.0', () => {
  console.log(`[video-signaling] WebSocket 信令服务已启动 :${PORT}`);
});
