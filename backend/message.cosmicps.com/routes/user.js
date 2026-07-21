const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { adminAuth } = require('../middleware/adminAuth');
const { pool } = require('../config/database');
const { escapeLike } = require('../utils/helpers');

// 辅助函数：将相对路径的头像URL转换为完整URL
function normalizeAvatarUrl(req, avatarUrl) {
  if (!avatarUrl) return null;
  if (avatarUrl.startsWith('http://') || avatarUrl.startsWith('https://')) {
    return avatarUrl; // 已经是完整URL
  }
  if (avatarUrl.startsWith('/')) {
    const protocol = req.protocol;
    const host = req.get('host');
    return `${protocol}://${host}${avatarUrl}`;
  }
  return avatarUrl;
}

/** 生产默认关闭；需 ALLOW_ADMIN_USER_QUERY=true 且通过 adminAuth */
function allowAdminUserQuery(req, res, next) {
  if (process.env.ALLOW_ADMIN_USER_QUERY !== 'true') {
    return res.status(404).json({ error: 'Not found' });
  }
  return adminAuth(req, res, next);
}

// 搜索用户（用于添加好友/开始聊天）
// ⚠️ 重要：此路由必须在 /:userId 之前，否则 /search 会被当作 /:userId 匹配
router.get('/search', authenticate, async (req, res) => {
  try {
    const { q } = req.query;

    if (!q || q.length < 2) {
      return res.status(400).json({ error: '搜索关键词至少2个字符' });
    }

    const searchQuery = q.trim();
    const searchPattern = `%${escapeLike(searchQuery)}%`;

    console.log(`🔍 [User Search] 用户 ${req.user.id} 搜索关键词: "${searchQuery}"`);

    const [users] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) ESCAPE '\\\\'
         OR (nickname IS NOT NULL AND nickname != '' AND LOWER(TRIM(nickname)) LIKE LOWER(?) ESCAPE '\\\\')
       )
       LIMIT 20`,
      [searchPattern, searchPattern]
    );

    users.forEach(user => {
      user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);
    });

    res.json({ users });
  } catch (error) {
    console.error('❌ [User Search] 搜索用户错误:', error);
    res.status(500).json({ error: '搜索用户失败' });
  }
});

// 获取用户信息
router.get('/profile', authenticate, async (req, res) => {
  try {
    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' 
         AND COLUMN_NAME IN ('theme_color', 'chat_background', 'chat_background_opacity')`,
      [process.env.DB_NAME || 'message_db']
    );
    const existingColumns = columns.map(col => col.COLUMN_NAME);

    let selectFields = 'id, email, nickname, avatar_url, created_at';
    if (existingColumns.includes('theme_color')) selectFields += ', theme_color';
    if (existingColumns.includes('chat_background')) selectFields += ', chat_background';
    if (existingColumns.includes('chat_background_opacity')) selectFields += ', chat_background_opacity';

    const [users] = await pool.execute(
      `SELECT ${selectFields} FROM users WHERE id = ?`,
      [req.user.id]
    );

    if (users.length === 0) {
      return res.status(404).json({ error: '用户不存在' });
    }

    const user = users[0];
    user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);
    if (user.chat_background) {
      user.chat_background = normalizeAvatarUrl(req, user.chat_background);
    }
    if (user.chat_background_opacity != null) {
      user.chat_background_opacity = Number(user.chat_background_opacity);
    }

    res.json({ user });
  } catch (error) {
    console.error('获取用户信息错误:', error);
    res.status(500).json({ error: '获取用户信息失败' });
  }
});

// 更新用户信息
router.put('/profile', authenticate, async (req, res) => {
  try {
    const { nickname, avatar_url, theme_color, chat_background, chat_background_opacity } = req.body;

    const updates = {};
    if (nickname !== undefined) updates.nickname = nickname;
    if (avatar_url !== undefined) updates.avatar_url = avatar_url;
    if (theme_color !== undefined) updates.theme_color = theme_color;
    if (chat_background !== undefined) updates.chat_background = chat_background;
    if (chat_background_opacity !== undefined) updates.chat_background_opacity = chat_background_opacity;

    if (Object.keys(updates).length === 0) {
      return res.status(400).json({ error: '没有要更新的字段' });
    }

    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME IN ('theme_color', 'chat_background', 'chat_background_opacity')`,
      [process.env.DB_NAME || 'message_db']
    );

    const existingColumns = columns.map(col => col.COLUMN_NAME);
    const finalUpdates = {};
    const finalValues = [];

    if (updates.nickname !== undefined) {
      finalUpdates.nickname = updates.nickname;
      finalValues.push(updates.nickname);
    }
    if (updates.avatar_url !== undefined) {
      finalUpdates.avatar_url = updates.avatar_url;
      finalValues.push(updates.avatar_url);
    }
    if (updates.theme_color !== undefined && existingColumns.includes('theme_color')) {
      finalUpdates.theme_color = updates.theme_color;
      finalValues.push(updates.theme_color);
    }
    if (updates.chat_background !== undefined && existingColumns.includes('chat_background')) {
      finalUpdates.chat_background = updates.chat_background;
      finalValues.push(updates.chat_background);
    }
    if (updates.chat_background_opacity !== undefined && existingColumns.includes('chat_background_opacity')) {
      finalUpdates.chat_background_opacity = updates.chat_background_opacity;
      finalValues.push(updates.chat_background_opacity);
    }

    if (finalValues.length === 0) {
      return res.status(400).json({ error: '没有可更新的字段' });
    }

    const finalSetClause = Object.keys(finalUpdates).map(key => `${key} = ?`).join(', ');
    finalValues.push(req.user.id);

    await pool.execute(
      `UPDATE users SET ${finalSetClause} WHERE id = ?`,
      finalValues
    );

    let selectFields = 'id, email, nickname, avatar_url, created_at';
    if (existingColumns.includes('theme_color')) selectFields += ', theme_color';
    if (existingColumns.includes('chat_background')) selectFields += ', chat_background';
    if (existingColumns.includes('chat_background_opacity')) selectFields += ', chat_background_opacity';

    const [users] = await pool.execute(
      `SELECT ${selectFields} FROM users WHERE id = ?`,
      [req.user.id]
    );

    if (users.length === 0) {
      return res.status(404).json({ error: '用户不存在' });
    }

    const user = users[0];
    user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);
    if (user.chat_background) {
      user.chat_background = normalizeAvatarUrl(req, user.chat_background);
    }
    if (user.chat_background_opacity != null) {
      user.chat_background_opacity = Number(user.chat_background_opacity);
    }

    res.json({ user });
  } catch (error) {
    console.error('更新用户信息错误:', error);
    res.status(500).json({ error: '更新用户信息失败' });
  }
});

// 上报设备推送 token（APNs / HarmonyOS，仅更新请求体中提供的字段）
router.put('/device-token', (req, res, next) => {
  const body = req.body || {};
  const hasApns = typeof body.apns_device_token === 'string' && body.apns_device_token.length > 0;
  const harmonyRaw = body.harmony_device_token ?? body.ohos_push_token;
  const hasHarmony = typeof harmonyRaw === 'string' && harmonyRaw.length > 0;
  const hasAuth = !!(req.headers.authorization && req.headers.authorization.startsWith('Bearer '));
  console.log('[User] PUT /device-token, apns:', hasApns, 'harmony:', hasHarmony, ', auth:', hasAuth ? 'yes' : 'no');
  next();
}, authenticate, async (req, res) => {
  try {
    const body = req.body || {};
    const updates = {};

    if (body.apns_device_token !== undefined) {
      if (typeof body.apns_device_token !== 'string' || body.apns_device_token.length < 10) {
        return res.status(400).json({ error: 'apns_device_token 须为有效字符串' });
      }
      // 规范化：偶发出现两次 token 拼接（128/160 hex），取最后一段 64 hex
      let token = String(body.apns_device_token).trim().toLowerCase().replace(/[^0-9a-f]/g, '');
      if (token.length > 64) {
        token = token.slice(-64);
      }
      if (token.length < 16) {
        return res.status(400).json({ error: 'apns_device_token 格式无效' });
      }
      updates.apns_device_token = token;
      const envRaw = String(body.apns_env || '').toLowerCase();
      updates.apns_env = (envRaw === 'production' || envRaw === 'prod') ? 'production' : 'sandbox';
      if (typeof body.apns_bundle_id === 'string' && body.apns_bundle_id.trim().length > 0) {
        updates.apns_bundle_id = body.apns_bundle_id.trim();
      }
    }

    const harmonyToken = body.harmony_device_token ?? body.ohos_push_token;
    if (body.harmony_device_token !== undefined || body.ohos_push_token !== undefined) {
      if (typeof harmonyToken !== 'string' || harmonyToken.length < 10) {
        return res.status(400).json({ error: 'harmony_device_token / ohos_push_token 须为有效字符串' });
      }
      updates.harmony_device_token = harmonyToken;
    }

    if (Object.keys(updates).length === 0) {
      return res.status(400).json({
        error: '请提供 apns_device_token 和/或 harmony_device_token（ohos_push_token）'
      });
    }

    const dbName = process.env.DB_NAME || 'message';
    const columnNames = Object.keys(updates);
    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME IN (${columnNames.map(() => '?').join(',')})`,
      [dbName, ...columnNames]
    );
    const existing = new Set(columns.map((c) => c.COLUMN_NAME));
    const missing = columnNames.filter((c) => !existing.has(c));
    if (missing.length > 0) {
      console.error('[User] PUT /device-token 缺少列:', missing.join(', '));
      return res.status(400).json({ error: `服务端未启用推送字段（${missing.join(', ')}）` });
    }

    const setClause = columnNames.map((k) => `${k} = ?`).join(', ');
    const values = columnNames.map((k) => updates[k]);
    values.push(req.user.id);

    await pool.execute(`UPDATE users SET ${setClause} WHERE id = ?`, values);
    console.log('[User] 已更新 device token, userId=', req.user.id, ', fields=', columnNames.join(', '));

    res.json({ message: '已更新设备token', updated: columnNames });
  } catch (e) {
    console.error('[User] 更新 device token 失败:', e);
    res.status(500).json({ error: '更新设备token失败' });
  }
});

// 删除账户（永久删除，符合App Store要求）
router.delete('/account', authenticate, async (req, res) => {
  let connection;
  try {
    const userId = req.user.id;
    console.log(`🗑️ [Account Deletion] 用户 ${userId} 请求删除账户`);

    connection = await pool.getConnection();
    await connection.beginTransaction();

    try {
      const [momentResults] = await connection.execute(
        'SELECT id FROM moments WHERE user_id = ?',
        [userId]
      );
      const momentIds = momentResults.map(m => m.id);

      if (momentIds.length > 0) {
        const placeholders = momentIds.map(() => '?').join(',');
        await connection.execute(
          `DELETE FROM moment_comments WHERE moment_id IN (${placeholders})`,
          momentIds
        );
        await connection.execute(
          `DELETE FROM moment_likes WHERE moment_id IN (${placeholders})`,
          momentIds
        );
      }
      await connection.execute('DELETE FROM moments WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM moment_likes WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM moment_comments WHERE user_id = ?', [userId]);

      await connection.execute(
        'DELETE FROM friendships WHERE user_id = ? OR friend_id = ?',
        [userId, userId]
      );

      const [sessionResults] = await connection.execute(
        'SELECT id FROM chat_sessions WHERE user_id = ?',
        [userId]
      );
      const sessionIds = sessionResults.map(s => s.id);

      if (sessionIds.length > 0) {
        const placeholders = sessionIds.map(() => '?').join(',');
        await connection.execute(
          `DELETE FROM messages WHERE session_id IN (${placeholders})`,
          sessionIds
        );
      }
      await connection.execute('DELETE FROM messages WHERE sender_id = ? OR receiver_id = ?', [userId, userId]);
      await connection.execute('DELETE FROM chat_sessions WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM chat_sessions WHERE target_user_id = ?', [userId]);

      await connection.execute('DELETE FROM virtual_characters WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM user_chat_styles WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM user_accounts WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM notifications WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM ai_usage_daily WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM user_ai_credits WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM iap_transactions WHERE user_id = ?', [userId]);
      await connection.execute('DELETE FROM verification_codes WHERE email = (SELECT email FROM users WHERE id = ?)', [userId]);
      await connection.execute('DELETE FROM users WHERE id = ?', [userId]);

      await connection.commit();
      console.log(`✅ [Account Deletion] 用户 ${userId} 账户已永久删除`);

      res.json({ message: '账户已永久删除', deleted: true });
    } catch (error) {
      await connection.rollback();
      throw error;
    }
  } catch (error) {
    console.error('❌ [Account Deletion] 删除账户失败:', error);
    if (connection) {
      try {
        await connection.rollback();
      } catch (rollbackError) {
        console.error('回滚失败:', rollbackError);
      }
    }
    res.status(500).json({ error: '删除账户失败，请稍后重试' });
  } finally {
    if (connection) {
      connection.release();
    }
  }
});

// 管理端点：查询用户（生产默认关闭，需 ALLOW_ADMIN_USER_QUERY=true + adminAuth）
router.get('/admin/query', allowAdminUserQuery, async (req, res) => {
  try {
    const { q } = req.query;

    if (!q) {
      return res.status(400).json({ error: '缺少查询参数 q' });
    }

    const [exactMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE nickname = ?`,
      [q]
    );

    const [caseInsensitive] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE LOWER(nickname) = LOWER(?)`,
      [q]
    );

    const [fuzzyMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE nickname LIKE ? OR LOWER(nickname) LIKE ?`,
      [`%${q}%`, `%${q.toLowerCase()}%`]
    );

    const [searchLogic] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND LOWER(nickname) LIKE LOWER(?))
       )
       LIMIT 20`,
      [`%${q}%`, `%${q}%`]
    );

    res.json({
      query: q,
      exactMatch,
      caseInsensitive,
      fuzzyMatch,
      searchLogic,
      summary: {
        exactCount: exactMatch.length,
        caseInsensitiveCount: caseInsensitive.length,
        fuzzyCount: fuzzyMatch.length,
        searchLogicCount: searchLogic.length
      }
    });
  } catch (error) {
    console.error('❌ [Admin Query] 查询失败:', error);
    res.status(500).json({ error: '查询失败' });
  }
});

// 批量在线状态（须在 /:userId 之前）
router.get('/online-status', authenticate, async (req, res) => {
  try {
    const { isUserOnline } = require('../socket/socketHandler');
    const raw = String(req.query.ids || '').trim();
    if (!raw) {
      return res.json({ online: {} });
    }
    const ids = [...new Set(
      raw
        .split(',')
        .map((s) => parseInt(s.trim(), 10))
        .filter((n) => Number.isFinite(n) && n > 0)
    )].slice(0, 100);

    const selfId = req.user.id;
    const otherIds = ids.filter((id) => id !== selfId);

    let allowed = new Set(ids.includes(selfId) ? [selfId] : []);
    if (otherIds.length > 0) {
      const placeholders = otherIds.map(() => '?').join(',');
      const [friends] = await pool.execute(
        `SELECT friend_id AS uid FROM friendships
         WHERE user_id = ? AND status = 'accepted' AND friend_id IN (${placeholders})
         UNION
         SELECT user_id AS uid FROM friendships
         WHERE friend_id = ? AND status = 'accepted' AND user_id IN (${placeholders})`,
        [selfId, ...otherIds, selfId, ...otherIds]
      );
      for (const row of friends) {
        allowed.add(parseInt(row.uid, 10));
      }
    }

    const online = {};
    for (const id of ids) {
      if (!allowed.has(id)) continue;
      online[String(id)] = isUserOnline(id);
    }
    res.json({ online });
  } catch (error) {
    console.error('获取在线状态错误:', error);
    res.status(500).json({ error: '获取在线状态失败' });
  }
});

// 根据ID获取用户信息（公开信息，不包含 email）
// ⚠️ 必须放在 /search、/profile、/admin/* 等字面路径之后
router.get('/:userId', authenticate, async (req, res) => {
  try {
    const userId = parseInt(req.params.userId, 10);

    if (isNaN(userId)) {
      return res.status(400).json({ error: '无效的用户ID' });
    }

    const [users] = await pool.execute(
      'SELECT id, nickname, avatar_url, created_at FROM users WHERE id = ?',
      [userId]
    );

    if (users.length === 0) {
      return res.status(404).json({ error: '用户不存在' });
    }

    const user = users[0];
    user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);

    res.json({ user });
  } catch (error) {
    console.error('获取用户信息错误:', error);
    res.status(500).json({ error: '获取用户信息失败' });
  }
});

module.exports = router;
