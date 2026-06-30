/**
 * Add users.apns_device_token column (optional).
 *
 * Usage (server):
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/add_apns_device_token_column.js
 */

const mysql = require('mysql2/promise');
require('dotenv').config();

async function main() {
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message',
    port: process.env.DB_PORT || 3306
  });

  const [cols] = await conn.execute(
    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'apns_device_token'`,
    [process.env.DB_NAME || 'message']
  );

  if (cols.length === 0) {
    await conn.execute(`ALTER TABLE users ADD COLUMN apns_device_token VARCHAR(255) NULL AFTER chat_background`);
    console.log('OK added users.apns_device_token');
  } else {
    console.log('OK users.apns_device_token already exists');
  }

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});

