/**
 * 腾讯云 TRTC UserSig 签发（TLSSigAPIv2）
 * Env: TRTC_SDK_APP_ID, TRTC_SECRET_KEY
 */
const crypto = require('crypto');
const zlib = require('zlib');

function isConfigured() {
  return Boolean(process.env.TRTC_SDK_APP_ID && process.env.TRTC_SECRET_KEY);
}

function getSdkAppId() {
  const n = parseInt(process.env.TRTC_SDK_APP_ID, 10);
  return Number.isFinite(n) ? n : 0;
}

function base64UrlEncode(buf) {
  return Buffer.from(buf)
    .toString('base64')
    .replace(/\+/g, '*')
    .replace(/\//g, '-')
    .replace(/=+$/g, '');
}

/**
 * @param {string|number} userId
 * @param {number} expireSeconds
 */
function genUserSig(userId, expireSeconds = 86400) {
  if (!isConfigured()) {
    const err = new Error('TRTC 未配置：请设置 TRTC_SDK_APP_ID / TRTC_SECRET_KEY');
    err.code = 'TRTC_NOT_CONFIGURED';
    throw err;
  }
  const sdkAppId = getSdkAppId();
  const secretKey = process.env.TRTC_SECRET_KEY;
  const currTime = Math.floor(Date.now() / 1000);
  const sigDoc = {
    'TLS.ver': '2.0',
    'TLS.identifier': String(userId),
    'TLS.sdkappid': sdkAppId,
    'TLS.expire': expireSeconds,
    'TLS.time': currTime,
  };
  const contentToBeSigned = `TLS.identifier:${sigDoc['TLS.identifier']}\n`
    + `TLS.sdkappid:${sigDoc['TLS.sdkappid']}\n`
    + `TLS.time:${sigDoc['TLS.time']}\n`
    + `TLS.expire:${sigDoc['TLS.expire']}\n`;
  sigDoc['TLS.sig'] = crypto.createHmac('sha256', secretKey).update(contentToBeSigned).digest('base64');
  const compressed = zlib.deflateSync(Buffer.from(JSON.stringify(sigDoc)));
  return base64UrlEncode(compressed);
}

/**
 * @param {object} opts
 * @param {number|string} opts.userId
 * @param {number} opts.roomId  数字房间号（通话/直播记录 id）
 * @param {string} [opts.strRoomId]
 * @param {number} [opts.expireSeconds]
 */
function buildCredentials({ userId, roomId, strRoomId, expireSeconds = 86400 }) {
  const sdkAppId = getSdkAppId();
  const uid = String(userId);
  const userSig = genUserSig(uid, expireSeconds);
  const numericRoom = Number(roomId) || 0;
  // 同时下发数字房号与字符串房号时，客户端应二选一；通话用 room_id，直播可用 str_room_id
  return {
    sdk_app_id: sdkAppId,
    user_id: uid,
    user_sig: userSig,
    room_id: numericRoom,
    str_room_id: strRoomId ? String(strRoomId) : `room_${numericRoom}`,
    expire_at: Math.floor(Date.now() / 1000) + expireSeconds,
  };
}

module.exports = {
  isConfigured,
  getSdkAppId,
  genUserSig,
  buildCredentials,
};
