// 查询用户"lia"是否存在
require('dotenv').config({ path: require('path').join(__dirname, '.env') });
const mysql = require('mysql2/promise');

async function queryUser() {
  let pool;
  
  try {
    // 尝试使用.env中的配置
    pool = mysql.createPool({
      host: process.env.DB_HOST || 'localhost',
      user: process.env.DB_USER || 'root',
      password: process.env.DB_PASSWORD || '',
      database: process.env.DB_NAME || 'message_db',
      port: process.env.DB_PORT || 3306,
      connectTimeout: 10000
    });
    
    const searchQuery = 'lia';
    console.log(`🔍 正在查询数据库中昵称或邮箱包含"${searchQuery}"的用户...\n`);
    console.log(`数据库: ${process.env.DB_HOST || 'localhost'}:${process.env.DB_PORT || 3306}/${process.env.DB_NAME || 'message_db'}\n`);
    
    // 1. 精确匹配昵称
    const [exact] = await pool.execute(
      `SELECT id, email, nickname, avatar_url, created_at FROM users WHERE nickname = ?`,
      [searchQuery]
    );
    
    console.log('1. 精确匹配 nickname = "lia":');
    if (exact.length > 0) {
      console.log(`   ✅ 找到 ${exact.length} 个用户:`);
      exact.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}", 注册时间: ${u.created_at}`);
      });
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 2. 大小写不敏感匹配昵称
    const [caseInsensitive] = await pool.execute(
      `SELECT id, email, nickname FROM users WHERE LOWER(nickname) = LOWER(?)`,
      [searchQuery]
    );
    
    console.log('2. 大小写不敏感匹配昵称:');
    if (caseInsensitive.length > 0) {
      console.log(`   ✅ 找到 ${caseInsensitive.length} 个用户`);
      caseInsensitive.forEach(u => console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 3. 模糊匹配（包含lia）
    const [fuzzy] = await pool.execute(
      `SELECT id, email, nickname FROM users WHERE nickname LIKE ? OR LOWER(nickname) LIKE LOWER(?)`,
      [`%${searchQuery}%`, `%${searchQuery}%`]
    );
    
    console.log('3. 模糊匹配（昵称包含"lia"）:');
    if (fuzzy.length > 0) {
      console.log(`   ✅ 找到 ${fuzzy.length} 个用户`);
      fuzzy.forEach(u => console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}"`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 4. 使用搜索API逻辑（同时搜索邮箱和昵称）
    const searchPattern = `%${searchQuery}%`;
    const [searchAPI] = await pool.execute(
      `SELECT id, email, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND nickname != '' AND LOWER(TRIM(nickname)) LIKE LOWER(?))
       )
       LIMIT 20`,
      [searchPattern, searchPattern]
    );
    
    console.log('4. 使用修复后的搜索逻辑（搜索邮箱和昵称）:');
    if (searchAPI.length > 0) {
      console.log(`   ✅ 找到 ${searchAPI.length} 个用户`);
      searchAPI.forEach(u => console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}", 头像: ${u.avatar_url || '(无)'}`));
    } else {
      console.log('   ❌ 未找到');
    }
    console.log('');
    
    // 5. 查询所有包含"lia"的用户（包括邮箱）
    const [allLia] = await pool.execute(
      `SELECT id, email, nickname FROM users 
       WHERE email LIKE ? OR nickname LIKE ? OR LOWER(email) LIKE LOWER(?) OR LOWER(nickname) LIKE LOWER(?)
       ORDER BY id DESC LIMIT 20`,
      [`%${searchQuery}%`, `%${searchQuery}%`, `%${searchQuery}%`, `%${searchQuery}%`]
    );
    
    console.log('5. 所有包含"lia"的用户（包括邮箱，最近20个）:');
    if (allLia.length > 0) {
      allLia.forEach(u => {
        const emailMatch = u.email && u.email.toLowerCase().includes(searchQuery.toLowerCase());
        const nicknameMatch = u.nickname && u.nickname.toLowerCase().includes(searchQuery.toLowerCase());
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}" ${emailMatch ? '✅ 邮箱匹配' : ''} ${nicknameMatch ? '✅ 昵称匹配' : ''}`);
      });
    } else {
      console.log('   未找到');
    }
    
    console.log('\n=== 查询结果总结 ===');
    if (exact.length > 0 || caseInsensitive.length > 0 || fuzzy.length > 0 || searchAPI.length > 0) {
      console.log('✅ 数据库中存在昵称或邮箱包含"lia"的用户');
    } else {
      console.log('❌ 数据库中不存在昵称或邮箱包含"lia"的用户');
      console.log('可能原因：');
      console.log('1. 用户昵称或邮箱不包含"lia"');
      console.log('2. 用户昵称有空格或特殊字符');
      console.log('3. 用户尚未注册');
    }
    
  } catch (error) {
    console.error('❌ 查询失败:', error.message);
    if (error.code === 'ECONNREFUSED' || error.code === 'ETIMEDOUT') {
      console.error('无法连接到数据库，请检查：');
      console.error(`- DB_HOST: ${process.env.DB_HOST || 'localhost'}`);
      console.error(`- DB_PORT: ${process.env.DB_PORT || 3306}`);
      console.error(`- DB_NAME: ${process.env.DB_NAME || 'message_db'}`);
    }
  } finally {
    if (pool) {
      await pool.end();
    }
    process.exit(0);
  }
}

queryUser();
