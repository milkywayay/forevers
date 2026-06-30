/**
 * Create iap_transactions table.
 *
 * Usage (server):
 *   cd /www/wwwroot/message.cosmicps.com
 *   node scripts/create_iap_transactions_table.js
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
    CREATE TABLE IF NOT EXISTS iap_transactions (
      id INT AUTO_INCREMENT PRIMARY KEY,
      user_id INT NOT NULL,
      transaction_id VARCHAR(64) NOT NULL,
      original_transaction_id VARCHAR(64),
      product_id VARCHAR(255) NOT NULL,
      bundle_id VARCHAR(255),
      environment VARCHAR(32),
      purchase_date_ms BIGINT,
      signed_transaction TEXT,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      UNIQUE KEY uniq_transaction_id (transaction_id),
      INDEX idx_user_id (user_id),
      INDEX idx_product_id (product_id),
      INDEX idx_created_at (created_at),
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);

  console.log('OK created iap_transactions');
  await conn.end();
}

main().catch((e) => {
  console.error('FAILED', e);
  process.exit(1);
});

