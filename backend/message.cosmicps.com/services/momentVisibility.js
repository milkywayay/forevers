const VISIBILITY = {
  PUBLIC: 'public',
  FRIENDS: 'friends',
  PRIVATE: 'private',
  FRIENDS_EXCEPT: 'friends_except',
};

const VISIBILITY_VALUES = new Set(Object.values(VISIBILITY));

const CONTENT_TYPE = {
  ALL: 'all',
  VIDEO: 'video',
  IMAGE: 'image',
  TEXT: 'text',
};

function normalizeVisibility(value) {
  const v = String(value || '').trim().toLowerCase();
  if (VISIBILITY_VALUES.has(v)) return v;
  return VISIBILITY.FRIENDS;
}

function normalizeContentType(value) {
  const v = String(value || '').trim().toLowerCase();
  if (v === CONTENT_TYPE.VIDEO || v === CONTENT_TYPE.IMAGE || v === CONTENT_TYPE.TEXT) {
    return v;
  }
  return CONTENT_TYPE.ALL;
}

function normalizeVisibilityFilter(value) {
  const v = String(value || '').trim().toLowerCase();
  if (!v || v === 'all') return null;
  if (VISIBILITY_VALUES.has(v)) return v;
  return null;
}

function parsePositiveIntIds(input) {
  let list = input;
  if (typeof input === 'string') {
    try {
      const parsed = JSON.parse(input);
      list = parsed;
    } catch (_) {
      list = input.split(',').map((s) => s.trim()).filter(Boolean);
    }
  }
  if (!Array.isArray(list)) return [];
  const ids = [];
  const seen = new Set();
  for (const item of list) {
    const n = parseInt(item, 10);
    if (!Number.isFinite(n) || n <= 0 || seen.has(n)) continue;
    seen.add(n);
    ids.push(n);
  }
  return ids;
}

/**
 * 内容类型互斥规则：有视频归 video，否则有图归 image，否则 text。
 */
function contentTypeWhere(alias = 'm', contentType) {
  const type = normalizeContentType(contentType);
  const hasVideo = `(${alias}.video_url IS NOT NULL AND ${alias}.video_url != '')`;
  const hasImages = `(
    ${alias}.images IS NOT NULL
    AND ${alias}.images != ''
    AND ${alias}.images != 'null'
    AND ${alias}.images != '[]'
  )`;
  if (type === CONTENT_TYPE.VIDEO) return hasVideo;
  if (type === CONTENT_TYPE.IMAGE) return `(NOT ${hasVideo} AND ${hasImages})`;
  if (type === CONTENT_TYPE.TEXT) return `(NOT ${hasVideo} AND NOT ${hasImages})`;
  return '1=1';
}

/**
 * SQL 片段：当前登录用户 viewerId 是否可看到别名表 m 下的动态。
 * 参数顺序由 appendViewerParams 追加（共 6 个 viewerId）。
 */
function momentVisibleToViewerWhere(alias = 'm') {
  return `(
    ${alias}.user_id = ?
    OR (
      NOT EXISTS (
        SELECT 1 FROM friendships b
        WHERE (
          (b.user_id = ? AND b.friend_id = ${alias}.user_id)
          OR (b.user_id = ${alias}.user_id AND b.friend_id = ?)
        ) AND b.status = 'blocked'
      )
      AND (
        COALESCE(${alias}.visibility, 'friends') = 'public'
        OR (
          COALESCE(${alias}.visibility, 'friends') = 'friends'
          AND EXISTS (
            SELECT 1 FROM friendships f
            WHERE f.user_id = ? AND f.friend_id = ${alias}.user_id
              AND f.status = 'accepted'
          )
        )
        OR (
          COALESCE(${alias}.visibility, 'friends') = 'friends_except'
          AND EXISTS (
            SELECT 1 FROM friendships f2
            WHERE f2.user_id = ? AND f2.friend_id = ${alias}.user_id
              AND f2.status = 'accepted'
          )
          AND NOT EXISTS (
            SELECT 1 FROM moment_audience_excludes e
            WHERE e.moment_id = ${alias}.id AND e.user_id = ?
          )
        )
      )
    )
  )`;
}

/** 为 momentVisibleToViewerWhere 追加 6 个 viewerId 参数 */
function appendViewerParams(params, viewerId) {
  return [...params, viewerId, viewerId, viewerId, viewerId, viewerId, viewerId];
}

async function isBlockedBetween(pool, userA, userB) {
  const [rows] = await pool.execute(
    `SELECT 1 FROM friendships
     WHERE ((user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?))
       AND status = 'blocked' LIMIT 1`,
    [userA, userB, userB, userA]
  );
  return rows.length > 0;
}

async function isAcceptedFriend(pool, viewerId, ownerId) {
  const [rows] = await pool.execute(
    `SELECT 1 FROM friendships
     WHERE user_id = ? AND friend_id = ? AND status = 'accepted' LIMIT 1`,
    [viewerId, ownerId]
  );
  return rows.length > 0;
}

async function isExcludedViewer(pool, momentId, viewerId) {
  const [rows] = await pool.execute(
    `SELECT 1 FROM moment_audience_excludes
     WHERE moment_id = ? AND user_id = ? LIMIT 1`,
    [momentId, viewerId]
  );
  return rows.length > 0;
}

async function getMomentById(pool, momentId) {
  const [rows] = await pool.execute(
    'SELECT id, user_id, visibility FROM moments WHERE id = ?',
    [momentId]
  );
  return rows[0] || null;
}

async function canViewerAccessMoment(pool, viewerId, moment) {
  if (!moment) return false;
  const ownerId = Number(moment.user_id);
  const vid = Number(viewerId);
  if (ownerId === vid) return true;
  if (await isBlockedBetween(pool, vid, ownerId)) return false;

  const visibility = normalizeVisibility(moment.visibility);
  if (visibility === VISIBILITY.PRIVATE) return false;
  if (visibility === VISIBILITY.PUBLIC) return true;

  const isFriend = await isAcceptedFriend(pool, vid, ownerId);
  if (!isFriend) return false;

  if (visibility === VISIBILITY.FRIENDS_EXCEPT) {
    return !(await isExcludedViewer(pool, moment.id, vid));
  }
  return true;
}

async function assertViewerCanAccessMoment(pool, viewerId, momentId) {
  const moment = await getMomentById(pool, momentId);
  if (!moment) {
    return { ok: false, status: 404, error: '动态不存在', code: 'MOMENT_NOT_FOUND' };
  }
  const allowed = await canViewerAccessMoment(pool, viewerId, moment);
  if (!allowed) {
    return { ok: false, status: 403, error: '无权查看该动态', code: 'NO_PERMISSION' };
  }
  return { ok: true, moment };
}

/**
 * 校验排除名单：必须是作者的已接受好友，且不能包含自己。
 */
async function validateExceptedUserIds(pool, ownerId, exceptedUserIds) {
  const ids = parsePositiveIntIds(exceptedUserIds).filter((id) => id !== Number(ownerId));
  if (ids.length === 0) return { ok: true, ids: [] };

  const placeholders = ids.map(() => '?').join(',');
  const [rows] = await pool.execute(
    `SELECT friend_id FROM friendships
     WHERE user_id = ? AND status = 'accepted' AND friend_id IN (${placeholders})`,
    [ownerId, ...ids]
  );
  const allowed = new Set(rows.map((r) => Number(r.friend_id)));
  const invalid = ids.filter((id) => !allowed.has(id));
  if (invalid.length > 0) {
    return {
      ok: false,
      status: 400,
      error: '排除名单只能选择已通过的好友',
      code: 'INVALID_EXCEPTED_USERS',
      invalid,
    };
  }
  return { ok: true, ids };
}

async function replaceExceptedUsers(connection, momentId, exceptedUserIds) {
  await connection.execute('DELETE FROM moment_audience_excludes WHERE moment_id = ?', [momentId]);
  for (const uid of exceptedUserIds) {
    await connection.execute(
      'INSERT INTO moment_audience_excludes (moment_id, user_id) VALUES (?, ?)',
      [momentId, uid]
    );
  }
}

async function loadExceptedUserIdsMap(pool, momentIds) {
  const map = new Map();
  if (!momentIds || momentIds.length === 0) return map;
  const placeholders = momentIds.map(() => '?').join(',');
  const [rows] = await pool.execute(
    `SELECT moment_id, user_id FROM moment_audience_excludes
     WHERE moment_id IN (${placeholders})
     ORDER BY moment_id ASC, user_id ASC`,
    momentIds
  );
  for (const row of rows) {
    const mid = Number(row.moment_id);
    if (!map.has(mid)) map.set(mid, []);
    map.get(mid).push(Number(row.user_id));
  }
  return map;
}

/**
 * 仅作者查看自己的动态时，附加 excepted_user_ids。
 */
async function attachExceptedUserIdsForOwner(pool, moments, viewerId) {
  if (!Array.isArray(moments) || moments.length === 0) return moments;
  const ownIds = moments
    .filter((m) => Number(m.user_id) === Number(viewerId) && normalizeVisibility(m.visibility) === VISIBILITY.FRIENDS_EXCEPT)
    .map((m) => Number(m.id));
  const map = await loadExceptedUserIdsMap(pool, ownIds);
  for (const moment of moments) {
    if (Number(moment.user_id) !== Number(viewerId)) {
      delete moment.excepted_user_ids;
      continue;
    }
    if (normalizeVisibility(moment.visibility) === VISIBILITY.FRIENDS_EXCEPT) {
      moment.excepted_user_ids = map.get(Number(moment.id)) || [];
    } else {
      moment.excepted_user_ids = [];
    }
  }
  return moments;
}

module.exports = {
  VISIBILITY,
  VISIBILITY_VALUES,
  CONTENT_TYPE,
  normalizeVisibility,
  normalizeContentType,
  normalizeVisibilityFilter,
  parsePositiveIntIds,
  contentTypeWhere,
  momentVisibleToViewerWhere,
  appendViewerParams,
  isBlockedBetween,
  isAcceptedFriend,
  isExcludedViewer,
  getMomentById,
  canViewerAccessMoment,
  assertViewerCanAccessMoment,
  validateExceptedUserIds,
  replaceExceptedUsers,
  loadExceptedUserIdsMap,
  attachExceptedUserIdsForOwner,
};
