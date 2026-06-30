const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');

function normalizeUrl(req, url) {
  if (!url) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (url.startsWith('/')) {
    const protocol = req.protocol;
    const host = req.get('host');
    return `${protocol}://${host}${url}`;
  }
  return url;
}

// 获取通知列表（站内通知）
router.get('/', authenticate, async (req, res) => {
  try {
    const { page = 1, limit = 20, unreadOnly = 'false' } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;
    const onlyUnread = String(unreadOnly).toLowerCase() === 'true';

    const whereUnread = onlyUnread ? ' AND n.is_read = FALSE ' : '';

    const [rows] = await pool.execute(
      `SELECT 
         n.*,
         u.nickname as actor_nickname,
         u.avatar_url as actor_avatar,
         m.content as moment_content
       FROM notifications n
       LEFT JOIN users u ON n.actor_id = u.id
       LEFT JOIN moments m ON n.moment_id = m.id
       WHERE n.user_id = ? ${whereUnread}
       ORDER BY n.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id]
    );

    rows.forEach(r => {
      r.is_read = Boolean(r.is_read);
      r.actor_avatar = normalizeUrl(req, r.actor_avatar);
    });

    const [countRows] = await pool.execute(
      `SELECT COUNT(*) as total FROM notifications WHERE user_id = ? ${onlyUnread ? ' AND is_read = FALSE' : ''}`,
      [req.user.id]
    );

    const [unreadRows] = await pool.execute(
      `SELECT COUNT(*) as unread FROM notifications WHERE user_id = ? AND is_read = FALSE`,
      [req.user.id]
    );

    res.json({
      notifications: rows,
      unread_count: unreadRows[0]?.unread || 0,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countRows[0].total,
        totalPages: Math.ceil(countRows[0].total / limitNum)
      }
    });
  } catch (e) {
    console.error('[Notifications] 获取失败:', e);
    res.status(500).json({ error: '获取通知失败' });
  }
});

// 标记已读（单条）
router.post('/:id/read', authenticate, async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    if (!id) return res.status(400).json({ error: '无效的通知ID' });

    const [result] = await pool.execute(
      `UPDATE notifications SET is_read = TRUE WHERE id = ? AND user_id = ?`,
      [id, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({ error: '通知不存在' });
    }

    res.json({ message: '已读' });
  } catch (e) {
    console.error('[Notifications] 标记已读失败:', e);
    res.status(500).json({ error: '标记已读失败' });
  }
});

// 一键全部已读
router.post('/read-all', authenticate, async (req, res) => {
  try {
    await pool.execute(
      `UPDATE notifications SET is_read = TRUE WHERE user_id = ? AND is_read = FALSE`,
      [req.user.id]
    );
    res.json({ message: '已全部标记为已读' });
  } catch (e) {
    console.error('[Notifications] 全部已读失败:', e);
    res.status(500).json({ error: '操作失败' });
  }
});

module.exports = router;

