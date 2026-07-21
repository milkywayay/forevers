/**
 * Add users.harmony_device_token column (HarmonyOS / 纯血鸿蒙推送令牌).
 *
 * Usage:
 *   cd backend/message.cosmicps.com
 *   node scripts/add_harmony_device_token_column.js
 */

const mysql = require('mysql2/promise');
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env'), override: true });

async function main() {
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message',
    port: process.env.DB_PORT || 3306
  });

  const dbName = process.env.DB_NAME || 'message';
  const [cols] = await conn.execute(
    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'harmony_device_token'`,
    [dbName]
  );

  if (cols.length === 0) {
    await conn.execute(
      `ALTER TABLE users ADD COLUMN harmony_device_token TEXT NULL COMMENT 'HarmonyOS 推送令牌' AFTER apns_device_token`
    );
    console.log('OK added users.harmony_device_token');
  } else {
    console.log('OK users.harmony_device_token already exists');
  }

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});
