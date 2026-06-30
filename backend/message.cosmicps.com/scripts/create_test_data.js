/**
 * 测试数据生成脚本
 * 
 * 使用方法：
 * node scripts/create_test_data.js
 */

require('dotenv').config();
const { pool } = require('../config/database');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const axios = require('axios');

// 配置
const BASE_URL = 'http://localhost:3000/api';
const NUM_USERS = 5;
const NUM_MESSAGES = 20;

// 创建测试用户
async function createTestUsers() {
    console.log('开始创建测试用户...');
    const users = [];

    for (let i = 1; i <= NUM_USERS; i++) {
        const email = `test${i}@example.com`;
        const password = 'password123';
        const nickname = `测试用户${i}`;
        const hashedPassword = await bcrypt.hash(password, 10);

        try {
            // 检查用户是否已存在
            const [existingUsers] = await pool.execute(
                'SELECT * FROM users WHERE email = ?',
                [email]
            );

            let userId;
            if (existingUsers.length > 0) {
                console.log(`用户 ${email} 已存在，跳过创建`);
                userId = existingUsers[0].id;
            } else {
        // 创建新用户
        const [result] = await pool.execute(
          'INSERT INTO users (email, password_hash, nickname, created_at) VALUES (?, ?, ?, NOW())',
          [email, hashedPassword, nickname]
        );
                userId = result.insertId;
                console.log(`创建用户 ${email} 成功，ID: ${userId}`);
            }

            // 生成token
            const token = jwt.sign({ userId }, process.env.JWT_SECRET || 'your-secret-key', { expiresIn: '7d' });

            users.push({
                id: userId,
                email,
                nickname,
                password, // 明文密码，仅用于测试
                token
            });
        } catch (error) {
            console.error(`创建用户 ${email} 失败:`, error);
        }
    }

    console.log(`创建了 ${users.length} 个测试用户`);
    return users;
}

// 创建测试会话
async function createTestSessions(users) {
    console.log('开始创建测试会话...');
    const sessions = [];

    // 为每个用户创建与其他用户的会话
    for (let i = 0; i < users.length; i++) {
        for (let j = 0; j < users.length; j++) {
            if (i === j) continue; // 跳过自己

            const user1 = users[i];
            const user2 = users[j];

            try {
                // 检查会话是否已存在
                const [existingSessions] = await pool.execute(
                    'SELECT * FROM chat_sessions WHERE user_id = ? AND target_user_id = ? AND chat_type = "real"',
                    [user1.id, user2.id]
                );

                let sessionId;
                if (existingSessions.length > 0) {
                    console.log(`会话 ${user1.nickname} -> ${user2.nickname} 已存在，跳过创建`);
                    sessionId = existingSessions[0].id;
                } else {
                    // 创建新会话
                    const [result] = await pool.execute(
                        'INSERT INTO chat_sessions (user_id, chat_type, target_user_id, title, last_message_at, created_at) VALUES (?, "real", ?, NULL, NOW(), NOW())',
                        [user1.id, user2.id]
                    );
                    sessionId = result.insertId;
                    console.log(`创建会话 ${user1.nickname} -> ${user2.nickname} 成功，ID: ${sessionId}`);
                }

                sessions.push({
                    id: sessionId,
                    user_id: user1.id,
                    target_user_id: user2.id
                });
            } catch (error) {
                console.error(`创建会话 ${user1.nickname} -> ${user2.nickname} 失败:`, error);
            }
        }
    }

    console.log(`创建了 ${sessions.length} 个测试会话`);
    return sessions;
}

// 创建测试消息
async function createTestMessages(users, sessions) {
    console.log('开始创建测试消息...');
    const messages = [];
    const messageContents = [
        '你好！',
        '最近怎么样？',
        '今天天气真好',
        '我在测试聊天功能',
        '这是一条测试消息',
        '希望一切正常',
        '我们来测试消息同步',
        '看看是否能实时收到',
        '测试长消息：这是一条非常长的消息，用于测试消息换行和显示效果。希望UI能够正确处理这种情况，不会出现显示异常。',
        '测试特殊字符：!@#$%^&*()',
        '测试表情符号：😀😂🤣😊😍'
    ];

    // 为每个会话创建随机数量的消息
    for (const session of sessions) {
        const numMessages = Math.floor(Math.random() * NUM_MESSAGES) + 1; // 1到NUM_MESSAGES条消息
        
        for (let i = 0; i < numMessages; i++) {
            const sender = session.user_id;
            const receiver = session.target_user_id;
            const content = messageContents[Math.floor(Math.random() * messageContents.length)];
            const isAiGenerated = false;
            const createdAt = new Date(Date.now() - Math.floor(Math.random() * 7 * 24 * 60 * 60 * 1000)); // 过去7天内的随机时间

            try {
                // 保存消息到发送者会话
                const [result] = await pool.execute(
                    `INSERT INTO messages 
                    (session_id, sender_id, receiver_id, content, message_type, is_ai_generated, created_at) 
                    VALUES (?, ?, ?, ?, 'text', ?, ?)`,
                    [session.id, sender, receiver, content, isAiGenerated, createdAt]
                );
                
                // 更新会话最后消息时间
                await pool.execute(
                    'UPDATE chat_sessions SET last_message_at = ? WHERE id = ?',
                    [createdAt, session.id]
                );

                // 查找或创建接收者会话
                const [receiverSessions] = await pool.execute(
                    'SELECT id FROM chat_sessions WHERE user_id = ? AND target_user_id = ? AND chat_type = "real"',
                    [receiver, sender]
                );

                let receiverSessionId;
                if (receiverSessions.length > 0) {
                    receiverSessionId = receiverSessions[0].id;
                } else {
                    const [receiverResult] = await pool.execute(
                        'INSERT INTO chat_sessions (user_id, chat_type, target_user_id, title, last_message_at, created_at) VALUES (?, "real", ?, NULL, ?, NOW())',
                        [receiver, sender, createdAt]
                    );
                    receiverSessionId = receiverResult.insertId;
                }

                // 保存消息到接收者会话
                await pool.execute(
                    `INSERT INTO messages 
                    (session_id, sender_id, receiver_id, content, message_type, is_ai_generated, created_at) 
                    VALUES (?, ?, ?, ?, 'text', ?, ?)`,
                    [receiverSessionId, sender, receiver, content, isAiGenerated, createdAt]
                );
                
                // 更新接收者会话最后消息时间
                await pool.execute(
                    'UPDATE chat_sessions SET last_message_at = ? WHERE id = ?',
                    [createdAt, receiverSessionId]
                );

                messages.push({
                    id: result.insertId,
                    session_id: session.id,
                    sender_id: sender,
                    receiver_id: receiver,
                    content
                });
            } catch (error) {
                console.error(`创建消息失败:`, error);
            }
        }
    }

    console.log(`创建了 ${messages.length} 条测试消息`);
    return messages;
}

// 创建测试朋友圈
async function createTestMoments(users) {
    console.log('开始创建测试朋友圈...');
    const moments = [];
    const momentContents = [
        '今天天气真好！',
        '分享一张美图',
        '新的一天，新的开始',
        '周末愉快！',
        '工作中...',
        '美食分享',
        '旅行日记',
        '读书笔记',
        '生活点滴',
        '思考人生'
    ];

    // 为每个用户创建1-3条朋友圈
    for (const user of users) {
        const numMoments = Math.floor(Math.random() * 3) + 1; // 1到3条朋友圈
        
        for (let i = 0; i < numMoments; i++) {
            const content = momentContents[Math.floor(Math.random() * momentContents.length)];
            const createdAt = new Date(Date.now() - Math.floor(Math.random() * 7 * 24 * 60 * 60 * 1000)); // 过去7天内的随机时间

            try {
                // 创建朋友圈
                const [result] = await pool.execute(
                    'INSERT INTO moments (user_id, content, created_at) VALUES (?, ?, ?)',
                    [user.id, content, createdAt]
                );
                
                moments.push({
                    id: result.insertId,
                    user_id: user.id,
                    content
                });
            } catch (error) {
                console.error(`创建朋友圈失败:`, error);
            }
        }
    }

    console.log(`创建了 ${moments.length} 条测试朋友圈`);
    return moments;
}

// 创建测试好友关系
async function createTestFriendships(users) {
    console.log('开始创建测试好友关系...');
    const friendships = [];

    // 为每个用户创建与其他用户的好友关系
    for (let i = 0; i < users.length; i++) {
        for (let j = i + 1; j < users.length; j++) {
            const user1 = users[i];
            const user2 = users[j];

            try {
                // 检查好友关系是否已存在
                const [existingFriendships1] = await pool.execute(
                    'SELECT * FROM friendships WHERE user_id = ? AND friend_id = ?',
                    [user1.id, user2.id]
                );

                const [existingFriendships2] = await pool.execute(
                    'SELECT * FROM friendships WHERE user_id = ? AND friend_id = ?',
                    [user2.id, user1.id]
                );

                if (existingFriendships1.length > 0 && existingFriendships2.length > 0) {
                    console.log(`好友关系 ${user1.nickname} <-> ${user2.nickname} 已存在，跳过创建`);
                    continue;
                }

                // 创建双向好友关系
                if (existingFriendships1.length === 0) {
                    await pool.execute(
                        'INSERT INTO friendships (user_id, friend_id, status, created_at) VALUES (?, ?, "accepted", NOW())',
                        [user1.id, user2.id]
                    );
                }

                if (existingFriendships2.length === 0) {
                    await pool.execute(
                        'INSERT INTO friendships (user_id, friend_id, status, created_at) VALUES (?, ?, "accepted", NOW())',
                        [user2.id, user1.id]
                    );
                }

                friendships.push({
                    user1_id: user1.id,
                    user2_id: user2.id
                });

                console.log(`创建好友关系 ${user1.nickname} <-> ${user2.nickname} 成功`);
            } catch (error) {
                console.error(`创建好友关系 ${user1.nickname} <-> ${user2.nickname} 失败:`, error);
            }
        }
    }

    console.log(`创建了 ${friendships.length} 对好友关系`);
    return friendships;
}

// 主函数
async function main() {
    try {
        console.log('开始创建测试数据...');
        
        // 创建测试用户
        const users = await createTestUsers();
        
        // 创建测试会话
        const sessions = await createTestSessions(users);
        
        // 创建测试消息
        await createTestMessages(users, sessions);
        
        // 创建测试朋友圈
        await createTestMoments(users);
        
        // 创建测试好友关系
        await createTestFriendships(users);
        
        console.log('测试数据创建完成！');
        
        // 输出测试用户信息
        console.log('\n测试用户信息:');
        users.forEach(user => {
            console.log(`用户: ${user.nickname} (${user.email}), 密码: ${user.password}, ID: ${user.id}`);
        });
        
        process.exit(0);
    } catch (error) {
        console.error('创建测试数据失败:', error);
        process.exit(1);
    }
}

// 执行主函数
main();