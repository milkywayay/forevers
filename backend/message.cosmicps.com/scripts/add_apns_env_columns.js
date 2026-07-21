/**
 * Ensure users.apns_env / apns_bundle_id columns exist.
 * Usage: node scripts/add_apns_env_columns.js
 */
const mysql = require('mysql2/promise');
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env'), override: true });

async function ensureColumn(conn, column, definition) {
  const db = process.env.DB_NAME || 'message';
  const [cols] = await conn.execute(
    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = ?`,
    [db, column]
  );
  if (cols.length === 0) {
    await conn.execute(`ALTER TABLE users ADD COLUMN ${definition}`);
    console.log('OK added', column);
  } else {
    console.log('OK exists', column);
  }
}

async function main() {
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message',
    port: process.env.DB_PORT || 3306,
  });
  await ensureColumn(
    conn,
    'apns_env',
    `apns_env ENUM('sandbox','production') NULL DEFAULT NULL COMMENT 'APNs 环境' AFTER apns_device_token`
  );
  await ensureColumn(
    conn,
    'apns_bundle_id',
    `apns_bundle_id VARCHAR(255) NULL COMMENT '上报时的 Bundle ID' AFTER apns_env`
  );
  try {
    await conn.execute(
      `ALTER TABLE messages MODIFY COLUMN message_type ENUM('text','image','video','file','audio','location','sticker') DEFAULT 'text'`
    );
    console.log('OK messages.message_type includes sticker');
  } catch (e) {
    console.warn('messages.message_type:', e.message);
  }
  await conn.end();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
