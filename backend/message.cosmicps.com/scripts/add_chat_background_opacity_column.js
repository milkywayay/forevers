/**
 * Add users.chat_background_opacity column (0..1).
 *
 * Usage (server):
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/add_chat_background_opacity_column.js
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

  const schema = process.env.DB_NAME || 'message';
  const [cols] = await conn.execute(
    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users' AND COLUMN_NAME = 'chat_background_opacity'`,
    [schema]
  );

  if (cols.length === 0) {
    await conn.execute(
      `ALTER TABLE users ADD COLUMN chat_background_opacity FLOAT DEFAULT 0.18 NULL AFTER chat_background`
    );
    console.log('OK added users.chat_background_opacity');
  } else {
    console.log('OK users.chat_background_opacity already exists');
  }

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});

