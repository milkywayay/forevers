/**
 * 微信移动应用 OAuth 登录（开放平台）
 * https://developers.weixin.qq.com/doc/oplatform/Mobile_App/WeChat_Login/Development_Guide.html
 */

function appId() {
  return (process.env.WECHAT_APP_ID || process.env.WECHAT_PAY_APP_ID || '').trim();
}

function appSecret() {
  return (process.env.WECHAT_APP_SECRET || '').trim();
}

function isConfigured() {
  return Boolean(appId() && appSecret());
}

async function exchangeCode(code) {
  if (!isConfigured()) {
    throw Object.assign(new Error('微信登录未配置'), { status: 503 });
  }
  const params = new URLSearchParams({
    appid: appId(),
    secret: appSecret(),
    code: String(code).trim(),
    grant_type: 'authorization_code'
  });
  const res = await fetch(`https://api.weixin.qq.com/sns/oauth2/access_token?${params}`);
  const data = await res.json();
  if (data.errcode) {
    throw Object.assign(new Error(data.errmsg || '微信授权失败'), { status: 401, detail: data });
  }
  if (!data.openid) {
    throw Object.assign(new Error('微信未返回 openid'), { status: 502, detail: data });
  }
  return data;
}

async function fetchUserInfo(accessToken, openid) {
  const params = new URLSearchParams({
    access_token: accessToken,
    openid,
    lang: 'zh_CN'
  });
  const res = await fetch(`https://api.weixin.qq.com/sns/userinfo?${params}`);
  const data = await res.json();
  if (data.errcode) {
    throw Object.assign(new Error(data.errmsg || '获取微信用户信息失败'), { status: 502, detail: data });
  }
  return data;
}

module.exports = {
  appId,
  isConfigured,
  exchangeCode,
  fetchUserInfo
};
