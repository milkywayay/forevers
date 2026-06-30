// 测试搜索Wenxy的脚本
require('dotenv').config({ path: require('path').join(__dirname, '.env') });
const mysql = require('mysql2/promise');

async function testSearch() {
  let pool;
  
  try {
    pool = mysql.createPool({
      host: process.env.DB_HOST || 'localhost',
      user: process.env.DB_USER || 'root',
      password: process.env.DB_PASSWORD || '',
      database: process.env.DB_NAME || 'message_db',
      port: process.env.DB_PORT || 3306,
      connectTimeout: 10000
    });
    
    const searchQuery = 'Wenxy';
    const searchPattern = `%${searchQuery}%`;
    const searchUserId = 1; // 假设搜索者ID为1
    
    console.log(`🔍 测试搜索: "${searchQuery}"`);
    console.log(`搜索模式: "${searchPattern}"`);
    console.log(`排除用户ID: ${searchUserId}`);
    console.log('');
    
    // 使用与API完全相同的查询
    const [users] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND nickname != '' AND LOWER(TRIM(nickname)) LIKE LOWER(?))
       ) AND id != ?
       LIMIT 20`,
      [searchPattern, searchPattern, searchUserId]
    );
    
    console.log(`✅ 找到 ${users.length} 个用户:`);
    if (users.length > 0) {
      users.forEach(u => {
        console.log(`   - ID: ${u.id}, 昵称: "${u.nickname || '(无)'}", 头像: ${u.avatar_url || '(无)'}`);
      });
    } else {
      console.log('   ❌ 未找到用户');
      console.log('');
      console.log('调试：检查所有用户:');
      const [allUsers] = await pool.execute(
        `SELECT id, email, nickname FROM users WHERE id != ? LIMIT 10`,
        [searchUserId]
      );
      allUsers.forEach(u => {
        const emailMatch = u.email && u.email.toLowerCase().includes(searchQuery.toLowerCase());
        const nicknameMatch = u.nickname && u.nickname.toLowerCase().includes(searchQuery.toLowerCase());
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}"`);
        console.log(`     匹配: Email=${emailMatch}, 昵称=${nicknameMatch}`);
      });
    }
    
  } catch (error) {
    console.error('❌ 测试失败:', error.message);
  } finally {
    if (pool) {
      await pool.end();
    }
    process.exit(0);
  }
}

testSearch();
