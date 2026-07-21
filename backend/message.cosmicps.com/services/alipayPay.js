const crypto = require('crypto');
const fs = require('fs');

function normalizeKey(raw, type) {
  const text = (raw || '').trim();
  if (!text) return null;
  if (text.includes('BEGIN')) return text;
  const header = type === 'public' ? 'PUBLIC KEY' : 'RSA PRIVATE KEY';
  const lines = text.match(/.{1,64}/g) || [text];
  return `-----BEGIN ${header}-----\n${lines.join('\n')}\n-----END ${header}-----`;
}

function loadKeyFromEnv(inlineName, pathName, type) {
  const inline = (process.env[inlineName] || '').trim();
  if (inline) return normalizeKey(inline, type);
  const keyPath = (process.env[pathName] || '').trim();
  if (keyPath && fs.existsSync(keyPath)) {
    const text = fs.readFileSync(keyPath, 'utf8').trim();
    return text.includes('BEGIN') ? text : normalizeKey(text, type);
  }
  return null;
}

function loadPrivateKey() {
  return loadKeyFromEnv('ALIPAY_PRIVATE_KEY', 'ALIPAY_PRIVATE_KEY_PATH', 'private');
}

function loadPublicKey() {
  return loadKeyFromEnv('ALIPAY_PUBLIC_KEY', 'ALIPAY_PUBLIC_KEY_PATH', 'public');
}

function isConfigured() {
  return !!(process.env.ALIPAY_APP_ID && loadPrivateKey());
}

function signParams(params, privateKeyPem) {
  const sorted = Object.keys(params)
    .filter((k) => params[k] !== undefined && params[k] !== null && params[k] !== '' && k !== 'sign')
    .sort()
    .map((k) => `${k}=${params[k]}`)
    .join('&');
  return crypto.createSign('RSA-SHA256').update(sorted, 'utf8').sign(privateKeyPem, 'base64');
}

function buildOrderString({ orderNo, title, amountCny, notifyUrl }) {
  if (!isConfigured()) {
    throw Object.assign(new Error('支付宝未配置'), { status: 503 });
  }
  const appId = process.env.ALIPAY_APP_ID;
  const privateKey = loadPrivateKey();
  const bizContent = JSON.stringify({
    out_trade_no: orderNo,
    total_amount: amountCny.toFixed(2),
    subject: title.slice(0, 128),
    product_code: 'QUICK_MSECURITY_PAY'
  });
  const params = {
    app_id: appId,
    method: 'alipay.trade.app.pay',
    format: 'JSON',
    charset: 'utf-8',
    sign_type: 'RSA2',
    timestamp: new Date().toISOString().slice(0, 19).replace('T', ' '),
    version: '1.0',
    notify_url: notifyUrl,
    biz_content: bizContent
  };
  const sign = signParams(params, privateKey);
  const encoded = Object.keys(params)
    .sort()
    .map((k) => `${k}=${encodeURIComponent(params[k])}`)
    .join('&');
  return `${encoded}&sign=${encodeURIComponent(sign)}`;
}

function verifyNotifySign(params) {
  const sign = params.sign;
  if (!sign) return false;
  const publicKey = loadPublicKey();
  if (!publicKey) return true; // 未配置公钥时跳过（建议生产配置）
  const sorted = Object.keys(params)
    .filter((k) => params[k] !== undefined && params[k] !== null && params[k] !== '' && k !== 'sign' && k !== 'sign_type')
    .sort()
    .map((k) => `${k}=${params[k]}`)
    .join('&');
  return crypto.createVerify('RSA-SHA256').update(sorted, 'utf8').verify(publicKey, sign, 'base64');
}

module.exports = {
  isConfigured,
  buildOrderString,
  verifyNotifySign
};
