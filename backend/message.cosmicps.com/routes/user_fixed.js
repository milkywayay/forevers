//user.js
const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');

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

// 根据ID获取用户信息（公开信息）
router.get('/:userId', authenticate, async (req, res) => {
  try {
    const userId = parseInt(req.params.userId);
    
    if (isNaN(userId)) {
      return res.status(400).json({ error: '无效的用户ID' });
    }

    const [users] = await pool.execute(
      'SELECT id, email, nickname, avatar_url, created_at FROM users WHERE id = ?',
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

// 获取用户信息
router.get('/profile', authenticate, async (req, res) => {
  try {
    // 动态选择字段（兼容未迁移的库）
    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' 
         AND COLUMN_NAME IN ('theme_color', 'chat_background', 'chat_background_opacity')`,
      [process.env.DB_NAME || 'message']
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

    // 如果avatar_url是相对路径，转换为完整URL
    const user = users[0];
    user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);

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
    console.log('📸 [Backend] 收到更新用户资料请求');
    console.log('📸 [Backend] 用户ID:', req.user.id);
    console.log('📸 [Backend] 请求体:', JSON.stringify({ nickname, avatar_url, theme_color, chat_background, chat_background_opacity }, null, 2));
    
    const updates = {};
    const values = [];

    if (nickname !== undefined) {
      updates.nickname = nickname;
      values.push(nickname);
      console.log('📸 [Backend] 将更新昵称:', nickname);
    }

    if (avatar_url !== undefined) {
      updates.avatar_url = avatar_url;
      values.push(avatar_url);
      console.log('📸 [Backend] 将更新头像URL:', avatar_url);
    }

    if (theme_color !== undefined) {
      updates.theme_color = theme_color;
      values.push(theme_color);
      console.log('📸 [Backend] 将更新主题颜色:', theme_color);
    }

    if (chat_background !== undefined) {
      updates.chat_background = chat_background;
      values.push(chat_background);
      console.log('📸 [Backend] 将更新聊天背景:', chat_background);
    }

    if (chat_background_opacity !== undefined) {
      updates.chat_background_opacity = chat_background_opacity;
      values.push(chat_background_opacity);
      console.log('📸 [Backend] 将更新聊天背景透明度:', chat_background_opacity);
    }

    if (values.length === 0) {
      console.log('📸 [Backend] ❌ 没有要更新的字段');
      return res.status(400).json({ error: '没有要更新的字段' });
    }

    // 检查字段是否存在，如果不存在则跳过更新（兼容线上未迁移时的新增字段）
    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME IN ('theme_color', 'chat_background', 'chat_background_opacity')`,
      [process.env.DB_NAME || 'message']
    );
    
    const existingColumns = columns.map(col => col.COLUMN_NAME);
    const finalUpdates = {};
    const finalValues = [];
    
    // 只更新存在的字段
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
      console.log('📸 [Backend] ❌ 没有可更新的字段');
      return res.status(400).json({ error: '没有可更新的字段' });
    }
    
    const finalSetClause = Object.keys(finalUpdates).map(key => `${key} = ?`).join(', ');
    finalValues.push(req.user.id);
    
    console.log('📸 [Backend] 最终SQL更新语句:', `UPDATE users SET ${finalSetClause} WHERE id = ?`);
    console.log('📸 [Backend] 最终更新值:', finalValues);

    await pool.execute(
      `UPDATE users SET ${finalSetClause} WHERE id = ?`,
      finalValues
    );

    // 查询用户信息，根据字段是否存在选择查询
    let selectFields = 'id, email, nickname, avatar_url, created_at';
    if (existingColumns.includes('theme_color')) {
      selectFields += ', theme_color';
    }
    if (existingColumns.includes('chat_background')) {
      selectFields += ', chat_background';
    }
    if (existingColumns.includes('chat_background_opacity')) {
      selectFields += ', chat_background_opacity';
    }
    
    const [users] = await pool.execute(
      `SELECT ${selectFields} FROM users WHERE id = ?`,
      [req.user.id]
    );

    if (users.length === 0) {
      console.log('📸 [Backend] ❌ 更新后查询用户失败，用户不存在');
      return res.status(404).json({ error: '用户不存在' });
    }

    // 如果avatar_url是相对路径，转换为完整URL
    const user = users[0];
    user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);

    console.log('📸 [Backend] ✅ 更新成功，返回用户信息:');
    console.log('📸 [Backend]   - ID:', user.id);
    console.log('📸 [Backend]   - 昵称:', user.nickname);
    console.log('📸 [Backend]   - 头像URL:', user.avatar_url);
    console.log('📸 [Backend]   - 主题颜色:', user.theme_color);
    console.log('📸 [Backend]   - 聊天背景:', user.chat_background);
    console.log('📸 [Backend] 返回的完整用户对象:', JSON.stringify(user, null, 2));

    res.json({ user });
  } catch (error) {
    console.error('📸 [Backend] ❌ 更新用户信息错误:', error);
    res.status(500).json({ error: '更新用户信息失败' });
  }
});

// 上报设备推送 token（可选，用于 APNs）
router.put('/device-token', authenticate, async (req, res) => {
  try {
    const { apns_device_token } = req.body || {};
    if (!apns_device_token || typeof apns_device_token !== 'string') {
      return res.status(400).json({ error: '缺少 apns_device_token' });
    }

    // 列是否存在（兼容未迁移的库）
    const [columns] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'apns_device_token'`,
      [process.env.DB_NAME || 'message']
    );
    if (columns.length === 0) {
      return res.status(400).json({ error: '服务端未启用推送字段（apns_device_token）' });
    }

    await pool.execute(
      `UPDATE users SET apns_device_token = ? WHERE id = ?`,
      [apns_device_token, req.user.id]
    );

    res.json({ message: '已更新设备token' });
  } catch (e) {
    console.error('[User] 更新 device token 失败:', e);
    res.status(500).json({ error: '更新设备token失败' });
  }
});

// 搜索用户（用于添加好友/开始聊天）
router.get('/search', authenticate, async (req, res) => {
  try {
    const { q } = req.query;

    if (!q || q.length < 2) {
      return res.status(400).json({ error: '搜索关键词至少2个字符' });
    }

    // 清理搜索关键词：去除首尾空格
    const searchQuery = q.trim();
    const searchPattern = `%${searchQuery}%`;
    
    console.log(`🔍 [User Search] 用户 ${req.user.id} 搜索关键词: "${searchQuery}"`);
    console.log(`🔍 [User Search] 搜索模式: "${searchPattern}"`);

    // 隐私保护：不返回 email，只返回公开信息
    // 搜索时仍然可以通过 email 匹配，但不返回给前端
    // 使用 LOWER() 确保大小写不敏感搜索，处理 nickname 可能为 NULL 的情况
    const [users] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND LOWER(nickname) LIKE LOWER(?))
       ) AND id != ?
       LIMIT 20`,
      [searchPattern, searchPattern, req.user.id]
    );

    console.log(`🔍 [User Search] 找到 ${users.length} 个用户`);
    if (users.length > 0) {
      console.log(`🔍 [User Search] 匹配的用户ID: ${users.map(u => u.id).join(', ')}`);
      users.forEach(user => {
        console.log(`🔍 [User Search]   - ID: ${user.id}, 昵称: ${user.nickname || '(无)'}, 头像: ${user.avatar_url || '(无)'}`);
      });
    } else {
      // 如果没有找到，尝试调试查询
      console.log(`🔍 [User Search] 调试：尝试查询所有用户（排除自己）`);
      const [allUsers] = await pool.execute(
        `SELECT id, email, nickname FROM users WHERE id != ? LIMIT 5`,
        [req.user.id]
      );
      console.log(`🔍 [User Search] 数据库中存在的用户示例:`);
      allUsers.forEach(u => {
        console.log(`🔍 [User Search]   - ID: ${u.id}, Email: ${u.email}, 昵称: ${u.nickname || '(无)'}`);
        // 检查是否匹配
        const emailMatch = u.email && u.email.toLowerCase().includes(searchQuery.toLowerCase());
        const nicknameMatch = u.nickname && u.nickname.toLowerCase().includes(searchQuery.toLowerCase());
        console.log(`🔍 [User Search]     Email匹配: ${emailMatch}, 昵称匹配: ${nicknameMatch}`);
      });
    }

    users.forEach(user => {
      user.avatar_url = normalizeAvatarUrl(req, user.avatar_url);
    });

    res.json({ users });
  } catch (error) {
    console.error('❌ [User Search] 搜索用户错误:', error);
    console.error('❌ [User Search] 错误堆栈:', error.stack);
    res.status(500).json({ error: '搜索用户失败' });
  }
});

module.exports = router;
