// 本地查询Wenxy用户（通过API）
require('dotenv').config();
const https = require('https');

const API_BASE = process.env.API_BASE || 'https://message.cosmicps.com/api';
const SEARCH_QUERY = 'Wenxy';

console.log('🔍 正在通过API查询昵称为"Wenxy"的用户...\n');
console.log(`API地址: ${API_BASE}/user/search?q=${SEARCH_QUERY}\n`);

// 注意：这需要有效的token，如果没有token，会返回401
// 这里只是展示如何查询，实际使用时需要先登录获取token

const options = {
  hostname: 'message.cosmicps.com',
  path: `/api/user/search?q=${encodeURIComponent(SEARCH_QUERY)}`,
  method: 'GET',
  headers: {
    'Content-Type': 'application/json'
  }
};

const req = https.request(options, (res) => {
  let data = '';

  res.on('data', (chunk) => {
    data += chunk;
  });

  res.on('end', () => {
    if (res.statusCode === 200) {
      try {
        const result = JSON.parse(data);
        console.log('✅ 查询成功:');
        console.log(JSON.stringify(result, null, 2));
        
        if (result.users && result.users.length > 0) {
          console.log(`\n找到 ${result.users.length} 个用户:`);
          result.users.forEach(user => {
            console.log(`  - ID: ${user.id}, 昵称: "${user.nickname || '(无)'}", 头像: ${user.avatar_url || '(无)'}`);
          });
        } else {
          console.log('\n❌ 未找到匹配的用户');
        }
      } catch (e) {
        console.error('解析响应失败:', e);
        console.log('原始响应:', data);
      }
    } else if (res.statusCode === 401) {
      console.log('❌ 需要登录token');
      console.log('提示: 请先登录获取token，或直接在服务器上运行查询脚本');
    } else {
      console.error(`❌ 查询失败，状态码: ${res.statusCode}`);
      console.log('响应:', data);
    }
  });
});

req.on('error', (error) => {
  console.error('❌ 请求失败:', error.message);
});

req.end();
