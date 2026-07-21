const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');

const ALLOWED_TYPES = new Set(['user', 'message', 'moment']);
const RATE_LIMIT = 10;

// POST /api/reports
router.post('/', authenticate, async (req, res) => {
  try {
    const targetType = String(req.body?.target_type || '').trim().toLowerCase();
    const targetId = parseInt(req.body?.target_id, 10);
    const reason = String(req.body?.reason || '').trim();

    if (!ALLOWED_TYPES.has(targetType)) {
      return res.status(400).json({ error: '无效的举报类型', code: 'INVALID_TARGET_TYPE' });
    }
    if (!Number.isFinite(targetId) || targetId < 1) {
      return res.status(400).json({ error: '无效的举报对象', code: 'INVALID_TARGET_ID' });
    }
    if (!reason || reason.length < 2) {
      return res.status(400).json({ error: '请填写举报原因' });
    }
    if (reason.length > 2000) {
      return res.status(400).json({ error: '举报原因过长' });
    }

    const [[hourCount]] = await pool.execute(
      `SELECT COUNT(*) AS c FROM reports
       WHERE reporter_id = ? AND created_at >= DATE_SUB(NOW(), INTERVAL 1 HOUR)`,
      [req.user.id]
    );
    if (Number(hourCount?.c || 0) >= RATE_LIMIT) {
      return res.status(429).json({ error: '举报过于频繁，请稍后再试', code: 'RATE_LIMIT_HOUR' });
    }

    const [[dayCount]] = await pool.execute(
      `SELECT COUNT(*) AS c FROM reports
       WHERE reporter_id = ? AND created_at >= DATE_SUB(NOW(), INTERVAL 1 DAY)`,
      [req.user.id]
    );
    if (Number(dayCount?.c || 0) >= RATE_LIMIT) {
      return res.status(429).json({ error: '今日举报次数已达上限', code: 'RATE_LIMIT_DAY' });
    }

    const [result] = await pool.execute(
      `INSERT INTO reports (reporter_id, target_type, target_id, reason) VALUES (?, ?, ?, ?)`,
      [req.user.id, targetType, targetId, reason]
    );

    res.status(201).json({
      success: true,
      report: {
        id: result.insertId,
        target_type: targetType,
        target_id: targetId,
      },
    });
  } catch (error) {
    console.error('提交举报错误:', error);
    res.status(500).json({ error: '提交举报失败' });
  }
});

module.exports = router;
