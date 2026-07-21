const express = require('express');
const router = express.Router();
const { v4: uuidv4 } = require('uuid');
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { listProducts, getProduct } = require('../services/paymentProducts');
const wechatPay = require('../services/wechatPay');
const alipayPay = require('../services/alipayPay');

const PAYMENT_PLATFORMS = ['ios', 'android', 'h5', 'harmony'];

/** ohos 与 harmony 归一为 harmony */
function normalizePaymentPlatform(platform) {
  const p = String(platform || 'ios').trim().toLowerCase();
  if (p === 'ohos') return 'harmony';
  return PAYMENT_PLATFORMS.includes(p) ? p : 'ios';
}

function notifyBaseUrl() {
  return (process.env.PAYMENT_NOTIFY_BASE_URL || 'https://message.cosmicps.com').replace(/\/$/, '');
}

function makeOrderNo() {
  const ts = Date.now().toString();
  const rand = uuidv4().replace(/-/g, '').slice(0, 8);
  return `FS${ts}${rand}`;
}

async function grantCredits(conn, userId, credits) {
  await conn.execute(
    `INSERT INTO user_ai_credits (user_id, credits)
     VALUES (?, ?)
     ON DUPLICATE KEY UPDATE credits = credits + VALUES(credits)`,
    [userId, credits]
  );
  const [rows] = await conn.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [userId]);
  return rows[0]?.credits ? parseInt(rows[0].credits, 10) : 0;
}

async function markOrderPaid(orderNo, tradeNo, notifyRaw) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [orders] = await conn.execute(
      'SELECT * FROM payment_orders WHERE order_no = ? FOR UPDATE',
      [orderNo]
    );
    if (orders.length === 0) {
      await conn.rollback();
      return { ok: false, reason: 'order_not_found' };
    }
    const order = orders[0];
    if (order.status === 'paid') {
      await conn.commit();
      const [rows] = await conn.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [order.user_id]);
      return {
        ok: true,
        duplicate: true,
        credits: rows[0]?.credits ? parseInt(rows[0].credits, 10) : 0
      };
    }
    await conn.execute(
      `UPDATE payment_orders SET status = 'paid', trade_no = ?, notify_raw = ?, paid_at = NOW() WHERE order_no = ?`,
      [tradeNo || null, notifyRaw ? JSON.stringify(notifyRaw).slice(0, 8000) : null, orderNo]
    );
    const credits = await grantCredits(conn, order.user_id, order.credits);
    await conn.commit();
    return { ok: true, user_id: order.user_id, added: order.credits, credits };
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
}

router.get('/products', authenticate, (req, res) => {
  res.json({
    products: listProducts(),
    channels: {
      wechat: wechatPay.isConfigured(),
      alipay: alipayPay.isConfigured()
    }
  });
});

router.post('/create', authenticate, async (req, res) => {
  try {
    const productId = String(req.body?.product_id || '').trim();
    const channel = String(req.body?.channel || '').trim().toLowerCase();
    const platform = normalizePaymentPlatform(req.body?.platform);
    if (!['wechat', 'alipay'].includes(channel)) {
      return res.status(400).json({ error: 'channel 必须为 wechat 或 alipay' });
    }
    const product = getProduct(productId);
    if (!product) return res.status(400).json({ error: '无效的商品' });

    const orderNo = makeOrderNo();
    await pool.execute(
      `INSERT INTO payment_orders
       (order_no, user_id, channel, platform, product_id, title, amount_cny, amount_fen, credits, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending')`,
      [
        orderNo,
        req.user.id,
        channel,
        platform,
        product.id,
        product.title,
        product.price_cny,
        product.amount_fen,
        product.credits
      ]
    );

    const notifyUrl = `${notifyBaseUrl()}/api/payment/${channel}/notify`;

    if (channel === 'wechat') {
      const wx = await wechatPay.createAppOrder({
        orderNo,
        description: product.title,
        amountFen: product.amount_fen,
        notifyUrl
      });
      await pool.execute('UPDATE payment_orders SET prepay_id = ? WHERE order_no = ?', [wx.prepay_id, orderNo]);
      return res.json({
        order_no: orderNo,
        channel,
        product,
        wechat: wx.app_pay
      });
    }

    const orderString = alipayPay.buildOrderString({
      orderNo,
      title: product.title,
      amountCny: product.price_cny,
      notifyUrl
    });
    return res.json({
      order_no: orderNo,
      channel,
      product,
      alipay: { order_string: orderString }
    });
  } catch (e) {
    console.error('[Payment] create error:', e);
    res.status(e.status || 500).json({ error: e.message || '创建支付订单失败', detail: e.detail || null });
  }
});

router.get('/orders/:orderNo', authenticate, async (req, res) => {
  try {
    const orderNo = String(req.params.orderNo || '').trim();
    const [rows] = await pool.execute(
      'SELECT order_no, channel, product_id, title, amount_cny, credits, status, trade_no, paid_at, created_at FROM payment_orders WHERE order_no = ? AND user_id = ? LIMIT 1',
      [orderNo, req.user.id]
    );
    if (rows.length === 0) return res.status(404).json({ error: '订单不存在' });
    const order = rows[0];
    let credits = 0;
    const [crows] = await pool.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [req.user.id]);
    credits = crows[0]?.credits ? parseInt(crows[0].credits, 10) : 0;
    res.json({ order, credits });
  } catch (e) {
    res.status(500).json({ error: '查询订单失败' });
  }
});

router.post('/wechat/notify', async (req, res) => {
  try {
    const body = req.body || {};
    if (!wechatPay.verifyNotifySignature(req.headers, JSON.stringify(body))) {
      return res.status(401).json({ code: 'FAIL', message: 'invalid signature' });
    }
    const resource = body.resource;
    if (!resource) return res.status(400).end();
    const plain = wechatPay.decryptResource(resource);
    const orderNo = plain.out_trade_no;
    const tradeNo = plain.transaction_id;
    const state = plain.trade_state || plain.trade_state_desc;
    if (state && state !== 'SUCCESS') {
      return res.status(200).json({ code: 'SUCCESS', message: 'ignored' });
    }
    await markOrderPaid(orderNo, tradeNo, plain);
    res.status(200).json({ code: 'SUCCESS', message: '成功' });
  } catch (e) {
    console.error('[Payment] wechat notify error:', e);
    res.status(500).json({ code: 'FAIL', message: e.message });
  }
});

router.post('/alipay/notify', async (req, res) => {
  try {
    const params = req.body || {};
    if (!alipayPay.verifyNotifySign(params)) {
      return res.status(400).send('fail');
    }
    const orderNo = params.out_trade_no;
    const tradeNo = params.trade_no;
    const status = params.trade_status;
    if (!['TRADE_SUCCESS', 'TRADE_FINISHED'].includes(status)) {
      return res.send('success');
    }
    await markOrderPaid(orderNo, tradeNo, params);
    res.send('success');
  } catch (e) {
    console.error('[Payment] alipay notify error:', e);
    res.status(500).send('fail');
  }
});

module.exports = router;
