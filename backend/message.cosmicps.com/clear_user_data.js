#!/usr/bin/env node

/**
 * 清空用户数据脚本
 * 清空所有用户相关的数据，但保留表结构
 */

require('dotenv').config();
const { pool } = require('./config/database');

async function clearUserData() {
    let connection;
    try {
        console.log('开始清空用户数据...\n');
        
        // 获取连接
        connection = await pool.getConnection();
        
        // 检查表是否存在并清空数据
        const tables = [
            { name: 'moment_comments', desc: '朋友圈评论' },
            { name: 'moment_likes', desc: '朋友圈点赞' },
            { name: 'moments', desc: '朋友圈动态' },
            { name: 'friendships', desc: '好友关系' },
            { name: 'user_accounts', desc: '用户账号记录' },
            { name: 'user_chat_styles', desc: '用户聊天风格分析' },
            { name: 'messages', desc: '消息' },
            { name: 'chat_sessions', desc: '聊天会话' },
            { name: 'virtual_characters', desc: '虚拟角色' },
            { name: 'verification_codes', desc: '验证码' },
            { name: 'users', desc: '用户' }
        ];
        
        let step = 1;
        for (const table of tables) {
            try {
                // 检查表是否存在
                const [tables] = await connection.query(
                    `SELECT COUNT(*) as count FROM information_schema.tables 
                     WHERE table_schema = ? AND table_name = ?`,
                    [process.env.DB_NAME || 'message', table.name]
                );
                
                if (tables[0].count > 0) {
                    console.log(`${step}. 删除${table.desc}...`);
                    const [result] = await connection.query(`DELETE FROM ${table.name}`);
                    console.log(`   ✅ 已清空 ${result.affectedRows} 条记录`);
                    step++;
                } else {
                    console.log(`${step}. ${table.desc} (表不存在，跳过)`);
                    step++;
                }
            } catch (error) {
                console.log(`${step}. ${table.desc} (清空失败: ${error.message})`);
                step++;
            }
        }
        
        console.log('\n✅ 所有用户数据已清空！');
        console.log('表结构已保留，可以重新注册测试。\n');
        
    } catch (error) {
        console.error('❌ 清空数据失败:', error.message);
        console.error(error);
        process.exit(1);
    } finally {
        if (connection) {
            connection.release();
        }
        process.exit(0);
    }
}

clearUserData();
