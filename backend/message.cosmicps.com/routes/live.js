const express = require('express');
const crypto = require('crypto');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { emitToUser, getIO } = require('../services/realtime');
const { buildCredentials, isConfigured } = require('../services/trtcUserSig');
const { sendLivePush } = require('../services/push');

function channelForLive(roomId) {
  return `live_${roomId}`;
}

function liveSocketRoom(roomId) {
  return `live_${roomId}`;
}

async function loadRoom(roomId) {
  const [rows] = await pool.execute(`SELECT * FROM live_rooms WHERE id = ?`, [roomId]);
  return rows[0] || null;
}

async function loadHost(userId) {
  const [hostRows] = await pool.execute(
    `SELECT id, nickname, avatar_url FROM users WHERE id = ?`,
    [userId]
  );
  return hostRows[0] || null;
}

function decorateRoom(room, host) {
  return {
    id: room.id,
    host_user_id: room.host_user_id,
    title: room.title,
    channel_name: room.channel_name,
    status: room.status,
    cover_url: room.cover_url,
    viewer_count: room.viewer_count || 0,
    guest_user_id: room.guest_user_id || null,
    created_at: room.created_at,
    ended_at: room.ended_at,
    host_nickname: host?.nickname || null,
    host_avatar: host?.avatar_url || null,
  };
}

async function notifyFriendsLiveStarted(hostId, decorated) {
  const [rows] = await pool.execute(
    `SELECT f.user_id, u.apns_device_token, u.apns_env, u.apns_bundle_id
     FROM friendships f
     JOIN users u ON u.id = f.user_id
     WHERE f.friend_id = ? AND f.status = 'accepted'`,
    [hostId]
  );
  const name = decorated.host_nickname || '好友';
  const title = '直播提醒';
  const body = `${name} 开播了：${decorated.title || '直播中'}`;

  for (const f of rows) {
    const friendId = f.user_id;
    let notificationId = null;
    try {
      const [ins] = await pool.execute(
        `INSERT INTO notifications (user_id, type, actor_id, live_id, is_read)
         VALUES (?, 'friend_live', ?, ?, FALSE)`,
        [friendId, hostId, decorated.id]
      );
      notificationId = ins.insertId;
    } catch (insErr) {
      console.warn('[Live] friend_live notification insert:', insErr.message || insErr);
    }

    emitToUser(friendId, 'live_started', decorated);
    emitToUser(friendId, 'new_notification', {
      id: notificationId,
      type: 'friend_live',
      actor_id: hostId,
      live_id: decorated.id,
      actor_nickname: name,
      comment_preview: decorated.title,
    });

    if (f.apns_device_token) {
      sendLivePush(f.apns_device_token, {
        title,
        body,
        liveId: decorated.id,
        hostId,
        apnsEnv: f.apns_env,
        bundleId: f.apns_bundle_id,
      }).catch((e) => console.warn('[Live] friend_live push:', e.message || e));
    }
  }
}

// GET /api/live/feed
router.get('/feed', authenticate, async (req, res) => {
  try {
    const [rooms] = await pool.execute(
      `SELECT r.*, u.nickname AS host_nickname, u.avatar_url AS host_avatar
       FROM live_rooms r
       JOIN users u ON u.id = r.host_user_id
       WHERE r.status = 'live'
       ORDER BY r.created_at DESC
       LIMIT 100`
    );
    res.json({
      rooms: rooms.map((r) => ({
        id: r.id,
        host_user_id: r.host_user_id,
        title: r.title,
        channel_name: r.channel_name,
        status: r.status,
        cover_url: r.cover_url,
        viewer_count: r.viewer_count || 0,
        guest_user_id: r.guest_user_id || null,
        created_at: r.created_at,
        host_nickname: r.host_nickname,
        host_avatar: r.host_avatar,
      })),
    });
  } catch (e) {
    console.error('[Live] feed:', e);
    res.status(500).json({ error: '获取直播列表失败' });
  }
});

// GET /api/live/:id — 单间详情（通知 Deep Link）
router.get('/:id', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.status(404).json({ error: '直播不存在' });
    const host = await loadHost(room.host_user_id);
    res.json({ room: decorateRoom(room, host) });
  } catch (e) {
    console.error('[Live] get:', e);
    res.status(500).json({ error: '获取直播失败' });
  }
});

// POST /api/live/start
router.post('/start', authenticate, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({ error: '直播服务未配置(TRTC)', code: 'TRTC_NOT_CONFIGURED' });
    }
    const title = String(req.body?.title || '直播中').trim().slice(0, 80) || '直播中';
    const coverUrl = req.body?.cover_url ? String(req.body.cover_url).slice(0, 500) : null;

    await pool.execute(
      `UPDATE live_rooms SET status = 'ended', ended_at = NOW(), guest_user_id = NULL
       WHERE host_user_id = ? AND status = 'live'`,
      [req.user.id]
    );

    const temp = `live_tmp_${crypto.randomBytes(6).toString('hex')}`;
    const [ins] = await pool.execute(
      `INSERT INTO live_rooms (host_user_id, title, channel_name, status, cover_url, viewer_count)
       VALUES (?, ?, ?, 'live', ?, 0)`,
      [req.user.id, title, temp, coverUrl]
    );
    const roomId = ins.insertId;
    const channelName = channelForLive(roomId);
    await pool.execute(`UPDATE live_rooms SET channel_name = ? WHERE id = ?`, [channelName, roomId]);

    const tokenInfo = buildCredentials({ userId: req.user.id, roomId: roomId, strRoomId: channelName });
    const host = await loadHost(req.user.id);
    const room = await loadRoom(roomId);
    const decorated = decorateRoom(room, host);

    emitToUser(req.user.id, 'live_started', decorated);
    notifyFriendsLiveStarted(req.user.id, decorated).catch((e) =>
      console.warn('[Live] notify friends:', e.message || e)
    );

    res.status(201).json({ room: decorated, trtc: tokenInfo });
  } catch (e) {
    if (e.code === 'TRTC_NOT_CONFIGURED') {
      return res.status(503).json({ error: e.message, code: e.code });
    }
    console.error('[Live] start:', e);
    res.status(500).json({ error: '开播失败' });
  }
});

// POST /api/live/:id/join
router.post('/:id/join', authenticate, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({ error: '直播服务未配置(TRTC)', code: 'TRTC_NOT_CONFIGURED' });
    }
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.status(404).json({ error: '直播不存在' });
    if (room.status !== 'live') return res.status(409).json({ error: '直播已结束' });

    const isHost = room.host_user_id === req.user.id;
    const isGuest = room.guest_user_id === req.user.id;
    const tokenInfo = buildCredentials({
      userId: req.user.id,
      roomId: roomId,
      strRoomId: room.channel_name,
    });

    if (!isHost) {
      await pool.execute(
        `UPDATE live_rooms SET viewer_count = viewer_count + 1 WHERE id = ? AND status = 'live'`,
        [roomId]
      );
    }

    const host = await loadHost(room.host_user_id);
    const fresh = await loadRoom(roomId);
    let role = 'audience';
    if (isHost) role = 'host';
    else if (isGuest) role = 'guest';

    res.json({
      room: decorateRoom(fresh, host),
      trtc: tokenInfo,
      role,
    });
  } catch (e) {
    if (e.code === 'TRTC_NOT_CONFIGURED') {
      return res.status(503).json({ error: e.message, code: e.code });
    }
    console.error('[Live] join:', e);
    res.status(500).json({ error: '加入直播失败' });
  }
});

// POST /api/live/:id/leave — 减观看人数
router.post('/:id/leave', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.json({ message: 'ok' });
    if (room.host_user_id !== req.user.id && room.status === 'live') {
      await pool.execute(
        `UPDATE live_rooms SET viewer_count = GREATEST(viewer_count - 1, 0) WHERE id = ? AND status = 'live'`,
        [roomId]
      );
    }
    res.json({ message: 'ok' });
  } catch (e) {
    console.error('[Live] leave:', e);
    res.status(500).json({ error: '离开直播失败' });
  }
});

// POST /api/live/:id/end
router.post('/:id/end', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.status(404).json({ error: '直播不存在' });
    if (room.host_user_id !== req.user.id) return res.status(403).json({ error: '只有主播可结束' });
    if (room.status !== 'live') return res.json({ message: '已结束' });

    await pool.execute(
      `UPDATE live_rooms SET status = 'ended', ended_at = NOW(), guest_user_id = NULL WHERE id = ?`,
      [roomId]
    );
    const payload = { id: roomId, status: 'ended', host_user_id: room.host_user_id };
    const io = getIO();
    if (io) {
      io.to(liveSocketRoom(roomId)).emit('live_ended', payload);
      io.emit('live_ended', payload);
    }
    emitToUser(req.user.id, 'live_ended', payload);

    res.json({ message: '直播已结束' });
  } catch (e) {
    console.error('[Live] end:', e);
    res.status(500).json({ error: '结束直播失败' });
  }
});

// GET /api/live/:id/comments
router.get('/:id/comments', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 50));
    const [rows] = await pool.execute(
      `SELECT c.id, c.live_id, c.user_id, c.content, c.created_at,
              u.nickname, u.avatar_url
       FROM live_comments c
       JOIN users u ON u.id = c.user_id
       WHERE c.live_id = ?
       ORDER BY c.id DESC
       LIMIT ${limit}`,
      [roomId]
    );
    res.json({ comments: rows.reverse() });
  } catch (e) {
    console.error('[Live] comments list:', e);
    res.status(500).json({ error: '获取评论失败' });
  }
});

// POST /api/live/:id/comments
router.post('/:id/comments', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const content = String(req.body?.content || '').trim().slice(0, 500);
    if (!content) return res.status(400).json({ error: '评论不能为空' });

    const room = await loadRoom(roomId);
    if (!room || room.status !== 'live') return res.status(409).json({ error: '直播已结束' });

    const [ins] = await pool.execute(
      `INSERT INTO live_comments (live_id, user_id, content) VALUES (?, ?, ?)`,
      [roomId, req.user.id, content]
    );
    const [userRows] = await pool.execute(
      `SELECT nickname, avatar_url FROM users WHERE id = ?`,
      [req.user.id]
    );
    const comment = {
      id: ins.insertId,
      live_id: roomId,
      user_id: req.user.id,
      content,
      created_at: new Date().toISOString(),
      nickname: userRows[0]?.nickname || null,
      avatar_url: userRows[0]?.avatar_url || null,
    };
    const io = getIO();
    if (io) io.to(liveSocketRoom(roomId)).emit('live_comment', comment);
    res.status(201).json({ comment });
  } catch (e) {
    console.error('[Live] comment:', e);
    res.status(500).json({ error: '发送评论失败' });
  }
});

// POST /api/live/:id/mic/request — 观众申请连麦（也可纯 socket）
router.post('/:id/mic/request', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room || room.status !== 'live') return res.status(409).json({ error: '直播已结束' });
    if (room.host_user_id === req.user.id) return res.status(400).json({ error: '主播无需申请' });
    if (room.guest_user_id) return res.status(409).json({ error: '已有嘉宾连麦中' });

    const [userRows] = await pool.execute(
      `SELECT nickname, avatar_url FROM users WHERE id = ?`,
      [req.user.id]
    );
    const payload = {
      live_id: roomId,
      user_id: req.user.id,
      nickname: userRows[0]?.nickname || null,
      avatar_url: userRows[0]?.avatar_url || null,
    };
    emitToUser(room.host_user_id, 'live_mic_request', payload);
    const io = getIO();
    if (io) io.to(liveSocketRoom(roomId)).emit('live_mic_request', payload);
    res.json({ message: '已发送连麦申请' });
  } catch (e) {
    console.error('[Live] mic request:', e);
    res.status(500).json({ error: '申请连麦失败' });
  }
});

// POST /api/live/:id/mic/accept { user_id }
router.post('/:id/mic/accept', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const guestId = parseInt(req.body?.user_id, 10);
    if (!guestId) return res.status(400).json({ error: '缺少 user_id' });

    const room = await loadRoom(roomId);
    if (!room || room.status !== 'live') return res.status(409).json({ error: '直播已结束' });
    if (room.host_user_id !== req.user.id) return res.status(403).json({ error: '只有主播可同意' });
    if (room.guest_user_id) return res.status(409).json({ error: '已有嘉宾连麦中' });

    const [result] = await pool.execute(
      `UPDATE live_rooms SET guest_user_id = ? WHERE id = ? AND status = 'live' AND guest_user_id IS NULL`,
      [guestId, roomId]
    );
    if (!result.affectedRows) return res.status(409).json({ error: '连麦席位已被占用' });

    const host = await loadHost(room.host_user_id);
    const fresh = await loadRoom(roomId);
    const decorated = decorateRoom(fresh, host);
    const payload = {
      live_id: roomId,
      guest_user_id: guestId,
      host_user_id: room.host_user_id,
      room: decorated,
    };
    emitToUser(guestId, 'live_mic_accept', payload);
    emitToUser(room.host_user_id, 'live_mic_accept', payload);
    const io = getIO();
    if (io) io.to(liveSocketRoom(roomId)).emit('live_mic_accept', payload);

    res.json({ room: decorated });
  } catch (e) {
    console.error('[Live] mic accept:', e);
    res.status(500).json({ error: '同意连麦失败' });
  }
});

// POST /api/live/:id/mic/reject { user_id }
router.post('/:id/mic/reject', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const guestId = parseInt(req.body?.user_id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.status(404).json({ error: '直播不存在' });
    if (room.host_user_id !== req.user.id) return res.status(403).json({ error: '只有主播可拒绝' });

    const payload = { live_id: roomId, user_id: guestId, host_user_id: room.host_user_id };
    if (guestId) emitToUser(guestId, 'live_mic_reject', payload);
    res.json({ message: '已拒绝' });
  } catch (e) {
    console.error('[Live] mic reject:', e);
    res.status(500).json({ error: '拒绝连麦失败' });
  }
});

// POST /api/live/:id/mic/end
router.post('/:id/mic/end', authenticate, async (req, res) => {
  try {
    const roomId = parseInt(req.params.id, 10);
    const room = await loadRoom(roomId);
    if (!room) return res.status(404).json({ error: '直播不存在' });
    const isHost = room.host_user_id === req.user.id;
    const isGuest = room.guest_user_id === req.user.id;
    if (!isHost && !isGuest) return res.status(403).json({ error: '无权结束连麦' });

    const guestId = room.guest_user_id;
    await pool.execute(`UPDATE live_rooms SET guest_user_id = NULL WHERE id = ?`, [roomId]);
    const payload = {
      live_id: roomId,
      by_user_id: req.user.id,
      guest_user_id: guestId,
      host_user_id: room.host_user_id,
    };
    if (guestId) emitToUser(guestId, 'live_mic_end', payload);
    emitToUser(room.host_user_id, 'live_mic_end', payload);
    const io = getIO();
    if (io) io.to(liveSocketRoom(roomId)).emit('live_mic_end', payload);

    res.json({ message: '连麦已结束' });
  } catch (e) {
    console.error('[Live] mic end:', e);
    res.status(500).json({ error: '结束连麦失败' });
  }
});

module.exports = router;
