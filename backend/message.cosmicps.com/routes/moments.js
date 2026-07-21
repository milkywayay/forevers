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
const {
  VISIBILITY,
  normalizeVisibility,
  normalizeContentType,
  normalizeVisibilityFilter,
  contentTypeWhere,
  momentVisibleToViewerWhere,
  appendViewerParams,
  assertViewerCanAccessMoment,
  validateExceptedUserIds,
  replaceExceptedUsers,
  attachExceptedUserIdsForOwner,
} = require('../services/momentVisibility');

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

function parseListQuery(query) {
  const pageNum = Math.max(1, parseInt(query.page, 10) || 1);
  const limitNum = Math.min(50, Math.max(1, parseInt(query.limit, 10) || 20));
  const offset = (pageNum - 1) * limitNum;
  const contentType = normalizeContentType(query.content_type);
  const visibilityFilter = normalizeVisibilityFilter(query.visibility);
  return { pageNum, limitNum, offset, contentType, visibilityFilter };
}

function buildOwnerFilterClauses(alias, { contentType, visibilityFilter }) {
  const clauses = [];
  const params = [];
  const typeWhere = contentTypeWhere(alias, contentType);
  if (typeWhere !== '1=1') clauses.push(typeWhere);
  if (visibilityFilter) {
    clauses.push(`COALESCE(${alias}.visibility, 'friends') = ?`);
    params.push(visibilityFilter);
  }
  return { clauses, params };
}

function buildViewerFilterClauses(alias, { contentType }) {
  const clauses = [];
  const typeWhere = contentTypeWhere(alias, contentType);
  if (typeWhere !== '1=1') clauses.push(typeWhere);
  return { clauses };
}

function decorateMoments(req, moments) {
  moments.forEach((moment) => {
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
}

async function resolvePrivacyPayload(pool, ownerId, body) {
  const visibility = normalizeVisibility(body.visibility);
  let exceptedIds = [];
  if (visibility === VISIBILITY.FRIENDS_EXCEPT) {
    const raw =
      body.excepted_user_ids ??
      body.exceptedUserIds ??
      body.excluded_user_ids ??
      body.audience_user_ids ??
      [];
    const validated = await validateExceptedUserIds(pool, ownerId, raw);
    if (!validated.ok) return validated;
    exceptedIds = validated.ids;
    if (exceptedIds.length === 0) {
      return {
        ok: false,
        status: 400,
        error: '请至少选择一位不给看的好友',
        code: 'EMPTY_EXCEPTED_USERS',
      };
    }
  }
  return { ok: true, visibility, exceptedIds };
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

    const privacy = await resolvePrivacyPayload(pool, req.user.id, req.body);
    if (!privacy.ok) {
      return res.status(privacy.status).json({ error: privacy.error, code: privacy.code });
    }
    const { visibility, exceptedIds } = privacy;

    const connection = await pool.getConnection();
    let insertId;
    try {
      await connection.beginTransaction();
      const [result] = await connection.execute(
        `INSERT INTO moments (user_id, content, images, video_url, video_thumbnail, location, visibility)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [req.user.id, content || null, images, videoUrl, videoThumbnail, location || null, visibility]
      );
      insertId = result.insertId;
      if (visibility === VISIBILITY.FRIENDS_EXCEPT) {
        await replaceExceptedUsers(connection, insertId, exceptedIds);
      }
      await connection.commit();
    } catch (txErr) {
      await connection.rollback();
      throw txErr;
    } finally {
      connection.release();
    }

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.id = ?`,
      [insertId]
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
    moment.excepted_user_ids = visibility === VISIBILITY.FRIENDS_EXCEPT ? exceptedIds : [];

    // 通知：私密不推送；friends_except 排除名单中的好友不推送
    if (visibility !== VISIBILITY.PRIVATE) {
      try {
        const [rows] = await pool.execute(
          `SELECT f.user_id, u.apns_device_token, u.apns_env, u.apns_bundle_id
           FROM friendships f
           JOIN users u ON u.id = f.user_id
           WHERE f.friend_id = ? AND f.status = 'accepted'`,
          [req.user.id]
        );
        const excluded = new Set(exceptedIds.map(Number));
        const friends = rows.filter((r) => !excluded.has(Number(r.user_id)));
        const isVideo = !!videoUrl;
        const previewText = (content && String(content).trim())
          ? String(content).trim().slice(0, 40)
          : (isVideo ? '发布了新视频' : '发布了新动态');
        const body = `${moment.nickname || '好友'}：${previewText}`;

        // 作者自身仅用于本地列表刷新，不写通知
        emitToUser(req.user.id, 'new_moment', {
          moment_id: moment.id, user_id: req.user.id, nickname: moment.nickname,
        });

        for (const f of friends) {
          const friendId = f.user_id;
          let notificationId = null;
          try {
            const [ins] = await pool.execute(
              `INSERT INTO notifications (user_id, type, actor_id, moment_id, is_read)
               VALUES (?, 'new_moment', ?, ?, FALSE)`,
              [friendId, req.user.id, moment.id]
            );
            notificationId = ins.insertId;
          } catch (insErr) {
            console.warn('[Moments] new_moment notification insert:', insErr.message || insErr);
          }
          emitToUser(friendId, 'new_moment', {
            id: notificationId,
            moment_id: moment.id,
            user_id: req.user.id,
            nickname: moment.nickname,
            is_video: isVideo,
          });
          emitToUser(friendId, 'new_notification', {
            id: notificationId,
            type: 'new_moment',
            actor_id: req.user.id,
            actor_nickname: moment.nickname,
            actor_avatar: moment.avatar_url,
            moment_id: moment.id,
            comment_preview: previewText,
            created_at: new Date().toISOString(),
            is_read: false,
          });
          if (f.apns_device_token) {
            await sendMomentPush(f.apns_device_token, {
              title: '朋友圈',
              body,
              type: 'new_moment',
              momentId: moment.id,
              actorId: req.user.id,
              apnsEnv: f.apns_env,
              bundleId: f.apns_bundle_id,
            }).catch((e) => console.warn('[Moments] new_moment push:', e.message || e));
          }
        }
      } catch (e) {
        console.error('[Moments] emit new_moment:', e.message || e);
      }
    }

    res.status(201).json({ moment });
  } catch (error) {
    console.error('发布动态错误:', error);
    res.status(500).json({ error: '发布动态失败' });
  }
});

// 获取朋友圈动态（好友 + 自己的动态 + 公开动态，按可见性过滤）
router.get('/', authenticate, async (req, res) => {
  try {
    const { pageNum, limitNum, offset, contentType } = parseListQuery(req.query);
    const viewerId = req.user.id;
    const visWhere = momentVisibleToViewerWhere('m');
    const { clauses } = buildViewerFilterClauses('m', { contentType });
    const extraWhere = clauses.length ? ` AND ${clauses.join(' AND ')}` : '';

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE ${visWhere}${extraWhere}
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      appendViewerParams([viewerId], viewerId)
    );

    decorateMoments(req, moments);
    await attachExceptedUserIdsForOwner(pool, moments, viewerId);

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments m WHERE ${visWhere}${extraWhere}`,
      appendViewerParams([], viewerId)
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

// 获取指定用户的朋友圈动态（按可见性过滤）
router.get('/user/:userId', authenticate, async (req, res) => {
  try {
    const userId = parseInt(req.params.userId, 10);
    if (!userId) return res.status(400).json({ error: '无效的用户ID' });

    const { pageNum, limitNum, offset, contentType } = parseListQuery(req.query);
    const viewerId = req.user.id;
    const visWhere = momentVisibleToViewerWhere('m');
    const { clauses } = buildViewerFilterClauses('m', { contentType });
    const extraWhere = clauses.length ? ` AND ${clauses.join(' AND ')}` : '';

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.user_id = ? AND ${visWhere}${extraWhere}
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      appendViewerParams([viewerId, userId], viewerId)
    );

    decorateMoments(req, moments);
    await attachExceptedUserIdsForOwner(pool, moments, viewerId);

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments m WHERE m.user_id = ? AND ${visWhere}${extraWhere}`,
      appendViewerParams([userId], viewerId)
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

// 我的发布（支持 privacy + content_type 双筛选）
router.get('/mine', authenticate, async (req, res) => {
  try {
    const { pageNum, limitNum, offset, contentType, visibilityFilter } = parseListQuery(req.query);
    const { clauses, params: filterParams } = buildOwnerFilterClauses('m', { contentType, visibilityFilter });
    const extraWhere = clauses.length ? ` AND ${clauses.join(' AND ')}` : '';

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.user_id = ?${extraWhere}
       ORDER BY m.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      [req.user.id, req.user.id, ...filterParams]
    );

    decorateMoments(req, moments);
    await attachExceptedUserIdsForOwner(pool, moments, req.user.id);

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total FROM moments m WHERE m.user_id = ?${extraWhere}`,
      [req.user.id, ...filterParams]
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

// 我点赞过的朋友圈（仅返回当前仍可见的动态）
router.get('/my-likes', authenticate, async (req, res) => {
  try {
    const { pageNum, limitNum, offset, contentType } = parseListQuery(req.query);
    const viewerId = req.user.id;
    const visWhere = momentVisibleToViewerWhere('m');
    const { clauses } = buildViewerFilterClauses('m', { contentType });
    const extraWhere = clauses.length ? ` AND ${clauses.join(' AND ')}` : '';

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       TRUE as is_liked
       FROM moment_likes l
       JOIN moments m ON l.moment_id = m.id
       JOIN users u ON m.user_id = u.id
       WHERE l.user_id = ? AND ${visWhere}${extraWhere}
       ORDER BY l.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      appendViewerParams([viewerId], viewerId)
    );

    decorateMoments(req, moments);
    await attachExceptedUserIdsForOwner(pool, moments, viewerId);

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total
       FROM moment_likes l
       JOIN moments m ON l.moment_id = m.id
       WHERE l.user_id = ? AND ${visWhere}${extraWhere}`,
      appendViewerParams([viewerId], viewerId)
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

// 我评论过的朋友圈（返回 moment 列表，仅当前仍可见）
router.get('/my-comments', authenticate, async (req, res) => {
  try {
    const { pageNum, limitNum, offset, contentType } = parseListQuery(req.query);
    const viewerId = req.user.id;
    const visWhere = momentVisibleToViewerWhere('m');
    const { clauses } = buildViewerFilterClauses('m', { contentType });
    const extraWhere = clauses.length ? ` AND ${clauses.join(' AND ')}` : '';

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
       WHERE c.user_id = ? AND ${visWhere}${extraWhere}
       ORDER BY c.created_at DESC
       LIMIT ${limitNum} OFFSET ${offset}`,
      appendViewerParams([viewerId, viewerId], viewerId)
    );

    decorateMoments(req, rows);
    await attachExceptedUserIdsForOwner(pool, rows, viewerId);

    const [countResult] = await pool.execute(
      `SELECT COUNT(*) as total
       FROM moment_comments c
       JOIN moments m ON c.moment_id = m.id
       WHERE c.user_id = ? AND ${visWhere}${extraWhere}`,
      appendViewerParams([viewerId], viewerId)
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

    const access = await assertViewerCanAccessMoment(pool, req.user.id, momentId);
    if (!access.ok) {
      return res.status(access.status).json({ error: access.error, code: access.code });
    }
    const momentOwnerId = access.moment.user_id;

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
        const [ownerRows] = await pool.execute(
          'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
          [momentOwnerId]
        ).catch(() => [[]]);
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
            apnsEnv: ownerRows?.[0]?.apns_env,
            bundleId: ownerRows?.[0]?.apns_bundle_id,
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
    
    const access = await assertViewerCanAccessMoment(pool, req.user.id, momentId);
    if (!access.ok) {
      return res.status(access.status).json({ error: access.error, code: access.code });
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

    const access = await assertViewerCanAccessMoment(pool, req.user.id, momentId);
    if (!access.ok) {
      return res.status(access.status).json({ error: access.error, code: access.code });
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

    const [actor] = await pool.execute('SELECT nickname, avatar_url FROM users WHERE id = ?', [req.user.id]);
    const actorNickname = actor[0]?.nickname || null;
    const actorAvatar = normalizeUrl(req, actor[0]?.avatar_url || null);

    // 被通知集合去重（避免作者与被回复者重复、且不给自己发）
    const notified = new Set([req.user.id]);

    async function pushMomentNotification(recipientId, type, bodyText) {
      if (!recipientId || notified.has(Number(recipientId))) return;
      notified.add(Number(recipientId));
      const [ins] = await pool.execute(
        `INSERT INTO notifications (user_id, type, actor_id, moment_id, comment_id, is_read)
         VALUES (?, ?, ?, ?, ?, FALSE)`,
        [recipientId, type, req.user.id, momentId, comment.id]
      );
      emitToUser(recipientId, 'new_notification', {
        id: ins.insertId,
        type,
        actor_id: req.user.id,
        actor_nickname: actorNickname,
        actor_avatar: actorAvatar,
        moment_id: parseInt(momentId, 10),
        comment_id: comment.id,
        comment_preview: content.slice(0, 80),
        created_at: new Date().toISOString(),
        is_read: false
      });
      const [rows] = await pool.execute(
        'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
        [recipientId]
      ).catch(() => [[]]);
      const deviceToken = rows?.[0]?.apns_device_token;
      if (deviceToken) {
        await sendMomentPush(deviceToken, {
          title: '朋友圈',
          body: bodyText,
          type,
          momentId: parseInt(momentId, 10),
          commentId: comment.id,
          actorId: req.user.id,
          apnsEnv: rows?.[0]?.apns_env,
          bundleId: rows?.[0]?.apns_bundle_id,
        });
      }
    }

    // 1) 通知被回复的评论作者
    if (reply_to_comment_id) {
      const [replyRows] = await pool.execute(
        'SELECT user_id FROM moment_comments WHERE id = ? AND moment_id = ?',
        [reply_to_comment_id, momentId]
      );
      const repliedUserId = replyRows[0]?.user_id;
      if (repliedUserId) {
        await pushMomentNotification(
          repliedUserId,
          'moment_comment_reply',
          `${actorNickname || '有人'} 回复了你的评论`
        );
      }
    }

    // 2) 通知动态作者
    const [momentRows] = await pool.execute('SELECT user_id FROM moments WHERE id = ?', [momentId]);
    const momentOwnerId = momentRows[0]?.user_id;
    if (momentOwnerId) {
      await pushMomentNotification(
        momentOwnerId,
        'moment_comment',
        `${actorNickname || '有人'} 评论了你的朋友圈`
      );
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

    const access = await assertViewerCanAccessMoment(pool, req.user.id, momentId);
    if (!access.ok) {
      return res.status(access.status).json({ error: access.error, code: access.code });
    }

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
          'SELECT apns_device_token, apns_env, apns_bundle_id FROM users WHERE id = ?',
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
            apnsEnv: ownerRows[0]?.apns_env,
            bundleId: ownerRows[0]?.apns_bundle_id,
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

// 仅作者：修改动态隐私（含排除名单）
router.patch('/:momentId/privacy', authenticate, async (req, res) => {
  try {
    const momentId = parseInt(req.params.momentId, 10);
    if (!momentId) {
      return res.status(400).json({ error: '无效的动态ID', code: 'INVALID_MOMENT_ID' });
    }

    const [owned] = await pool.execute(
      'SELECT id, user_id, visibility FROM moments WHERE id = ? AND user_id = ?',
      [momentId, req.user.id]
    );
    if (owned.length === 0) {
      return res.status(404).json({ error: '动态不存在', code: 'MOMENT_NOT_FOUND' });
    }

    const privacy = await resolvePrivacyPayload(pool, req.user.id, req.body);
    if (!privacy.ok) {
      return res.status(privacy.status).json({ error: privacy.error, code: privacy.code });
    }
    const { visibility, exceptedIds } = privacy;

    const connection = await pool.getConnection();
    try {
      await connection.beginTransaction();
      await connection.execute(
        'UPDATE moments SET visibility = ? WHERE id = ? AND user_id = ?',
        [visibility, momentId, req.user.id]
      );
      if (visibility === VISIBILITY.FRIENDS_EXCEPT) {
        await replaceExceptedUsers(connection, momentId, exceptedIds);
      } else {
        await replaceExceptedUsers(connection, momentId, []);
      }
      await connection.commit();
    } catch (txErr) {
      await connection.rollback();
      throw txErr;
    } finally {
      connection.release();
    }

    const [moments] = await pool.execute(
      `SELECT m.*, u.nickname, u.avatar_url,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id) as like_count,
       (SELECT COUNT(*) FROM moment_comments WHERE moment_id = m.id) as comment_count,
       (SELECT COUNT(*) FROM moment_likes WHERE moment_id = m.id AND user_id = ?) > 0 as is_liked
       FROM moments m
       JOIN users u ON m.user_id = u.id
       WHERE m.id = ?`,
      [req.user.id, momentId]
    );
    decorateMoments(req, moments);
    await attachExceptedUserIdsForOwner(pool, moments, req.user.id);

    res.json({ moment: moments[0] });
  } catch (error) {
    console.error('更新动态隐私错误:', error);
    res.status(500).json({ error: '更新动态隐私失败' });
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