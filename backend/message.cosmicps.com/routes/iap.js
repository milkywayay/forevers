const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { verifySignedTransaction, parseProductCreditsMap, isBundleIdAllowed } = require('../services/iap');

// 验签并发放 AI credits（支持 sandbox/production）
router.post('/verify-and-grant', authenticate, async (req, res) => {
  try {
    const signedTransaction = req.body?.signedTransaction;
    const { env, payload } = await verifySignedTransaction(signedTransaction);

    const transactionId = payload.transactionId || payload.transaction_id;
    const originalTransactionId = payload.originalTransactionId || payload.original_transaction_id || null;
    const productId = payload.productId || payload.product_id;
    const bundleId = payload.bundleId || payload.bundle_id || null;
    const purchaseDateMs = payload.purchaseDate || payload.purchase_date || null;

    if (!transactionId || !productId) {
      return res.status(400).json({ error: '交易信息不完整（缺少 transactionId/productId）' });
    }

    if (bundleId && !isBundleIdAllowed(bundleId)) {
      return res.status(400).json({ error: 'bundleId 不匹配，拒绝发放' });
    }

    const map = parseProductCreditsMap();
    const creditsToAdd = parseInt(map[productId], 10);
    if (!creditsToAdd || creditsToAdd <= 0) {
      return res.status(400).json({ error: `未配置该商品的发放规则：${productId}` });
    }

    // 幂等：同 transaction_id 只能处理一次
    const conn = await pool.getConnection();
    try {
      await conn.beginTransaction();

      const [exists] = await conn.execute(
        'SELECT id FROM iap_transactions WHERE transaction_id = ? LIMIT 1',
        [String(transactionId)]
      );

      if (exists.length === 0) {
        await conn.execute(
          `INSERT INTO iap_transactions
           (user_id, transaction_id, original_transaction_id, product_id, bundle_id, environment, purchase_date_ms, signed_transaction)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            req.user.id,
            String(transactionId),
            originalTransactionId ? String(originalTransactionId) : null,
            String(productId),
            bundleId ? String(bundleId) : null,
            env,
            purchaseDateMs ? parseInt(purchaseDateMs, 10) : null,
            signedTransaction
          ]
        );

        await conn.execute(
          `INSERT INTO user_ai_credits (user_id, credits)
           VALUES (?, ?)
           ON DUPLICATE KEY UPDATE credits = credits + VALUES(credits)`,
          [req.user.id, creditsToAdd]
        );
      }

      const [rows] = await conn.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [req.user.id]);
      await conn.commit();

      res.json({
        message: 'OK',
        environment: env,
        product_id: productId,
        transaction_id: String(transactionId),
        added: exists.length === 0 ? creditsToAdd : 0,
        credits: rows[0]?.credits ? parseInt(rows[0].credits, 10) : 0
      });
    } catch (e) {
      await conn.rollback();
      throw e;
    } finally {
      conn.release();
    }
  } catch (e) {
    console.error('[IAP] verify-and-grant error:', e);
    res.status(e.status || 500).json({ error: e.message || 'IAP 处理失败' });
  }
});

// Apple Server Notifications V2：处理退款/撤销，扣回 credits
router.post('/apple-notifications', async (req, res) => {
  try {
    const signedPayload = req.body?.signedPayload;
    if (!signedPayload) return res.status(400).json({ error: 'missing signedPayload' });

    const { payload } = await verifySignedTransaction(signedPayload);
    const notificationType = payload.notificationType || payload.notification_type;
    const data = payload.data || {};
    const signedTx = data.signedTransactionInfo || data.signed_transaction_info;
    if (!signedTx) return res.json({ ok: true });

    const { payload: tx } = await verifySignedTransaction(signedTx);
    const transactionId = String(tx.transactionId || tx.transaction_id || '');
    const productId = String(tx.productId || tx.product_id || '');

    if (!transactionId) return res.json({ ok: true });

    const refundTypes = ['REFUND', 'REVOKE'];
    if (!refundTypes.includes(String(notificationType))) {
      return res.json({ ok: true, skipped: notificationType });
    }

    const map = parseProductCreditsMap();
    const credits = parseInt(map[productId], 10) || 0;
    if (credits <= 0) return res.json({ ok: true });

    const [rows] = await pool.execute(
      'SELECT user_id FROM iap_transactions WHERE transaction_id = ? LIMIT 1',
      [transactionId]
    );
    if (rows.length === 0) return res.json({ ok: true, note: 'transaction not found' });

    const userId = rows[0].user_id;
    await pool.execute(
      'UPDATE user_ai_credits SET credits = GREATEST(credits - ?, 0) WHERE user_id = ?',
      [credits, userId]
    );
    await pool.execute(
      `UPDATE iap_transactions SET environment = CONCAT(COALESCE(environment,''), '_refunded') WHERE transaction_id = ?`,
      [transactionId]
    ).catch(() => {});

    console.log(`[IAP] Refund processed: user=${userId} tx=${transactionId} -${credits}`);
    res.json({ ok: true, user_id: userId, deducted: credits });
  } catch (e) {
    console.error('[IAP] apple-notifications error:', e);
    res.status(500).json({ error: e.message });
  }
});

module.exports = router;

