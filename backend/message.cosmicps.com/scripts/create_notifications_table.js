/**
 * Create notifications table for in-app notifications.
 *
 * Usage (server):
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/create_notifications_table.js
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

  await conn.execute(`
    CREATE TABLE IF NOT EXISTS notifications (
      id INT AUTO_INCREMENT PRIMARY KEY,
      user_id INT NOT NULL COMMENT '接收者',
      type ENUM('moment_like', 'moment_comment') NOT NULL,
      actor_id INT NOT NULL COMMENT '触发者（点赞/评论的人）',
      moment_id INT,
      comment_id INT,
      is_read BOOLEAN DEFAULT FALSE,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      INDEX idx_user_id (user_id),
      INDEX idx_is_read (is_read),
      INDEX idx_created_at (created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);

  // Try best-effort to add FKs; skip if existing constraints/tables differ.
  try {
    await conn.execute(`ALTER TABLE notifications
      ADD CONSTRAINT fk_notifications_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    `);
  } catch (e) {}

  try {
    await conn.execute(`ALTER TABLE notifications
      ADD CONSTRAINT fk_notifications_actor FOREIGN KEY (actor_id) REFERENCES users(id) ON DELETE CASCADE
    `);
  } catch (e) {}

  try {
    await conn.execute(`ALTER TABLE notifications
      ADD CONSTRAINT fk_notifications_moment FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE
    `);
  } catch (e) {}

  try {
    await conn.execute(`ALTER TABLE notifications
      ADD CONSTRAINT fk_notifications_comment FOREIGN KEY (comment_id) REFERENCES moment_comments(id) ON DELETE CASCADE
    `);
  } catch (e) {}

  const [rows] = await conn.execute(`SHOW TABLES LIKE 'notifications'`);
  console.log('OK', rows);

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});

