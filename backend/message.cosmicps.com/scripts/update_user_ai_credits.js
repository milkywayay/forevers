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

  try {
    const email = 'milkywayay@qq.com';
    const credits = 3;

    // 先查找用户ID
    const [users] = await conn.execute('SELECT id FROM users WHERE email = ?', [email]);
    
    if (users.length === 0) {
      console.error(`用户 ${email} 不存在`);
      process.exit(1);
    }

    const userId = users[0].id;
    console.log(`找到用户: ${email}, ID: ${userId}`);

    // 更新或插入 credits
    await conn.execute(
      `INSERT INTO user_ai_credits (user_id, credits)
       VALUES (?, ?)
       ON DUPLICATE KEY UPDATE credits = ?`,
      [userId, credits, credits]
    );

    // 验证更新
    const [result] = await conn.execute('SELECT credits FROM user_ai_credits WHERE user_id = ?', [userId]);
    console.log(`✅ 成功更新用户 ${email} 的 AI credits 为: ${result[0]?.credits || 0}`);

  } catch (e) {
    console.error('❌ 更新失败:', e);
    process.exit(1);
  } finally {
    await conn.end();
  }
}

main();
