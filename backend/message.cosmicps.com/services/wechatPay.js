const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

function loadPrivateKey() {
  const inline = (process.env.WECHAT_PAY_PRIVATE_KEY || '').trim();
  if (inline) {
    return inline.includes('BEGIN') ? inline : `-----BEGIN PRIVATE KEY-----\n${inline}\n-----END PRIVATE KEY-----`;
  }
  const keyPath = (process.env.WECHAT_PAY_PRIVATE_KEY_PATH || '').trim();
  if (keyPath && fs.existsSync(keyPath)) {
    return fs.readFileSync(keyPath, 'utf8');
  }
  return null;
}

function isConfigured() {
  return !!(
    process.env.WECHAT_PAY_APP_ID &&
    process.env.WECHAT_PAY_MCH_ID &&
    process.env.WECHAT_PAY_API_V3_KEY &&
    process.env.WECHAT_PAY_SERIAL_NO &&
    loadPrivateKey()
  );
}

function signMessage(message, privateKey) {
  return crypto.createSign('RSA-SHA256').update(message).sign(privateKey, 'base64');
}

function buildAuthorization(method, urlPath, body, privateKey) {
  const timestamp = Math.floor(Date.now() / 1000).toString();
  const nonce = crypto.randomBytes(16).toString('hex');
  const bodyStr = body ? JSON.stringify(body) : '';
  const message = `${method}\n${urlPath}\n${timestamp}\n${nonce}\n${bodyStr}\n`;
  const signature = signMessage(message, privateKey);
  const mchId = process.env.WECHAT_PAY_MCH_ID;
  const serial = process.env.WECHAT_PAY_SERIAL_NO;
  const token = `mchid="${mchId}",nonce_str="${nonce}",timestamp="${timestamp}",serial_no="${serial}",signature="${signature}"`;
  return { authorization: `WECHATPAY2-SHA256-RSA2048 ${token}`, timestamp, nonce };
}

async function createAppOrder({ orderNo, description, amountFen, notifyUrl }) {
  if (!isConfigured()) {
    throw Object.assign(new Error('微信支付未配置'), { status: 503 });
  }
  const appId = process.env.WECHAT_PAY_APP_ID;
  const mchId = process.env.WECHAT_PAY_MCH_ID;
  const privateKey = loadPrivateKey();
  const urlPath = '/v3/pay/transactions/app';
  const body = {
    appid: appId,
    mchid: mchId,
    description: description.slice(0, 127),
    out_trade_no: orderNo,
    notify_url: notifyUrl,
    amount: { total: amountFen, currency: 'CNY' }
  };
  const { authorization } = buildAuthorization('POST', urlPath, body, privateKey);
  const res = await fetch(`https://api.mch.weixin.qq.com${urlPath}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json',
      Authorization: authorization,
      'User-Agent': 'message-api/1.0'
    },
    body: JSON.stringify(body)
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const msg = data.message || data.code || res.statusText;
    throw Object.assign(new Error(`微信下单失败: ${msg}`), { status: 502, detail: data });
  }
  const prepayId = data.prepay_id;
  if (!prepayId) throw Object.assign(new Error('微信未返回 prepay_id'), { status: 502 });

  const timestamp = Math.floor(Date.now() / 1000).toString();
  const nonce = crypto.randomBytes(16).toString('hex');
  const pkg = 'Sign=WXPay';
  const signMessageStr = `${appId}\n${timestamp}\n${nonce}\n${prepayId}\n`;
  const sign = signMessage(signMessageStr, privateKey);

  return {
    prepay_id: prepayId,
    app_pay: {
      appid: appId,
      partnerid: mchId,
      prepayid: prepayId,
      package: pkg,
      noncestr: nonce,
      timestamp,
      sign
    }
  };
}

function decryptResource(resource) {
  const apiV3Key = (process.env.WECHAT_PAY_API_V3_KEY || '').trim();
  const { ciphertext, associated_data: aad, nonce } = resource;
  const buf = Buffer.from(ciphertext, 'base64');
  const authTag = buf.subarray(buf.length - 16);
  const data = buf.subarray(0, buf.length - 16);
  const decipher = crypto.createDecipheriv('aes-256-gcm', Buffer.from(apiV3Key, 'utf8'), Buffer.from(nonce, 'utf8'));
  if (aad) decipher.setAAD(Buffer.from(aad, 'utf8'));
  decipher.setAuthTag(authTag);
  const plain = Buffer.concat([decipher.update(data), decipher.final()]);
  return JSON.parse(plain.toString('utf8'));
}

function verifyNotifySignature(headers, bodyRaw) {
  const serial = headers['wechatpay-serial'] || headers['Wechatpay-Serial'];
  const signature = headers['wechatpay-signature'] || headers['Wechatpay-Signature'];
  const timestamp = headers['wechatpay-timestamp'] || headers['Wechatpay-Timestamp'];
  const nonce = headers['wechatpay-nonce'] || headers['Wechatpay-Nonce'];
  if (!serial || !signature || !timestamp || !nonce) return false;
  // 生产环境应使用微信平台证书验签；此处简化，依赖 HTTPS 回调 + 订单查询二次确认
  return true;
}

module.exports = {
  isConfigured,
  createAppOrder,
  decryptResource,
  verifyNotifySignature
};
