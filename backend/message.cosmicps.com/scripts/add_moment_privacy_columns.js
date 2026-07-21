/**
 * Expand moments.visibility ENUM and create moment_audience_excludes.
 *
 * Usage:
 *   cd backend/message.cosmicps.com
 *   node scripts/add_moment_privacy_columns.js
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
    port: process.env.DB_PORT || 3306,
  });

  const dbName = process.env.DB_NAME || 'message';

  const [cols] = await conn.execute(
    `SELECT COLUMN_TYPE FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'moments' AND COLUMN_NAME = 'visibility'`,
    [dbName]
  );

  if (cols.length === 0) {
    await conn.execute(
      `ALTER TABLE moments
       ADD COLUMN visibility ENUM('public','friends','private','friends_except')
       NOT NULL DEFAULT 'friends'
       COMMENT 'public=所有人 friends=仅好友 private=仅自己 friends_except=好友但排除指定人'`
    );
    console.log('OK added moments.visibility');
  } else {
    await conn.execute(
      `ALTER TABLE moments
       MODIFY COLUMN visibility ENUM('public','friends','private','friends_except')
       NOT NULL DEFAULT 'friends'
       COMMENT 'public=所有人 friends=仅好友 private=仅自己 friends_except=好友但排除指定人'`
    );
    console.log('OK moments.visibility enum updated');
  }

  await conn.execute(`
    CREATE TABLE IF NOT EXISTS moment_audience_excludes (
      id INT AUTO_INCREMENT PRIMARY KEY,
      moment_id INT NOT NULL,
      user_id INT NOT NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      UNIQUE KEY uniq_moment_exclude (moment_id, user_id),
      INDEX idx_exclude_user (user_id),
      FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE,
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);
  console.log('OK moment_audience_excludes ready');

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});
