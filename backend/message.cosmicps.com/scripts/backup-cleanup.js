#!/usr/bin/env node
/** 清理 COS 过期数据库备份 */
const cos = require('/opt/cosmicps-cos');
const COS = require('cos-nodejs-sdk-v5');

const keepDays = Number(process.env.COS_BACKUP_KEEP_DAYS || 30);
const prefix = process.env.COS_BACKUP_PREFIX || 'message_cosmicps';
const kind = process.env.COS_BACKUP_KIND || 'db-backups';
const cutoff = Date.now() - keepDays * 86400000;

cos.loadCosEnv();
const client = new COS({
  SecretId: process.env.COS_SECRET_ID,
  SecretKey: process.env.COS_SECRET_KEY
});

const fullPrefix = `${String(prefix).replace(/^\/+|\/+$/g, '')}/${kind}/`;

function listAll(marker) {
  return new Promise((resolve, reject) => {
    client.getBucket({
      Bucket: process.env.COS_BUCKET,
      Region: process.env.COS_REGION,
      Prefix: fullPrefix,
      MaxKeys: 1000,
      Marker: marker
    }, (err, data) => (err ? reject(err) : resolve(data)));
  });
}

async function cleanupCos() {
  let marker;
  let removed = 0;
  do {
    const data = await listAll(marker);
    for (const item of data.Contents || []) {
      if (new Date(item.LastModified).getTime() < cutoff) {
        await new Promise((resolve, reject) => {
          client.deleteObject({
            Bucket: process.env.COS_BUCKET,
            Region: process.env.COS_REGION,
            Key: item.Key
          }, (err) => (err ? reject(err) : resolve()));
        });
        removed += 1;
      }
    }
    marker = data.IsTruncated === 'true' ? data.NextMarker : undefined;
  } while (marker);
  console.log(`[backup-cleanup] cos removed=${removed} keepDays=${keepDays}`);
}

cleanupCos()
  .then(() => {})
  .catch((e) => {
    console.error(`[backup-cleanup] failed: ${e.message}`);
    process.exit(1);
  });
