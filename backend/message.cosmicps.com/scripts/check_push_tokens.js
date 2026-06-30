#!/usr/bin/env node
/**
 * 检查指定邮箱用户的 apns_device_token 状态
 * 用法: node scripts/check_push_tokens.js [email1] [email2] ...
 * 不传参数则查 milkywayay@qq.com 和 t420747968@163.com
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const { pool } = require('../config/database');

const emails = process.argv.slice(2).length
  ? process.argv.slice(2)
  : ['milkywayay@qq.com', 't420747968@163.com'];

async function main() {
  const placeholders = emails.map(() => '?').join(',');
  const [rows] = await pool.execute(
    `SELECT id, email, nickname,
       CASE
         WHEN apns_device_token IS NULL OR apns_device_token = '' THEN '未设置'
         ELSE CONCAT('已设置(', LENGTH(apns_device_token), '字符, 前16:', LEFT(apns_device_token, 16), '...)')
       END AS token_status,
       LENGTH(apns_device_token) AS token_len,
       created_at,
       updated_at
     FROM users
     WHERE email IN (${placeholders})`,
    emails
  );
  console.log('推送 Token 检查结果:\n');
  rows.forEach((r) => {
    console.log(`${r.email} (${r.nickname}, id=${r.id})`);
    console.log(`  token: ${r.token_status}, 长度=${r.token_len}`);
    console.log(`  created_at: ${r.created_at}`);
    console.log(`  updated_at: ${r.updated_at}  ← 最后更新（含 token/资料）`);
    console.log('');
  });
  if (rows.length) {
    console.log('说明: updated_at = 该账号任意资料或 device-token 最近一次更新时的服务器时间');
  }
  process.exit(0);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
