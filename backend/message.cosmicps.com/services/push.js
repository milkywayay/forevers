/**
 * APNs push notifications (optional).
 *
 * Required env (when enabled):
 * - APNS_BUNDLE_ID (e.g. com.this.lovers.AILoversTest2)
 * - APNS_KEY_ID
 * - APNS_TEAM_ID
 * - APNS_P8_BASE64   (base64 of AuthKey_XXXXXX.p8)
 * Optional:
 * - APNS_PRODUCTION=true/false
 */

let apn = null;
try {
  apn = require('apn');
} catch (_) {
  apn = null;
}

function isEnabled() {
  return Boolean(
    apn &&
    process.env.APNS_BUNDLE_ID &&
    process.env.APNS_KEY_ID &&
    process.env.APNS_TEAM_ID &&
    process.env.APNS_P8_BASE64
  );
}

let provider = null;
function getProvider() {
  if (!isEnabled()) return null;
  if (provider) return provider;

  const key = Buffer.from(process.env.APNS_P8_BASE64, 'base64').toString('utf8');
  provider = new apn.Provider({
    token: {
      key,
      keyId: process.env.APNS_KEY_ID,
      teamId: process.env.APNS_TEAM_ID
    },
    production: String(process.env.APNS_PRODUCTION || 'false').toLowerCase() === 'true'
  });
  return provider;
}

async function sendToDeviceToken(deviceToken, { title, body, payload, category, badge }) {
  try {
    if (!isEnabled()) {
      console.log('📡 [APNs] 未发送: 未配置 APNS_BUNDLE_ID/APNS_KEY_ID/APNS_TEAM_ID/APNS_P8_BASE64');
      return { ok: false, skipped: true, reason: 'apns_not_configured' };
    }
    if (!deviceToken) {
      console.log('📡 [APNs] 未发送: 接收方未上报 device token（请在该设备上打开 App 并允许通知）');
      return { ok: false, skipped: true, reason: 'no_device_token' };
    }

    const p = getProvider();
    if (!p) {
      console.log('📡 [APNs] 未发送: provider 初始化失败');
      return { ok: false, skipped: true, reason: 'apns_provider_missing' };
    }

    const note = new apn.Notification();
    note.topic = process.env.APNS_BUNDLE_ID;
    note.alert = { title: title || '', body: body || '' };
    note.sound = 'default';
    note.priority = 10;
    note.payload = payload || {};
    if (category) {
      note.category = category;
    }
    if (badge !== undefined && badge !== null) {
      note.badge = badge;
    }

    const result = await p.send(note, deviceToken);
    const failed = (result.failed || []).map(x => x.response || x.error || x);
    if (failed.length > 0) {
      console.log('📡 [APNs] 发送失败:', JSON.stringify(failed));
      return { ok: false, failed };
    }
    console.log('📡 [APNs] 已发送:', title, '->', deviceToken.slice(0, 16) + '...');
    return { ok: true };
  } catch (e) {
    console.log('📡 [APNs] 异常:', e.message || String(e));
    return { ok: false, error: e.message || String(e) };
  }
}

function formatMessagePushBody(message) {
  let body = (message && (message.content || message.body)) || '';
  const type = message && message.message_type;
  if (type === 'image') body = '[图片]';
  else if (type === 'video') body = '[视频]';
  else if (type === 'audio') body = '[语音]';
  else if (type === 'file') body = '[文件]';
  else if (type === 'location') body = '[位置]';
  if (!body) body = '[新消息]';
  if (body.length > 80) body = `${body.slice(0, 77)}...`;
  return body;
}

function buildMessagePushPayload({ sessionId, senderId, messageId, groupId }) {
  const payload = {
    type: 'message',
    sessionId,
    session_id: sessionId,
    senderId,
    sender_id: senderId,
    messageId,
    message_id: messageId,
  };
  if (groupId != null) {
    payload.groupId = groupId;
    payload.group_id = groupId;
  }
  return payload;
}

async function sendMessagePush(deviceToken, { title, body, sessionId, senderId, messageId, groupId }) {
  return sendToDeviceToken(deviceToken, {
    title,
    body,
    category: 'MESSAGE',
    badge: 1,
    payload: buildMessagePushPayload({ sessionId, senderId, messageId, groupId }),
  });
}

function buildMomentPushPayload({ type, momentId, commentId, actorId }) {
  const payload = {
    type,
    momentId,
    moment_id: momentId,
  };
  if (commentId != null) {
    payload.commentId = commentId;
    payload.comment_id = commentId;
  }
  if (actorId != null) {
    payload.actorId = actorId;
    payload.actor_id = actorId;
  }
  return payload;
}

async function sendMomentPush(deviceToken, { title, body, type, momentId, commentId, actorId }) {
  return sendToDeviceToken(deviceToken, {
    title,
    body,
    category: 'MOMENT',
    badge: 1,
    payload: buildMomentPushPayload({ type, momentId, commentId, actorId }),
  });
}

module.exports = {
  isEnabled,
  sendToDeviceToken,
  formatMessagePushBody,
  sendMessagePush,
  sendMomentPush,
};

