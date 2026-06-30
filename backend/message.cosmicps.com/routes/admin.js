const express = require('express');
const router = express.Router();
const path = require('path');
const fs = require('fs');
const jwt = require('jsonwebtoken');
const { pool } = require('../config/database');
const { adminAuth } = require('../middleware/adminAuth');
const verificationCodeService = require('../services/verificationCodeService');
const notifyService = require('../services/notifyService');

const ADMIN_EMAIL = 'milkywayay@qq.com';

// ---------- 无需 adminAuth 的登录相关接口 ----------
router.post('/send-code', async (req, res) => {
  try {
    const email = (req.body?.email || '').toString().trim().toLowerCase();
    if (email !== ADMIN_EMAIL) {
      return res.status(403).json({ error: '仅允许指定邮箱使用管理后台' });
    }
    const code = verificationCodeService.generateCode();
    const saved = await verificationCodeService.saveCode('admin:' + email, code, 'email', 10);
    if (!saved) {
      return res.status(500).json({ error: '验证码保存失败，请稍后重试' });
    }
    const sent = await notifyService.sendRegisterEmailCode(email, code);
    if (!sent) {
      return res.status(500).json({ error: '验证码发送失败，请检查邮件配置' });
    }
    res.json({ message: '验证码已发送' });
  } catch (e) {
    console.error('Admin send-code error:', e);
    res.status(500).json({ error: '发送验证码失败' });
  }
});

router.post('/login', async (req, res) => {
  try {
    const email = (req.body?.email || '').toString().trim().toLowerCase();
    const code = (req.body?.code || '').toString().trim();
    if (email !== ADMIN_EMAIL) {
      return res.status(403).json({ error: '仅允许指定邮箱使用管理后台' });
    }
    if (!code) {
      return res.status(400).json({ error: '请输入验证码' });
    }
    const ok = await verificationCodeService.verifyCode('admin:' + email, code, 'email');
    if (!ok) {
      return res.status(401).json({ error: '验证码错误或已过期' });
    }
    const token = jwt.sign(
      { admin: true, email },
      process.env.JWT_SECRET || 'your-secret-key',
      { expiresIn: '7d' }
    );
    res.json({ token });
  } catch (e) {
    console.error('Admin login error:', e);
    res.status(500).json({ error: '登录失败' });
  }
});

router.use(adminAuth);

// ---------- 访问趋势（按日统计消息量、新增用户，供折线图）----------
// 将日期转为 YYYY-MM-DD（与 MySQL DATE() 及前端展示一致，用本地日期）
function toDateKey(val) {
  if (val == null) return '';
  if (val instanceof Date) {
    const y = val.getFullYear();
    const m = String(val.getMonth() + 1).padStart(2, '0');
    const d = String(val.getDate()).padStart(2, '0');
    return y + '-' + m + '-' + d;
  }
  const s = String(val).trim();
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.slice(0, 10);
  return s;
}

router.get('/trend', async (req, res) => {
  try {
    const days = Math.min(90, Math.max(7, parseInt(req.query.days) || 14));
    const [rowsMessages] = await pool.execute(
      `SELECT DATE(created_at) as d, COUNT(*) as c FROM messages WHERE created_at >= DATE_SUB(CURDATE(), INTERVAL ? DAY) GROUP BY DATE(created_at) ORDER BY d`,
      [days]
    );
    const [rowsUsers] = await pool.execute(
      `SELECT DATE(created_at) as d, COUNT(*) as c FROM users WHERE created_at >= DATE_SUB(CURDATE(), INTERVAL ? DAY) GROUP BY DATE(created_at) ORDER BY d`,
      [days]
    );
    const [rowsMoments] = await pool.execute(
      `SELECT DATE(created_at) as d, COUNT(*) as c FROM moments WHERE created_at >= DATE_SUB(CURDATE(), INTERVAL ? DAY) GROUP BY DATE(created_at) ORDER BY d`,
      [days]
    );
    const labels = [];
    for (let i = days - 1; i >= 0; i--) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      const y = d.getFullYear();
      const m = String(d.getMonth() + 1).padStart(2, '0');
      const day = String(d.getDate()).padStart(2, '0');
      labels.push(y + '-' + m + '-' + day);
    }
    const map = (rows) => {
      const m = {};
      (rows || []).forEach((r) => { m[toDateKey(r.d)] = r.c; });
      return m;
    };
    const msgMap = map(rowsMessages);
    const userMap = map(rowsUsers);
    const momentMap = map(rowsMoments);
    res.json({
      labels,
      messageCount: labels.map((d) => msgMap[d] || 0),
      userCount: labels.map((d) => userMap[d] || 0),
      momentCount: labels.map((d) => momentMap[d] || 0)
    });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 概览 ----------
router.get('/overview', async (req, res) => {
  try {
    const [users] = await pool.execute('SELECT COUNT(*) as c FROM users');
    const [sessions] = await pool.execute('SELECT COUNT(*) as c FROM chat_sessions');
    const [messages] = await pool.execute('SELECT COUNT(*) as c FROM messages');
    const [friendships] = await pool.execute('SELECT COUNT(*) as c FROM friendships');
    const [moments] = await pool.execute('SELECT COUNT(*) as c FROM moments');
    const [notifications] = await pool.execute('SELECT COUNT(*) as c FROM notifications');
    const [iap] = await pool.execute('SELECT COUNT(*) as c FROM iap_transactions');
    res.json({
      users: users[0].c,
      chat_sessions: sessions[0].c,
      messages: messages[0].c,
      friendships: friendships[0].c,
      moments: moments[0].c,
      notifications: notifications[0].c,
      iap_transactions: iap[0].c
    });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 用户（含 apns_device_token，便于后台实时查看推送能力）----------
router.get('/users', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit) || 20));
    const offset = (page - 1) * limit;
    const q = (req.query.q || '').trim();
    let where = '';
    const params = [];
    if (q) {
      where = ' WHERE email LIKE ? OR nickname LIKE ? ';
      params.push(`%${q}%`, `%${q}%`);
    }
    let rows;
    try {
      [rows] = await pool.execute(
        `SELECT id, email, nickname, avatar_url, theme_color, apns_device_token, created_at, updated_at FROM users ${where} ORDER BY id DESC LIMIT ? OFFSET ?`,
        [...params, String(limit), String(offset)]
      );
    } catch (colErr) {
      if (colErr.code === 'ER_BAD_FIELD_ERROR') {
        [rows] = await pool.execute(
          `SELECT id, email, nickname, avatar_url, theme_color, created_at, updated_at FROM users ${where} ORDER BY id DESC LIMIT ? OFFSET ?`,
          [...params, String(limit), String(offset)]
        );
        rows.forEach(r => { r.apns_device_token = null; });
      } else throw colErr;
    }
    const [[{ c }]] = await pool.execute(`SELECT COUNT(*) as c FROM users ${where}`, params);
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

router.get('/users/:id', async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const [[user]] = await pool.execute(
      'SELECT * FROM users WHERE id = ?',
      [id]
    );
    if (!user) return res.status(404).json({ error: '用户不存在' });
    const [sessionsCount] = await pool.execute('SELECT COUNT(*) as c FROM chat_sessions WHERE user_id = ?', [id]);
    const [messagesCount] = await pool.execute('SELECT COUNT(*) as c FROM messages WHERE sender_id = ? OR receiver_id = ?', [id, id]);
    const [friendsCount] = await pool.execute('SELECT COUNT(*) as c FROM friendships WHERE (user_id = ? OR friend_id = ?) AND status = ?', [id, id, 'accepted']);
    const [momentsCount] = await pool.execute('SELECT COUNT(*) as c FROM moments WHERE user_id = ?', [id]);
    res.json({
      user,
      counts: {
        chat_sessions: sessionsCount[0].c,
        messages: messagesCount[0].c,
        friendships: friendsCount[0].c,
        moments: momentsCount[0].c
      }
    });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 用户 Device Token 说明 ----------
// apns_device_token：APNs 设备令牌。由 iOS App 在「允许通知」后通过 registerForRemoteNotifications 获得并上报。
// 有值则后台/未打开 App 时可向该设备发系统推送；无则无法推送，需在该设备上打开 App 并允许通知以自动上报，或在此处手动填写后保存。

// ---------- 管理员为指定用户设置 Device Token（无则填、有则改）----------
router.put('/users/:id/device-token', async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const token = req.body && req.body.apns_device_token ? String(req.body.apns_device_token).trim() : '';
    if (!token) return res.status(400).json({ error: '请提供 apns_device_token' });
    const [cols] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'apns_device_token'`,
      [process.env.DB_NAME || 'message']
    );
    if (cols.length === 0) return res.status(400).json({ error: 'users 表无 apns_device_token 列' });
    const [r] = await pool.execute('UPDATE users SET apns_device_token = ? WHERE id = ?', [token, id]);
    if (r.affectedRows === 0) return res.status(404).json({ error: '用户不存在' });
    res.json({ ok: true, message: '已更新 device token' });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 聊天会话 ----------
router.get('/chat-sessions', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit) || 20));
    const offset = (page - 1) * limit;
    const [rows] = await pool.execute(`
      SELECT cs.*, u.nickname as user_nickname, u.email as user_email,
        tu.nickname as target_nickname, tu.email as target_email
      FROM chat_sessions cs
      LEFT JOIN users u ON cs.user_id = u.id
      LEFT JOIN users tu ON cs.target_user_id = tu.id
      ORDER BY cs.last_message_at DESC, cs.id DESC
      LIMIT ? OFFSET ?
    `, [String(limit), String(offset)]);
    const [[{ c }]] = await pool.execute('SELECT COUNT(*) as c FROM chat_sessions');
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 消息 ----------
router.get('/messages', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit) || 50));
    const offset = (page - 1) * limit;
    const sessionId = req.query.session_id ? parseInt(req.query.session_id, 10) : null;
    const userId = req.query.user_id ? parseInt(req.query.user_id, 10) : null;
    let where = '1=1';
    const params = [];
    if (sessionId) { where += ' AND m.session_id = ?'; params.push(sessionId); }
    if (userId) { where += ' AND (m.sender_id = ? OR m.receiver_id = ?)'; params.push(userId, userId); }
    const [rows] = await pool.execute(`
      SELECT m.*, su.nickname as sender_nickname, ru.nickname as receiver_nickname
      FROM messages m
      LEFT JOIN users su ON m.sender_id = su.id
      LEFT JOIN users ru ON m.receiver_id = ru.id
      WHERE ${where}
      ORDER BY m.id DESC
      LIMIT ? OFFSET ?
    `, [...params, String(limit), String(offset)]);
    const [[{ c }]] = await pool.execute(`SELECT COUNT(*) as c FROM messages m WHERE ${where}`, params);
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 好友关系 ----------
router.get('/friendships', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(200, Math.max(1, parseInt(req.query.limit) || 50));
    const offset = (page - 1) * limit;
    const [rows] = await pool.execute(`
      SELECT f.*, u1.nickname as user_nickname, u1.email as user_email,
        u2.nickname as friend_nickname, u2.email as friend_email
      FROM friendships f
      LEFT JOIN users u1 ON f.user_id = u1.id
      LEFT JOIN users u2 ON f.friend_id = u2.id
      ORDER BY f.id DESC
      LIMIT ? OFFSET ?
    `, [String(limit), String(offset)]);
    const [[{ c }]] = await pool.execute('SELECT COUNT(*) as c FROM friendships');
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 朋友圈动态 ----------
router.get('/moments', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit) || 20));
    const offset = (page - 1) * limit;
    const [rows] = await pool.execute(`
      SELECT m.*, u.nickname as user_nickname, u.email as user_email
      FROM moments m
      LEFT JOIN users u ON m.user_id = u.id
      ORDER BY m.id DESC
      LIMIT ? OFFSET ?
    `, [String(limit), String(offset)]);
    const [[{ c }]] = await pool.execute('SELECT COUNT(*) as c FROM moments');
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 朋友圈点赞/评论 ----------
router.get('/moment-likes', async (req, res) => {
  try {
    const [rows] = await pool.execute(`
      SELECT ml.*, u.nickname as user_nickname, mo.user_id as moment_owner_id
      FROM moment_likes ml
      LEFT JOIN users u ON ml.user_id = u.id
      LEFT JOIN moments mo ON ml.moment_id = mo.id
      ORDER BY ml.id DESC LIMIT 500
    `);
    res.json({ list: rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

router.get('/moment-comments', async (req, res) => {
  try {
    const [rows] = await pool.execute(`
      SELECT mc.*, u.nickname as user_nickname, mo.user_id as moment_owner_id
      FROM moment_comments mc
      LEFT JOIN users u ON mc.user_id = u.id
      LEFT JOIN moments mo ON mc.moment_id = mo.id
      ORDER BY mc.id DESC LIMIT 500
    `);
    res.json({ list: rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 站内通知 ----------
router.get('/notifications', async (req, res) => {
  try {
    const page = Math.max(1, parseInt(req.query.page) || 1);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit) || 50));
    const offset = (page - 1) * limit;
    const [rows] = await pool.execute(`
      SELECT n.*, u.nickname as user_nickname, a.nickname as actor_nickname
      FROM notifications n
      LEFT JOIN users u ON n.user_id = u.id
      LEFT JOIN users a ON n.actor_id = a.id
      ORDER BY n.id DESC
      LIMIT ? OFFSET ?
    `, [String(limit), String(offset)]);
    const [[{ c }]] = await pool.execute('SELECT COUNT(*) as c FROM notifications');
    res.json({ list: rows, total: c, page, limit });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- IAP 交易 ----------
router.get('/iap', async (req, res) => {
  try {
    const [rows] = await pool.execute(`
      SELECT i.*, u.nickname, u.email FROM iap_transactions i
      LEFT JOIN users u ON i.user_id = u.id
      ORDER BY i.id DESC LIMIT 500
    `);
    res.json({ list: rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 虚拟角色 ----------
router.get('/virtual-characters', async (req, res) => {
  try {
    const [rows] = await pool.execute(`
      SELECT v.*, u.nickname as user_nickname, u.email FROM virtual_characters v
      LEFT JOIN users u ON v.user_id = u.id
      ORDER BY v.id DESC LIMIT 500
    `);
    res.json({ list: rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 验证码（最近） ----------
router.get('/verification-codes', async (req, res) => {
  try {
    const limit = Math.min(200, Math.max(1, parseInt(req.query.limit) || 50));
    const [rows] = await pool.execute(
      'SELECT * FROM verification_codes ORDER BY id DESC LIMIT ?',
      [String(limit)]
    );
    res.json({ list: rows });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 群组（若有） ----------
router.get('/groups', async (req, res) => {
  try {
    const [rows] = await pool.execute('SELECT * FROM `groups` ORDER BY id DESC LIMIT 200').catch(() => [[]]);
    const [members] = await pool.execute(`
      SELECT gm.*, u.nickname FROM group_members gm
      LEFT JOIN users u ON gm.user_id = u.id
      ORDER BY gm.group_id, gm.user_id LIMIT 500
    `).catch(() => [[]]);
    res.json({ list: rows, members });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 日志（读取 nohup.out，支持按时间筛选） ----------
// 从行首解析日期，支持: 2025-02-21, 2025-02-21 12:00, 2025-02-21T12:00:00 等
function parseLogLineDate(line) {
  if (!line || typeof line !== 'string') return null;
  const s = line.trim();
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})(?:[T\s](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?(?:Z)?)?/);
  if (!m) return null;
  const [, y, mo, d, h, min, sec] = m;
  const date = new Date(
    parseInt(y, 10),
    parseInt(mo, 10) - 1,
    parseInt(d, 10),
    h ? parseInt(h, 10) : 0,
    min ? parseInt(min, 10) : 0,
    sec ? parseInt(sec, 10) : 0
  );
  return isNaN(date.getTime()) ? null : date;
}

router.get('/logs', async (req, res) => {
  try {
    const lines = Math.min(5000, Math.max(1, parseInt(req.query.lines) || 500));
    const since = req.query.since ? String(req.query.since).trim() : null;
    const until = req.query.until ? String(req.query.until).trim() : null;
    const logPath = process.env.ADMIN_LOG_PATH || path.join(__dirname, '..', 'nohup.out');
    if (!fs.existsSync(logPath)) {
      return res.json({ content: '(日志文件不存在: ' + logPath + ')', path: logPath });
    }
    const content = fs.readFileSync(logPath, 'utf8');
    let all = content.split(/\r?\n/);
    if (since || until) {
      const sinceDate = since ? new Date(since) : null;
      const untilDate = until ? new Date(until) : null;
      if (sinceDate && isNaN(sinceDate.getTime())) return res.status(400).json({ error: '无效的 since 时间' });
      if (untilDate && isNaN(untilDate.getTime())) return res.status(400).json({ error: '无效的 until 时间' });
      all = all.filter((line) => {
        const d = parseLogLineDate(line);
        if (!d) return true; // 无时间戳的行保留
        if (sinceDate && d < sinceDate) return false;
        if (untilDate && d > untilDate) return false;
        return true;
      });
      all = all.slice(-lines); // 时间筛选后仍只返回最多 lines 行
    } else {
      all = all.slice(-lines);
    }
    const last = all.join('\n');
    const totalFileLines = content.split(/\r?\n/).length;
    res.json({ content: last, path: logPath, totalLines: all.length, totalFileLines, filtered: !!(since || until) });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- SQL 查询（仅允许 SELECT） ----------
router.post('/sql', async (req, res) => {
  try {
    const sql = (req.body && req.body.q) ? String(req.body.q).trim() : '';
    const upper = sql.toUpperCase();
    if (!sql) return res.status(400).json({ error: '缺少 q 参数' });
    if (upper.startsWith('INSERT') || upper.startsWith('UPDATE') || upper.startsWith('DELETE') ||
        upper.startsWith('DROP') || upper.startsWith('CREATE') || upper.startsWith('ALTER') ||
        upper.startsWith('TRUNCATE') || upper.startsWith('REPLACE') || upper.includes(';')) {
      return res.status(400).json({ error: '仅允许执行 SELECT 查询' });
    }
    const [rows] = await pool.execute(sql);
    res.json({ rows, count: rows.length });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 表列表（供 SQL 页参考） ----------
router.get('/tables', async (req, res) => {
  try {
    const db = process.env.DB_NAME || 'message_db';
    const [rows] = await pool.execute(
      'SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = ? ORDER BY TABLE_NAME',
      [db]
    );
    res.json({ tables: rows.map(r => r.TABLE_NAME) });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ---------- 浮生寰员（mem）代理：健康检查与说明 ----------
const MEM_BASE = (process.env.MEM_API_URL || 'https://mem.cosmicps.com').replace(/\/$/, '');
router.get('/mem/health', async (req, res) => {
  try {
    const u = new URL('/health', MEM_BASE);
    const controller = new AbortController();
    const t = setTimeout(() => controller.abort(), 5000);
    const r = await fetch(u.toString(), { signal: controller.signal });
    clearTimeout(t);
    const data = await r.json().catch(() => ({}));
    res.json({ ok: true, status: data.status, service: data.service || 'membership-api' });
  } catch (e) {
    res.status(502).json({ ok: false, error: e.message || '浮生寰员服务不可达' });
  }
});

// ---------- 浮生寰代（ruanzhu）代理：健康检查与说明 ----------
const RUANZHU_BASE = (process.env.RUANZHU_API_URL || 'https://dai.cosmicps.com').replace(/\/$/, '');
router.get('/ruanzhu/health', async (req, res) => {
  try {
    const u = new URL('/api/v1/healthz', RUANZHU_BASE);
    const controller = new AbortController();
    const t = setTimeout(() => controller.abort(), 5000);
    const r = await fetch(u.toString(), { signal: controller.signal });
    clearTimeout(t);
    const data = await r.json().catch(() => ({}));
    res.json({ ok: true, status: data.status || 'ok' });
  } catch (e) {
    res.status(502).json({ ok: false, error: e.message || '浮生寰代服务不可达' });
  }
});

module.exports = router;
