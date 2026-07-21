const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { sendToDeviceToken } = require('../services/push');
const { getIO, emitToUser } = require('../services/realtime');

function normalizeUrl(req, url) {
  if (!url) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  if (url.startsWith('/')) {
    const protocol = req.protocol;
    const host = req.get('host');
    return `${protocol}://${host}${url}`;
  }
  return url;
}

// 获取已删除但允许AI评论的好友（用于 AI 模拟评论等）
router.get('/deleted-ai-enabled', authenticate, async (req, res) => {
  try {
    const [friends] = await pool.execute(`
      SELECT f.*, u.id as friend_user_id, u.nickname, u.avatar_url
      FROM friendships f
      JOIN users u ON f.friend_id = u.id
      WHERE f.user_id = ? AND f.status = 'deleted' AND f.ai_comment_enabled = TRUE
    `, [req.user.id]);
    friends.forEach(friend => {
      friend.avatar_url = normalizeUrl(req, friend.avatar_url);
    });
    res.json({ friends });
  } catch (error) {
    console.error('获取已删除好友错误:', error);
    res.status(500).json({ error: '获取已删除好友失败' });
  }
});

// 获取全部已删除的好友（用于「已删除的好友」列表，可开关 AI 续聊）
router.get('/deleted', authenticate, async (req, res) => {
  try {
    const [friends] = await pool.execute(`
      SELECT f.*, u.id as friend_user_id, u.nickname, u.avatar_url
      FROM friendships f
      JOIN users u ON f.friend_id = u.id
      WHERE f.user_id = ? AND f.status = 'deleted'
      ORDER BY f.updated_at DESC
    `, [req.user.id]);
    friends.forEach(friend => {
      friend.avatar_url = normalizeUrl(req, friend.avatar_url);
    });
    res.json({ friends });
  } catch (error) {
    console.error('获取已删除好友列表错误:', error);
    res.status(500).json({ error: '获取失败' });
  }
});

// 查询与某用户的好友关系状态（用于动态页点头像加好友）
router.get('/status/:userId', authenticate, async (req, res) => {
  try {
    const targetId = parseInt(req.params.userId, 10);
    if (!Number.isFinite(targetId) || targetId < 1) {
      return res.status(400).json({ error: '无效的用户ID' });
    }
    if (targetId === req.user.id) {
      return res.json({ is_self: true, status: 'self', can_request: false });
    }

    const [blocked] = await pool.execute(
      `SELECT user_id FROM friendships
       WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
         AND status = 'blocked' LIMIT 1`,
      [req.user.id, targetId, targetId, req.user.id]
    );
    if (blocked.length > 0) {
      const iBlocked = Number(blocked[0].user_id) === req.user.id;
      return res.json({
        is_self: false,
        status: 'blocked',
        direction: iBlocked ? 'outgoing' : 'incoming',
        can_request: false,
      });
    }

    const [accepted] = await pool.execute(
      `SELECT 1 FROM friendships
       WHERE user_id = ? AND friend_id = ? AND status = 'accepted' LIMIT 1`,
      [req.user.id, targetId]
    );
    if (accepted.length > 0) {
      return res.json({ is_self: false, status: 'accepted', can_request: false });
    }

    const [outgoing] = await pool.execute(
      `SELECT 1 FROM friendships
       WHERE user_id = ? AND friend_id = ? AND status = 'pending' LIMIT 1`,
      [req.user.id, targetId]
    );
    if (outgoing.length > 0) {
      return res.json({ is_self: false, status: 'pending_outgoing', can_request: false });
    }

    const [incoming] = await pool.execute(
      `SELECT 1 FROM friendships
       WHERE user_id = ? AND friend_id = ? AND status = 'pending' LIMIT 1`,
      [targetId, req.user.id]
    );
    if (incoming.length > 0) {
      return res.json({ is_self: false, status: 'pending_incoming', can_request: false });
    }

    return res.json({ is_self: false, status: 'none', can_request: true });
  } catch (error) {
    console.error('获取好友关系状态错误:', error);
    res.status(500).json({ error: '获取好友关系状态失败' });
  }
});

// 添加好友/发送好友请求
router.post('/request', authenticate, async (req, res) => {
  try {
    const friendId = parseInt(req.body.friend_id, 10);
    console.log(`📨 [request] me(req.user.id)=${req.user.id} 向 friendId=${friendId} 发送好友请求`);
    if (!Number.isFinite(friendId) || friendId < 1 || friendId === req.user.id) {
      return res.status(400).json({ error: '无效的好友ID' });
    }

    // 仅 pending / accepted 视为阻塞；deleted 允许重新发起请求（否则删好友后永远无法再加）
    const [active] = await pool.execute(
      `SELECT id FROM friendships
       WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
       AND status IN ('pending', 'accepted')`,
      [req.user.id, friendId, friendId, req.user.id]
    );

    if (active.length > 0) {
      return res.status(400).json({ error: '已经是好友或已有待处理请求', code: 'FRIEND_REQUEST_EXISTS' });
    }

    // 拉黑拦截：任一方向存在 blocked 则不允许发起请求（否则会触发 UNIQUE 冲突 500）
    const [blockedRows] = await pool.execute(
      `SELECT user_id FROM friendships
       WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
       AND status = 'blocked'`,
      [req.user.id, friendId, friendId, req.user.id]
    );
    if (blockedRows.length > 0) {
      const iBlocked = blockedRows.some(r => Number(r.user_id) === req.user.id);
      return res.status(403).json({
        error: iBlocked ? '你已拉黑该用户，请先解除拉黑' : '无法添加该用户',
        code: iBlocked ? 'YOU_BLOCKED_TARGET' : 'BLOCKED_BY_TARGET'
      });
    }

    // 若曾删除过该方向关系，将 deleted 复活为 pending，避免 UNIQUE(user_id,friend_id) 下 INSERT 失败
    const [upd] = await pool.execute(
      `UPDATE friendships SET status = 'pending', updated_at = NOW()
       WHERE user_id = ? AND friend_id = ? AND status = 'deleted'`,
      [req.user.id, friendId]
    );

    if (!upd.affectedRows) {
      await pool.execute(
        'INSERT INTO friendships (user_id, friend_id, status) VALUES (?, ?, "pending")',
        [req.user.id, friendId]
      );
    }

    const requesterName = req.user.nickname || req.user.email || '有人';

    // 推送：给被请求方发 APNs（锁屏/后台弹窗，与聊天消息同一通道）
    try {
      const [[target]] = await pool.execute(
        'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
        [friendId]
      );
      const deviceToken = target?.apns_device_token;
      const pushResult = await sendToDeviceToken(deviceToken, {
        title: '好友请求',
        body: `${requesterName} 请求添加你为好友`,
        category: 'FRIEND_REQUEST',
        badge: 1,
        payload: {
          type: 'friend_request',
          requester_id: req.user.id,
          requester_nickname: requesterName,
        },
        apnsEnv: target?.apns_env,
        bundleId: target?.apns_bundle_id,
      });
      if (pushResult.ok) {
        console.log('📡 [Friendship] ✅ 好友请求 APNs 已发送至 user', friendId);
      } else {
        console.log(
          '📡 [Friendship] 好友请求 APNs 未送达:',
          pushResult.reason || pushResult.error || JSON.stringify(pushResult.failed || '')
        );
      }
    } catch (e) {
      console.warn('好友请求推送失败:', e.message);
    }

    // 实时通知：对方在线时刷新请求列表
    try {
      const io = getIO();
      if (io) {
        io.to(`user_${friendId}`).emit('friend_request', {
          requester_id: req.user.id,
          requester_nickname: requesterName
        });
      }
    } catch (e) {
      console.warn('好友请求 socket 通知失败:', e.message);
    }

    res.json({ message: '好友请求已发送' });
  } catch (error) {
    console.error('发送好友请求错误:', error);
    res.status(500).json({ error: '发送好友请求失败' });
  }
});

// 接受好友请求
router.post('/accept/:friendId', authenticate, async (req, res) => {
  try {
    const friendId = parseInt(req.params.friendId, 10);
    console.log(`🤝 [accept] me(req.user.id)=${req.user.id} 尝试接受来自 friendId=${friendId} 的请求`);
    if (!Number.isFinite(friendId) || friendId < 1) {
      return res.status(400).json({ error: '无效的好友ID', code: 'INVALID_FRIEND_ID' });
    }

    // 诊断：打印该用户当前所有相关 friendships 行，定位“看得到却接受失败”
    try {
      const [diag] = await pool.execute(
        `SELECT id,user_id,friend_id,status FROM friendships
         WHERE user_id IN (?, ?) OR friend_id IN (?, ?)`,
        [friendId, req.user.id, friendId, req.user.id]
      );
      console.log(`🤝 [accept] 相关 friendships 行:`, JSON.stringify(diag));
    } catch (e) {
      console.log('🤝 [accept] 诊断查询失败:', e.message);
    }

    // 接受请求：两步（更新 pending→accepted、建立反向关系）需原子化，避免出现单向好友
    const conn = await pool.getConnection();
    try {
      await conn.beginTransaction();

      const [requests] = await conn.execute(
        'SELECT id FROM friendships WHERE user_id = ? AND friend_id = ? AND status = "pending"',
        [friendId, req.user.id]
      );

      if (requests.length === 0) {
        console.log(`🤝 [accept] ❌ 未找到 pending 行: user_id=${friendId} AND friend_id=${req.user.id}`);
        const [alreadyFriends] = await conn.execute(
          `SELECT id FROM friendships
           WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
           AND status = 'accepted'`,
          [friendId, req.user.id, req.user.id, friendId]
        );
        await conn.rollback();
        conn.release();
        if (alreadyFriends.length > 0) {
          return res.json({ message: '已是好友', code: 'ALREADY_FRIENDS' });
        }
        return res.status(404).json({
          error: '没有待处理的好友请求，可能已处理或已过期',
          code: 'NO_PENDING_REQUEST'
        });
      }

      await conn.execute(
        'UPDATE friendships SET status = "accepted" WHERE user_id = ? AND friend_id = ?',
        [friendId, req.user.id]
      );

      await conn.execute(
        'INSERT INTO friendships (user_id, friend_id, status) VALUES (?, ?, "accepted") ON DUPLICATE KEY UPDATE status = "accepted"',
        [req.user.id, friendId]
      );

      await conn.commit();
      conn.release();
    } catch (txErr) {
      await conn.rollback();
      conn.release();
      throw txErr;
    }

    // 自动给添加方（friendId）发一条消息「We are family～」（以通过方身份发送）
    const accepterId = req.user.id;
    const requesterId = parseInt(friendId, 10);
    const welcomeContent = 'We are family～';
    try {
      let bSessionId = null;
      let aSessionId = null;
      const [bSessions] = await pool.execute(
        `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
        [accepterId, requesterId]
      );
      if (bSessions.length > 0) {
        bSessionId = bSessions[0].id;
      } else {
        const [br] = await pool.execute(
          `INSERT INTO chat_sessions (user_id, chat_type, target_user_id, title, last_message_at) VALUES (?, 'real', ?, NULL, NOW())`,
          [accepterId, requesterId]
        );
        bSessionId = br.insertId;
      }
      const [aSessions] = await pool.execute(
        `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
        [requesterId, accepterId]
      );
      if (aSessions.length > 0) {
        aSessionId = aSessions[0].id;
      } else {
        const [ar] = await pool.execute(
          `INSERT INTO chat_sessions (user_id, chat_type, target_user_id, title, last_message_at) VALUES (?, 'real', ?, NULL, NOW())`,
          [requesterId, accepterId]
        );
        aSessionId = ar.insertId;
      }
      await pool.execute(
        `INSERT INTO messages (session_id, sender_id, receiver_id, content, message_type) VALUES (?, ?, ?, ?, 'text')`,
        [bSessionId, accepterId, requesterId, welcomeContent]
      );
      const [aMsg] = await pool.execute(
        `INSERT INTO messages (session_id, sender_id, receiver_id, content, message_type) VALUES (?, ?, ?, ?, 'text')`,
        [aSessionId, accepterId, requesterId, welcomeContent]
      );
      const receiverMessageId = aMsg.insertId;
      await pool.execute('UPDATE chat_sessions SET last_message_at = NOW() WHERE id IN (?, ?)', [bSessionId, aSessionId]);
      const io = getIO();
      if (io && aSessionId != null) {
        const accepterName = req.user.nickname || req.user.email || '有人';
        const socketMessage = {
          id: receiverMessageId,
          session_id: aSessionId,
          sender_id: accepterId,
          receiver_id: requesterId,
          content: welcomeContent,
          message_type: 'text',
          sender_nickname: accepterName,
          sender_avatar: req.user.avatar_url || null,
          is_ai_generated: false,
          is_recalled: false,
          is_read: 0
        };
        io.to(`user_${requesterId}`).emit('new_message', socketMessage);
      }
    } catch (e) {
      console.warn('发送 We are family～ 消息失败:', e.message);
    }

    // 推送：通知添加方（friendId）「XXX 已通过你的好友请求」
    try {
      const [[target]] = await pool.execute(
        'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
        [friendId]
      );
      const deviceToken = target?.apns_device_token;
      const accepterName = req.user.nickname || req.user.email || '有人';
      const pushResult = await sendToDeviceToken(deviceToken, {
        title: '好友请求已通过',
        body: `${accepterName} 已通过你的好友请求`,
        category: 'FRIEND_ACCEPTED',
        badge: 1,
        payload: {
          type: 'friend_request_accepted',
          accepter_id: req.user.id,
          accepterId: req.user.id,
          accepter_nickname: accepterName,
        },
        apnsEnv: target?.apns_env,
        bundleId: target?.apns_bundle_id,
      });
      if (pushResult.ok) {
        console.log('📡 [Friendship] ✅ 好友通过 APNs 已发送至 user', friendId);
      }
    } catch (e) {
      console.warn('好友通过推送失败:', e.message);
    }

    // 前台 Socket：通知请求方刷新好友列表
    try {
      emitToUser(friendId, 'friend_request_accepted', {
        accepter_id: req.user.id,
        accepterId: req.user.id,
        accepter_nickname: req.user.nickname || req.user.email || '有人',
      });
    } catch (e) {
      console.warn('好友通过 Socket 失败:', e.message);
    }

    res.json({ message: '好友请求已接受' });
  } catch (error) {
    console.error('接受好友请求错误:', error);
    res.status(500).json({ error: '接受好友请求失败' });
  }
});

// 获取好友列表
router.get('/list', authenticate, async (req, res) => {
  try {
    // 隐私保护：不返回 email
    const [friendships] = await pool.execute(
      `SELECT f.*, u.id as friend_user_id, u.nickname, u.avatar_url
       FROM friendships f
       JOIN users u ON f.friend_id = u.id
       WHERE f.user_id = ? AND f.status = 'accepted'
       ORDER BY f.updated_at DESC`,
      [req.user.id]
    );

    friendships.forEach(friend => {
      friend.avatar_url = normalizeUrl(req, friend.avatar_url);
    });

    res.json({ friends: friendships });
  } catch (error) {
    console.error('获取好友列表错误:', error);
    res.status(500).json({ error: '获取好友列表失败' });
  }
});

// 拒绝好友请求：仅删除对方发来的 pending 请求行，不污染其它状态（避免请求方误入"已删除的好友"）
router.post('/reject/:friendId', authenticate, async (req, res) => {
  try {
    const friendId = parseInt(req.params.friendId, 10);
    if (!Number.isFinite(friendId) || friendId < 1) {
      return res.status(400).json({ error: '无效的好友ID', code: 'INVALID_FRIEND_ID' });
    }
    console.log(`🚫 [reject] me(req.user.id)=${req.user.id} 拒绝来自 friendId=${friendId} 的请求`);
    const [result] = await pool.execute(
      'DELETE FROM friendships WHERE user_id = ? AND friend_id = ? AND status = "pending"',
      [friendId, req.user.id]
    );
    if (!result.affectedRows) {
      return res.status(404).json({ error: '没有待处理的好友请求', code: 'NO_PENDING_REQUEST' });
    }
    res.json({ message: '已拒绝好友请求' });
  } catch (error) {
    console.error('拒绝好友请求错误:', error);
    res.status(500).json({ error: '拒绝好友请求失败' });
  }
});

// 删除好友：仅对已是好友(accepted)的关系双向置为 deleted
router.delete('/:friendId', authenticate, async (req, res) => {
  try {
    const friendId = parseInt(req.params.friendId, 10);
    if (!Number.isFinite(friendId) || friendId < 1) {
      return res.status(400).json({ error: '无效的好友ID', code: 'INVALID_FRIEND_ID' });
    }

    const [result] = await pool.execute(
      `UPDATE friendships SET status = "deleted"
       WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
       AND status = "accepted"`,
      [req.user.id, friendId, friendId, req.user.id]
    );

    if (!result.affectedRows) {
      return res.status(404).json({ error: '对方不是你的好友', code: 'NOT_FRIEND' });
    }

    res.json({ message: '好友已删除' });
  } catch (error) {
    console.error('删除好友错误:', error);
    res.status(500).json({ error: '删除好友失败' });
  }
});

// 拉黑用户：我方关系置为 blocked，并解除对方对我的好友关系（防止其继续发消息/看朋友圈）
router.post('/block/:friendId', authenticate, async (req, res) => {
  const friendId = parseInt(req.params.friendId, 10);
  if (!Number.isFinite(friendId) || friendId < 1 || friendId === req.user.id) {
    return res.status(400).json({ error: '无效的好友ID', code: 'INVALID_FRIEND_ID' });
  }
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await conn.execute(
      `INSERT INTO friendships (user_id, friend_id, status) VALUES (?, ?, 'blocked')
       ON DUPLICATE KEY UPDATE status = 'blocked', updated_at = NOW()`,
      [req.user.id, friendId]
    );
    await conn.execute(
      `UPDATE friendships SET status = 'deleted', updated_at = NOW()
       WHERE user_id = ? AND friend_id = ? AND status IN ('accepted','pending')`,
      [friendId, req.user.id]
    );
    await conn.commit();
    conn.release();
    res.json({ message: '已拉黑' });
  } catch (error) {
    await conn.rollback();
    conn.release();
    console.error('拉黑用户错误:', error);
    res.status(500).json({ error: '拉黑失败' });
  }
});

// 解除拉黑：blocked → deleted（不自动恢复好友，需重新加好友）
router.post('/unblock/:friendId', authenticate, async (req, res) => {
  try {
    const friendId = parseInt(req.params.friendId, 10);
    if (!Number.isFinite(friendId) || friendId < 1) {
      return res.status(400).json({ error: '无效的好友ID', code: 'INVALID_FRIEND_ID' });
    }
    const [result] = await pool.execute(
      `UPDATE friendships SET status = 'deleted', updated_at = NOW()
       WHERE user_id = ? AND friend_id = ? AND status = 'blocked'`,
      [req.user.id, friendId]
    );
    if (!result.affectedRows) {
      return res.status(404).json({ error: '未拉黑该用户', code: 'NOT_BLOCKED' });
    }
    res.json({ message: '已解除拉黑' });
  } catch (error) {
    console.error('解除拉黑错误:', error);
    res.status(500).json({ error: '解除拉黑失败' });
  }
});

// 设置AI评论开关
router.put('/:friendId/ai-comment', authenticate, async (req, res) => {
  try {
    const { friendId } = req.params;
    const { enabled } = req.body;

    // 只允许对已删除的好友设置
    const [friendships] = await pool.execute(
      'SELECT * FROM friendships WHERE user_id = ? AND friend_id = ? AND status = "deleted"',
      [req.user.id, friendId]
    );

    if (friendships.length === 0) {
      return res.status(404).json({ error: '该用户不是已删除的好友' });
    }

    await pool.execute(
      'UPDATE friendships SET ai_comment_enabled = ? WHERE user_id = ? AND friend_id = ?',
      [enabled ? 1 : 0, req.user.id, friendId]
    );

    res.json({ message: enabled ? '已开启AI评论' : '已关闭AI评论' });
  } catch (error) {
    console.error('设置AI评论开关错误:', error);
    res.status(500).json({ error: '设置失败' });
  }
});

// 获取待处理的好友请求：对方发来的（incoming）+ 我发出的（outgoing）
router.get('/requests', authenticate, async (req, res) => {
  try {
    const myId = req.user.id;
    // 对方发来的：friend_id = 我，user_id = 对方
    const [incoming] = await pool.execute(
      `SELECT f.*, u.id as friend_user_id, u.nickname, u.avatar_url
       FROM friendships f
       JOIN users u ON f.user_id = u.id
       WHERE f.friend_id = ? AND f.status = 'pending'
       ORDER BY f.created_at DESC`,
      [myId]
    );
    // 我发出的：user_id = 我，friend_id = 对方
    const [outgoing] = await pool.execute(
      `SELECT f.*, u.id as friend_user_id, u.nickname, u.avatar_url
       FROM friendships f
       JOIN users u ON f.friend_id = u.id
       WHERE f.user_id = ? AND f.status = 'pending'
       ORDER BY f.created_at DESC`,
      [myId]
    );

    incoming.forEach(r => { r.avatar_url = normalizeUrl(req, r.avatar_url); });
    outgoing.forEach(r => { r.avatar_url = normalizeUrl(req, r.avatar_url); });

    res.json({
      requests: incoming,
      incoming,
      outgoing
    });
  } catch (error) {
    console.error('获取好友请求错误:', error);
    res.status(500).json({ error: '获取好友请求失败' });
  }
});

// 仅获取未读数量（红点用，不返回完整列表）
router.get('/requests/count', authenticate, async (req, res) => {
  try {
    const [[r]] = await pool.execute(
      'SELECT COUNT(*) as c FROM friendships WHERE friend_id = ? AND status = ?',
      [req.user.id, 'pending']
    );
    res.json({ incoming: r?.c ?? 0 });
  } catch (error) {
    console.error('获取好友请求数量错误:', error);
    res.status(500).json({ error: '获取失败' });
  }
});

module.exports = router;
