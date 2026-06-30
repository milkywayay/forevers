#!/usr/bin/env node

/**
 * 更新 messages 表结构，添加缺失的字段
 */

require('dotenv').config();
const { pool } = require('./config/database');

async function updateMessagesTable() {
    let connection;
    try {
        console.log('开始更新 messages 表结构...\n');
        
        connection = await pool.getConnection();
        
        // 检查并添加字段
        const fieldsToAdd = [
            { name: 'file_url', type: 'VARCHAR(500) DEFAULT NULL' },
            { name: 'thumbnail_url', type: 'VARCHAR(500) DEFAULT NULL' },
            { name: 'file_size', type: 'INT DEFAULT NULL' },
            { name: 'duration', type: 'INT DEFAULT NULL COMMENT "视频/音频时长（秒）"' },
            { name: 'is_recalled', type: 'TINYINT(1) DEFAULT 0 COMMENT "是否已撤回"' },
            { name: 'reply_to_message_id', type: 'INT DEFAULT NULL COMMENT "回复的消息ID"' }
        ];
        
        for (const field of fieldsToAdd) {
            try {
                // 检查字段是否存在
                const [columns] = await connection.query(
                    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS 
                     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'messages' AND COLUMN_NAME = ?`,
                    [process.env.DB_NAME || 'message', field.name]
                );
                
                if (columns.length === 0) {
                    console.log(`添加字段: ${field.name}...`);
                    await connection.query(
                        `ALTER TABLE messages ADD COLUMN ${field.name} ${field.type}`
                    );
                    console.log(`  ✅ ${field.name} 已添加`);
                } else {
                    console.log(`  ⏭️  ${field.name} 已存在，跳过`);
                }
            } catch (error) {
                if (error.code === 'ER_DUP_FIELDNAME') {
                    console.log(`  ⏭️  ${field.name} 已存在，跳过`);
                } else {
                    console.error(`  ❌ 添加 ${field.name} 失败:`, error.message);
                }
            }
        }
        
        // 更新 message_type 枚举值
        try {
            console.log('\n更新 message_type 枚举值...');
            await connection.query(
                `ALTER TABLE messages MODIFY COLUMN message_type 
                 ENUM('text', 'image', 'video', 'file', 'audio', 'location') DEFAULT 'text'`
            );
            console.log('  ✅ message_type 枚举值已更新');
        } catch (error) {
            console.log('  ⏭️  message_type 可能已经是正确的枚举值');
        }
        
        // 添加外键和索引
        try {
            console.log('\n添加 reply_to_message_id 外键和索引...');
            
            // 先检查索引是否存在
            const [indexes] = await connection.query(
                `SELECT INDEX_NAME FROM INFORMATION_SCHEMA.STATISTICS 
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'messages' AND INDEX_NAME = 'idx_reply_to'`,
                [process.env.DB_NAME || 'message']
            );
            
            if (indexes.length === 0) {
                await connection.query(
                    'ALTER TABLE messages ADD INDEX idx_reply_to (reply_to_message_id)'
                );
                console.log('  ✅ 索引已添加');
            } else {
                console.log('  ⏭️  索引已存在，跳过');
            }
            
            // 添加外键（如果不存在）
            const [foreignKeys] = await connection.query(
                `SELECT CONSTRAINT_NAME FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE 
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'messages' 
                 AND COLUMN_NAME = 'reply_to_message_id' AND REFERENCED_TABLE_NAME IS NOT NULL`,
                [process.env.DB_NAME || 'message']
            );
            
            if (foreignKeys.length === 0) {
                await connection.query(
                    `ALTER TABLE messages 
                     ADD CONSTRAINT fk_reply_to_message 
                     FOREIGN KEY (reply_to_message_id) REFERENCES messages(id) ON DELETE SET NULL`
                );
                console.log('  ✅ 外键已添加');
            } else {
                console.log('  ⏭️  外键已存在，跳过');
            }
        } catch (error) {
            if (error.code === 'ER_DUP_KEYNAME' || error.code === 'ER_DUP_KEY') {
                console.log('  ⏭️  索引或外键已存在，跳过');
            } else {
                console.error('  ❌ 添加索引/外键失败:', error.message);
            }
        }
        
        console.log('\n✅ messages 表结构更新完成！');
        
    } catch (error) {
        console.error('❌ 更新失败:', error.message);
        console.error(error);
        process.exit(1);
    } finally {
        if (connection) {
            connection.release();
        }
        process.exit(0);
    }
}

updateMessagesTable();
