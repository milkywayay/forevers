#!/usr/bin/env node
/** 上传数据库备份到 COS，保留本地文件 */
const path = require('path');
const cos = require('/opt/cosmicps-cos');

const localPath = process.argv[2];
if (!localPath) {
  console.error('usage: backup-upload-cos.js <localPath>');
  process.exit(1);
}

const prefix = process.env.COS_BACKUP_PREFIX || 'message_cosmicps';
const kind = process.env.COS_BACKUP_KIND || 'db-backups';

cos.uploadLocalFile({
  localPath,
  prefix,
  kind,
  filename: path.basename(localPath),
  contentType: 'application/gzip',
  deleteLocal: false
}).then((r) => {
  console.log(`[backup-upload] ok key=${r.key}`);
}).catch((e) => {
  console.error(`[backup-upload] failed: ${e.message}`);
  process.exit(1);
});
