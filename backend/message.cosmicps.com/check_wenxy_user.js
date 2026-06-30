// 检查数据库中是否有昵称为Wenxy的用户
require('dotenv').config();
const { pool } = require('./config/database');

async function checkUser() {
  try {
    console.log('🔍 正在查询昵称为"Wenxy"的用户...\n');
    
    // 1. 精确匹配
    const [exactMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE nickname = ?`,
      ['Wenxy']
    );
    
    console.log('1. 精确匹配 nickname = "Wenxy":');
    console.log(exactMatch.length > 0 ? `   找到 ${exactMatch.length} 个用户` : '   未找到');
    if (exactMatch.length > 0) {
      exactMatch.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`);
      });
    }
    console.log('');
    
    // 2. 大小写不敏感匹配
    const [caseInsensitive] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE LOWER(nickname) = LOWER(?)`,
      ['Wenxy']
    );
    
    console.log('2. 大小写不敏感匹配 LOWER(nickname) = LOWER("Wenxy"):');
    console.log(caseInsensitive.length > 0 ? `   找到 ${caseInsensitive.length} 个用户` : '   未找到');
    if (caseInsensitive.length > 0) {
      caseInsensitive.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`);
      });
    }
    console.log('');
    
    // 3. 模糊匹配（包含Wenxy）
    const [fuzzyMatch] = await pool.execute(
      `SELECT id, email, nickname, avatar_url FROM users WHERE nickname LIKE ? OR LOWER(nickname) LIKE ?`,
      ['%Wenxy%', '%wenxy%']
    );
    
    console.log('3. 模糊匹配（包含"Wenxy"）:');
    console.log(fuzzyMatch.length > 0 ? `   找到 ${fuzzyMatch.length} 个用户` : '   未找到');
    if (fuzzyMatch.length > 0) {
      fuzzyMatch.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname}"`);
      });
    }
    console.log('');
    
    // 4. 测试搜索逻辑（模拟搜索"wenxy"）
    const [searchTest] = await pool.execute(
      `SELECT id, nickname, avatar_url 
       FROM users 
       WHERE (
         LOWER(email) LIKE LOWER(?) 
         OR (nickname IS NOT NULL AND LOWER(nickname) LIKE LOWER(?))
       )
       LIMIT 20`,
      ['%wenxy%', '%wenxy%']
    );
    
    console.log('4. 使用修复后的搜索逻辑（搜索"wenxy"）:');
    console.log(searchTest.length > 0 ? `   找到 ${searchTest.length} 个用户` : '   未找到');
    if (searchTest.length > 0) {
      searchTest.forEach(u => {
        console.log(`   - ID: ${u.id}, 昵称: "${u.nickname || '(无)'}", 头像: ${u.avatar_url || '(无)'}`);
      });
    }
    console.log('');
    
    // 5. 查询所有包含"wen"的用户
    const [allWen] = await pool.execute(
      `SELECT id, email, nickname FROM users WHERE nickname LIKE ? OR LOWER(nickname) LIKE ? LIMIT 10`,
      ['%wen%', '%wen%']
    );
    
    console.log('5. 所有包含"wen"的用户（前10个）:');
    if (allWen.length > 0) {
      allWen.forEach(u => {
        console.log(`   - ID: ${u.id}, Email: ${u.email}, 昵称: "${u.nickname || '(无)'}"`);
      });
    } else {
      console.log('   未找到');
    }
    console.log('');
    
    // 6. 检查nickname字段是否有NULL值
    const [nullCheck] = await pool.execute(
      `SELECT COUNT(*) as total, 
              SUM(CASE WHEN nickname IS NULL THEN 1 ELSE 0 END) as null_count,
              SUM(CASE WHEN nickname = '' THEN 1 ELSE 0 END) as empty_count
       FROM users`
    );
    
    console.log('6. 用户昵称统计:');
    console.log(`   总用户数: ${nullCheck[0].total}`);
    console.log(`   nickname为NULL: ${nullCheck[0].null_count}`);
    console.log(`   nickname为空字符串: ${nullCheck[0].empty_count}`);
    
  } catch (error) {
    console.error('❌ 查询失败:', error);
  } finally {
    process.exit(0);
  }
}

checkUser();
