#!/usr/bin/env node

/**
 * 重置用户密码脚本
 * 用法: node reset_password.js <email> <new_password>
 */

require('dotenv').config();
const { pool } = require('./config/database');
const bcrypt = require('bcryptjs');

async function resetPassword() {
    const email = process.argv[2];
    const newPassword = process.argv[3];
    
    if (!email || !newPassword) {
        console.log('用法: node reset_password.js <email> <new_password>');
        process.exit(1);
    }
    
    let connection;
    try {
        console.log('开始重置密码...\n');
        console.log('邮箱:', email);
        console.log('新密码长度:', newPassword.length);
        
        connection = await pool.getConnection();
        
        // 查找用户
        const [users] = await connection.query(
            'SELECT id, email FROM users WHERE email = ?',
            [email.toLowerCase()]
        );
        
        if (users.length === 0) {
            console.log('❌ 用户不存在');
            process.exit(1);
        }
        
        const user = users[0];
        console.log('找到用户:', user.email, '(ID:', user.id, ')');
        
        // 加密新密码
        console.log('\n加密新密码...');
        const passwordHash = await bcrypt.hash(newPassword, 10);
        console.log('密码哈希长度:', passwordHash.length);
        console.log('密码哈希前20个字符:', passwordHash.substring(0, 20));
        
        // 更新密码
        await connection.query(
            'UPDATE users SET password_hash = ? WHERE id = ?',
            [passwordHash, user.id]
        );
        
        console.log('\n✅ 密码重置成功！');
        console.log('现在可以使用新密码登录了。\n');
        
    } catch (error) {
        console.error('❌ 重置密码失败:', error.message);
        console.error(error);
        process.exit(1);
    } finally {
        if (connection) {
            connection.release();
        }
        process.exit(0);
    }
}

resetPassword();
