// 修复搜索功能并查询Wenxy用户
// 在服务器上运行: node fix_search_wenxy.js

require('dotenv').config({ path: require('path').join(__dirname, '.env') });
const { pool } = require('./config/database');

async function queryAndFix() {
  try {
    console.log('🔍 查询nickname为"Wenxy"的用户...\n');
    
    // 1. 精确查询
    const [exact] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE nickname = ?`,
      ['Wenxy']
    );
    
    console.log('1. 精确匹配 "Wenxy":');
    if (exact.length > 0) {
      console.log(`   ✅ 找到 ${exact.length} 个用户`);
      exact.forEach(u => console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 2. 大小写不敏感
    const [caseInsensitive] = await pool.execute(
      `SELECT id, email, nickname FROM users WHERE LOWER(nickname) = LOWER(?)`,
      ['Wenxy']
    );
    
    console.log('2. 大小写不敏感匹配:');
    if (caseInsensitive.length > 0) {
      console.log(`   ✅ 找到 ${caseInsensitive.length} 个用户`);
      caseInsensitive.forEach(u => console.log(`   - ID: ${u.id}, 昵称: "${u.nickname}"`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 3. 使用搜索API的逻辑
    const searchPattern = '%Wenxy%';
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
    
    console.log('3. 使用搜索API逻辑（搜索"Wenxy"）:');
    if (searchAPI.length > 0) {
      console.log(`   ✅ 找到 ${searchAPI.length} 个用户`);
      searchAPI.forEach(u => console.log(`   - ID: ${u.id}, 昵称: "${u.nickname || '(无)'}"`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 4. 查询所有用户（用于调试）
    const [allUsers] = await pool.execute(
      `SELECT id, email, nickname FROM users ORDER BY id DESC LIMIT 20`
    );
    
    console.log('4. 数据库中所有用户（最近20个）:');
    allUsers.forEach(u => {
      const matches = u.nickname && u.nickname.toLowerCase().includes('wenxy');
      console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}" ${matches ? '✅ 匹配' : ''}`);
    });
    
  } catch (error) {
    console.error('❌ 查询失败:', error);
  } finally {
    await pool.end();
    process.exit(0);
  }
}

queryAndFix();
