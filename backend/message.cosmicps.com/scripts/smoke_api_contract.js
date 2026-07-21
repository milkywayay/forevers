/**
 * 轻量 API 契约冒烟：不依赖真实登录/数据库。
 * - 导出 EXPECTED_MOUNTS / USER_ROUTE_ORDER 供客户端与 CI 对照
 * - 校验 user 路由注册顺序（字面路径须在 /:userId 之前）
 * - 可选：对运行中的服务 GET /health（SMOKE_BASE_URL）
 *
 * Usage:
 *   node scripts/smoke_api_contract.js
 *   SMOKE_BASE_URL=https://message.cosmicps.com node scripts/smoke_api_contract.js
 */

'use strict';

const path = require('path');
const fs = require('fs');

/** server.js 挂载的预期前缀（与 server.js app.use 保持同步） */
const EXPECTED_MOUNTS = [
  { method: 'USE', path: '/api/auth' },
  { method: 'USE', path: '/api/chat' },
  { method: 'USE', path: '/api/user' },
  { method: 'USE', path: '/api/ai' },
  { method: 'USE', path: '/api/upload' },
  { method: 'USE', path: '/api/moments' },
  { method: 'USE', path: '/api/friendship' },
  { method: 'USE', path: '/api/notifications' },
  { method: 'USE', path: '/api/iap' },
  { method: 'USE', path: '/api/payment' },
  { method: 'USE', path: '/api/admin' },
  { method: 'USE', path: '/api/stickers' },
  { method: 'USE', path: '/api/calls' },
  { method: 'USE', path: '/api/live' },
  { method: 'GET', path: '/health' },
  { method: 'SOCKET_IO', path: process.env.SOCKET_IO_PATH || '/socket.io' }
];

/**
 * /api/user 下字面路径必须全部位于 GET /:userId 之前。
 * PUT /device-token 支持 apns_device_token + harmony_device_token|ohos_push_token
 */
const USER_ROUTE_ORDER = [
  { method: 'GET', path: '/search' },
  { method: 'GET', path: '/profile' },
  { method: 'PUT', path: '/profile' },
  { method: 'PUT', path: '/device-token' },
  { method: 'DELETE', path: '/account' },
  { method: 'GET', path: '/admin/query' },
  { method: 'GET', path: '/:userId' }
];

const PAYMENT_PLATFORMS = ['ios', 'android', 'h5', 'harmony'];

function assertUserRouteOrder() {
  // routes/user 仅在请求时访问 pool/auth；此处检查 router.stack 注册顺序即可。
  const userRouter = require(path.join(__dirname, '..', 'routes', 'user'));

  const routes = [];
  for (const layer of userRouter.stack) {
    if (!layer.route) continue;
    const methods = Object.keys(layer.route.methods).filter((m) => layer.route.methods[m]);
    for (const method of methods) {
      routes.push({ method: method.toUpperCase(), path: layer.route.path });
    }
  }

  const pathIndex = (method, p) =>
    routes.findIndex((r) => r.method === method && r.path === p);

  const paramIdx = pathIndex('GET', '/:userId');
  if (paramIdx < 0) {
    throw new Error('GET /:userId 未注册');
  }

  const mustBefore = [
    ['GET', '/search'],
    ['GET', '/profile'],
    ['PUT', '/profile'],
    ['PUT', '/device-token'],
    ['DELETE', '/account'],
    ['GET', '/admin/query']
  ];

  for (const [method, p] of mustBefore) {
    const idx = pathIndex(method, p);
    if (idx < 0) {
      throw new Error(`缺少路由 ${method} ${p}`);
    }
    if (idx >= paramIdx) {
      throw new Error(`路由顺序错误: ${method} ${p} (index=${idx}) 必须在 GET /:userId (index=${paramIdx}) 之前`);
    }
  }

  return routes;
}

function assertPaymentPlatformHelper() {
  const paymentPath = path.join(__dirname, '..', 'routes', 'payment.js');
  const src = fs.readFileSync(paymentPath, 'utf8');
  if (!src.includes('normalizePaymentPlatform') || !src.includes("'harmony'")) {
    throw new Error('payment.js 未包含 harmony 平台支持');
  }
  if (!src.includes('ohos')) {
    throw new Error('payment.js 应接受 ohos 并归一为 harmony');
  }
}

function assertMomentPrivacyContract() {
  const momentsPath = path.join(__dirname, '..', 'routes', 'moments.js');
  const visPath = path.join(__dirname, '..', 'services', 'momentVisibility.js');
  const momentsSrc = fs.readFileSync(momentsPath, 'utf8');
  const visSrc = fs.readFileSync(visPath, 'utf8');

  for (const needle of [
    "'private'",
    "'friends_except'",
    'moment_audience_excludes',
    '/:momentId/privacy',
    'content_type',
    'excepted_user_ids'
  ]) {
    if (!momentsSrc.includes(needle) && !visSrc.includes(needle)) {
      throw new Error(`moment privacy contract missing: ${needle}`);
    }
  }
  if (!visSrc.includes('FRIENDS_EXCEPT') || !visSrc.includes('PRIVATE')) {
    throw new Error('momentVisibility.js 缺少 FRIENDS_EXCEPT / PRIVATE');
  }
  if (!momentsSrc.includes('patch') && !momentsSrc.includes("router.patch('/:momentId/privacy'")) {
    throw new Error('moments.js 缺少 PATCH /:momentId/privacy');
  }
}

async function optionalHealthCheck() {
  const base = process.env.SMOKE_BASE_URL;
  if (!base) return { skipped: true };
  const url = `${base.replace(/\/$/, '')}/health`;
  const res = await fetch(url);
  if (!res.ok) throw new Error(`health ${res.status} ${url}`);
  const json = await res.json();
  if (json.status !== 'ok') throw new Error(`health body unexpected: ${JSON.stringify(json)}`);
  return { ok: true, url };
}

async function main() {
  console.log('[smoke] EXPECTED_MOUNTS:', EXPECTED_MOUNTS.length);
  const routes = assertUserRouteOrder();
  console.log('[smoke] user routes OK:', routes.map((r) => `${r.method} ${r.path}`).join(', '));
  assertPaymentPlatformHelper();
  console.log('[smoke] payment platform contract OK (harmony/ohos)');
  assertMomentPrivacyContract();
  console.log('[smoke] moment privacy contract OK (private/friends_except/filters)');
  const health = await optionalHealthCheck();
  if (health.skipped) {
    console.log('[smoke] health check skipped (set SMOKE_BASE_URL to enable)');
  } else {
    console.log('[smoke] health OK:', health.url);
  }
  console.log('[smoke] PASS');
}

module.exports = {
  EXPECTED_MOUNTS,
  USER_ROUTE_ORDER,
  PAYMENT_PLATFORMS,
  assertUserRouteOrder,
  assertPaymentPlatformHelper,
  assertMomentPrivacyContract
};

if (require.main === module) {
  main().catch((e) => {
    console.error('[smoke] FAIL:', e.message || e);
    process.exit(1);
  });
}
