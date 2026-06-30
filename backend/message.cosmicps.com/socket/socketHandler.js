const { pool } = require('../config/database');
const jwt = require('jsonwebtoken');
const { sendMessagePush, formatMessagePushBody } = require('../services/push');

async function fanoutGroupMessage(io, baseUrl, groupId, senderId, message, senderName) {
  const [members] = await pool.execute(
    'SELECT gm.user_id, u.apns_device_token FROM group_members gm JOIN users u ON u.id = gm.user_id WHERE gm.group_id = ?',
    [groupId]
  );
  const [[groupRow]] = await pool.execute('SELECT name FROM `groups` WHERE id = ?', [groupId]);
  const groupName = groupRow?.name || '群聊';
  const msgBody = formatMessagePushBody(message);

  for (const row of members) {
    const uid = row.user_id;
    if (uid === senderId) continue;
    const [[sess]] = await pool.execute(
      `SELECT id FROM chat_sessions WHERE user_id = ? AND chat_type = 'group' AND group_id = ?`,
      [uid, groupId]
    );
    if (!sess?.id) continue;
    const memberMessage = normalizeMessage(baseUrl, { ...message, session_id: sess.id });
    io.to(`user_${uid}`).emit('new_message', memberMessage);

    try {
      const pushResult = await sendMessagePush(row.apns_device_token, {
        title: groupName,
        body: `${senderName}: ${msgBody}`,
        sessionId: sess.id,
        senderId,
        messageId: message.id,
        groupId,
      });
      if (pushResult.ok) {
        console.log('📡 [Backend] ✅ Socket 群聊 APNs → user', uid);
      }
    } catch (e) {
      console.warn('📡 [Backend] Socket 群聊 APNs 异常:', e.message);
    }
  }
}

// 存储在线用户
const onlineUsers = new Map(); // userId -> socketId

function buildBaseUrl(socket) {
  const forwardedProto = socket.handshake.headers['x-forwarded-proto'];
  const protocol = forwardedProto ? forwardedProto.split(',')[0] : 'http';
  const host = socket.handshake.headers.host;
  if (!host) return null;
  return `${protocol}://${host}`;
}

function normalizeUrl(baseUrl, url) {
  if (!url) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  if (url.startsWith('/') && baseUrl) {
    return `${baseUrl}${url}`;
  }
  return url;
}

function normalizeMessage(baseUrl, message) {
  if (!message) return message;
  message.is_ai_generated = Boolean(message.is_ai_generated);
  message.is_recalled = Boolean(message.is_recalled);
  message.sender_avatar = normalizeUrl(baseUrl, message.sender_avatar);
  message.file_url = normalizeUrl(baseUrl, message.file_url);
  message.thumbnail_url = normalizeUrl(baseUrl, message.thumbnail_url);
  return message;
}

function socketHandler(io) {
  // Socket.io中间件：验证token
  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth.token || socket.handshake.headers.authorization?.substring(7);
      
      if (!token) {
        return next(new Error('未提供认证令牌'));
      }

      const decoded = jwt.verify(token, process.env.JWT_SECRET || 'your-secret-key');
      
      // 验证用户
      const [users] = await pool.execute(
        'SELECT id, email, nickname FROM users WHERE id = ?',
        [decoded.userId]
      );

      if (users.length === 0) {
        return next(new Error('用户不存在'));
      }

      socket.userId = decoded.userId;
      socket.user = users[0];
      next();
    } catch (error) {
      next(new Error('认证失败'));
    }
  });

  io.on('connection', (socket) => {
    console.log(`用户 ${socket.user.nickname} (${socket.userId}) 已连接`);
    const baseUrl = buildBaseUrl(socket);

    // 将用户添加到在线列表
    onlineUsers.set(socket.userId, socket.id);

    // 通知用户上线
    socket.broadcast.emit('user_online', {
      userId: socket.userId,
      nickname: socket.user.nickname
    });

    // 加入用户专属房间
    socket.join(`user_${socket.userId}`);
    
    // 测试连接
    socket.on('test_connection', (data) => {
      console.log(`用户 ${socket.user.nickname} (${socket.userId}) 测试连接: ${JSON.stringify(data)}`);
      socket.emit('test_connection_response', {
        status: 'success',
        message: '连接测试成功',
        userId: socket.userId,
        nickname: socket.user.nickname,
        timestamp: new Date().toISOString()
      });
    });

    // 发送消息
    socket.on('send_message', async (data) => {
      try {
        const { session_id, content, receiver_id, message_id } = data;
        const rid = receiver_id ? parseInt(receiver_id, 10) : null;

        if (!session_id) {
          socket.emit('error', { message: '会话ID和消息内容不能为空' });
          return;
        }

        // 验证会话属于当前用户
        const [sessions] = await pool.execute(
          `SELECT cs.* FROM chat_sessions cs
           LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
           WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
          [socket.userId, session_id, socket.userId, socket.userId]
        );

        if (sessions.length === 0) {
          socket.emit('error', { message: '会话不存在' });
          return;
        }

        const sessionRow = sessions[0];
        const isGroup = sessionRow.chat_type === 'group';
        const groupId = sessionRow.group_id ? parseInt(sessionRow.group_id, 10) : null;

        // 如果已经通过HTTP API保存消息，只做转发
        if (message_id) {
          const [messages] = await pool.execute(`
            SELECT m.*, u.nickname as sender_nickname, u.avatar_url as sender_avatar
            FROM messages m
            LEFT JOIN users u ON m.sender_id = u.id
            WHERE m.id = ?
          `, [message_id]);

          const message = normalizeMessage(baseUrl, messages[0]);

          if (!message) {
            socket.emit('error', { message: '消息不存在' });
            return;
          }

          // 发送给发送者会话
          io.to(`session_${session_id}`).emit('new_message', message);

          if (isGroup && groupId) {
            await fanoutGroupMessage(io, baseUrl, groupId, socket.userId, message, socket.user?.nickname || '有人');
            return;
          }

          // 发送给接收者：使用接收者自己的会话ID
          if (rid) {
            const [receiverSessions] = await pool.execute(
              `SELECT id FROM chat_sessions 
               WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
              [rid, socket.userId]
            );

            let receiverSessionId = receiverSessions[0]?.id;
            if (!receiverSessionId) {
              const [receiverResult] = await pool.execute(
                `INSERT INTO chat_sessions 
                 (user_id, chat_type, target_user_id, title, last_message_at) 
                 VALUES (?, 'real', ?, NULL, NOW())`,
                [rid, socket.userId]
              );
              receiverSessionId = receiverResult.insertId;
            }

            if (receiverSessionId) {
              const [receiverMessages] = await pool.execute(`
                SELECT m.*, u.nickname as sender_nickname, u.avatar_url as sender_avatar
                FROM messages m
                LEFT JOIN users u ON m.sender_id = u.id
                WHERE m.session_id = ? AND m.sender_id = ?
                ORDER BY m.created_at DESC
                LIMIT 1
              `, [receiverSessionId, socket.userId]);

              const receiverMessage = normalizeMessage(baseUrl, receiverMessages[0]);

              if (receiverMessage) {
                // 使用用户房间推送（避免 receiver_id 类型不一致 / 多设备 / map 失效）
                io.to(`user_${rid}`).emit('new_message', receiverMessage);
              }
            }
          }
          return;
        }

        // 保存消息到数据库
        const [result] = await pool.execute(
          `INSERT INTO messages 
           (session_id, sender_id, receiver_id, content, message_type) 
           VALUES (?, ?, ?, ?, 'text')`,
          [session_id, socket.userId, receiver_id || null, content]
        );

        // 更新会话最后消息时间
        await pool.execute(
          'UPDATE chat_sessions SET last_message_at = NOW() WHERE id = ?',
          [session_id]
        );

        // 获取消息详情
        const [messages] = await pool.execute(`
          SELECT m.*, u.nickname as sender_nickname, u.avatar_url as sender_avatar
          FROM messages m
          LEFT JOIN users u ON m.sender_id = u.id
          WHERE m.id = ?
        `, [result.insertId]);

        const message = normalizeMessage(baseUrl, messages[0]);

        // 发送给发送者（确认）
        socket.emit('message_sent', message);

        if (isGroup && groupId) {
          io.to(`session_${session_id}`).emit('new_message', message);
          await fanoutGroupMessage(io, baseUrl, groupId, socket.userId, message, socket.user?.nickname || '有人');
          return;
        }

        // 如果是真实聊天，发送给接收者
        if (rid) {
          const [receiverSessions] = await pool.execute(
            `SELECT id FROM chat_sessions 
             WHERE user_id = ? AND chat_type = 'real' AND target_user_id = ?`,
            [rid, socket.userId]
          );

          let receiverSessionId = receiverSessions[0]?.id;
          if (!receiverSessionId) {
            const [receiverResult] = await pool.execute(
              `INSERT INTO chat_sessions 
               (user_id, chat_type, target_user_id, title, last_message_at) 
               VALUES (?, 'real', ?, NULL, NOW())`,
              [rid, socket.userId]
            );
            receiverSessionId = receiverResult.insertId;
          }

          if (receiverSessionId) {
            const [receiverInsert] = await pool.execute(
              `INSERT INTO messages 
               (session_id, sender_id, receiver_id, content, message_type) 
               VALUES (?, ?, ?, ?, 'text')`,
              [receiverSessionId, socket.userId, rid, content]
            );

            const receiverMessageId = receiverInsert?.insertId ?? null;

            const [receiverMessages] = await pool.execute(`
              SELECT m.*, u.nickname as sender_nickname, u.avatar_url as sender_avatar
              FROM messages m
              LEFT JOIN users u ON m.sender_id = u.id
              WHERE m.session_id = ? AND m.sender_id = ?
              ORDER BY m.created_at DESC
              LIMIT 1
            `, [receiverSessionId, socket.userId]);

            const receiverMessage = normalizeMessage(baseUrl, receiverMessages[0]);
            if (receiverMessage) {
              io.to(`user_${rid}`).emit('new_message', receiverMessage);
            }

            // 真实聊天：通过 Socket 路径发送消息时，同样给接收者发 APNs 推送
            try {
              const [rows] = await pool.execute(
                'SELECT apns_device_token FROM users WHERE id = ?',
                [rid]
              );
              const deviceToken = rows[0]?.apns_device_token;
              const senderName = socket.user?.nickname || '有人';
              const body = formatMessagePushBody({ content, message_type: 'text' });

              const pushResult = await sendMessagePush(deviceToken, {
                title: senderName,
                body,
                sessionId: receiverSessionId,
                senderId: socket.userId,
                messageId: receiverMessageId,
              });

              if (pushResult.ok) {
                console.log('📡 [Backend] ✅ 已通过 Socket 路径向接收者发送 APNs 推送');
              } else if (pushResult.skipped) {
                console.log('📡 [Backend] 跳过 APNs (socket):', pushResult.reason || '');
              } else {
                console.log('📡 [Backend] APNs 推送失败 (socket):', pushResult.error || pushResult.failed);
              }
            } catch (e) {
              console.warn('📡 [Backend] APNs 推送异常 (socket):', e.message);
            }
          }
        }

        // 发送给会话房间的所有成员
        io.to(`session_${session_id}`).emit('new_message', message);
      } catch (error) {
        console.error('发送消息错误:', error);
        socket.emit('error', { message: '发送消息失败' });
      }
    });

    // 加入会话房间（需校验该会话属于当前用户或其所在群，防止偷听他人会话）
    socket.on('join_session', async (session_id) => {
      try {
        const sid = parseInt(session_id, 10);
        if (!Number.isFinite(sid)) return;
        const [rows] = await pool.execute(
          `SELECT cs.id FROM chat_sessions cs
           LEFT JOIN group_members gm ON cs.group_id = gm.group_id AND gm.user_id = ?
           WHERE cs.id = ? AND (cs.user_id = ? OR (cs.chat_type = 'group' AND gm.user_id = ?))`,
          [socket.userId, sid, socket.userId, socket.userId]
        );
        if (rows.length === 0) {
          socket.emit('error', { message: '无权加入该会话' });
          return;
        }
        socket.join(`session_${sid}`);
        console.log(`用户 ${socket.userId} 加入会话 ${sid}`);
      } catch (e) {
        console.warn('join_session 校验失败:', e.message);
      }
    });

    // 离开会话房间
    socket.on('leave_session', (session_id) => {
      socket.leave(`session_${session_id}`);
      console.log(`用户 ${socket.userId} 离开会话 ${session_id}`);
    });

    // 用户输入状态
    socket.on('typing', (data) => {
      const { session_id } = data;
      console.log(`用户 ${socket.user.nickname} (${socket.userId}) 正在输入，会话 ${session_id}`);
      socket.to(`session_${session_id}`).emit('user_typing', {
        userId: socket.userId,
        nickname: socket.user.nickname,
        isTyping: true,
        session_id: session_id
      });
    });

    socket.on('stop_typing', (data) => {
      const { session_id } = data;
      console.log(`用户 ${socket.user.nickname} (${socket.userId}) 停止输入，会话 ${session_id}`);
      socket.to(`session_${session_id}`).emit('user_typing', {
        userId: socket.userId,
        nickname: socket.user.nickname,
        isTyping: false,
        session_id: session_id
      });
    });

    // 断开连接
    socket.on('disconnect', () => {
      console.log(`用户 ${socket.user.nickname} (${socket.userId}) 已断开连接`);
      onlineUsers.delete(socket.userId);
      
      socket.broadcast.emit('user_offline', {
        userId: socket.userId,
        nickname: socket.user.nickname
      });
    });
  });
}

module.exports = socketHandler;
