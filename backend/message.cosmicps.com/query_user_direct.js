// 直接查询用户（不通过SSH，直接在服务器运行）
// 使用方法: 在服务器上运行: node query_user_direct.js Wenxy

require('dotenv').config({ path: require('path').join(__dirname, '.env') });
const { pool } = require('./config/database');

const searchQuery = process.argv[2] || 'Wenxy';

async function queryUser() {
  try {
    console.log(`🔍 正在查询昵称包含"${searchQuery}"的用户...\n`);
    
    // 1. 精确匹配
    const [exactMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url, created_at FROM users WHERE nickname = ?`,
      [searchQuery]
    );
    
    console.log(`1. 精确匹配 nickname = "${searchQuery}":`);
    if (exactMatch.length > 0) {
      console.log(`   ✅ 找到 ${exactMatch.length} 个用户`);
      exactMatch.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`);
      });
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 2. 大小写不敏感匹配
    const [caseInsensitive] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE LOWER(nickname) = LOWER(?)`,
      [searchQuery]
    );
    
    console.log(`2. 大小写不敏感匹配 LOWER(nickname) = LOWER("${searchQuery}"):`);
    if (caseInsensitive.length > 0) {
      console.log(`   ✅ 找到 ${caseInsensitive.length} 个用户`);
      caseInsensitive.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`);
      });
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 3. 模糊匹配（包含）
    const searchPattern = `%${searchQuery}%`;
    const [fuzzyMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users 
       WHERE nickname LIKE ? OR LOWER(nickname) LIKE LOWER(?)`,
      [searchPattern, searchPattern]
    );
    
    console.log(`3. 模糊匹配（包含"${searchQuery}"）:`);
    if (fuzzyMatch.length > 0) {
      console.log(`   ✅ 找到 ${fuzzyMatch.length} 个用户`);
      fuzzyMatch.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}"`);
      });
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 4. 使用搜索API的逻辑（模拟搜索）
    const [searchAPI] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND LOWER(nickname) LIKE LOWER(?))
       )
       LIMIT 20`,
      [searchPattern, searchPattern]
    );
    
    console.log(`4. 使用搜索API的逻辑（搜索"${searchQuery}"）:`);
    if (searchAPI.length > 0) {
      console.log(`   ✅ 找到 ${searchAPI.length} 个用户`);
      searchAPI.forEach(u => {
        console.log(`   - ID: ${u.id}, 昵称: "${u.nickname || '(无)'}", 头像: ${u.avatar_url || '(无)'}`);
      });
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 5. 查询所有用户（前10个，用于调试）
    const [allUsers] = await pool.execute(
      `SELECT id, email, nickname FROM users ORDER BY id DESC LIMIT 10`
    );
    
    console.log('5. 数据库中最近注册的10个用户:');
    if (allUsers.length > 0) {
      allUsers.forEach(u => {
        const matches = u.nickname && u.nickname.toLowerCase().includes(searchQuery.toLowerCase());
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}" ${matches ? '✅ 匹配' : ''}`);
      });
    } else {
      console.log('   未找到用户');
    }
    console.log('');
    
    // 6. 统计信息
    const [stats] = await pool.execute(
      `SELECT COUNT(*) as total, 
              SUM(CASE WHEN nickname IS NULL THEN 1 ELSE 0 END) as null_count,
              SUM(CASE WHEN nickname = '' THEN 1 ELSE 0 END) as empty_count
       FROM users`
    );
    
    console.log('6. 用户统计:');
    console.log(`   总用户数: ${stats[0].total}`);
    console.log(`   nickname为NULL: ${stats[0].null_count}`);
    console.log(`   nickname为空字符串: ${stats[0].empty_count}`);
    
  } catch (error) {
    console.error('❌ 查询失败:', error);
    console.error('错误堆栈:', error.stack);
  } finally {
    await pool.end();
    process.exit(0);
  }
}

queryUser();
