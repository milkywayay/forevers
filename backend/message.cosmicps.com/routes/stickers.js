const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');

const CUSTOM_PACK_NAME = '自定义表情';

function normalizeUrl(req, url) {
  if (!url) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  if (url.startsWith('/')) {
    return `${req.protocol}://${req.get('host')}${url}`;
  }
  return url;
}

function decorateSticker(req, s) {
  return {
    ...s,
    image_url: normalizeUrl(req, s.image_url),
    thumb_url: normalizeUrl(req, s.thumb_url),
  };
}

function decoratePack(req, pack, stickers) {
  return {
    ...pack,
    is_system: Boolean(pack.is_system),
    is_custom: Boolean(pack.is_custom),
    cover_url: normalizeUrl(req, pack.cover_url),
    stickers: (stickers || []).map((s) => decorateSticker(req, s)),
  };
}

async function ensureCustomPack(userId) {
  const [existing] = await pool.execute(
    `SELECT * FROM sticker_packs
     WHERE owner_user_id = ? AND is_custom = 1
     LIMIT 1`,
    [userId]
  );
  if (existing[0]) return existing[0];

  const [ins] = await pool.execute(
    `INSERT INTO sticker_packs (owner_user_id, name, cover_url, is_system, is_custom)
     VALUES (?, ?, NULL, 0, 1)`,
    [userId, CUSTOM_PACK_NAME]
  );
  const packId = ins.insertId;
  await pool.execute(
    `INSERT INTO user_sticker_packs (user_id, pack_id, sort_order)
     VALUES (?, ?, 0)
     ON DUPLICATE KEY UPDATE sort_order = sort_order`,
    [userId, packId]
  );
  const [rows] = await pool.execute(`SELECT * FROM sticker_packs WHERE id = ?`, [packId]);
  return rows[0];
}

// GET /api/stickers/custom — 我的自定义表情（微信「自定义表情」栏）
router.get('/custom', authenticate, async (req, res) => {
  try {
    const pack = await ensureCustomPack(req.user.id);
    const [stickers] = await pool.execute(
      `SELECT * FROM stickers WHERE pack_id = ? ORDER BY sort_order ASC, id DESC`,
      [pack.id]
    );
    res.json({
      pack_id: pack.id,
      stickers: stickers.map((s) => decorateSticker(req, s)),
    });
  } catch (e) {
    console.error('[Stickers] list custom:', e);
    res.status(500).json({ error: '获取自定义表情失败' });
  }
});

// POST /api/stickers/custom — 添加自定义表情（已上传 URL）
router.post('/custom', authenticate, async (req, res) => {
  try {
    const urls = Array.isArray(req.body?.image_urls) ? req.body.image_urls : [];
    if (urls.length === 0) return res.status(400).json({ error: '请提供 image_urls' });

    const pack = await ensureCustomPack(req.user.id);
    const [maxRows] = await pool.execute(
      `SELECT COALESCE(MAX(sort_order), 0) as m FROM stickers WHERE pack_id = ?`,
      [pack.id]
    );
    let sort = (maxRows[0]?.m || 0) + 1;
    const created = [];
    for (const raw of urls.slice(0, 48)) {
      const url = String(raw || '').trim();
      if (!url) continue;
      const [ins] = await pool.execute(
        `INSERT INTO stickers (pack_id, image_url, thumb_url, sort_order) VALUES (?, ?, ?, ?)`,
        [pack.id, url, url, sort++]
      );
      created.push(
        decorateSticker(req, {
          id: ins.insertId,
          pack_id: pack.id,
          image_url: url,
          thumb_url: url,
          sort_order: sort - 1,
        })
      );
    }
    if (created[0] && !pack.cover_url) {
      await pool.execute(`UPDATE sticker_packs SET cover_url = ? WHERE id = ?`, [
        created[0].image_url,
        pack.id,
      ]);
    }
    res.status(201).json({ stickers: created });
  } catch (e) {
    console.error('[Stickers] add custom:', e);
    res.status(500).json({ error: '添加自定义表情失败' });
  }
});

// GET /api/stickers/packs — 系统包 + 我添加的包（不含自定义栏，自定义走 /custom）
router.get('/packs', authenticate, async (req, res) => {
  try {
    const userId = req.user.id;
    const [packs] = await pool.execute(
      `SELECT DISTINCT p.*
       FROM sticker_packs p
       LEFT JOIN user_sticker_packs usp ON usp.pack_id = p.id AND usp.user_id = ?
       WHERE (p.is_system = 1 OR p.owner_user_id = ? OR usp.user_id IS NOT NULL)
         AND COALESCE(p.is_custom, 0) = 0
       ORDER BY p.is_system DESC, COALESCE(usp.sort_order, 999), p.id DESC`,
      [userId, userId]
    );
    const result = [];
    for (const pack of packs) {
      const [stickers] = await pool.execute(
        `SELECT * FROM stickers WHERE pack_id = ? ORDER BY sort_order ASC, id ASC`,
        [pack.id]
      );
      result.push(decoratePack(req, pack, stickers));
    }
    res.json({ packs: result });
  } catch (e) {
    console.error('[Stickers] list packs:', e);
    res.status(500).json({ error: '获取表情包失败' });
  }
});

// POST /api/stickers/packs — 创建表情包
router.post('/packs', authenticate, async (req, res) => {
  try {
    const name = String(req.body?.name || '').trim();
    if (!name) return res.status(400).json({ error: '请填写表情包名称' });
    if (name.length > 40) return res.status(400).json({ error: '名称过长' });

    const [ins] = await pool.execute(
      `INSERT INTO sticker_packs (owner_user_id, name, cover_url, is_system, is_custom)
       VALUES (?, ?, NULL, 0, 0)`,
      [req.user.id, name]
    );
    const packId = ins.insertId;
    await pool.execute(
      `INSERT INTO user_sticker_packs (user_id, pack_id, sort_order)
       VALUES (?, ?, 0)
       ON DUPLICATE KEY UPDATE sort_order = sort_order`,
      [req.user.id, packId]
    );
    const [rows] = await pool.execute(`SELECT * FROM sticker_packs WHERE id = ?`, [packId]);
    res.status(201).json({ pack: decoratePack(req, rows[0], []) });
  } catch (e) {
    console.error('[Stickers] create pack:', e);
    res.status(500).json({ error: '创建表情包失败' });
  }
});

// POST /api/stickers/packs/:id/items — 批量添加表情（已上传的 URL 列表）
router.post('/packs/:id/items', authenticate, async (req, res) => {
  try {
    const packId = parseInt(req.params.id, 10);
    const urls = Array.isArray(req.body?.image_urls) ? req.body.image_urls : [];
    if (!packId || urls.length === 0) {
      return res.status(400).json({ error: '请提供 image_urls' });
    }

    const [packs] = await pool.execute(`SELECT * FROM sticker_packs WHERE id = ?`, [packId]);
    const pack = packs[0];
    if (!pack) return res.status(404).json({ error: '表情包不存在' });
    if (pack.is_system || pack.owner_user_id !== req.user.id) {
      return res.status(403).json({ error: '只能编辑自己的表情包' });
    }

    const [maxRows] = await pool.execute(
      `SELECT COALESCE(MAX(sort_order), 0) as m FROM stickers WHERE pack_id = ?`,
      [packId]
    );
    let sort = (maxRows[0]?.m || 0) + 1;
    const created = [];
    for (const raw of urls.slice(0, 48)) {
      const url = String(raw || '').trim();
      if (!url) continue;
      const [ins] = await pool.execute(
        `INSERT INTO stickers (pack_id, image_url, thumb_url, sort_order) VALUES (?, ?, ?, ?)`,
        [packId, url, url, sort++]
      );
      created.push({
        id: ins.insertId,
        pack_id: packId,
        image_url: normalizeUrl(req, url),
        thumb_url: normalizeUrl(req, url),
        sort_order: sort - 1,
      });
    }
    if (created[0] && !pack.cover_url) {
      await pool.execute(`UPDATE sticker_packs SET cover_url = ? WHERE id = ?`, [urls[0], packId]);
    }
    res.status(201).json({ stickers: created });
  } catch (e) {
    console.error('[Stickers] add items:', e);
    res.status(500).json({ error: '添加表情失败' });
  }
});

// POST /api/stickers/packs/:id/add — 添加到我的表情
router.post('/packs/:id/add', authenticate, async (req, res) => {
  try {
    const packId = parseInt(req.params.id, 10);
    const [packs] = await pool.execute(`SELECT id FROM sticker_packs WHERE id = ?`, [packId]);
    if (!packs[0]) return res.status(404).json({ error: '表情包不存在' });
    await pool.execute(
      `INSERT INTO user_sticker_packs (user_id, pack_id, sort_order)
       VALUES (?, ?, 0)
       ON DUPLICATE KEY UPDATE sort_order = sort_order`,
      [req.user.id, packId]
    );
    res.json({ message: '已添加' });
  } catch (e) {
    console.error('[Stickers] add pack:', e);
    res.status(500).json({ error: '添加失败' });
  }
});

// DELETE /api/stickers/:id
router.delete('/:id', authenticate, async (req, res) => {
  try {
    const stickerId = parseInt(req.params.id, 10);
    const [rows] = await pool.execute(
      `SELECT s.*, p.owner_user_id, p.is_system, p.is_custom
       FROM stickers s JOIN sticker_packs p ON p.id = s.pack_id
       WHERE s.id = ?`,
      [stickerId]
    );
    const row = rows[0];
    if (!row) return res.status(404).json({ error: '表情不存在' });
    if (row.is_system || row.owner_user_id !== req.user.id) {
      return res.status(403).json({ error: '只能删除自己的表情' });
    }
    await pool.execute(`DELETE FROM stickers WHERE id = ?`, [stickerId]);
    res.json({ message: '已删除' });
  } catch (e) {
    console.error('[Stickers] delete sticker:', e);
    res.status(500).json({ error: '删除失败' });
  }
});

// DELETE /api/stickers/packs/:id
router.delete('/packs/:id', authenticate, async (req, res) => {
  try {
    const packId = parseInt(req.params.id, 10);
    const [packs] = await pool.execute(`SELECT * FROM sticker_packs WHERE id = ?`, [packId]);
    const pack = packs[0];
    if (!pack) return res.status(404).json({ error: '表情包不存在' });
    if (pack.is_system) return res.status(403).json({ error: '不能删除系统表情包' });
    if (pack.is_custom) return res.status(403).json({ error: '不能删除自定义表情栏' });
    if (pack.owner_user_id === req.user.id) {
      await pool.execute(`DELETE FROM sticker_packs WHERE id = ?`, [packId]);
    } else {
      await pool.execute(`DELETE FROM user_sticker_packs WHERE user_id = ? AND pack_id = ?`, [
        req.user.id,
        packId,
      ]);
    }
    res.json({ message: '已删除' });
  } catch (e) {
    console.error('[Stickers] delete pack:', e);
    res.status(500).json({ error: '删除失败' });
  }
});

module.exports = router;
