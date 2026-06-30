/**
 * 将数据库里的本地 /uploads URL 迁移为 COS URL（不上传文件，只改引用）
 *
 * 适用场景：
 * 1) 你已经把 /uploads 文件上传到 COS（可用 migrate_uploads_to_cos.js）
 * 2) 需要把 DB 里存的 url/路径改成 COS 地址
 *
 * 用法（服务器上）：
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/update_db_urls_to_cos.js
 *
 * 依赖环境变量：
 *   DB_HOST/DB_USER/DB_PASSWORD/DB_NAME/DB_PORT
 *   COS_BUCKET/COS_REGION/COS_BASE_URL(可选)/COS_PREFIX(可选)
 *
 * 可选环境变量：
 *   DRY_RUN=1   只打印将要修改的数量，不写数据库
 */

require('dotenv').config();
const mysql = require('mysql2/promise');

const DRY_RUN = process.env.DRY_RUN === '1';

function buildCosBase() {
  const base = process.env.COS_BASE_URL;
  if (base) return base.replace(/\/+$/, '');
  const bucket = process.env.COS_BUCKET;
  const region = process.env.COS_REGION;
  if (!bucket || !region) throw new Error('缺少 COS_BUCKET/COS_REGION');
  return `https://${bucket}.cos.${region}.myqcloud.com`;
}

function buildKey(kind, filename) {
  const prefix = (process.env.COS_PREFIX || 'message_cosmicps').replace(/^\/+|\/+$/g, '');
  return `${prefix}/${kind}/${filename}`;
}

function toCosUrl(local) {
  if (!local) return local;
  const base = buildCosBase();
  // 支持以下格式：
  // 1) /uploads/images/xxx.png
  // 2) https://message.cosmicps.com/uploads/images/xxx.png
  // 3) http://message.cosmicps.com/uploads/images/xxx.png
  const m = String(local).match(/\/uploads\/(avatars|images|videos)\/([^?#]+)/i);
  if (!m) return local;
  const kind = m[1];
  const filename = m[2];
  const key = buildKey(kind, filename);
  return `${base}/${key}`;
}

function normalizeImagesJson(val) {
  if (!val) return val;
  try {
    const arr = JSON.parse(val);
    if (!Array.isArray(arr)) return val;
    const mapped = arr.map((u) => toCosUrl(u));
    return JSON.stringify(mapped);
  } catch {
    return val;
  }
}

async function main() {
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message',
    port: process.env.DB_PORT ? Number(process.env.DB_PORT) : 3306,
  });

  console.log('[DB2COS] dryRun=', DRY_RUN);
  console.log('[DB2COS] cosBase=', buildCosBase());
  console.log('[DB2COS] cosPrefix=', process.env.COS_PREFIX || 'message_cosmicps');

  // users.avatar_url
  const [users] = await conn.execute('SELECT id, avatar_url FROM users WHERE avatar_url IS NOT NULL AND avatar_url != ""');
  let usersUpdated = 0;
  for (const u of users) {
    const next = toCosUrl(u.avatar_url);
    if (next !== u.avatar_url) {
      usersUpdated++;
      if (!DRY_RUN) await conn.execute('UPDATE users SET avatar_url = ? WHERE id = ?', [next, u.id]);
    }
  }
  console.log('[DB2COS] users.avatar_url updates=', usersUpdated);

  // messages.file_url / thumbnail_url
  const [msgs] = await conn.execute('SELECT id, file_url, thumbnail_url FROM messages WHERE (file_url IS NOT NULL AND file_url != \"\") OR (thumbnail_url IS NOT NULL AND thumbnail_url != \"\")');
  let msgUpdated = 0;
  for (const m of msgs) {
    const nextFile = toCosUrl(m.file_url);
    const nextThumb = toCosUrl(m.thumbnail_url);
    if (nextFile !== m.file_url || nextThumb !== m.thumbnail_url) {
      msgUpdated++;
      if (!DRY_RUN) await conn.execute('UPDATE messages SET file_url = ?, thumbnail_url = ? WHERE id = ?', [nextFile, nextThumb, m.id]);
    }
  }
  console.log('[DB2COS] messages url updates=', msgUpdated);

  // moments.images / video_url / video_thumbnail
  const [moments] = await conn.execute('SELECT id, images, video_url, video_thumbnail FROM moments');
  let momentsUpdated = 0;
  for (const mo of moments) {
    const nextImages = normalizeImagesJson(mo.images);
    const nextVideo = toCosUrl(mo.video_url);
    const nextThumb = toCosUrl(mo.video_thumbnail);
    if (nextImages !== mo.images || nextVideo !== mo.video_url || nextThumb !== mo.video_thumbnail) {
      momentsUpdated++;
      if (!DRY_RUN) {
        await conn.execute('UPDATE moments SET images = ?, video_url = ?, video_thumbnail = ? WHERE id = ?', [nextImages, nextVideo, nextThumb, mo.id]);
      }
    }
  }
  console.log('[DB2COS] moments url updates=', momentsUpdated);

  await conn.end();
  console.log('[DB2COS] DONE');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});

