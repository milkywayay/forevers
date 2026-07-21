/**
 * Create payment_orders table for WeChat / Alipay recharge.
 * platform: ios | android | h5 | harmony（ohos 在 API 层归一为 harmony）
 *
 * Usage:
 *   cd backend/message.cosmicps.com
 *   node scripts/create_payment_orders_table.js
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env'), override: true });
const { pool } = require('../config/database');

async function main() {
  await pool.execute(`
    CREATE TABLE IF NOT EXISTS payment_orders (
      id INT AUTO_INCREMENT PRIMARY KEY,
      order_no VARCHAR(64) NOT NULL UNIQUE,
      user_id INT NOT NULL,
      channel ENUM('wechat','alipay') NOT NULL,
      platform ENUM('ios','android','h5','harmony') NOT NULL DEFAULT 'ios',
      product_id VARCHAR(64) NOT NULL,
      title VARCHAR(128) NOT NULL,
      amount_cny DECIMAL(10,2) NOT NULL,
      amount_fen INT NOT NULL,
      credits INT NOT NULL,
      status ENUM('pending','paid','failed','closed') NOT NULL DEFAULT 'pending',
      trade_no VARCHAR(128) NULL,
      prepay_id VARCHAR(128) NULL,
      notify_raw TEXT NULL,
      paid_at DATETIME NULL,
      created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
      updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
      INDEX idx_payment_user (user_id),
      INDEX idx_payment_status (status),
      INDEX idx_payment_trade (trade_no)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
  `);
  try {
    await pool.execute(`
      ALTER TABLE payment_orders
      MODIFY COLUMN platform ENUM('ios','android','h5','harmony') NOT NULL DEFAULT 'ios'
    `);
  } catch (e) {
    if (e.code !== 'ER_INVALID_USE_OF_NULL') { /* 已迁移 */ }
  }
  console.log('OK created payment_orders');
  process.exit(0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
