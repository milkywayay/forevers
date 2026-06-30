#!/usr/bin/env node

/**
 * 清理重复的聊天会话
 * 对于相同用户之间的真实聊天，只保留最新的一个会话
 */

require('dotenv').config();
const { pool } = require('./config/database');

async function cleanDuplicateSessions() {
    let connection;
    try {
        console.log('开始清理重复的聊天会话...\n');
        
        // 获取连接
        connection = await pool.getConnection();
        
        // 查找重复的真实聊天会话（相同用户之间的多个会话）
        const [duplicates] = await connection.query(`
            SELECT 
                user_id,
                target_user_id,
                COUNT(*) as count,
                GROUP_CONCAT(id ORDER BY created_at DESC) as session_ids
            FROM chat_sessions
            WHERE chat_type = 'real' AND target_user_id IS NOT NULL
            GROUP BY user_id, target_user_id
            HAVING count > 1
        `);
        
        if (duplicates.length === 0) {
            console.log('✅ 没有发现重复的会话');
            return;
        }
        
        console.log(`发现 ${duplicates.length} 组重复会话\n`);
        
        let totalDeleted = 0;
        
        for (const dup of duplicates) {
            const sessionIds = dup.session_ids.split(',').map(id => parseInt(id));
            // 保留最新的（第一个），删除其他的
            const toDelete = sessionIds.slice(1);
            
            console.log(`用户 ${dup.user_id} 与用户 ${dup.target_user_id} 有 ${dup.count} 个会话`);
            console.log(`  保留会话 ID: ${sessionIds[0]}`);
            console.log(`  删除会话 ID: ${toDelete.join(', ')}`);
            
            // 先删除这些会话的消息
            for (const sessionId of toDelete) {
                await connection.query('DELETE FROM messages WHERE session_id = ?', [sessionId]);
            }
            
            // 删除重复的会话
            const placeholders = toDelete.map(() => '?').join(',');
            const [result] = await connection.query(
                `DELETE FROM chat_sessions WHERE id IN (${placeholders})`,
                toDelete
            );
            
            totalDeleted += result.affectedRows;
            console.log(`  ✅ 已删除 ${result.affectedRows} 个重复会话\n`);
        }
        
        console.log(`\n✅ 清理完成！共删除 ${totalDeleted} 个重复会话`);
        
    } catch (error) {
        console.error('❌ 清理失败:', error.message);
        console.error(error);
        process.exit(1);
    } finally {
        if (connection) {
            connection.release();
        }
        process.exit(0);
    }
}

cleanDuplicateSessions();
