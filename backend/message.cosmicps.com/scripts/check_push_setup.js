#!/usr/bin/env node
/**
 * 在服务器上运行，检查 APNs 推送配置与用户 token 是否就绪
 * 用法：cd /www/wwwroot/message.cosmicps.com && node scripts/check_push_setup.js
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const push = require('../services/push');

async function main() {
  console.log('========== APNs 推送配置检查 ==========');
  console.log('APNS_BUNDLE_ID:', process.env.APNS_BUNDLE_ID ? process.env.APNS_BUNDLE_ID : '(未设置)');
  console.log('APNS_KEY_ID:', process.env.APNS_KEY_ID ? '(已设置)' : '(未设置)');
  console.log('APNS_TEAM_ID:', process.env.APNS_TEAM_ID ? '(已设置)' : '(未设置)');
  console.log('APNS_P8_BASE64:', process.env.APNS_P8_BASE64 ? `(已设置, ${process.env.APNS_P8_BASE64.length} 字符)` : '(未设置)');
  console.log('APNS_PRODUCTION:', process.env.APNS_PRODUCTION || 'false', '(开发/TestFlight 用 false，上架后用 true)');
  console.log('推送服务 isEnabled():', push.isEnabled());
  console.log('');

  const mysql = require('mysql2/promise');
  const pool = mysql.createPool({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message_db',
    port: parseInt(process.env.DB_PORT || '3306', 10)
  });

  try {
    const [cols] = await pool.execute(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'apns_device_token'`,
      [process.env.DB_NAME || 'message']
    );
    if (cols.length === 0) {
      console.log('❌ users 表缺少 apns_device_token 列，请运行: node scripts/add_apns_device_token_column.js');
    } else {
      const [rows] = await pool.execute(
        'SELECT id, email, nickname, apns_device_token FROM users ORDER BY id LIMIT 20'
      );
      console.log('最近用户 device token 情况（共', rows.length, '条）:');
      rows.forEach(r => {
        const has = r.apns_device_token && r.apns_device_token.length > 10;
        console.log('  id=', r.id, ' email=', r.email, ' token=', has ? r.apns_device_token.slice(0, 16) + '...' : '(无)');
      });
    }
  } finally {
    await pool.end();
  }
  console.log('========== 检查结束 ==========');
}

main().catch(e => {
  console.error(e);
  process.exit(1);
});
