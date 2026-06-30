#!/usr/bin/env node
/**
 * 在服务器上执行一次：创建 groups、group_members 表（若不存在）
 * 用法：cd /www/wwwroot/message.cosmicps.com && node scripts/run_add_group_chat.js
 */
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const mysql = require('mysql2/promise');

async function run() {
  const pool = mysql.createPool({
    host: process.env.DB_HOST || 'localhost',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'message_db',
    port: parseInt(process.env.DB_PORT || '3306', 10)
  });

  try {
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS \`groups\` (
        id INT AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(128) NOT NULL,
        avatar_url VARCHAR(500),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX idx_created_at (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    console.log('✅ groups 表已存在或已创建');

    await pool.execute(`
      CREATE TABLE IF NOT EXISTS group_members (
        group_id INT NOT NULL,
        user_id INT NOT NULL,
        role ENUM('owner', 'admin', 'member') DEFAULT 'member',
        joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (group_id, user_id),
        FOREIGN KEY (group_id) REFERENCES \`groups\`(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    console.log('✅ group_members 表已存在或已创建');

    // chat_sessions 增加 group_id（若尚未添加则执行）
    try {
      await pool.execute(`
        ALTER TABLE chat_sessions
        MODIFY COLUMN chat_type ENUM('real', 'ai_continue', 'virtual', 'group') NOT NULL DEFAULT 'real'
      `);
      console.log('✅ chat_sessions.chat_type 已包含 group');
    } catch (e) {
      if (e.code === 'ER_INVALID_USE_OF_NULL' || e.message && e.message.includes('Duplicate')) { /* 已存在 */ }
      else console.log('⚠️ chat_sessions.chat_type:', e.message);
    }

    try {
      await pool.execute(`ALTER TABLE chat_sessions ADD COLUMN group_id INT NULL AFTER virtual_character_id`);
      console.log('✅ chat_sessions.group_id 已添加');
    } catch (e) {
      if (e.code === 'ER_DUP_FIELDNAME') console.log('✅ chat_sessions.group_id 已存在');
      else console.log('⚠️ group_id:', e.message);
    }

    try {
      await pool.execute(`ALTER TABLE chat_sessions ADD INDEX idx_group_id (group_id)`);
      console.log('✅ idx_group_id 已添加');
    } catch (e) {
      if (e.code === 'ER_DUP_KEYNAME') console.log('✅ idx_group_id 已存在');
      else console.log('⚠️ idx_group_id:', e.message);
    }

    console.log('✅ 群聊相关表/字段已就绪');
  } finally {
    await pool.end();
  }
}

run().catch(err => {
  console.error('❌ 执行失败:', err.message);
  process.exit(1);
});
