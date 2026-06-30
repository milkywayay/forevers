const https = require('https');
const crypto = require('crypto');
const { X509Certificate } = require('crypto');

// jose 是 ESM 包：在 CommonJS 环境下需要动态 import
let _josePromise = null;
async function loadJose() {
  if (!_josePromise) _josePromise = import('jose');
  return _josePromise;
}

const PROD_KEYS_URL = 'https://api.storekit.itunes.apple.com/inApps/v1/keys';
const SANDBOX_KEYS_URL = 'https://api.storekit-sandbox.itunes.apple.com/inApps/v1/keys';

function parseSha256AllowlistEnv() {
  const raw = (process.env.IAP_ROOT_SHA256_ALLOWLIST || '').toString().trim();
  if (!raw) return [];
  return raw
    .split(',')
    .map((s) => s.trim().toLowerCase().replace(/:/g, ''))
    .filter((s) => /^[0-9a-f]{64}$/.test(s));
}

function getRootSha256Allowlist() {
  // 内置：Apple Root CA - G3
  const builtIn = [
    '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179'
  ];
  const extra = parseSha256AllowlistEnv();
  return new Set([...builtIn, ...extra]);
}

function base64UrlToBuffer(s) {
  // base64url -> base64
  let b64 = s.replace(/-/g, '+').replace(/_/g, '/');
  // pad
  while (b64.length % 4 !== 0) b64 += '=';
  return Buffer.from(b64, 'base64');
}

function base64UrlToJson(s) {
  return JSON.parse(base64UrlToBuffer(s).toString('utf8'));
}

function fetchJson(url) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, (res) => {
      let raw = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => (raw += chunk));
      res.on('end', () => {
        try {
          if (res.statusCode && res.statusCode >= 400) {
            return reject(new Error(`HTTP ${res.statusCode} from ${url}`));
          }
          resolve(JSON.parse(raw));
        } catch (e) {
          reject(e);
        }
      });
    });
    req.on('error', reject);
    req.end();
  });
}

const caches = {
  production: { jwks: null, fetchedAt: 0, keys: new Map() },
  sandbox: { jwks: null, fetchedAt: 0, keys: new Map() }
};

async function loadJWKS(env) {
  const ttlMs = 6 * 60 * 60 * 1000;
  const c = caches[env];
  if (c.jwks && Date.now() - c.fetchedAt < ttlMs) return c.jwks;

  const url = env === 'production' ? PROD_KEYS_URL : SANDBOX_KEYS_URL;
  const jwks = await fetchJson(url);
  c.jwks = jwks;
  c.fetchedAt = Date.now();
  c.keys.clear();
  return jwks;
}

async function resolveKey(env, kid) {
  const c = caches[env];
  if (c.keys.has(kid)) return c.keys.get(kid);

  const { importJWK } = await loadJose();
  const jwks = await loadJWKS(env);
  const jwk = (jwks.keys || []).find((k) => k.kid === kid);
  if (!jwk) {
    // key 可能刚轮换，强制刷新一次
    c.jwks = null;
    const jwks2 = await loadJWKS(env);
    const jwk2 = (jwks2.keys || []).find((k) => k.kid === kid);
    if (!jwk2) return null;
    const key2 = await importJWK(jwk2, jwk2.alg);
    c.keys.set(kid, key2);
    return key2;
  }

  const key = await importJWK(jwk, jwk.alg);
  c.keys.set(kid, key);
  return key;
}

async function verifySignedTransaction(jws) {
  if (!jws || typeof jws !== 'string') {
    const err = new Error('缺少 signedTransaction（JWS）');
    err.status = 400;
    throw err;
  }

  const parts = jws.split('.');
  if (parts.length !== 3) {
    const err = new Error('signedTransaction 格式错误');
    err.status = 400;
    throw err;
  }
  const [h64, p64, s64] = parts;

  let header;
  try {
    header = base64UrlToJson(h64);
  } catch (e) {
    const err = new Error('signedTransaction 格式错误');
    err.status = 400;
    throw err;
  }

  // StoreKit2/ServerAPI 的 JWS 通常携带 x5c 证书链（推荐校验方式）
  if (Array.isArray(header.x5c) && header.x5c.length >= 2) {
    try {
      if (header.alg && header.alg !== 'ES256') {
        throw new Error(`不支持的 alg：${header.alg}`);
      }

      const certs = header.x5c.map((b64) => new X509Certificate(Buffer.from(b64, 'base64')));

      // 逐级校验证书链签名（leaf -> ... -> root）
      for (let i = 0; i < certs.length - 1; i++) {
        const ok = certs[i].verify(certs[i + 1].publicKey);
        if (!ok) throw new Error('证书链校验失败');
      }

      const root = certs[certs.length - 1];
      // root 自签
      if (!root.verify(root.publicKey)) throw new Error('根证书不是自签');

      // 根证书指纹白名单（可通过 env 扩展）
      const rootFp = crypto.createHash('sha256').update(root.raw).digest('hex');
      const allow = getRootSha256Allowlist();
      if (!allow.has(rootFp)) {
        const subj = root.subject || '';
        throw new Error(`根证书不在白名单（sha256=${rootFp} subject=${subj}）。可通过 IAP_ROOT_SHA256_ALLOWLIST 追加该指纹`);
      }

      // 用 leaf 证书公钥验 JWS 签名（JWS 的 ECDSA 签名为 raw R||S，即 ieee-p1363）
      const data = Buffer.from(`${h64}.${p64}`, 'utf8');
      const sig = base64UrlToBuffer(s64);
      const okSig = crypto.verify('sha256', data, { key: certs[0].publicKey, dsaEncoding: 'ieee-p1363' }, sig);
      if (!okSig) throw new Error('JWS 签名校验失败');

      const payload = base64UrlToJson(p64);

      const env = payload.environment || payload.Environment || null;
      const envNorm = (env || '').toString().toLowerCase() === 'production' ? 'production' : 'sandbox';
      return { env: envNorm, payload };
    } catch (e) {
      const err = new Error(`Apple 交易验签失败：${e.message}`);
      err.status = 400;
      throw err;
    }
  }

  // 先尝试 production，再尝试 sandbox（两者都会验证签名）
  const kid = header.kid;
  for (const env of ['production', 'sandbox']) {
    try {
      if (!kid) continue;
      const { jwtVerify } = await loadJose();
      const key = await resolveKey(env, kid);
      if (!key) continue;
      const { payload } = await jwtVerify(jws, key);
      const pEnv = payload.environment || payload.Environment || null;
      return { env: pEnv || env, payload };
    } catch (_) {
      // try next
    }
  }

  const err = new Error('Apple 交易验签失败（可能是环境/Key 未同步或 JWS 非法）');
  err.status = 400;
  throw err;
}

function parseProductCreditsMap() {
  const defaults = {
    'com.milkyway.forevers.ai.credits100': 100,
    'com.milkyway.forevers.ai.credits1000': 1000
  };
  const raw = (process.env.IAP_PRODUCT_CREDITS_JSON || '').toString().trim();
  if (!raw) return defaults;
  try {
    const obj = JSON.parse(raw);
    if (!obj || typeof obj !== 'object') return defaults;
    return { ...defaults, ...obj };
  } catch {
    return defaults;
  }
}

function isBundleIdAllowed(bundleId) {
  const raw = (process.env.IAP_ALLOWED_BUNDLE_IDS || '').toString().trim();
  if (!raw) return true; // 未配置则不限制（方便本地联调）
  const allowed = raw.split(',').map((s) => s.trim()).filter(Boolean);
  return allowed.includes(bundleId);
}

module.exports = {
  verifySignedTransaction,
  parseProductCreditsMap,
  isBundleIdAllowed
};

