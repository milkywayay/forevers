const express = require('express');
const http = require('http');
const socketIo = require('socket.io');
const cors = require('cors');
const path = require('path');
// 强制从当前目录加载 .env，并覆盖已有环境变量，避免重启/脚本导致 env 不一致
require('dotenv').config({ path: path.join(__dirname, '.env'), override: true });

const { initDatabase, testConnection } = require('./config/database');

const app = express();
const server = http.createServer(app);
const io = socketIo(server, {
  cors: {
    origin: "*",
    methods: ["GET", "POST"]
  },
  path: process.env.SOCKET_IO_PATH || '/socket.io'
});

// 中间件
// 配置 trust proxy（只信任 Nginx 代理）
app.set('trust proxy', 1); // 只信任第一层代理（Nginx）
app.use(cors());
app.use(express.json({ limit: '50mb' }));
app.use(express.urlencoded({ extended: true, limit: '50mb' }));

// 静态文件服务（用于上传的文件）
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));
app.use('/public', express.static(path.join(__dirname, 'public')));
app.get('/landing.css', (req, res) => res.sendFile(path.join(__dirname, 'landing.css')));

// 路由
const authRoutes = require('./routes/auth');
const chatRoutes = require('./routes/chat');
const userRoutes = require('./routes/user');
const aiRoutes = require('./routes/ai');
const uploadRoutes = require('./routes/upload');
const momentRoutes = require('./routes/moments');
const friendshipRoutes = require('./routes/friendship');
const notificationRoutes = require('./routes/notifications');
const iapRoutes = require('./routes/iap');
const paymentRoutes = require('./routes/payment');
const adminRoutes = require('./routes/admin');
const stickerRoutes = require('./routes/stickers');
const callRoutes = require('./routes/calls');
const liveRoutes = require('./routes/live');
const reportRoutes = require('./routes/reports');

app.use('/api/auth', authRoutes);
app.use('/api/chat', chatRoutes);
app.use('/api/user', userRoutes);
app.use('/api/ai', aiRoutes);
app.use('/api/upload', uploadRoutes);
app.use('/api/moments', momentRoutes);
app.use('/api/friendship', friendshipRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/iap', iapRoutes);
app.use('/api/payment', paymentRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/stickers', stickerRoutes);
app.use('/api/calls', callRoutes);
app.use('/api/live', liveRoutes);
app.use('/api/reports', reportRoutes);

// 管理后台：禁止缓存，确保每次拿到最新页面
const adminIndex = path.join(__dirname, 'public/admin', 'index.html');
const noCache = (req, res, next) => {
  res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate, proxy-revalidate');
  res.setHeader('Pragma', 'no-cache');
  next();
};
app.get('/admin', noCache, (req, res) => res.sendFile(adminIndex));
app.get('/admin/', noCache, (req, res) => res.sendFile(adminIndex));
app.use('/admin', noCache, express.static(path.join(__dirname, 'public/admin'), { maxAge: 0 }));

// 隐私政策页（线上地址：https://message.cosmicps.com/privacy 或 /privacy.html）
const privacyPath = path.join(__dirname, 'public/privacy.html');
app.get('/privacy', (req, res) => res.sendFile(privacyPath));
app.get('/privacy.html', (req, res) => res.sendFile(privacyPath));

// 官网首页（线上多由 Nginx 直接返回根目录静态文件；此处保证经 Node 反代或本地调试时一致）
const siteIndexHtml = path.join(__dirname, 'index.html');
app.get('/', (req, res) => res.sendFile(siteIndexHtml));

// Socket.io 连接处理（iOS / Android / 鸿蒙客户端共用）
// 鸿蒙可用 Socket.IO：HTTP long-polling + WebSocket 升级；路径见 SOCKET_IO_PATH。
// 说明：docs/HARMONY_REALTIME.md ；预留标准 WS：services/harmonyWsGateway.js（默认不启用）
const { socketHandler } = require('./socket/socketHandler');
socketHandler(io);
// 让路由层可以 emit 到用户房间
require('./services/realtime').setIO(io);
// 鸿蒙标准 WebSocket 预留（默认不启用原生 WS，仍走 Socket.IO）
const { attachHarmonyWsGateway } = require('./services/harmonyWsGateway');
attachHarmonyWsGateway(server, { path: '/ws/harmony' });
// AI 主动问候
const { startAiProactiveWorker } = require('./services/aiProactiveWorker');
startAiProactiveWorker();

// SSH配置模块（仅开发环境需要，生产环境可无此文件）
let sshConfig = null;
if (process.env.NODE_ENV === 'development') {
  try {
    sshConfig = require('./config/ssh');
  } catch (e) {
    // 生产环境或无 config/ssh 时忽略
  }
}

// 健康检查
app.get('/health', (req, res) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString() });
});

// SSH配置信息接口（仅开发环境）
if (process.env.NODE_ENV === 'development' && sshConfig) {
  app.get('/api/config/ssh', (req, res) => {
    res.json({
      success: true,
      data: sshConfig.getSSHConfig(),
      commands: {
        ssh: sshConfig.buildSSHCommand('echo "test"'),
        scp: sshConfig.buildSCPCommand('./test.txt', '/tmp/test.txt'),
        tunnel: sshConfig.buildSSHTunnelCommand(3000, '127.0.0.1', 3001)
      }
    });
  });
}

// 错误处理
app.use((err, req, res, next) => {
  console.error('Error:', err);
  res.status(err.status || 500).json({
    error: {
      message: err.message || 'Internal Server Error',
      ...(process.env.NODE_ENV === 'development' && { stack: err.stack })
    }
  });
});

const PORT = process.env.PORT || 3001;
const HOST = process.env.HOST || '127.0.0.1'; // 只监听本地，不暴露到公网

server.on('error', (err) => {
  if (err.code === 'EADDRINUSE') {
    console.error(`❌ 端口 ${PORT} 已被占用，请先停止旧进程: pkill -f "node server.js" 或使用 start.sh 重启`);
    process.exit(1);
  }
  console.error('❌ 服务器错误:', err);
  process.exit(1);
});

server.listen(PORT, HOST, async () => {
  console.log(`🚀 服务器运行在 ${HOST}:${PORT}`);
  console.log(`📡 Socket.io 路径: ${process.env.SOCKET_IO_PATH || '/socket.io'}`);
  console.log(`🔒 服务仅监听本地接口，通过 Nginx 反向代理访问`);
  try {
    await testConnection();
    await initDatabase();
  } catch (err) {
    console.error('❌ 数据库初始化失败:', err);
  }
});
