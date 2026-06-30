// 通过API查询用户（需要认证token）
require('dotenv').config();
const axios = require('axios');

const API_BASE = process.env.API_BASE || 'https://message.cosmicps.com/api';

async function queryUser() {
  try {
    // 这里需要一个有效的token，或者我们可以直接查询数据库
    console.log('需要通过API查询，但需要认证token');
    console.log('建议直接在服务器上运行查询脚本');
  } catch (error) {
    console.error('查询失败:', error);
  }
}

queryUser();
