/**
 * APNs push notifications (optional).
 *
 * Required env (when enabled):
 * - APNS_BUNDLE_ID (e.g. com.this.lovers.AILoversTest2)
 * - APNS_KEY_ID
 * - APNS_TEAM_ID
 * - APNS_P8_BASE64   (base64 of AuthKey_XXXXXX.p8)
 * Optional:
 * - APNS_BUNDLE_ID_SANDBOX / APNS_BUNDLE_ID_PRODUCTION (分环境 Bundle ID)
 * - APNS_PRODUCTION 仅作缺省 env（当用户未上报 apns_env 时）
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
    (process.env.APNS_BUNDLE_ID || process.env.APNS_BUNDLE_ID_SANDBOX || process.env.APNS_BUNDLE_ID_PRODUCTION) &&
    process.env.APNS_KEY_ID &&
    process.env.APNS_TEAM_ID &&
    process.env.APNS_P8_BASE64
  );
}

const providers = { sandbox: null, production: null };

function normalizeEnv(apnsEnv) {
  const v = String(apnsEnv || '').toLowerCase();
  if (v === 'production' || v === 'prod') return 'production';
  if (v === 'sandbox' || v === 'development' || v === 'debug') return 'sandbox';
  // 用户未上报时：沿用全局开关，默认 sandbox（更利于 Debug 联调）
  return String(process.env.APNS_PRODUCTION || 'false').toLowerCase() === 'true'
    ? 'production'
    : 'sandbox';
}

function resolveBundleId(env, overrideBundleId) {
  if (overrideBundleId && String(overrideBundleId).trim()) {
    return String(overrideBundleId).trim();
  }
  if (env === 'production') {
    return process.env.APNS_BUNDLE_ID_PRODUCTION || process.env.APNS_BUNDLE_ID;
  }
  return process.env.APNS_BUNDLE_ID_SANDBOX || process.env.APNS_BUNDLE_ID;
}

function getProvider(env) {
  if (!isEnabled()) return null;
  const key = env === 'production' ? 'production' : 'sandbox';
  if (providers[key]) return providers[key];

  const p8 = Buffer.from(process.env.APNS_P8_BASE64, 'base64').toString('utf8');
  providers[key] = new apn.Provider({
    token: {
      key: p8,
      keyId: process.env.APNS_KEY_ID,
      teamId: process.env.APNS_TEAM_ID,
    },
    production: key === 'production',
  });
  return providers[key];
}

async function sendToDeviceToken(deviceToken, { title, body, payload, category, badge, apnsEnv, bundleId, mutableContent }) {
  try {
    if (!isEnabled()) {
      console.log('📡 [APNs] 未发送: 未配置 APNS_BUNDLE_ID/APNS_KEY_ID/APNS_TEAM_ID/APNS_P8_BASE64');
      return { ok: false, skipped: true, reason: 'apns_not_configured' };
    }
    if (!deviceToken) {
      console.log('📡 [APNs] 未发送: 接收方未上报 device token（请在该设备上打开 App 并允许通知）');
      return { ok: false, skipped: true, reason: 'no_device_token' };
    }

    const env = normalizeEnv(apnsEnv);
    const topic = resolveBundleId(env, bundleId);
    if (!topic) {
      return { ok: false, skipped: true, reason: 'apns_bundle_id_missing' };
    }

    const p = getProvider(env);
    if (!p) {
      console.log('📡 [APNs] 未发送: provider 初始化失败');
      return { ok: false, skipped: true, reason: 'apns_provider_missing' };
    }

    const note = new apn.Notification();
    note.topic = topic;
    note.alert = { title: title || '', body: body || '' };
    note.sound = 'default';
    note.priority = 10;
    note.payload = payload || {};
    // NSE 下载对方头像并渲染 Communication Notification
    if (mutableContent !== false) {
      note.mutableContent = 1;
    }
    if (category) {
      note.category = category;
    }
    if (badge !== undefined && badge !== null) {
      note.badge = badge;
    }

    const result = await p.send(note, deviceToken);
    const failed = (result.failed || []).map((x) => x.response || x.error || x);
    if (failed.length > 0) {
      const reasonStr = JSON.stringify(failed);
      // Xcode Debug token 常被误发到 production：自动回退 sandbox 再试一次
      const looksBadToken = /BadDeviceToken|DeviceTokenNotForTopic|TopicDisallowed/i.test(reasonStr);
      if (looksBadToken && env === 'production' && !String(apnsEnv || '').trim()) {
        console.log('📡 [APNs] production 失败，回退 sandbox 重试…', reasonStr);
        return sendToDeviceToken(deviceToken, {
          title,
          body,
          payload,
          category,
          badge,
          apnsEnv: 'sandbox',
          bundleId,
          mutableContent,
        });
      }
      if (looksBadToken && env === 'sandbox' && !String(apnsEnv || '').trim()) {
        console.log('📡 [APNs] sandbox 失败，回退 production 重试…', reasonStr);
        return sendToDeviceToken(deviceToken, {
          title,
          body,
          payload,
          category,
          badge,
          apnsEnv: 'production',
          bundleId,
          mutableContent,
        });
      }
      console.log('📡 [APNs] 发送失败 env=', env, 'topic=', topic, reasonStr);
      return { ok: false, failed, env, topic };
    }
    console.log('📡 [APNs] 已发送 env=', env, 'topic=', topic, title, '->', String(deviceToken).slice(0, 16) + '...');
    return { ok: true, env, topic };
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
  else if (type === 'sticker') body = '[表情]';
  if (!body) body = '[新消息]';
  if (body.length > 80) body = `${body.slice(0, 77)}...`;
  return body;
}

/** 推送 payload 里头像必须是绝对 URL，供 NSE 下载 */
function absolutizeAvatarUrl(url) {
  if (!url) return null;
  const s = String(url).trim();
  if (!s) return null;
  if (/^https?:\/\//i.test(s)) return s;
  const base = (
    process.env.PUBLIC_BASE_URL ||
    process.env.API_PUBLIC_URL ||
    process.env.COS_BASE_URL ||
    'https://message.cosmicps.com'
  ).replace(/\/$/, '');
  if (s.startsWith('/')) return `${base}${s}`;
  return `${base}/${s}`;
}

function buildMessagePushPayload({ sessionId, senderId, messageId, groupId, senderAvatar, senderName }) {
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
  const avatar = absolutizeAvatarUrl(senderAvatar);
  if (avatar) {
    payload.senderAvatar = avatar;
    payload.avatar_url = avatar;
  }
  if (senderName) {
    payload.senderName = senderName;
  }
  return payload;
}

async function sendMessagePush(deviceToken, {
  title,
  body,
  sessionId,
  senderId,
  messageId,
  groupId,
  senderAvatar,
  senderName,
  apnsEnv,
  bundleId,
}) {
  return sendToDeviceToken(deviceToken, {
    title,
    body,
    category: 'MESSAGE',
    badge: 1,
    mutableContent: true,
    payload: buildMessagePushPayload({
      sessionId,
      senderId,
      messageId,
      groupId,
      senderAvatar,
      senderName: senderName || title,
    }),
    apnsEnv,
    bundleId,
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

async function sendMomentPush(deviceToken, { title, body, type, momentId, commentId, actorId, apnsEnv, bundleId }) {
  return sendToDeviceToken(deviceToken, {
    title,
    body,
    category: 'MOMENT',
    badge: 1,
    payload: buildMomentPushPayload({ type, momentId, commentId, actorId }),
    apnsEnv,
    bundleId,
  });
}

async function sendLivePush(deviceToken, { title, body, liveId, hostId, apnsEnv, bundleId }) {
  return sendToDeviceToken(deviceToken, {
    title,
    body,
    category: 'LIVE',
    badge: 1,
    payload: {
      type: 'friend_live',
      liveId,
      live_id: liveId,
      hostId,
      host_id: hostId,
      actorId: hostId,
      actor_id: hostId,
    },
    apnsEnv,
    bundleId,
  });
}

module.exports = {
  isEnabled,
  sendToDeviceToken,
  formatMessagePushBody,
  sendMessagePush,
  sendMomentPush,
  sendLivePush,
  normalizeEnv,
};
