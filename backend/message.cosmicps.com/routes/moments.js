const express = require('express');
const router = express.Router();
const { authenticate } = require('../middleware/auth');
const { pool } = require('../config/database');
const { uploadImage, uploadVideo, uploadMultiple } = require('../middleware/upload');
const OpenAI = require('openai');
const fs = require('fs');
const { maybeUploadAndReturnUrl, getStorageDriver } = require('../services/storage');
const { emitToUser } = require('../services/realtime');
const { sendMomentPush } = require('../services/push');

const openai = new OpenAI({
  apiKey: (process.env.OPENAI_API_KEY || process.env.DASHSCOPE_API_KEY || 'not-configured').trim(),
  baseURL: (process.env.OPENAI_BASE_URL || process.env.DASHSCOPE_BASE_URL || 'https://dashscope.aliyuncs.com/compatible-mode/v1').trim() || undefined
});

function normalizeUrl(req, url) {
  if (!url) return null;
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  if (url.startsWith('/')) {
    const protocol = req.protocol;
    const host = req.get('host');
    return `${protocol}://${host}${url}`;
  }
  return url;
}

function normalizeUrlArray(req, urls) {
  if (!Array.isArray(urls)) return urls;
  return urls.map((url) => normalizeUrl(req, url));
}

function parseImagesFromBody(images) {
  if (!images) return null;
  if (Array.isArray(images)) return images;
  if (typeof images === 'string') {
    try {
      const parsed = JSON.parse(images);
      return Array.isArray(parsed) ? parsed : null;
    } catch (error) {
      return null;
    }
  }
  return null;
}

// 发布朋友圈动态
router.post('/', authenticate, uploadMultiple, async (req, res) => {
  try {
    const { content, location } = req.body;
    let images = null;
    let videoUrl = null;
    let videoThumbnail = null;

    // 处理图片
    if (req.files && req.files.length > 0) {
      const imageFiles = req.files.filter(f => f.mimetype.startsWith('image/'));
      const videoFiles = req.files.filter(f => f.mimetype.startsWith('video/'));
      
      if (imageFiles.length > 0) {
        const protocol = req.protocol;
        const host = req.get('host');
        const urls = [];
        for (const f of imageFiles) {
          const localUrl = `${protocol}://${host}/uploads/images/${f.filename}`;
          let url = localUrl;
          try {
            const cosUrl = await maybeUploadAndReturnUrl({ kind: 'images', file: f });
            if (cosUrl) {
              url = cosUrl;
              fs.unlink(f.path, () => {});
            }
          } catch (e) {
            console.error('[Moments] 图片COS上传失败，回退本地:', e.message || e);
          }
          urls.push(url);
        }
        images = JSON.stringify(urls);
      }
      
      if (videoFiles.length > 0) {
        const f = videoFiles[0];
        const protocol = req.protocol;
        const host = req.get('host');
        const localUrl = `${protocol}://${host}/uploads/videos/${f.filename}`;
        videoUrl = localUrl;
        // 视频缩略图（可以后续实现视频处理生成缩略图）
        videoThumbnail = null;

        try {
          const cosUrl = await maybeUploadAndReturnUrl({ kind: 'videos', file: f });
          if (cosUrl) {
            videoUrl = cosUrl;
            fs.unlink(f.path, () => {});
          }
        } catch (e) {
          console.error('[Moments] 视频COS上传失败，回退本地:', e.message || e);
        }
      }
    }

    // 兼容前端先上传再提交URL的方式
    const bodyImages = parseImagesFromBody(req.body.images);
    if (!images && bodyImages && bodyImages.length > 0) {
      images = JSON.stringify(bodyImages);
    }
    if (!videoUrl && req.body.video_url) {
      videoUrl = req.body.video_url;
    }
    if (!videoThumbnail && req.body.video_thumbnail) {
      videoThumbnail = req.body.video_thumbnail;
    }

    // 校验：禁止纯空动态；限制文案长度
    const hasContent = content && String(content).trim().length > 0;
    const hasImages = images && images !== '[]' && images !== 'null';
    const hasVideo = !!videoUrl;
    if (!hasContent && !hasImages && !hasVideo) {
      return res.status(400).json({ error: '动态内容不能为空', code: 'EMPTY_MOMENT' });
    }
    if (content && String(content).length > 2000) {
      return res.status(400).json({ error: '动态内容过长', code: 'MOMENT_TOO_LONG' });
    }

    const [result] = await pool.execute(
      `INSERT INTO moments (user_id, content, images, video_url, video_thumbnail, location)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [req.user.id, content || null, images, videoUrl, videoThumbnail, location || null]
    );

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.id = ?`,
      [result.insertId]
    );

    const moment = moments[0];
    if (moment.images) {
      try {
        moment.images = JSON.parse(moment.images);
      } catch (e) {
        moment.images = [];
      }
    }
    moment.avatar_url = normalizeUrl(req, moment.avatar_url);
    moment.images = normalizeUrlArray(req, moment.images);
    moment.video_url = normalizeUrl(req, moment.video_url);
    moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);

    // 通知所有「能看到该动态」的用户刷新朋友圈（好友列表 + 自己）
    try {
      const [rows] = await pool.execute(
        `SELECT user_id FROM friendships WHERE friend_id = ? AND status = 'accepted'`,
        [req.user.id]
      );
      const recipientIds = [req.user.id, ...rows.map(r => r.user_id)];
      const payload = { moment_id: moment.id, user_id: req.user.id, nickname: moment.nickname };
      for (const uid of recipientIds) {
        emitToUser(uid, 'new_moment', payload);
      }
    } catch (e) {
      console.error('[Moments] emit new_moment:', e.message || e);
    }

    res.status(201).json({ moment });
  } catch (error) {
    console.error('发布动态错误:', error);
    res.status(500).json({ error: '发布动态失败' });
  }
});

// 获取朋友圈动态（好友的动态）
router.get('/', authenticate, async (req, res) => {
  try {
    const { page = 1, limit = 20 } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    // 获取好友列表（包括已删除但允许AI评论的好友）
    const [friendships] = await pool.execute(
      `SELECT friend_id, ai_comment_enabled
       FROM friendships
       WHERE user_id = ? AND (status = 'accepted' OR (status = 'deleted' AND ai_comment_enabled = TRUE))`,
      [req.user.id]
    );

    const friendIds = friendships.map(f => f.friend_id);
    friendIds.push(req.user.id); // 包括自己的动态

    if (friendIds.length === 0) {
      return res.json({ moments: [], pagination: { page: 1, limit, total: 0, totalPages: 0 } });
    }

    const placeholders = friendIds.map(() => '?').join(',');

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.user_id IN (${placeholders})
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id, ...friendIds]
    );

    // 解析images JSON
    moments.forEach(moment => {
      if (moment.images) {
        try {
          moment.images = JSON.parse(moment.images);
        } catch (e) {
          moment.images = [];
        }
      }
      moment.avatar_url = normalizeUrl(req, moment.avatar_url);
      moment.images = normalizeUrlArray(req, moment.images);
      moment.video_url = normalizeUrl(req, moment.video_url);
      moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);
    });

    // 获取总数
    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments WHERE user_id IN (${placeholders})`,
      friendIds
    );

    res.json({
      moments,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countResult[0].total,
        totalPages: Math.ceil(countResult[0].total / limitNum)
      }
    });
  } catch (error) {
    console.error('获取朋友圈动态错误:', error);
    res.status(500).json({ error: '获取朋友圈动态失败' });
  }
});

// 获取指定用户的朋友圈动态（用于“TA的朋友圈”/“我的发布”）
router.get('/user/:userId', authenticate, async (req, res) => {
  try {
    const userId = parseInt(req.params.userId, 10);
    if (!userId) return res.status(400).json({ error: '无效的用户ID' });

    // 权限：本人或双方为好友（accepted）
    if (userId !== req.user.id) {
      const [rels] = await pool.execute(
        `SELECT id FROM friendships
         WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
           AND status = 'accepted'
         LIMIT 1`,
        [req.user.id, userId, userId, req.user.id]
      );
      if (rels.length === 0) {
        return res.status(403).json({ error: '无权限查看该用户朋友圈' });
      }
    }

    const { page = 1, limit = 20 } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.user_id = ?
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id, userId]
    );

    moments.forEach(moment => {
      if (moment.images) {
        try { moment.images = JSON.parse(moment.images); } catch { moment.images = []; }
      }
      moment.avatar_url = normalizeUrl(req, moment.avatar_url);
      moment.images = normalizeUrlArray(req, moment.images);
      moment.video_url = normalizeUrl(req, moment.video_url);
      moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);
    });

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments WHERE user_id = ?`,
      [userId]
    );

    res.json({
      moments,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countResult[0].total,
        totalPages: Math.ceil(countResult[0].total / limitNum)
      }
    });
  } catch (e) {
    console.error('[Moments] 获取用户朋友圈失败:', e);
    res.status(500).json({ error: '获取用户朋友圈失败' });
  }
});

// 我的发布
router.get('/mine', authenticate, async (req, res) => {
  try {
    const { page = 1, limit = 20 } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.user_id = ?
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id, req.user.id]
    );

    moments.forEach(moment => {
      if (moment.images) {
        try { moment.images = JSON.parse(moment.images); } catch { moment.images = []; }
      }
      moment.avatar_url = normalizeUrl(req, moment.avatar_url);
      moment.images = normalizeUrlArray(req, moment.images);
      moment.video_url = normalizeUrl(req, moment.video_url);
      moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);
    });

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments WHERE user_id = ?`,
      [req.user.id]
    );

    res.json({
      moments,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countResult[0].total,
        totalPages: Math.ceil(countResult[0].total / limitNum)
      }
    });
  } catch (e) {
    console.error('[Moments] 获取我的发布失败:', e);
    res.status(500).json({ error: '获取我的发布失败' });
  }
});

// 我点赞过的朋友圈
router.get('/my-likes', authenticate, async (req, res) => {
  try {
    const { page = 1, limit = 20 } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       TRUE as is_liked
       FROM moment_likes l
       JOIN moments m ON l.moment_id = m.id
       JOIN users u ON m.user_id = u.id
       WHERE l.user_id = ?
       ORDER BY l.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id]
    );

    moments.forEach(moment => {
      if (moment.images) {
        try { moment.images = JSON.parse(moment.images); } catch { moment.images = []; }
      }
      moment.avatar_url = normalizeUrl(req, moment.avatar_url);
      moment.images = normalizeUrlArray(req, moment.images);
      moment.video_url = normalizeUrl(req, moment.video_url);
      moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);
    });

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moment_likes WHERE user_id = ?`,
      [req.user.id]
    );

    res.json({
      moments,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countResult[0].total,
        totalPages: Math.ceil(countResult[0].total / limitNum)
      }
    });
  } catch (e) {
    console.error('[Moments] 获取我的点赞失败:', e);
    res.status(500).json({ error: '获取我的点赞失败' });
  }
});

// 我评论过的朋友圈（返回 moment 列表，附带 my_comment / my_comment_at 供前端展示）
router.get('/my-comments', authenticate, async (req, res) => {
  try {
    const { page = 1, limit = 20 } = req.query;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(50, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    const [rows] = await pool.execute(
      `SELECT 
         m.*, u.nickname, u.avatar_url,
         (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
         (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
         (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked,
         c.content as my_comment,
         c.created_at as my_comment_at
       FROM moment_comments c
       JOIN moments m ON c.moment_id = m.id
       JOIN users u ON m.user_id = u.id
       WHERE c.user_id = ?
       ORDER BY c.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id, req.user.id]
    );

    rows.forEach(moment => {
      if (moment.images) {
        try { moment.images = JSON.parse(moment.images); } catch { moment.images = []; }
      }
      moment.avatar_url = normalizeUrl(req, moment.avatar_url);
      moment.images = normalizeUrlArray(req, moment.images);
      moment.video_url = normalizeUrl(req, moment.video_url);
      moment.video_thumbnail = normalizeUrl(req, moment.video_thumbnail);
    });

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moment_comments WHERE user_id = ?`,
      [req.user.id]
    );

    res.json({
      moments: rows,
      pagination: {
        page: pageNum,
        limit: limitNum,
        total: countResult[0].total,
        totalPages: Math.ceil(countResult[0].total / limitNum)
      }
    });
  } catch (e) {
    console.error('[Moments] 获取我的评论失败:', e);
    res.status(500).json({ error: '获取我的评论失败' });
  }
});

// 点赞/取消点赞
router.post('/:momentId/like', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;

    // 找到动态作者，用于通知
    const [momentRows] = await pool.execute(
      'SELECT id, user_id FROM moments WHERE id = ?',
      [momentId]
    );
    if (momentRows.length === 0) {
      return res.status(404).json({ error: '动态不存在', code: 'MOMENT_NOT_FOUND' });
    }
    const momentOwnerId = momentRows[0].user_id;

    // 权限：仅本人或好友（含已删除但开启AI续聊）可点赞
    if (parseInt(momentOwnerId, 10) !== req.user.id) {
      const [vis] = await pool.execute(
        `SELECT 1 FROM friendships WHERE user_id = ? AND friend_id = ?
         AND (status = 'accepted' OR (status = 'deleted' AND ai_comment_enabled = TRUE)) LIMIT 1`,
        [req.user.id, momentOwnerId]
      );
      if (vis.length === 0) {
        return res.status(403).json({ error: '无权操作该动态', code: 'NO_PERMISSION' });
      }
    }

    // 检查是否已点赞
    const [existing] = await pool.execute(
      'SELECT id FROM moment_likes WHERE moment_id = ? AND user_id = ?',
      [momentId, req.user.id]
    );

    if (existing.length > 0) {
      // 取消点赞
      await pool.execute(
        'DELETE FROM moment_likes WHERE moment_id = ? AND user_id = ?',
        [momentId, req.user.id]
      );
      res.json({ message: '已取消点赞', liked: false });
    } else {
      // 点赞
      await pool.execute(
        'INSERT INTO moment_likes (moment_id, user_id) VALUES (?, ?)',
        [momentId, req.user.id]
      );

      // 写入通知（不给自己发）
      if (momentOwnerId && momentOwnerId !== req.user.id) {
        const [ins] = await pool.execute(
          `INSERT INTO notifications (user_id, type, actor_id, moment_id, is_read)
           VALUES (?, 'moment_like', ?, ?, FALSE)`,
          [momentOwnerId, req.user.id, momentId]
        );
        const [actor] = await pool.execute('SELECT nickname, avatar_url FROM users WHERE id = ?', [req.user.id]);
        const [ownerRows] = await pool.execute('SELECT apns_device_token FROM users WHERE id = ?', [momentOwnerId]).catch(() => [[]]);
        emitToUser(momentOwnerId, 'new_notification', {
          id: ins.insertId,
          type: 'moment_like',
          actor_id: req.user.id,
          actor_nickname: actor[0]?.nickname || null,
          actor_avatar: normalizeUrl(req, actor[0]?.avatar_url || null),
          moment_id: parseInt(momentId, 10),
          created_at: new Date().toISOString(),
          is_read: false
        });

        // 可选：APNs 推送
        const deviceToken = ownerRows?.[0]?.apns_device_token;
        if (deviceToken) {
          await sendMomentPush(deviceToken, {
            title: '朋友圈',
            body: `${actor[0]?.nickname || '有人'} 赞了你的朋友圈`,
            type: 'moment_like',
            momentId: parseInt(momentId, 10),
            actorId: req.user.id,
          });
        }
      }
      res.json({ message: '点赞成功', liked: true });
    }
  } catch (error) {
    console.error('点赞错误:', error);
    res.status(500).json({ error: '点赞失败' });
  }
});

// 获取点赞列表
router.get('/:momentId/likes', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;
    
    // 验证动态是否存在
    const [momentCheck] = await pool.execute(
      'SELECT id FROM moments WHERE id = ?',
      [momentId]
    );
    
    if (momentCheck.length === 0) {
      return res.status(404).json({ error: '动态不存在' });
    }
    
    // 获取点赞列表
    const [likes] = await pool.execute(
      `SELECT l.*, u.nickname, u.avatar_url, 
       (SELECT COUNT(*) > 0 FROM friendships 
        WHERE (user_id = ? AND friend_id = u.id AND status = 'accepted') 
        OR (user_id = u.id AND friend_id = ? AND status = 'accepted')) as is_friend
       FROM moment_likes l
       JOIN users u ON l.user_id = u.id
       WHERE l.moment_id = ?
       ORDER BY l.created_at DESC`,
      [req.user.id, req.user.id, momentId]
    );
    
    // 处理头像URL
    likes.forEach(like => {
      like.avatar_url = normalizeUrl(req, like.avatar_url);
    });
    
    res.json({ likes });
  } catch (error) {
    console.error('获取点赞列表错误:', error);
    res.status(500).json({ error: '获取点赞列表失败' });
  }
});

// 评论
router.post('/:momentId/comments', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;
    const { content, reply_to_comment_id } = req.body;

    if (!content || !String(content).trim()) {
      return res.status(400).json({ error: '评论内容不能为空', code: 'EMPTY_COMMENT' });
    }
    if (String(content).length > 500) {
      return res.status(400).json({ error: '评论内容过长', code: 'COMMENT_TOO_LONG' });
    }

    // 权限：动态须存在，且仅本人或好友（含已删除但开启AI续聊）可评论
    const [ownerRows] = await pool.execute('SELECT user_id FROM moments WHERE id = ?', [momentId]);
    if (ownerRows.length === 0) {
      return res.status(404).json({ error: '动态不存在', code: 'MOMENT_NOT_FOUND' });
    }
    if (parseInt(ownerRows[0].user_id, 10) !== req.user.id) {
      const [vis] = await pool.execute(
        `SELECT 1 FROM friendships WHERE user_id = ? AND friend_id = ?
         AND (status = 'accepted' OR (status = 'deleted' AND ai_comment_enabled = TRUE)) LIMIT 1`,
        [req.user.id, ownerRows[0].user_id]
      );
      if (vis.length === 0) {
        return res.status(403).json({ error: '无权评论该动态', code: 'NO_PERMISSION' });
      }
    }

    const [result] = await pool.execute(
      `INSERT INTO moment_comments (moment_id, user_id, content, reply_to_comment_id)
       VALUES (?, ?, ?, ?)`,
      [momentId, req.user.id, content, reply_to_comment_id || null]
    );

    const [comments] = await pool.execute(
      `SELECT c.*, u.nickname, u.avatar_url, c.is_ai, c.ai_friend_id
       FROM moment_comments c
       JOIN users u ON c.user_id = u.id
       WHERE c.id = ?`,
      [result.insertId]
    );

    const comment = comments[0];
    comment.avatar_url = normalizeUrl(req, comment.avatar_url);

    // 通知动态作者（不给自己发）
    const [momentRows] = await pool.execute('SELECT user_id FROM moments WHERE id = ?', [momentId]);
    const momentOwnerId = momentRows[0]?.user_id;
    if (momentOwnerId && momentOwnerId !== req.user.id) {
      const [ins] = await pool.execute(
        `INSERT INTO notifications (user_id, type, actor_id, moment_id, comment_id, is_read)
         VALUES (?, 'moment_comment', ?, ?, ?, FALSE)`,
        [momentOwnerId, req.user.id, momentId, comment.id]
      );
      const [actor] = await pool.execute('SELECT nickname, avatar_url FROM users WHERE id = ?', [req.user.id]);
      const [ownerRows] = await pool.execute('SELECT apns_device_token FROM users WHERE id = ?', [momentOwnerId]).catch(() => [[]]);
      emitToUser(momentOwnerId, 'new_notification', {
        id: ins.insertId,
        type: 'moment_comment',
        actor_id: req.user.id,
        actor_nickname: actor[0]?.nickname || null,
        actor_avatar: normalizeUrl(req, actor[0]?.avatar_url || null),
        moment_id: parseInt(momentId, 10),
        comment_id: comment.id,
        comment_preview: content.slice(0, 80),
        created_at: new Date().toISOString(),
        is_read: false
      });

      // 可选：APNs 推送
      const deviceToken = ownerRows?.[0]?.apns_device_token;
      if (deviceToken) {
        await sendMomentPush(deviceToken, {
          title: '朋友圈',
          body: `${actor[0]?.nickname || '有人'} 评论了你的朋友圈`,
          type: 'moment_comment',
          momentId: parseInt(momentId, 10),
          commentId: comment.id,
          actorId: req.user.id,
        });
      }
    }

    res.status(201).json({ comment });
  } catch (error) {
    console.error('评论错误:', error);
    res.status(500).json({ error: '评论失败' });
  }
});

// 获取评论列表
router.get('/:momentId/comments', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;

    const [comments] = await pool.execute(
      `SELECT c.*, u.nickname, u.avatar_url, c.is_ai, c.ai_friend_id,
       ru.nickname as reply_to_nickname, ru.id as reply_to_user_id,
       (SELECT COUNT(*) > 0 FROM friendships 
        WHERE (user_id = ? AND friend_id = c.user_id AND status = 'accepted') 
        OR (user_id = c.user_id AND friend_id = ? AND status = 'accepted')) as is_friend
       FROM moment_comments c
       JOIN users u ON c.user_id = u.id
       LEFT JOIN moment_comments rc ON c.reply_to_comment_id = rc.id
       LEFT JOIN users ru ON rc.user_id = ru.id
       WHERE c.moment_id = ?
       ORDER BY c.created_at ASC`,
      [req.user.id, req.user.id, momentId]
    );

    comments.forEach(comment => {
      comment.avatar_url = normalizeUrl(req, comment.avatar_url);
    });

    res.json({ comments });
  } catch (error) {
    console.error('获取评论列表错误:', error);
    res.status(500).json({ error: '获取评论列表失败' });
  }
});

// AI生成评论（已删除好友的AI评论）
router.post('/:momentId/ai-comment', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;
    const { friend_id, lang } = req.body; // 已删除的好友ID
    const replyLang = (String(lang || '').toLowerCase().trim() === 'en' || String(lang || '').toLowerCase().startsWith('en-')) ? 'en' : 'zh';

    // 检查好友关系：必须是已删除且允许AI评论
    const [friendships] = await pool.execute(
      `SELECT friend_id, ai_comment_enabled
       FROM friendships
       WHERE user_id = ? AND friend_id = ? AND status = 'deleted' AND ai_comment_enabled = TRUE`,
      [req.user.id, friend_id]
    );

    if (friendships.length === 0) {
      return res.status(403).json({ error: '该好友不允许AI评论' });
    }

    // 获取动态内容
    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.id = ?`,
      [momentId]
    );

    if (moments.length === 0) {
      return res.status(404).json({ error: '动态不存在' });
    }

    const moment = moments[0];

    // 获取该好友的历史聊天记录，分析其评论风格
    const [chatSessions] = await pool.execute(
      `SELECT id FROM chat_sessions
       WHERE user_id = ? AND target_user_id = ? AND chat_type = 'real'
       ORDER BY last_message_at DESC LIMIT 1`,
      [req.user.id, friend_id]
    );

    let stylePrompt = replyLang === 'en'
      ? 'You are a friendly commenter. Write one natural, friendly comment.'
      : '你是一个友好的评论者，请写一条自然、友好的评论。';
    
    if (chatSessions.length > 0) {
      const [messages] = await pool.execute(
        `SELECT content FROM messages
         WHERE session_id = ? AND sender_id = ?
         ORDER BY created_at DESC LIMIT 30`,
        [chatSessions[0].id, friend_id]
      );

      if (messages.length > 0) {
        const chatHistory = messages.map(m => m.content).join('\n');
        stylePrompt = replyLang === 'en'
          ? `Based on the chat history below, analyze this person's comment style and write one comment for this moment. Match their tone and wording.

Chat history:
${chatHistory.substring(0, 1500)}

Moment content:
${moment.content || 'Shared an image'}

Write one comment in their style. Reply in English.`
          : `根据以下聊天记录，分析这个人的评论风格，然后为这条朋友圈动态写一条评论。评论要符合这个人的说话风格和语气。

聊天记录：
${chatHistory.substring(0, 1500)}

朋友圈内容：
${moment.content || '分享了一张图片'}

请写一条符合该人风格的评论：`;
      }
    }

    // 调用OpenAI生成评论
    const completion = await openai.chat.completions.create({
      model: 'gpt-3.5-turbo',
      messages: [
        {
          role: 'system',
          content: replyLang === 'en'
            ? 'You generate social comments that match a person\'s voice. Output the comment only, in English.'
            : '你是一个专业的评论生成助手，能够模仿不同人的说话风格。'
        },
        { role: 'user', content: stylePrompt }
      ],
      temperature: 0.7,
      max_tokens: 200
    });

    const aiComment = completion.choices[0].message.content;

    // 保存AI评论
    const [result] = await pool.execute(
      `INSERT INTO moment_comments (moment_id, user_id, content, is_ai, ai_friend_id)
       VALUES (?, ?, ?, TRUE, ?)`,
      [momentId, friend_id, aiComment, friend_id]
    );

    // 返回完整评论行，确保包含 moment_id / user_id / created_at（否则 iOS MomentComment 解码失败）
    const [rows] = await pool.execute(
      `SELECT c.*, u.nickname, u.avatar_url
       FROM moment_comments c JOIN users u ON c.user_id = u.id
       WHERE c.id = ?`,
      [result.insertId]
    );
    const out = rows[0] || null;
    if (out) {
      out.avatar_url = normalizeUrl(req, out.avatar_url);
      out.is_ai = Boolean(out.is_ai);
      if (out.created_at instanceof Date) out.created_at = out.created_at.toISOString();
    }

    // 通知动态作者（AI 模拟好友评论）
    const momentOwnerId = moment.user_id;
    if (momentOwnerId && momentOwnerId !== req.user.id) {
      const [friendUser] = await pool.execute('SELECT nickname, avatar_url FROM users WHERE id = ?', [friend_id]);
      const actorName = friendUser[0]?.nickname || '好友';
      try {
        const [ins] = await pool.execute(
          `INSERT INTO notifications (user_id, type, actor_id, moment_id, comment_id, is_read)
           VALUES (?, 'moment_comment', ?, ?, ?, FALSE)`,
          [momentOwnerId, friend_id, momentId, out?.id || result.insertId]
        );
        emitToUser(momentOwnerId, 'new_notification', {
          id: ins.insertId,
          type: 'moment_comment',
          actor_id: friend_id,
          actor_nickname: actorName,
          actor_avatar: normalizeUrl(req, friendUser[0]?.avatar_url || null),
          moment_id: parseInt(momentId, 10),
          comment_id: out?.id || result.insertId,
          comment_preview: (aiComment || '').slice(0, 80),
          created_at: new Date().toISOString(),
          is_read: false,
        });
        const [ownerRows] = await pool.execute(
          'SELECT apns_device_token FROM users WHERE id = ?',
          [momentOwnerId]
        );
        const deviceToken = ownerRows[0]?.apns_device_token;
        if (deviceToken) {
          await sendMomentPush(deviceToken, {
            title: '朋友圈',
            body: `${actorName} 评论了你的朋友圈`,
            type: 'moment_comment',
            momentId: parseInt(momentId, 10),
            commentId: out?.id || result.insertId,
            actorId: friend_id,
          });
        }
      } catch (notifyErr) {
        console.warn('[Moments] AI 评论通知推送失败:', notifyErr.message || notifyErr);
      }
    }

    res.status(201).json({ comment: out });
  } catch (error) {
    console.error('AI生成评论错误:', error);
    res.status(500).json({ error: 'AI生成评论失败' });
  }
});

// 删除动态
router.delete('/:momentId', authenticate, async (req, res) => {
  try {
    const { momentId } = req.params;

    const [result] = await pool.execute(
      'DELETE FROM moments WHERE id = ? AND user_id = ?',
      [momentId, req.user.id]
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({ error: '动态不存在' });
    }

    res.json({ message: '动态已删除' });
  } catch (error) {
    console.error('删除动态错误:', error);
    res.status(500).json({ error: '删除动态失败' });
  }
});

// 删除评论
router.delete('/:momentId/comments/:commentId', authenticate, async (req, res) => {
  try {
    const { momentId, commentId } = req.params;
    
    // 验证评论是否存在
    const [commentCheck] = await pool.execute(
      'SELECT * FROM moment_comments WHERE id = ? AND moment_id = ?',
      [commentId, momentId]
    );
    
    if (commentCheck.length === 0) {
      return res.status(404).json({ error: '评论不存在' });
    }
    
    // 验证是否有权限删除（评论作者或动态作者）
    const comment = commentCheck[0];
    
    // 检查动态作者
    const [momentCheck] = await pool.execute(
      'SELECT user_id FROM moments WHERE id = ?',
      [momentId]
    );
    
    if (momentCheck.length === 0) {
      return res.status(404).json({ error: '动态不存在' });
    }
    
    const momentAuthorId = momentCheck[0].user_id;
    
    // 只有评论作者或动态作者可以删除评论
    if (comment.user_id !== req.user.id && momentAuthorId !== req.user.id) {
      return res.status(403).json({ error: '没有权限删除此评论' });
    }
    
    // 删除评论
    await pool.execute(
      'DELETE FROM moment_comments WHERE id = ?',
      [commentId]
    );
    
    res.json({ message: '评论已删除' });
  } catch (error) {
    console.error('删除评论错误:', error);
    res.status(500).json({ error: '删除评论失败' });
  }
});

module.exports = router;