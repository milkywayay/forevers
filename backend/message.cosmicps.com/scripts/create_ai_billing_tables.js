/**
 * Create AI billing tables (usage quota + credits).
 *
 * Usage (server):
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/create_ai_billing_tables.js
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
    CREATE TABLE IF NOT EXISTS ai_usage_daily (
      id INT AUTO_INCREMENT PRIMARY KEY,
      user_id INT NOT NULL,
      day DATE NOT NULL,
      used INT NOT NULL DEFAULT 0,
      UNIQUE KEY uniq_user_day (user_id, day),
      INDEX idx_user_id (user_id),
      INDEX idx_day (day)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);

  await conn.execute(`
    CREATE TABLE IF NOT EXISTS user_ai_credits (
      user_id INT PRIMARY KEY,
      credits INT NOT NULL DEFAULT 0,
      updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);

  console.log('OK');
  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});

