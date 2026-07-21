const express = require('express');
const crypto = require('crypto');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { emitToUser } = require('../services/realtime');
const { buildCredentials, isConfigured, getSdkAppId } = require('../services/trtcUserSig');
const { sendToDeviceToken } = require('../services/push');

function channelForCall(callId) {
  return `call_${callId}`;
}

async function loadCall(callId) {
  const [rows] = await pool.execute(`SELECT * FROM call_sessions WHERE id = ?`, [callId]);
  return rows[0] || null;
}

async function pushCallInvite(calleeId, payload) {
  try {
    const [rows] = await pool.execute(
      `SELECT apns_device_token, apns_env, apns_bundle_id, nickname FROM users WHERE id = ?`,
      [calleeId]
    );
    const u = rows[0];
    if (!u?.apns_device_token) return;
    const isVideo = payload.media_type === 'video';
    await sendToDeviceToken(u.apns_device_token, {
      title: payload.caller_nickname || '通话邀请',
      body: isVideo ? '邀请你视频通话' : '邀请你语音通话',
      category: 'CALL',
      badge: 1,
      payload: {
        type: 'call_invite',
        callId: payload.call_id,
        call_id: payload.call_id,
        sessionId: payload.session_id,
        session_id: payload.session_id,
        mediaType: payload.media_type,
        media_type: payload.media_type,
      },
      apnsEnv: u.apns_env,
      bundleId: u.apns_bundle_id,
    });
  } catch (e) {
    console.warn('[Calls] push invite failed:', e.message || e);
  }
}

async function insertCallSystemMessage({ sessionId, senderId, receiverId, content }) {
  try {
    const [result] = await pool.execute(
      `INSERT INTO messages (session_id, sender_id, receiver_id, content, message_type)
       VALUES (?, ?, ?, ?, 'text')`,
      [sessionId, senderId, receiverId, content]
    );
    await pool.execute(`UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?`, [sessionId]);

    // 同步到对方会话
    const [recvSessions] = await pool.execute(
      `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
      [receiverId, senderId]
    );
    if (recvSessions[0]) {
      await pool.execute(
        `INSERT INTO messages (session_id, sender_id, receiver_id, content, message_type)
         VALUES (?, ?, ?, ?, 'text')`,
        [recvSessions[0].id, senderId, receiverId, content]
      );
      await pool.execute(`UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?`, [
        recvSessions[0].id,
      ]);
    }
    return result.insertId;
  } catch (e) {
    console.warn('[Calls] system message failed:', e.message || e);
    return null;
  }
}

function formatDuration(seconds) {
  const s = Math.max(0, Math.floor(seconds || 0));
  const m = Math.floor(s / 60);
  const r = s % 60;
  return `${m}:${String(r).padStart(2, '0')}`;
}

// POST /api/calls/invite
router.post('/invite', authenticate, async (req, res) => {
  try {
    if (!isConfigured()) {
      return res.status(503).json({ error: '音视频服务未配置(TRTC)', code: 'TRTC_NOT_CONFIGURED' });
    }
    const sessionId = parseInt(req.body?.session_id, 10);
    const mediaType = req.body?.media_type === 'video' ? 'video' : 'audio';
    if (!sessionId) return res.status(400).json({ error: '缺少 session_id' });

    const [sessions] = await pool.execute(
      `SELECT id, user_id, chat_type, target_user_id FROM chat_sessions WHERE id = ? AND user_id = ?`,
      [sessionId, req.user.id]
    );
    const session = sessions[0];
    if (!session) return res.status(404).json({ error: '会话不存在' });
    if (session.chat_type !== 'real' || !session.target_user_id) {
      return res.status(400).json({ error: '仅支持私聊通话' });
    }
    const calleeId = parseInt(session.target_user_id, 10);

    // 取消同双方未结束的响铃通话，并通知双方收起旧来电 UI
    const [oldRows] = await pool.execute(
      `SELECT id, caller_id, callee_id FROM call_sessions
       WHERE status = 'ringing'
         AND ((caller_id = ? AND callee_id = ?) OR (caller_id = ? AND callee_id = ?))`,
      [req.user.id, calleeId, calleeId, req.user.id]
    );
    if (oldRows.length > 0) {
      await pool.execute(
        `UPDATE call_sessions SET status = 'cancelled', ended_at = NOW()
         WHERE status = 'ringing'
           AND ((caller_id = ? AND callee_id = ?) OR (caller_id = ? AND callee_id = ?))`,
        [req.user.id, calleeId, calleeId, req.user.id]
      );
      for (const old of oldRows) {
        const payload = { call_id: old.id, status: 'cancelled', by_user_id: req.user.id };
        emitToUser(old.caller_id, 'call_ended', payload);
        emitToUser(old.callee_id, 'call_ended', payload);
      }
    }

    const tempChannel = `call_tmp_${crypto.randomBytes(8).toString('hex')}`;
    const [ins] = await pool.execute(
      `INSERT INTO call_sessions
       (session_id, caller_id, callee_id, media_type, channel_name, status)
       VALUES (?, ?, ?, ?, ?, 'ringing')`,
      [sessionId, req.user.id, calleeId, mediaType, tempChannel]
    );
    const callId = ins.insertId;
    const channelName = channelForCall(callId);
    await pool.execute(`UPDATE call_sessions SET channel_name = ? WHERE id = ?`, [channelName, callId]);

    const tokenInfo = buildCredentials({ userId: req.user.id, roomId: callId, strRoomId: channelName });
    const [callerRows] = await pool.execute(
      `SELECT id, nickname, avatar_url FROM users WHERE id = ?`,
      [req.user.id]
    );
    const caller = callerRows[0] || {};

    const invitePayload = {
      call_id: callId,
      session_id: sessionId,
      media_type: mediaType,
      channel_name: channelName,
      sdk_app_id: getSdkAppId(),
      caller_id: req.user.id,
      callee_id: calleeId,
      caller_nickname: caller.nickname || '',
      caller_avatar: caller.avatar_url || null,
      status: 'ringing',
    };
    emitToUser(calleeId, 'call_invite', invitePayload);
    await pushCallInvite(calleeId, invitePayload);

    res.status(201).json({
      call: {
        id: callId,
        session_id: sessionId,
        caller_id: req.user.id,
        callee_id: calleeId,
        media_type: mediaType,
        channel_name: channelName,
        status: 'ringing',
      },
      trtc: tokenInfo,
    });
  } catch (e) {
    if (e.code === 'TRTC_NOT_CONFIGURED') {
      return res.status(503).json({ error: e.message, code: e.code });
    }
    console.error('[Calls] invite:', e);
    res.status(500).json({ error: '发起通话失败' });
  }
});

// POST /api/calls/:id/accept
router.post('/:id/accept', authenticate, async (req, res) => {
  try {
    const callId = parseInt(req.params.id, 10);
    const call = await loadCall(callId);
    if (!call) return res.status(404).json({ error: '通话不存在' });
    if (call.callee_id !== req.user.id) return res.status(403).json({ error: '无权接听' });
    if (call.status !== 'ringing') {
      return res.status(409).json({ error: '通话状态不可接听', status: call.status });
    }

    await pool.execute(
      `UPDATE call_sessions SET status = 'active', started_at = NOW() WHERE id = ?`,
      [callId]
    );
    const tokenInfo = buildCredentials({ userId: req.user.id, roomId: callId, strRoomId: call.channel_name });
    const payload = {
      call_id: callId,
      session_id: call.session_id,
      media_type: call.media_type,
      channel_name: call.channel_name,
      sdk_app_id: getSdkAppId(),
      status: 'active',
      acceptor_id: req.user.id,
    };
    emitToUser(call.caller_id, 'call_accepted', payload);
    emitToUser(call.callee_id, 'call_accepted', payload);

    res.json({ call: { ...call, status: 'active' }, trtc: tokenInfo });
  } catch (e) {
    if (e.code === 'TRTC_NOT_CONFIGURED') {
      return res.status(503).json({ error: e.message, code: e.code });
    }
    console.error('[Calls] accept:', e);
    res.status(500).json({ error: '接听失败' });
  }
});

// POST /api/calls/:id/reject
router.post('/:id/reject', authenticate, async (req, res) => {
  try {
    const callId = parseInt(req.params.id, 10);
    const call = await loadCall(callId);
    if (!call) return res.status(404).json({ error: '通话不存在' });
    if (call.callee_id !== req.user.id) return res.status(403).json({ error: '无权操作' });
    if (call.status !== 'ringing') {
      return res.status(409).json({ error: '通话已结束或已接听' });
    }
    await pool.execute(
      `UPDATE call_sessions SET status = 'rejected', ended_at = NOW() WHERE id = ?`,
      [callId]
    );
    const payload = { call_id: callId, status: 'rejected', by_user_id: req.user.id };
    emitToUser(call.caller_id, 'call_rejected', payload);
    emitToUser(call.callee_id, 'call_rejected', payload);

    const label = call.media_type === 'video' ? '[视频通话] 已拒绝' : '[语音通话] 已拒绝';
    await insertCallSystemMessage({
      sessionId: call.session_id,
      senderId: call.caller_id,
      receiverId: call.callee_id,
      content: label,
    });

    res.json({ message: '已拒绝' });
  } catch (e) {
    console.error('[Calls] reject:', e);
    res.status(500).json({ error: '拒绝失败' });
  }
});

// POST /api/calls/:id/cancel
router.post('/:id/cancel', authenticate, async (req, res) => {
  try {
    const callId = parseInt(req.params.id, 10);
    const call = await loadCall(callId);
    if (!call) return res.status(404).json({ error: '通话不存在' });
    if (call.caller_id !== req.user.id) return res.status(403).json({ error: '无权取消' });
    if (call.status !== 'ringing') {
      return res.status(409).json({ error: '无法取消' });
    }
    await pool.execute(
      `UPDATE call_sessions SET status = 'cancelled', ended_at = NOW() WHERE id = ?`,
      [callId]
    );
    const payload = { call_id: callId, status: 'cancelled', by_user_id: req.user.id };
    emitToUser(call.callee_id, 'call_ended', payload);
    emitToUser(call.caller_id, 'call_ended', payload);

    const label = call.media_type === 'video' ? '[视频通话] 已取消' : '[语音通话] 已取消';
    await insertCallSystemMessage({
      sessionId: call.session_id,
      senderId: call.caller_id,
      receiverId: call.callee_id,
      content: label,
    });

    res.json({ message: '已取消' });
  } catch (e) {
    console.error('[Calls] cancel:', e);
    res.status(500).json({ error: '取消失败' });
  }
});

// POST /api/calls/:id/hangup
router.post('/:id/hangup', authenticate, async (req, res) => {
  try {
    const callId = parseInt(req.params.id, 10);
    const call = await loadCall(callId);
    if (!call) return res.status(404).json({ error: '通话不存在' });
    if (call.caller_id !== req.user.id && call.callee_id !== req.user.id) {
      return res.status(403).json({ error: '无权挂断' });
    }
    if (call.status === 'ended' || call.status === 'missed' || call.status === 'rejected' || call.status === 'cancelled') {
      return res.json({ message: '已结束' });
    }

    let status = 'ended';
    let content;
    if (call.status === 'ringing') {
      status = call.caller_id === req.user.id ? 'cancelled' : 'missed';
      content =
        call.media_type === 'video'
          ? status === 'missed'
            ? '[视频通话] 未接听'
            : '[视频通话] 已取消'
          : status === 'missed'
            ? '[语音通话] 未接听'
            : '[语音通话] 已取消';
    } else {
      // 用 MySQL 同一时钟算秒，避免 Node 解析 started_at 时区偏移（会变成数百分钟）
      let durationSec = 0;
      if (call.started_at) {
        const [diffRows] = await pool.execute(
          `SELECT TIMESTAMPDIFF(SECOND, started_at, NOW()) AS duration_sec
           FROM call_sessions WHERE id = ?`,
          [callId]
        );
        durationSec = Math.max(0, Number(diffRows[0]?.duration_sec) || 0);
      }
      const dur = formatDuration(durationSec);
      content = call.media_type === 'video' ? `[视频通话] ${dur}` : `[语音通话] ${dur}`;
    }

    await pool.execute(
      `UPDATE call_sessions SET status = ?, ended_at = NOW() WHERE id = ?`,
      [status, callId]
    );
    const payload = { call_id: callId, status, by_user_id: req.user.id };
    emitToUser(call.caller_id, 'call_ended', payload);
    emitToUser(call.callee_id, 'call_ended', payload);

    await insertCallSystemMessage({
      sessionId: call.session_id,
      senderId: call.caller_id,
      receiverId: call.callee_id,
      content,
    });

    res.json({ message: '已挂断', status });
  } catch (e) {
    console.error('[Calls] hangup:', e);
    res.status(500).json({ error: '挂断失败' });
  }
});

// GET /api/calls/:id/token
router.get('/:id/token', authenticate, async (req, res) => {
  try {
    const callId = parseInt(req.params.id, 10);
    const call = await loadCall(callId);
    if (!call) return res.status(404).json({ error: '通话不存在' });
    if (call.caller_id !== req.user.id && call.callee_id !== req.user.id) {
      return res.status(403).json({ error: '无权获取' });
    }
    const tokenInfo = buildCredentials({ userId: req.user.id, roomId: callId, strRoomId: call.channel_name });
    res.json({ trtc: tokenInfo, call: { id: call.id, channel_name: call.channel_name, media_type: call.media_type, status: call.status } });
  } catch (e) {
    if (e.code === 'TRTC_NOT_CONFIGURED') {
      return res.status(503).json({ error: e.message, code: e.code });
    }
    console.error('[Calls] token:', e);
    res.status(500).json({ error: '获取 Token 失败' });
  }
});

module.exports = router;
