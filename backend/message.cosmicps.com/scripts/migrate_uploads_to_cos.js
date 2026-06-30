/**
 * 迁移本地 uploads 到 COS
 *
 * 用法（服务器上）：
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/migrate_uploads_to_cos.js
 *
 * 环境变量：
 *   STORAGE_DRIVER=cos
 *   COS_SECRET_ID=...
 *   COS_SECRET_KEY=...
 *   COS_BUCKET=cosmicps-1326967527
 *   COS_REGION=ap-beijing
 *   COS_BASE_URL=https://<你的自定义域名>   (可选)
 *   COS_PREFIX=message_cosmicps            (可选)
 *
 * 可选：
 *   DELETE_LOCAL=1   上传成功后删除本地文件（默认不删）
 */

require('dotenv').config();
const fs = require('fs');
const path = require('path');
const { uploadToCosFromPath } = require('../services/storage');

const ROOT = path.join(__dirname, '..', 'uploads');
const DELETE_LOCAL = process.env.DELETE_LOCAL === '1';

function walk(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const name of fs.readdirSync(dir)) {
    const p = path.join(dir, name);
    const st = fs.statSync(p);
    if (st.isDirectory()) out.push(...walk(p));
    else out.push(p);
  }
  return out;
}

function kindFromPath(p) {
  const parts = p.split(path.sep);
  const idx = parts.lastIndexOf('uploads');
  const kind = idx >= 0 && parts[idx + 1] ? parts[idx + 1] : 'misc';
  return kind;
}

async function main() {
  console.log('[MIGRATE] root=', ROOT);
  const files = walk(ROOT);
  console.log('[MIGRATE] files=', files.length);

  let ok = 0, fail = 0;
  for (const p of files) {
    const filename = path.basename(p);
    const kind = kindFromPath(p);
    try {
      const { url, key } = await uploadToCosFromPath({
        kind,
        localPath: p,
        filename,
        contentType: undefined,
      });
      ok += 1;
      if (ok % 50 === 0) console.log(`[MIGRATE] ok=${ok} fail=${fail} ...`);
      if (DELETE_LOCAL) {
        fs.unlink(p, () => {});
      }
      // 输出映射（可用于后续更新 DB）
      console.log(`[MIGRATE] ${p} -> ${url} (key=${key})`);
    } catch (e) {
      fail += 1;
      console.error('[MIGRATE] FAIL', p, e && e.message ? e.message : e);
    }
  }
  console.log(`[MIGRATE] DONE ok=${ok} fail=${fail}`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});

