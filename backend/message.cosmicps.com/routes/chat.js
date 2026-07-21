const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { getIO, emitToUser } = require('../services/realtime');
const { sendToDeviceToken, formatMessagePushBody, sendMessagePush } = require('../services/push');
const { parseBool01, escapeLike, isSessionMuted } = require('../utils/helpers');

function normalizeMediaUrl(req, url) {
  if (!url) return url;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (url.startsWith('/')) {
    const protocol = req.protocol;
    const host = req.get('host');
    return `${protocol}://${host}${url}`;
  }
  return url;
}

function toIso(value) {
  if (value == null) return value;
  if (value instanceof Date) return value.toISOString();
  if (typeof value === 'string') {
    const s = value.trim();
    if (!s) return value;
    // 已带 Z / 偏移
    if (/[zZ]|[+-]\d{2}:?\d{2}$/.test(s)) {
      const d = new Date(s);
      if (!Number.isNaN(d.getTime())) return d.toISOString();
    }
    // MySQL DATETIME 无时区：按中国墙钟 (+08:00) 再转 UTC ISO
    const m = s.match(/^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})(\.\d+)?$/);
    if (m) {
      const d = new Date(`${m[1]}T${m[2]}${m[3] || ''}+08:00`);
      if (!Number.isNaN(d.getTime())) return d.toISOString();
    }
    const d = new Date(s);
    if (!Number.isNaN(d.getTime())) return d.toISOString();
  }
  return value;
}

function normalizeMessageMedia(req, msg) {
  if (!msg) return msg;
  msg.file_url = normalizeMediaUrl(req, msg.file_url);
  msg.thumbnail_url = normalizeMediaUrl(req, msg.thumbnail_url);
  if (msg.sender_avatar && msg.sender_avatar.startsWith('/')) {
    msg.sender_avatar = normalizeMediaUrl(req, msg.sender_avatar);
  }
  if (msg.created_at != null) msg.created_at = toIso(msg.created_at);
  return msg;
}

function normalizeSessionRow(session) {
  if (!session) return session;
  if (session.last_message_at != null) session.last_message_at = toIso(session.last_message_at);
  if (session.created_at != null) session.created_at = toIso(session.created_at);
  if (session.is_pinned != null) session.is_pinned = Boolean(Number(session.is_pinned));
  if (session.is_muted != null) session.is_muted = Boolean(Number(session.is_muted));
  return session;
}

/**
 * Real chat dual-writes messages with different IDs per session.
 * Map max mirrored message id: same sender_id + content + message_type + |created_at|<=15s.
 */
async function mapMirroredMessageMaxId(fromSessionId, toSessionId, senderIdFilter, maxFromId) {
  if (!fromSessionId || !toSessionId || !senderIdFilter || !maxFromId) return null;
  const [rows] = await pool.execute(
    `SELECT MAX(mto.id) AS mapped_max
     FROM messages mfrom
     INNER JOIN messages mto
       ON mto.session_id = ?
       AND mto.sender_id = mfrom.sender_id
       AND mto.content <=> mfrom.content
       AND mto.message_type = mfrom.message_type
       AND ABS(TIMESTAMPDIFF(SECOND, mto.created_at, mfrom.created_at)) <= 15
     WHERE mfrom.session_id = ?
       AND mfrom.id <= ?
       AND mfrom.sender_id = ?`,
    [toSessionId, fromSessionId, maxFromId, senderIdFilter]
  );
  const val = rows[0]?.mapped_max;
  if (val == null) return null;
  const n = parseInt(val, 10);
  return Number.isFinite(n) ? n : null;
}

/** 真实单聊：通知对端已读（对端用自己的 sessionId / 消息 ID 空间） */
async function notifyPeerRead(reqUserId, sessionRow, lastReadMessageId) {
  try {
    if (!sessionRow || !lastReadMessageId) return;
    if (sessionRow.chat_type !== 'real') return;
    const peerId = sessionRow.target_user_id ? parseInt(sessionRow.target_user_id, 10) : null;
    if (!peerId) return;
    const mySessionId = sessionRow.id ? parseInt(sessionRow.id, 10) : null;
    if (!mySessionId) return;

    const [peerSessions] = await pool.execute(
      `SELECT id FROM chat_sessions
       WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?
       LIMIT 1`,
      [peerId, reqUserId]
    );
    if (!peerSessions.length) return;
    const peerSessionId = peerSessions[0].id;

    // A 已读到 lastReadMessageId：映射「对端发出」的消息到对端 session 的 ID
    const mappedMax = await mapMirroredMessageMaxId(
      mySessionId,
      peerSessionId,
      peerId,
      parseInt(lastReadMessageId, 10) || lastReadMessageId
    );
    if (mappedMax == null) return;

    emitToUser(peerId, 'message_read', {
      sessionId: peerSessionId,
      userId: reqUserId,
      lastReadMessageId: mappedMax,
    });
  } catch (e) {
    console.warn('notifyPeerRead failed:', e.message);
  }
}

async function getPeerLastReadMessageId(reqUserId, sessionRow) {
  try {
    if (!sessionRow) return null;
    if (sessionRow.chat_type !== 'real') return null;
    const peerId = sessionRow.target_user_id ? parseInt(sessionRow.target_user_id, 10) : null;
    if (!peerId) return null;
    const mySessionId = sessionRow.id ? parseInt(sessionRow.id, 10) : null;
    if (!mySessionId) return null;

    const [peerSessions] = await pool.execute(
      `SELECT id FROM chat_sessions
       WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?
       LIMIT 1`,
      [peerId, reqUserId]
    );
    if (!peerSessions.length) return null;

    const [reads] = await pool.execute(
      `SELECT last_read_message_id FROM session_reads WHERE user_id = ? AND session_id = ?`,
      [peerId, peerSessions[0].id]
    );
    if (!reads.length) return null;
    const peerCursor = parseInt(reads[0].last_read_message_id, 10) || 0;
    if (!peerCursor) return 0;

    // B 的游标在 B 的 ID 空间：映射「A 发出且 B 已读」的消息到 A 的 session ID
    const mappedMax = await mapMirroredMessageMaxId(
      peerSessions[0].id,
      mySessionId,
      reqUserId,
      peerCursor
    );
    return mappedMax;
  } catch (e) {
    console.warn('getPeerLastReadMessageId failed:', e.message);
    return null;
  }
}

async function getOrCreateGroupSession(userId, groupId, title) {
  const [rows] = await pool.execute(
    `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ? LIMIT 1`,
    [userId, groupId]
  );
  if (rows[0]?.id) return rows[0].id;
  const [r] = await pool.execute(
    `INSERT INTO chat_sessions (user_id, chat_type, group_id, title, last_message_at) VALUES (?, 'group', ?, ?, NOW())`,
    [userId, groupId, title]
  );
  return r.insertId;
}

async function deleteUserGroupSession(userId, groupId) {
  await pool.execute(
    `DELETE FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
    [userId, groupId]
  );
}

async function dissolveGroupIfEmpty(groupId) {
  const [remaining] = await pool.execute(
    'SELECT COUNT(*) as c FROM group_members WHERE group_id = ?',
    [groupId]
  );
  if (remaining[0].c === 0) {
    await pool.execute('DELETE FROM chat_sessions WHERE group_id = ?', [groupId]);
    await pool.execute('DELETE FROM `groups` WHERE id = ?', [groupId]);
    return true;
  }
  return false;
}

async function notifyGroupRemoved(targetUserId, groupId, groupName, reason = 'removed') {
  try {
    emitToUser(targetUserId, 'group_member_removed', { group_id: groupId, groupId });
    const [[row]] = await pool.execute(
      'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
      [targetUserId]
    );
    if (row?.apns_device_token) {
      const body = reason === 'self'
        ? `你已退出群聊「${groupName || ''}」`
        : `你已被移出群聊「${groupName || ''}」`;
      await sendToDeviceToken(row.apns_device_token, {
        title: '群聊',
        body,
        payload: { type: 'group_removed', group_id: groupId, groupId },
        apnsEnv: row.apns_env,
        bundleId: row.apns_bundle_id,
      });
    }
  } catch (e) {
    console.warn('群移除通知失败:', e.message);
  }
}

async function fanoutGroupSocketMessage(groupId, senderId, socketMessage) {
  const [members] = await pool.execute(
    'SELECT user_id FROM group_members WHERE group_id = ?',
    [groupId]
  );
  for (const row of members) {
    const uid = row.user_id;
    if (uid === senderId) continue;
    const [[sess]] = await pool.execute(
      `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
      [uid, groupId]
    );
    if (!sess?.id) continue;
    emitToUser(uid, 'new_message', { ...socketMessage, session_id: sess.id });
  }
}

// 未读数：基于 session_reads 游标（群聊 receiver_id 为 null 时同样有效）
const UNREAD_COUNT_SUBQUERY = `
        COALESCE((
          SELECT COUNT(*) FROM messages m
          WHERE m.session_id = cs.id
          AND m.sender_id != ?
          AND (m.is_recalled = 0 OR m.is_recalled IS NULL)
          AND m.id > COALESCE((
            SELECT sr.last_read_message_id FROM session_reads sr
            WHERE sr.user_id = ? AND sr.session_id = cs.id
          ), 0)
        ), 0) as unread_count`;

// 获取所有聊天会话（含 1v1 + 群聊，群聊需在 group_members 中）
router.get('/sessions', authenticate, async (req, res) => {
  try {
    const [sessions] = await pool.execute(`
      SELECT 
        cs.*,
        u1.nickname as target_nickname,
        u1.avatar_url as target_avatar,
        g.name as group_name,
        g.avatar_url as group_avatar,
        vc.name as virtual_character_name,
        vc.avatar_url as virtual_character_avatar,
        COALESCE(sp.is_pinned, 0) as is_pinned,
        COALESCE(sp.is_muted, 0) as is_muted,
        (SELECT content FROM messages 
         WHERE session_id = cs.id 
         ORDER BY created_at DESC LIMIT 1) as last_message,
        ${UNREAD_COUNT_SUBQUERY}
      FROM chat_sessions cs
      LEFT JOIN users u1 ON cs.target_user_id = u1.id
      LEFT JOIN \`groups\` g ON cs.group_id = g.id
      LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
      LEFT JOIN session_preferences sp ON sp.user_id = cs.user_id AND sp.session_id = cs.id
      LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
      WHERE cs.user_id = ? AND (cs.chat_type != 'group' OR gm.user_id IS NOT NULL)
      ORDER BY COALESCE(sp.is_pinned, 0) DESC, cs.last_message_at DESC, cs.created_at DESC
    `, [req.user.id, req.user.id, req.user.id, req.user.id]);

    res.json({ sessions: sessions.map(normalizeSessionRow) });
  } catch (error) {
    console.error('获取会话列表错误:', error);
    res.status(500).json({ error: '获取会话列表失败' });
  }
});

// 消息全文搜索（会话内或跨会话）
router.get('/messages/search', authenticate, async (req, res) => {
  try {
    const q = (req.query.q || '').toString().trim();
    if (!q || q.length < 1) {
      return res.status(400).json({ error: '搜索关键词不能为空' });
    }
    const pattern = `%${escapeLike(q)}%`;
    const sessionIdRaw = req.query.session_id;
    const sessionId = sessionIdRaw != null && sessionIdRaw !== ''
      ? parseInt(sessionIdRaw, 10)
      : null;

    let messages;
    if (sessionId && Number.isFinite(sessionId)) {
      const [owned] = await pool.execute(
        `SELECT cs.id FROM chat_sessions cs
         LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
         WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
        [req.user.id, sessionId, req.user.id, req.user.id]
      );
      if (!owned.length) {
        return res.status(404).json({ error: '会话不存在' });
      }
      [messages] = await pool.execute(
        `SELECT m.id, m.session_id, m.content, m.message_type, m.created_at, m.sender_id
         FROM messages m
         WHERE m.session_id = ?
           AND (m.is_recalled = 0 OR m.is_recalled IS NULL)
           AND m.content LIKE ? ESCAPE '\\\\'
         ORDER BY m.created_at DESC
         LIMIT 50`,
        [sessionId, pattern]
      );
    } else {
      // 全局搜索默认仅扫最近 365 天，限制全表扫描
      [messages] = await pool.execute(
        `SELECT m.id, m.session_id, m.content, m.message_type, m.created_at, m.sender_id
         FROM messages m
         INNER JOIN chat_sessions cs ON cs.id = m.session_id
         LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
         WHERE (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))
           AND (m.is_recalled = 0 OR m.is_recalled IS NULL)
           AND m.created_at >= DATE_SUB(NOW(), INTERVAL 365 DAY)
           AND m.content LIKE ? ESCAPE '\\\\'
         ORDER BY m.created_at DESC
         LIMIT 50`,
        [req.user.id, req.user.id, req.user.id, pattern]
      );
    }

    const results = messages.map((m) => {
      let snippet = m.content || '';
      if (snippet.length > 120) snippet = `${snippet.slice(0, 117)}...`;
      return {
        id: m.id,
        session_id: m.session_id,
        content: snippet,
        message_type: m.message_type,
        sender_id: m.sender_id,
        created_at: toIso(m.created_at),
      };
    });

    res.json({ messages: results });
  } catch (error) {
    console.error('消息搜索错误:', error);
    res.status(500).json({ error: '消息搜索失败' });
  }
});

// 获取单个会话信息（本人会话或本人所在的群会话）
router.get('/sessions/:sessionId', authenticate, async (req, res) => {
  try {
    const { sessionId } = req.params;

    const [sessions] = await pool.execute(`
      SELECT 
        cs.*,
        u1.nickname as target_nickname,
        u1.avatar_url as target_avatar,
        g.name as group_name,
        g.avatar_url as group_avatar,
        vc.name as virtual_character_name,
        vc.avatar_url as virtual_character_avatar,
        COALESCE(sp.is_pinned, 0) as is_pinned,
        COALESCE(sp.is_muted, 0) as is_muted,
        (SELECT content FROM messages 
         WHERE session_id = cs.id 
         ORDER BY created_at DESC LIMIT 1) as last_message,
        ${UNREAD_COUNT_SUBQUERY}
      FROM chat_sessions cs
      LEFT JOIN users u1 ON cs.target_user_id = u1.id
      LEFT JOIN \`groups\` g ON cs.group_id = g.id
      LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
      LEFT JOIN session_preferences sp ON sp.user_id = cs.user_id AND sp.session_id = cs.id
      LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
      WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))
    `, [req.user.id, req.user.id, req.user.id, sessionId, req.user.id, req.user.id]);

    if (sessions.length === 0) {
      return res.status(404).json({ error: '会话不存在' });
    }

    res.json({ session: normalizeSessionRow(sessions[0]) });
  } catch (error) {
    console.error('获取会话信息错误:', error);
    res.status(500).json({ error: '获取会话信息失败' });
  }
});

// 创建聊天会话
router.post('/sessions', authenticate, async (req, res) => {
  try {
    const { chat_type, target_user_id, virtual_character_id, title } = req.body;

    if (!chat_type || !['real', 'ai_continue', 'virtual'].includes(chat_type)) {
      return res.status(400).json({ error: '无效的聊天类型' });
    }

    // AI续聊必须指定目标用户（被模仿的好友）
    if (chat_type === 'ai_continue' && !target_user_id) {
      return res.status(400).json({ error: 'AI续聊必须指定目标用户' });
    }

    // 对于真实聊天，必须先检查好友关系
    if (chat_type === 'real' && target_user_id) {
      // 检查是否已经是好友关系（status = 'accepted'）
      const [friendships] = await pool.execute(
        `SELECT * FROM friendships 
         WHERE user_id = ? AND friend_id = ? AND status = 'accepted'`,
        [req.user.id, target_user_id]
      );

      if (friendships.length === 0) {
        return res.status(403).json({ 
          error: '必须先添加好友才能开始聊天，请前往"好友管理"添加好友' 
        });
      }

      // 检查是否已存在与目标用户的会话
      const [existingSessions] = await pool.execute(
        `SELECT * FROM chat_sessions 
         WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
        [req.user.id, target_user_id]
      );

      if (existingSessions.length > 0) {
        // 返回已存在的会话
        // 隐私保护：不返回 target_email
        const [sessions] = await pool.execute(`
          SELECT 
            cs.*,
            u1.nickname as target_nickname,
            u1.avatar_url as target_avatar,
            vc.name as virtual_character_name,
            vc.avatar_url as virtual_character_avatar,
            (SELECT content FROM messages 
             WHERE session_id = cs.id 
             ORDER BY created_at DESC LIMIT 1) as last_message
          FROM chat_sessions cs
          LEFT JOIN users u1 ON cs.target_user_id = u1.id
          LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
          WHERE cs.id = ?
        `, [existingSessions[0].id]);
        
        return res.json({ session: sessions[0] });
      }
    }

    // AI续聊：检查是否已存在与目标用户的会话（避免重复创建）
    if (chat_type === 'ai_continue' && target_user_id) {
      const [existingSessions] = await pool.execute(
        `SELECT * FROM chat_sessions 
         WHERE user_id = ? AND chat_type = 'ai_continue' AND target_user_id = ?`,
        [req.user.id, target_user_id]
      );

      if (existingSessions.length > 0) {
        // 隐私保护：不返回 target_email
        const [sessions] = await pool.execute(`
          SELECT 
            cs.*,
            u1.nickname as target_nickname,
            u1.avatar_url as target_avatar,
            vc.name as virtual_character_name,
            vc.avatar_url as virtual_character_avatar,
            (SELECT content FROM messages 
             WHERE session_id = cs.id 
             ORDER BY created_at DESC LIMIT 1) as last_message
          FROM chat_sessions cs
          LEFT JOIN users u1 ON cs.target_user_id = u1.id
          LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
          WHERE cs.id = ?
        `, [existingSessions[0].id]);
        
        return res.json({ session: sessions[0] });
      }
    }

    // 对于虚拟角色聊天，检查是否已存在与该角色的会话
    if (chat_type === 'virtual' && virtual_character_id) {
      const [existingSessions] = await pool.execute(
        `SELECT * FROM chat_sessions 
         WHERE user_id = ? AND chat_type = 'virtual' AND virtual_character_id = ?`,
        [req.user.id, virtual_character_id]
      );

      if (existingSessions.length > 0) {
        // 返回已存在的会话
        // 隐私保护：不返回 target_email
        const [sessions] = await pool.execute(`
          SELECT 
            cs.*,
            u1.nickname as target_nickname,
            u1.avatar_url as target_avatar,
            vc.name as virtual_character_name,
            vc.avatar_url as virtual_character_avatar,
            (SELECT content FROM messages 
             WHERE session_id = cs.id 
             ORDER BY created_at DESC LIMIT 1) as last_message
          FROM chat_sessions cs
          LEFT JOIN users u1 ON cs.target_user_id = u1.id
          LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
          WHERE cs.id = ?
        `, [existingSessions[0].id]);
        
        return res.json({ session: sessions[0] });
      }
    }

    let sessionData = {
      user_id: req.user.id,
      chat_type,
      title: title || null  // 不设置默认值"新对话"，让前端根据昵称/账号显示
    };

    if (chat_type === 'real' && target_user_id) {
      sessionData.target_user_id = target_user_id;
    } else if (chat_type === 'virtual' && virtual_character_id) {
      sessionData.virtual_character_id = virtual_character_id;
    } else if (chat_type === 'ai_continue' && target_user_id) {
      sessionData.target_user_id = target_user_id;
    }

    // 注意：真实聊天创建会话时不再自动建立好友关系
    // 必须先通过好友管理添加好友，才能开始聊天

    const [result] = await pool.execute(
      `INSERT INTO chat_sessions 
       (user_id, chat_type, target_user_id, virtual_character_id, title, last_message_at) 
       VALUES (?, ?, ?, ?, ?, NOW())`,
      [
        sessionData.user_id,
        sessionData.chat_type,
        sessionData.target_user_id || null,
        sessionData.virtual_character_id || null,
        sessionData.title
      ]
    );

    // 隐私保护：不返回 target_email
    const [sessions] = await pool.execute(`
      SELECT 
        cs.*,
        u1.nickname as target_nickname,
        u1.avatar_url as target_avatar,
        vc.name as virtual_character_name,
        vc.avatar_url as virtual_character_avatar,
        (SELECT content FROM messages 
         WHERE session_id = cs.id 
         ORDER BY created_at DESC LIMIT 1) as last_message
      FROM chat_sessions cs
      LEFT JOIN users u1 ON cs.target_user_id = u1.id
      LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
      WHERE cs.id = ?
    `, [result.insertId]);

    res.status(201).json({ session: sessions[0] });
  } catch (error) {
    console.error('创建会话错误:', error);
    res.status(500).json({ error: '创建会话失败' });
  }
});

// 发送消息
router.post('/sessions/:sessionId/messages', authenticate, async (req, res) => {
  try {
    console.log('📨 [Backend] ========== 收到发送消息请求 ==========');
    console.log('📨 [Backend] 时间:', new Date().toISOString());
    console.log('📨 [Backend] 用户ID:', req.user.id);
    console.log('📨 [Backend] URL参数 sessionId:', req.params.sessionId);
    
    const sessionId = parseInt(req.params.sessionId);
    
    if (isNaN(sessionId)) {
      console.log('📨 [Backend] ❌ sessionId 不是有效数字:', req.params.sessionId);
      return res.status(400).json({ error: '无效的会话ID' });
    }
    
    const { content, message_type = 'text', file_url, receiver_id, reply_to_message_id, duration } = req.body;

    console.log('📨 [Backend] 解析后的 sessionId:', sessionId);
    console.log('📨 [Backend] 请求体:', JSON.stringify({ content, message_type, file_url, receiver_id, reply_to_message_id, duration }, null, 2));

    const trimmedContent = typeof content === 'string' ? content.trim() : content;
    if ((!trimmedContent || trimmedContent.length === 0) && !file_url) {
      console.log('📨 [Backend] ❌ 消息内容为空');
      return res.status(400).json({ error: '消息内容不能为空', code: 'EMPTY_MESSAGE' });
    }
    if (typeof content === 'string' && content.length > 5000) {
      return res.status(400).json({ error: '消息内容过长', code: 'MESSAGE_TOO_LONG' });
    }

    // 验证会话属于当前用户或当前用户在该群
    const [sessions] = await pool.execute(
      `SELECT cs.id, cs.chat_type, cs.target_user_id, cs.group_id
       FROM chat_sessions cs
       LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
       WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
      [req.user.id, sessionId, req.user.id, req.user.id]
    );

    if (sessions.length === 0) {
      console.log('📨 [Backend] ❌ 会话不存在或不属于当前用户');
      return res.status(404).json({ error: '会话不存在' });
    }

    const chatType = sessions[0].chat_type;
    const sessionTargetUserId = sessions[0].target_user_id ? parseInt(sessions[0].target_user_id) : null;
    const sessionGroupId = sessions[0].group_id ? parseInt(sessions[0].group_id) : null;
    // 安全：单聊接收方强制取会话目标用户，忽略客户端传入的 receiver_id（防止越权发信给任意用户）
    const finalReceiverId = (chatType === 'real') ? sessionTargetUserId : null;
    const finalReplyToMessageId = reply_to_message_id ? parseInt(reply_to_message_id) : null;

    // 单聊：校验双方仍为好友（删好友/拉黑后禁止继续发消息）
    if (chatType === 'real' && finalReceiverId) {
      const [friendRows] = await pool.execute(
        `SELECT status FROM friendships WHERE user_id = ? AND friend_id = ? AND status = 'accepted'`,
        [req.user.id, finalReceiverId]
      );
      if (friendRows.length === 0) {
        return res.status(403).json({ error: '你们已不是好友，无法发送消息', code: 'NOT_FRIEND' });
      }
    }

    // 群聊：禁言成员不可发消息
    if (chatType === 'group' && sessionGroupId) {
      const [muteRows] = await pool.execute(
        `SELECT is_muted FROM group_members WHERE group_id = ? AND user_id = ? LIMIT 1`,
        [sessionGroupId, req.user.id]
      );
      if (muteRows.length && Number(muteRows[0].is_muted) === 1) {
        return res.status(403).json({ error: '你已被禁言', code: 'GROUP_MUTED' });
      }
    }

    console.log('📨 [Backend] 最终参数:');
    console.log('📨 [Backend]   - sessionId:', sessionId, typeof sessionId);
    console.log('📨 [Backend]   - sender_id:', req.user.id, typeof req.user.id);
    console.log('📨 [Backend]   - receiver_id:', finalReceiverId, typeof finalReceiverId);
    console.log('📨 [Backend]   - content:', content || '[媒体]');
    console.log('📨 [Backend]   - message_type:', message_type);
    console.log('📨 [Backend]   - file_url:', file_url);
    console.log('📨 [Backend]   - reply_to_message_id:', finalReplyToMessageId);

    const audioDuration = duration != null ? parseInt(duration, 10) : null;
    const messageContent = content || (message_type === 'audio' ? '[语音]' : '[媒体]');

    // 保存消息到数据库（duration 列不存在时自动降级）
    let result;
    try {
      [result] = await pool.execute(
        `INSERT INTO messages 
         (session_id, sender_id, receiver_id, content, message_type, file_url, reply_to_message_id, duration) 
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        [sessionId, req.user.id, finalReceiverId, messageContent, message_type, file_url || null, finalReplyToMessageId, audioDuration]
      );
    } catch (insertErr) {
      if (insertErr.code !== 'ER_BAD_FIELD_ERROR') throw insertErr;
      [result] = await pool.execute(
        `INSERT INTO messages 
         (session_id, sender_id, receiver_id, content, message_type, file_url, reply_to_message_id) 
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [sessionId, req.user.id, finalReceiverId, messageContent, message_type, file_url || null, finalReplyToMessageId]
      );
    }

    console.log('📨 [Backend] ✅ 消息已保存，ID:', result.insertId);

    // 更新会话最后消息时间
    await pool.execute(
      'UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?',
      [sessionId]
    );

    // 真实聊天：同步保存到接收者会话（保证双方会话一致）；群聊只存一条消息，receiver_id 已为 null
    let receiverSessionId = null;
    let receiverMessageId = null;
    if (chatType === 'real' && finalReceiverId) {
      const [receiverSessions] = await pool.execute(
        `SELECT id FROM chat_sessions 
         WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
        [finalReceiverId, req.user.id]
      );

      if (receiverSessions.length > 0) {
        receiverSessionId = receiverSessions[0].id;
      } else {
        const [receiverResult] = await pool.execute(
          `INSERT INTO chat_sessions 
           (user_id, chat_type, target_user_id, title, last_message_at) 
           VALUES (?, 'real', ?, NULL, NOW())`,
          [finalReceiverId, req.user.id]
        );
        receiverSessionId = receiverResult.insertId;
      }

      if (receiverSessionId) {
        let receiverInsert;
        try {
          [receiverInsert] = await pool.execute(
            `INSERT INTO messages 
             (session_id, sender_id, receiver_id, content, message_type, file_url, reply_to_message_id, duration) 
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
            [receiverSessionId, req.user.id, finalReceiverId, messageContent, message_type, file_url || null, null, audioDuration]
          );
        } catch (insertErr) {
          if (insertErr.code !== 'ER_BAD_FIELD_ERROR') throw insertErr;
          [receiverInsert] = await pool.execute(
            `INSERT INTO messages 
             (session_id, sender_id, receiver_id, content, message_type, file_url, reply_to_message_id) 
             VALUES (?, ?, ?, ?, ?, ?, ?)`,
            [receiverSessionId, req.user.id, finalReceiverId, messageContent, message_type, file_url || null, null]
          );
        }
        receiverMessageId = receiverInsert?.insertId ?? null;

        await pool.execute(
          'UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?',
          [receiverSessionId]
        );
      }
    }

    // 获取消息详情
    const [messages] = await pool.execute(`
      SELECT 
        m.*,
        u.nickname as sender_nickname,
        u.avatar_url as sender_avatar,
        rm.content as reply_to_content,
        ru.nickname as reply_to_sender_name
      FROM messages m
      LEFT JOIN users u ON m.sender_id = u.id
      LEFT JOIN messages rm ON m.reply_to_message_id = rm.id
      LEFT JOIN users ru ON rm.sender_id = ru.id
      WHERE m.id = ?
    `, [result.insertId]);

    // 转换数据类型（MySQL返回的布尔值是0/1，需要转换为true/false）
    const message = messages[0];
    if (message) {
      message.is_ai_generated = Boolean(message.is_ai_generated);
      message.is_recalled = Boolean(message.is_recalled);
      normalizeMessageMedia(req, message);
    }

    // 通过 Socket.IO 发送 new_message 事件（确保前端能实时收到）
    const io = getIO();
    if (io && message) {
      // 确保消息格式完整（包含所有必要字段）
      const socketMessage = {
        ...message,
        // 确保类型字段正确
        message_type: message.message_type || 'text',
        // 确保布尔值正确
        is_ai_generated: Boolean(message.is_ai_generated),
        is_recalled: Boolean(message.is_recalled),
        is_read: message.is_read || 0
      };
      
      // 发送给发送者会话房间（使用发送方 session_id）
      io.to(`session_${sessionId}`).emit('new_message', socketMessage);
      console.log('📡 [Backend] ✅ 已通过Socket.IO发送new_message到会话房间:', `session_${sessionId}`, '消息ID:', message.id);
      
      // 如果是真实聊天，发送给接收者
      if (chatType === 'real' && finalReceiverId && receiverSessionId != null) {
        const receiverSocketMessage = {
          ...socketMessage,
          session_id: receiverSessionId,
          id: receiverMessageId ?? socketMessage.id
        };
        io.to(`user_${finalReceiverId}`).emit('new_message', receiverSocketMessage);
        console.log('📡 [Backend] ✅ 已通过Socket.IO发送new_message到接收者:', `user_${finalReceiverId}`, '接收方sessionId:', receiverSessionId, '消息ID:', receiverSocketMessage.id);
      }
      // 群聊：按各成员自己的 session_id 推送
      if (chatType === 'group' && sessionGroupId) {
        await fanoutGroupSocketMessage(sessionGroupId, req.user.id, socketMessage);
        console.log('📡 [Backend] ✅ 群消息已按成员 session 推送');
      }
    } else {
      console.log('📡 [Backend] ⚠️ Socket.IO未初始化或消息为空，跳过Socket推送');
    }

    // 真实聊天：给接收者发 APNs 推送（真机后台/断网时收不到 Socket，靠推送弹窗）
    if (chatType === 'real' && finalReceiverId && message) {
      try {
        if (receiverSessionId && await isSessionMuted(finalReceiverId, receiverSessionId)) {
          console.log('📡 [Backend] 跳过 APNs: 接收方已免打扰');
        } else {
          const [rows] = await pool.execute(
            'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
            [finalReceiverId]
          );
          const deviceToken = rows[0]?.apns_device_token;
          const senderName = message.sender_nickname || '有人';
          const body = formatMessagePushBody(message);
          const pushResult = await sendMessagePush(deviceToken, {
            title: senderName,
            body,
            sessionId: receiverSessionId,
            senderId: req.user.id,
            messageId: receiverMessageId ?? message.id,
            senderAvatar: message.sender_avatar || null,
            senderName,
            apnsEnv: rows[0]?.apns_env,
            bundleId: rows[0]?.apns_bundle_id,
          });
          if (pushResult.ok) {
            console.log('📡 [Backend] ✅ 已向接收者发送 APNs 推送');
          } else if (pushResult.skipped) {
            console.log('📡 [Backend] 跳过 APNs:', pushResult.reason || '');
          } else {
            console.log('📡 [Backend] APNs 推送失败:', pushResult.error || pushResult.failed);
          }
        }
      } catch (e) {
        console.warn('📡 [Backend] APNs 推送异常:', e.message);
      }
    }

    // 群聊：给其他成员发 APNs（后台/锁屏收消息）
    if (chatType === 'group' && sessionGroupId && message) {
      try {
        const [[groupRow]] = await pool.execute('SELECT name FROM `groups` WHERE id = ?', [sessionGroupId]);
        const groupName = groupRow?.name || '群聊';
        const senderName = message.sender_nickname || '有人';
        const msgBody = formatMessagePushBody(message);
        const [members] = await pool.execute(
          `SELECT gm.user_id, u.apns_device_token, u.apns_env, u.apns_bundle_id
           FROM group_members gm
           JOIN users u ON u.id = gm.user_id
           WHERE gm.group_id = ?`,
          [sessionGroupId]
        );
        let sent = 0;
        for (const row of members) {
          if (row.user_id === req.user.id || !row.apns_device_token) continue;
          const [[sess]] = await pool.execute(
            `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
            [row.user_id, sessionGroupId]
          );
          const memberSessionId = sess?.id ?? sessionId;
          if (await isSessionMuted(row.user_id, memberSessionId)) continue;
          const pushResult = await sendMessagePush(row.apns_device_token, {
            title: groupName,
            body: `${senderName}: ${msgBody}`,
            sessionId: memberSessionId,
            senderId: req.user.id,
            messageId: message.id,
            groupId: sessionGroupId,
            senderAvatar: message.sender_avatar || null,
            senderName,
            apnsEnv: row.apns_env,
            bundleId: row.apns_bundle_id,
          });
          if (pushResult.ok) sent += 1;
        }
        console.log(`📡 [Backend] 群聊 APNs 已尝试发送给 ${sent}/${Math.max(0, members.length - 1)} 名成员`);
      } catch (e) {
        console.warn('📡 [Backend] 群聊 APNs 推送异常:', e.message);
      }
    }

    console.log('📨 [Backend] ✅ 消息发送成功，返回消息:', JSON.stringify(message, null, 2));
    console.log('📨 [Backend] ==========================================');
    res.status(201).json({ message, receiver_session_id: receiverSessionId });
  } catch (error) {
    console.error('📨 [Backend] ❌ ========== 发送消息错误 ==========');
    console.error('📨 [Backend] 错误类型:', error.constructor.name);
    console.error('📨 [Backend] 错误消息:', error.message);
    console.error('📨 [Backend] 错误代码:', error.code);
    console.error('📨 [Backend] 错误堆栈:', error.stack);
    console.error('📨 [Backend] ==========================================');
    
    // 返回更详细的错误信息
    const errorMessage = error.message || '发送消息失败';
    const statusCode = error.code === 'ER_BAD_FIELD_ERROR' || error.code === 'ER_NO_SUCH_TABLE' ? 500 : 500;
    res.status(statusCode).json({ 
      error: errorMessage,
      code: error.code || 'UNKNOWN_ERROR'
    });
  }
});

// 获取会话消息
router.get('/sessions/:sessionId/messages', authenticate, async (req, res) => {
  try {
    const { sessionId } = req.params;
    const { page = 1, limit = 50 } = req.query;

    console.log('📥 [Backend] ========== 获取消息请求 ==========');
    console.log('📥 [Backend] 时间:', new Date().toISOString());
    console.log('📥 [Backend] 用户ID:', req.user.id);
    console.log('📥 [Backend] 会话ID:', sessionId);
    console.log('📥 [Backend] 页码:', page, '每页:', limit);

    // 验证会话属于当前用户或当前用户在该群
    const [sessions] = await pool.execute(
      `SELECT cs.id, cs.chat_type, cs.target_user_id, cs.user_id FROM chat_sessions cs
       LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
       WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
      [req.user.id, sessionId, req.user.id, req.user.id]
    );

    if (sessions.length === 0) {
      console.log('📥 [Backend] ❌ 会话不存在或不属于当前用户');
      return res.status(404).json({ error: '会话不存在' });
    }

    const sessionRow = sessions[0];
    const offset = (parseInt(page) - 1) * parseInt(limit);
    const limitValue = parseInt(limit);
    const sessionIdInt = parseInt(sessionId);

    console.log('📥 [Backend] 查询参数: offset=', offset, 'limit=', limitValue, 'sessionId=', sessionIdInt);
    console.log('📥 [Backend] 参数类型检查: offset=', typeof offset, 'limit=', typeof limitValue, 'sessionId=', typeof sessionIdInt);

    // MySQL2 的 LIMIT 和 OFFSET 需要使用字符串拼接，因为参数绑定对LIMIT/OFFSET有限制
    // 或者使用 LIMIT offset, limit 格式
    const [messages] = await pool.execute(`
      SELECT 
        m.*,
        u.nickname as sender_nickname,
        u.avatar_url as sender_avatar,
        rm.content as reply_to_content,
        ru.nickname as reply_to_sender_name
      FROM messages m
      LEFT JOIN users u ON m.sender_id = u.id
      LEFT JOIN messages rm ON m.reply_to_message_id = rm.id
      LEFT JOIN users ru ON rm.sender_id = ru.id
      WHERE m.session_id = ? AND (m.is_recalled = 0 OR m.is_recalled IS NULL)
      ORDER BY m.created_at DESC
      LIMIT ${limitValue} OFFSET ${offset}
    `, [sessionIdInt]);

    console.log('📥 [Backend] 查询到消息数量:', messages.length);

    // 转换数据类型并处理头像URL
    const processedMessages = messages.map(msg => {
      msg.is_ai_generated = Boolean(msg.is_ai_generated);
      msg.is_recalled = Boolean(msg.is_recalled);
      // AI 自动回复的 reply_to 仅服务端幂等用，历史列表也不展示引用块
      if (msg.is_ai_generated) {
        msg.reply_to_content = null;
        msg.reply_to_sender_name = null;
      }
      return normalizeMessageMedia(req, msg);
    });

    // 获取总数
    const [countResult] = await pool.execute(
      'SELECT COUNT(*) as total FROM messages WHERE session_id = ? AND (is_recalled = 0 OR is_recalled IS NULL)',
      [sessionIdInt]
    );

    const total = countResult[0].total;
    console.log('📥 [Backend] 消息总数:', total);
    console.log('📥 [Backend] 处理后消息数量:', processedMessages.length);
    
    // 标记已读：更新 session_reads 游标（群聊/单聊通用）
    try {
      const [maxRow] = await pool.execute(
        `SELECT COALESCE(MAX(id), 0) as max_id FROM messages
         WHERE session_id = ? AND (is_recalled = 0 OR is_recalled IS NULL)`,
        [sessionIdInt]
      );
      const maxId = parseInt(maxRow[0]?.max_id, 10) || 0;
      if (maxId > 0) {
        await pool.execute(
          `INSERT INTO session_reads (user_id, session_id, last_read_message_id, last_read_at)
           VALUES (?, ?, ?, NOW())
           ON DUPLICATE KEY UPDATE
             last_read_message_id = GREATEST(last_read_message_id, VALUES(last_read_message_id)),
             last_read_at = NOW()`,
          [req.user.id, sessionIdInt, maxId]
        );
        await notifyPeerRead(req.user.id, sessionRow, maxId);
      }
      // 单聊兼容：同步更新 receiver_id 侧 is_read
      await pool.execute(
        `UPDATE messages SET is_read = 1
         WHERE session_id = ? AND receiver_id = ? AND (is_read = 0 OR is_read IS NULL)`,
        [sessionIdInt, req.user.id]
      ).catch(() => {});
    } catch (readError) {
      if (readError.code !== 'ER_BAD_FIELD_ERROR' && readError.code !== 'ER_NO_SUCH_TABLE') {
        console.error('📥 [Backend] ⚠️ 标记已读失败:', readError);
      }
    }

    const peerLastRead = await getPeerLastReadMessageId(req.user.id, sessionRow);
    
    console.log('📥 [Backend] ✅ 消息获取成功');
    console.log('📥 [Backend] ==========================================');

    res.json({
      messages: processedMessages.reverse(), // 按时间正序
      peer_last_read_message_id: peerLastRead,
      pagination: {
        page: parseInt(page),
        limit: parseInt(limit),
        total: total,
        totalPages: Math.ceil(total / parseInt(limit))
      }
    });
  } catch (error) {
    console.error('📥 [Backend] ❌ ========== 获取消息错误 ==========');
    console.error('📥 [Backend] 错误类型:', error.constructor.name);
    console.error('📥 [Backend] 错误消息:', error.message);
    console.error('📥 [Backend] 错误代码:', error.code);
    console.error('📥 [Backend] SQL状态:', error.sqlState);
    console.error('📥 [Backend] SQL消息:', error.sqlMessage);
    console.error('📥 [Backend] 错误堆栈:', error.stack);
    console.error('📥 [Backend] ==========================================');
    res.status(500).json({ 
      error: '获取消息失败',
      message: error.message,
      code: error.code
    });
  }
});

// 撤回消息
router.post('/sessions/:sessionId/messages/:messageId/recall', authenticate, async (req, res) => {
  try {
    const sessionId = parseInt(req.params.sessionId, 10);
    const messageId = parseInt(req.params.messageId, 10);
    if (!Number.isFinite(sessionId) || !Number.isFinite(messageId)) {
      return res.status(400).json({ error: '无效的参数', code: 'INVALID_PARAM' });
    }

    // 验证消息属于当前用户
    const [messages] = await pool.execute(
      'SELECT sender_id, receiver_id, content, message_type, created_at FROM messages WHERE id = ? AND session_id = ?',
      [messageId, sessionId]
    );

    if (messages.length === 0) {
      return res.status(404).json({ error: '消息不存在', code: 'MESSAGE_NOT_FOUND' });
    }

    const msg = messages[0];
    if (parseInt(msg.sender_id, 10) !== req.user.id) {
      return res.status(403).json({ error: '只能撤回自己的消息', code: 'NOT_OWN_MESSAGE' });
    }

    // 同步撤回双方会话中的副本（单聊时发送方/接收方各存一条，sender/receiver/content/type/时间一致）
    if (msg.receiver_id != null) {
      await pool.execute(
        `UPDATE messages SET is_recalled = TRUE
         WHERE sender_id = ? AND receiver_id = ? AND message_type = ?
         AND content <=> ? AND ABS(TIMESTAMPDIFF(SECOND, created_at, ?)) <= 2`,
        [msg.sender_id, msg.receiver_id, msg.message_type, msg.content, msg.created_at]
      );
    } else {
      await pool.execute('UPDATE messages SET is_recalled = TRUE WHERE id = ?', [messageId]);
    }

    // 实时广播，客户端即时更新
    try {
      const [sessRows] = await pool.execute(
        'SELECT chat_type, group_id FROM chat_sessions WHERE id = ?',
        [sessionId]
      );
      const sess = sessRows[0];
      if (sess?.chat_type === 'group' && sess.group_id) {
        const gid = parseInt(sess.group_id, 10);
        const [members] = await pool.execute(
          'SELECT user_id FROM group_members WHERE group_id = ?',
          [gid]
        );
        for (const m of members) {
          const [[memberSess]] = await pool.execute(
            `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
            [m.user_id, gid]
          );
          const payload = {
            message_id: messageId,
            session_id: memberSess?.id ?? sessionId,
            sender_id: req.user.id,
          };
          emitToUser(m.user_id, 'message_recalled', payload);
        }
      } else {
        const payload = { message_id: messageId, session_id: sessionId, sender_id: req.user.id };
        emitToUser(req.user.id, 'message_recalled', payload);
        if (msg.receiver_id != null) {
          emitToUser(parseInt(msg.receiver_id, 10), 'message_recalled', payload);
        }
      }
    } catch (e) {
      console.warn('撤回广播失败:', e.message);
    }

    res.json({ message: '消息已撤回' });
  } catch (error) {
    console.error('撤回消息错误:', error);
    res.status(500).json({ error: '撤回消息失败' });
  }
});

// 更新会话标题 / 置顶 / 免打扰
router.put('/sessions/:sessionId', authenticate, async (req, res) => {
  try {
    const { sessionId } = req.params;
    const { title, is_pinned, is_muted } = req.body;

    // 验证会话属于当前用户
    const [sessions] = await pool.execute(
      'SELECT id FROM chat_sessions WHERE id = ? AND user_id = ?',
      [sessionId, req.user.id]
    );

    if (sessions.length === 0) {
      return res.status(404).json({ error: '会话不存在' });
    }

    if (title !== undefined) {
      await pool.execute(
        'UPDATE chat_sessions SET title = ? WHERE id = ?',
        [title || null, sessionId]
      );
    }

    if (is_pinned !== undefined || is_muted !== undefined) {
      const pinnedVal = is_pinned !== undefined ? parseBool01(is_pinned) : null;
      const mutedVal = is_muted !== undefined ? parseBool01(is_muted) : null;
      if (is_pinned !== undefined && pinnedVal === null) {
        return res.status(400).json({ error: '无效的 is_pinned 值' });
      }
      if (is_muted !== undefined && mutedVal === null) {
        return res.status(400).json({ error: '无效的 is_muted 值' });
      }
      await pool.execute(
        `INSERT INTO session_preferences (user_id, session_id, is_pinned, is_muted, updated_at)
         VALUES (?, ?, COALESCE(?, 0), COALESCE(?, 0), NOW())
         ON DUPLICATE KEY UPDATE
           is_pinned = IF(? IS NULL, is_pinned, VALUES(is_pinned)),
           is_muted = IF(? IS NULL, is_muted, VALUES(is_muted)),
           updated_at = NOW()`,
        [req.user.id, sessionId, pinnedVal, mutedVal, pinnedVal, mutedVal]
      );
    }

    // 获取更新后的会话
    // 隐私保护：不返回 target_email
    const [updatedSessions] = await pool.execute(`
      SELECT 
        cs.*,
        u1.nickname as target_nickname,
        u1.avatar_url as target_avatar,
        vc.name as virtual_character_name,
        vc.avatar_url as virtual_character_avatar,
        COALESCE(sp.is_pinned, 0) as is_pinned,
        COALESCE(sp.is_muted, 0) as is_muted,
        (SELECT content FROM messages 
         WHERE session_id = cs.id 
         ORDER BY created_at DESC LIMIT 1) as last_message
      FROM chat_sessions cs
      LEFT JOIN users u1 ON cs.target_user_id = u1.id
      LEFT JOIN virtual_characters vc ON cs.virtual_character_id = vc.id
      LEFT JOIN session_preferences sp ON sp.user_id = cs.user_id AND sp.session_id = cs.id
      WHERE cs.id = ?
    `, [sessionId]);

    res.json({ session: normalizeSessionRow(updatedSessions[0]) });
  } catch (error) {
    console.error('更新会话错误:', error);
    res.status(500).json({ error: '更新会话失败' });
  }
});

// 显式标记已读
router.post('/sessions/:sessionId/read', authenticate, async (req, res) => {
  try {
    const sessionId = parseInt(req.params.sessionId, 10);
    const lastReadMessageId = parseInt(req.body?.last_read_message_id, 10);
    if (!Number.isFinite(sessionId) || !Number.isFinite(lastReadMessageId) || lastReadMessageId < 1) {
      return res.status(400).json({ error: '无效的参数' });
    }

    const [sessions] = await pool.execute(
      `SELECT cs.id, cs.chat_type, cs.target_user_id, cs.user_id FROM chat_sessions cs
       LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
       WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
      [req.user.id, sessionId, req.user.id, req.user.id]
    );
    if (!sessions.length) {
      return res.status(404).json({ error: '会话不存在' });
    }

    const [msgExists] = await pool.execute(
      `SELECT id FROM messages WHERE id = ? AND session_id = ? LIMIT 1`,
      [lastReadMessageId, sessionId]
    );
    if (!msgExists.length) {
      return res.status(400).json({ error: '消息不存在于该会话', code: 'MESSAGE_NOT_IN_SESSION' });
    }

    await pool.execute(
      `INSERT INTO session_reads (user_id, session_id, last_read_message_id, last_read_at)
       VALUES (?, ?, ?, NOW())
       ON DUPLICATE KEY UPDATE
         last_read_message_id = GREATEST(last_read_message_id, VALUES(last_read_message_id)),
         last_read_at = NOW()`,
      [req.user.id, sessionId, lastReadMessageId]
    );

    await pool.execute(
      `UPDATE messages SET is_read = 1
       WHERE session_id = ? AND receiver_id = ? AND id <= ? AND (is_read = 0 OR is_read IS NULL)`,
      [sessionId, req.user.id, lastReadMessageId]
    ).catch(() => {});

    await notifyPeerRead(req.user.id, sessions[0], lastReadMessageId);

    res.json({
      success: true,
      last_read_message_id: lastReadMessageId,
      peer_last_read_message_id: await getPeerLastReadMessageId(req.user.id, sessions[0]),
    });
  } catch (error) {
    console.error('标记已读错误:', error);
    res.status(500).json({ error: '标记已读失败' });
  }
});

// 删除会话（群聊时为退群：从 group_members 移除；若最后一人则删群和会话）
router.delete('/sessions/:sessionId', authenticate, async (req, res) => {
  try {
    const { sessionId } = req.params;

    const [sessions] = await pool.execute(
      'SELECT id, chat_type, group_id, user_id FROM chat_sessions WHERE id = ?',
      [sessionId]
    );
    if (sessions.length === 0) {
      return res.status(404).json({ error: '会话不存在' });
    }
    const session = sessions[0];
    const isGroup = session.chat_type === 'group';
    const groupId = session.group_id;

    if (isGroup && groupId) {
      const [removed] = await pool.execute(
        'DELETE FROM group_members WHERE group_id = ? AND user_id = ?',
        [groupId, req.user.id]
      );
      if (removed.affectedRows === 0) {
        return res.status(404).json({ error: '您不在该群中' });
      }
      await deleteUserGroupSession(req.user.id, groupId);
      await dissolveGroupIfEmpty(groupId);
      return res.json({ message: '已退出群聊' });
    }

    const [result] = await pool.execute(
      'DELETE FROM chat_sessions WHERE id = ? AND user_id = ?',
      [sessionId, req.user.id]
    );
    if (result.affectedRows === 0) {
      return res.status(404).json({ error: '会话不存在' });
    }
    res.json({ message: '会话已删除' });
  } catch (error) {
    console.error('删除会话错误:', error);
    res.status(500).json({ error: '删除会话失败' });
  }
});

// ========== 群组 API ==========

// 创建群
router.post('/groups', authenticate, async (req, res) => {
  try {
    const { name, member_ids: memberIds } = req.body;
    if (!name || typeof name !== 'string' || name.trim().length === 0) {
      return res.status(400).json({ error: '群名称不能为空' });
    }
    const members = Array.isArray(memberIds) ? memberIds.map(id => parseInt(id, 10)).filter(Boolean) : [];
    const uniqueMembers = [...new Set(members)];
    if (uniqueMembers.includes(req.user.id)) {
      uniqueMembers.splice(uniqueMembers.indexOf(req.user.id), 1);
    }

    const [groupResult] = await pool.execute(
      'INSERT INTO `groups` (name) VALUES (?)',
      [name.trim().substring(0, 128)]
    );
    const groupId = groupResult.insertId;

    await pool.execute(
      'INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, ?)',
      [groupId, req.user.id, 'owner']
    );
    for (const uid of uniqueMembers) {
      await pool.execute(
        'INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, ?)',
        [groupId, uid, 'member']
      );
    }

    const groupTitle = name.trim().substring(0, 128);
    const allMemberIds = [req.user.id, ...uniqueMembers];
    for (const uid of allMemberIds) {
      await getOrCreateGroupSession(uid, groupId, groupTitle);
    }

    const [sessionRows] = await pool.execute(
      'SELECT id FROM chat_sessions WHERE group_id = ? AND user_id = ? ORDER BY id DESC LIMIT 1',
      [groupId, req.user.id]
    );
    const sessionId = sessionRows[0].id;

    // 通知被邀请成员
    for (const uid of uniqueMembers) {
      try {
        const [[memberSess]] = await pool.execute(
          `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
          [uid, groupId]
        );
        emitToUser(uid, 'group_invited', {
          group_id: groupId,
          groupId,
          group_name: groupTitle,
          session_id: memberSess?.id,
        });
        const [[urow]] = await pool.execute(
          'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
          [uid]
        );
        if (urow?.apns_device_token) {
          await sendToDeviceToken(urow.apns_device_token, {
            title: '群聊邀请',
            body: `${req.user.nickname || '有人'} 邀请你加入群聊「${groupTitle}」`,
            payload: {
              type: 'group_invited',
              group_id: groupId,
              groupId,
              session_id: memberSess?.id,
            },
            apnsEnv: urow.apns_env,
            bundleId: urow.apns_bundle_id,
          });
        }
      } catch (e) {
        console.warn('建群邀请推送失败:', e.message);
      }
    }

    const [sessionDetail] = await pool.execute(`
      SELECT cs.*, g.name as group_name, g.avatar_url as group_avatar
      FROM chat_sessions cs
      LEFT JOIN \`groups\` g ON cs.group_id = g.id
      WHERE cs.id = ?
    `, [sessionId]);

    res.status(201).json({ session: sessionDetail[0], group_id: groupId });
  } catch (error) {
    console.error('创建群错误:', error);
    res.status(500).json({ error: '创建群失败' });
  }
});

// 获取群信息及成员
router.get('/groups/:groupId', authenticate, async (req, res) => {
  try {
    const groupId = parseInt(req.params.groupId, 10);
    const [members] = await pool.execute(
      `SELECT gm.user_id, gm.role, gm.is_muted, u.nickname, u.avatar_url
       FROM group_members gm
       JOIN users u ON gm.user_id = u.id
       WHERE gm.group_id = ?
       ORDER BY FIELD(gm.role, 'owner', 'admin', 'member'), gm.joined_at`,
      [groupId]
    );
    if (members.length === 0) {
      return res.status(404).json({ error: '群不存在' });
    }
    const inGroup = members.some(m => m.user_id === req.user.id);
    if (!inGroup) {
      return res.status(403).json({ error: '您不是该群成员' });
    }
    const [groups] = await pool.execute(
      'SELECT id, name, avatar_url, announcement, created_at FROM `groups` WHERE id = ?',
      [groupId]
    );
    res.json({
      group: groups[0],
      members: members.map(m => ({
        user_id: m.user_id,
        role: m.role,
        nickname: m.nickname,
        avatar_url: m.avatar_url,
        is_muted: Boolean(Number(m.is_muted)),
      }))
    });
  } catch (error) {
    console.error('获取群信息错误:', error);
    res.status(500).json({ error: '获取群信息失败' });
  }
});

// 更新群信息（群主/管理员）
router.put('/groups/:groupId', authenticate, async (req, res) => {
  try {
    const groupId = parseInt(req.params.groupId, 10);
    const { name, avatar_url, announcement } = req.body;

    const [myRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, req.user.id]
    );
    if (myRole.length === 0 || (myRole[0].role !== 'owner' && myRole[0].role !== 'admin')) {
      return res.status(403).json({ error: '仅群主或管理员可修改群信息', code: 'NO_PERMISSION' });
    }

    const [groups] = await pool.execute('SELECT id, name, avatar_url, announcement FROM `groups` WHERE id = ?', [groupId]);
    if (!groups.length) {
      return res.status(404).json({ error: '群不存在' });
    }

    const nextName = name !== undefined
      ? String(name).trim().substring(0, 128)
      : groups[0].name;
    if (!nextName) {
      return res.status(400).json({ error: '群名称不能为空' });
    }
    const nextAvatar = avatar_url !== undefined ? (avatar_url || null) : groups[0].avatar_url;
    const nextAnnouncement = announcement !== undefined
      ? (announcement == null ? null : String(announcement))
      : groups[0].announcement;
    if (nextAnnouncement != null && nextAnnouncement.length > 2000) {
      return res.status(400).json({ error: '群公告最多 2000 字', code: 'ANNOUNCEMENT_TOO_LONG' });
    }

    await pool.execute(
      'UPDATE `groups` SET name = ?, avatar_url = ?, announcement = ? WHERE id = ?',
      [nextName, nextAvatar, nextAnnouncement, groupId]
    );

    // 同步各成员会话标题
    if (name !== undefined) {
      await pool.execute(
        `UPDATE chat_sessions SET title = ? WHERE chat_type = 'group' AND group_id = ?`,
        [nextName, groupId]
      );
    }

    const [updated] = await pool.execute(
      'SELECT id, name, avatar_url, announcement, created_at FROM `groups` WHERE id = ?',
      [groupId]
    );
    res.json({ group: updated[0] });
  } catch (error) {
    console.error('更新群信息错误:', error);
    res.status(500).json({ error: '更新群信息失败' });
  }
});

// 禁言/取消禁言群成员（群主/管理员）
router.post('/groups/:groupId/members/:userId/mute', authenticate, async (req, res) => {
  try {
    const groupId = parseInt(req.params.groupId, 10);
    const targetUserId = parseInt(req.params.userId, 10);
    const muted = req.body?.muted === true || req.body?.muted === 1 || req.body?.muted === 'true';

    const [myRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, req.user.id]
    );
    if (myRole.length === 0 || (myRole[0].role !== 'owner' && myRole[0].role !== 'admin')) {
      return res.status(403).json({ error: '仅群主或管理员可禁言成员', code: 'NO_PERMISSION' });
    }

    const [targetRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, targetUserId]
    );
    if (!targetRole.length) {
      return res.status(404).json({ error: '该用户不在群中' });
    }
    if (targetRole[0].role === 'owner') {
      return res.status(403).json({ error: '不能禁言群主', code: 'CANNOT_MUTE_OWNER' });
    }
    if (myRole[0].role === 'admin' && targetRole[0].role === 'admin') {
      return res.status(403).json({ error: '管理员不能禁言其他管理员', code: 'NO_PERMISSION' });
    }

    await pool.execute(
      'UPDATE group_members SET is_muted = ? WHERE group_id = ? AND user_id = ?',
      [muted ? 1 : 0, groupId, targetUserId]
    );

    res.json({ success: true, user_id: targetUserId, is_muted: muted });
  } catch (error) {
    console.error('禁言成员错误:', error);
    res.status(500).json({ error: '禁言操作失败' });
  }
});

// 邀请成员入群
router.post('/groups/:groupId/members', authenticate, async (req, res) => {
  try {
    const groupId = parseInt(req.params.groupId, 10);
    const memberIds = Array.isArray(req.body.member_ids) ? req.body.member_ids : [];
    const uniqueMembers = [...new Set(memberIds.map((id) => parseInt(id, 10)).filter(Boolean))];
    if (uniqueMembers.length === 0) {
      return res.status(400).json({ error: '请指定要邀请的成员' });
    }

    const [myRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, req.user.id]
    );
    if (myRole.length === 0 || (myRole[0].role !== 'owner' && myRole[0].role !== 'admin')) {
      return res.status(403).json({ error: '仅群主或管理员可邀请成员', code: 'NO_PERMISSION' });
    }

    const [[groupRow]] = await pool.execute('SELECT name FROM `groups` WHERE id = ?', [groupId]);
    const groupTitle = groupRow?.name || '群聊';
    const added = [];

    for (const uid of uniqueMembers) {
      if (uid === req.user.id) continue;
      const [existing] = await pool.execute(
        'SELECT user_id FROM group_members WHERE group_id = ? AND user_id = ?',
        [groupId, uid]
      );
      if (existing.length > 0) continue;

      await pool.execute(
        'INSERT INTO group_members (group_id, user_id, role) VALUES (?, ?, ?)',
        [groupId, uid, 'member']
      );
      const memberSessionId = await getOrCreateGroupSession(uid, groupId, groupTitle);
      added.push({ user_id: uid, session_id: memberSessionId });

      try {
        emitToUser(uid, 'group_invited', {
          group_id: groupId,
          groupId,
          group_name: groupTitle,
          session_id: memberSessionId,
        });
        const [[urow]] = await pool.execute(
          'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
          [uid]
        );
        if (urow?.apns_device_token) {
          await sendToDeviceToken(urow.apns_device_token, {
            title: '群聊邀请',
            body: `${req.user.nickname || '有人'} 邀请你加入群聊「${groupTitle}」`,
            payload: {
              type: 'group_invited',
              group_id: groupId,
              groupId,
              session_id: memberSessionId,
            },
            apnsEnv: urow.apns_env,
            bundleId: urow.apns_bundle_id,
          });
        }
      } catch (e) {
        console.warn('邀请成员推送失败:', e.message);
      }
    }

    res.json({ message: '邀请成功', added });
  } catch (error) {
    console.error('邀请成员错误:', error);
    res.status(500).json({ error: '邀请成员失败' });
  }
});

// 退群 / 移除成员
router.delete('/groups/:groupId/members/:userId', authenticate, async (req, res) => {
  try {
    const groupId = parseInt(req.params.groupId, 10);
    const targetUserId = parseInt(req.params.userId, 10);
    const [myRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, req.user.id]
    );
    if (myRole.length === 0) {
      return res.status(403).json({ error: '您不是该群成员' });
    }
    const isSelf = targetUserId === req.user.id;
    if (isSelf) {
      await pool.execute(
        'DELETE FROM group_members WHERE group_id = ? AND user_id = ?',
        [groupId, req.user.id]
      );
      await deleteUserGroupSession(req.user.id, groupId);
      await dissolveGroupIfEmpty(groupId);
      return res.json({ message: '已退出群聊' });
    }
    if (myRole[0].role !== 'owner' && myRole[0].role !== 'admin') {
      return res.status(403).json({ error: '仅群主或管理员可移除成员', code: 'NO_PERMISSION' });
    }
    const [targetRole] = await pool.execute(
      'SELECT role FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, targetUserId]
    );
    if (targetRole.length === 0) {
      return res.status(404).json({ error: '该用户不在群中', code: 'NOT_IN_GROUP' });
    }
    const target = targetRole[0].role;
    const my = myRole[0].role;
    if (target === 'owner') {
      return res.status(403).json({ error: '不能移除群主', code: 'CANNOT_REMOVE_OWNER' });
    }
    if (my === 'admin' && target === 'admin') {
      return res.status(403).json({ error: '管理员不能移除其他管理员', code: 'NO_PERMISSION' });
    }
    const [removed] = await pool.execute(
      'DELETE FROM group_members WHERE group_id = ? AND user_id = ?',
      [groupId, targetUserId]
    );
    if (removed.affectedRows === 0) {
      return res.status(404).json({ error: '该用户不在群中' });
    }
    await deleteUserGroupSession(targetUserId, groupId);
    const [[grow]] = await pool.execute('SELECT name FROM `groups` WHERE id = ?', [groupId]);
    await notifyGroupRemoved(targetUserId, groupId, grow?.name || '', 'removed');
    res.json({ message: '已移除该成员' });
  } catch (error) {
    console.error('退群/移除成员错误:', error);
    res.status(500).json({ error: '操作失败' });
  }
});

module.exports = router;
