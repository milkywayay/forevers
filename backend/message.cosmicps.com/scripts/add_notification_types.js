/**
 * Expand notifications.type ENUM to include new_moment / reply / ai / friend types.
 *
 * Usage:
 *   cd backend/message.cosmicps.com
 *   node scripts/add_notification_types.js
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

  await conn.execute(
    `ALTER TABLE notifications
     MODIFY COLUMN type ENUM(
       'moment_like',
       'moment_comment',
       'moment_comment_reply',
       'moment_ai_comment',
       'new_moment',
       'friend_request',
       'friend_request_accepted'
     ) NOT NULL`
  );
  console.log('OK notifications.type enum expanded');

  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});
