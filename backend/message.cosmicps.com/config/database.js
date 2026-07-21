const mysql = require('mysql2/promise');
require('dotenv').config();

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'message_db',
  port: process.env.DB_PORT || 3306,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  enableKeepAlive: true,
  keepAliveInitialDelay: 0,
  // 与业务墙钟一致；须配合下方 SET time_zone，否则 TIMESTAMP 按 UTC 读出再被当成 +08，整体偏早 8 小时
  timezone: '+08:00',
});

// MySQL 默认 SYSTEM 若为 UTC，TIMESTAMP 会以 UTC 墙钟返回；强制会话 +08 后 NOW()/读出与中国墙钟一致
pool.on('connection', (connection) => {
  connection.query("SET time_zone = '+08:00'", (err) => {
    if (err) console.warn('[DB] SET time_zone +08:00 failed:', err.message || err);
  });
});

// 初始化数据库表
async function ensureColumn(table, column, definition) {
  const dbName = process.env.DB_NAME || 'message_db';
  const [cols] = await pool.execute(
    `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND COLUMN_NAME = ?`,
    [dbName, table, column]
  );
  if (cols.length === 0) {
    await pool.execute(`ALTER TABLE \`${table}\` ADD COLUMN ${definition}`);
    console.log(`✅ 已添加列 ${table}.${column}`);
  }
}

async function initDatabase() {
  try {
    // 用户表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS users (
        id INT AUTO_INCREMENT PRIMARY KEY,
        email VARCHAR(255) UNIQUE NOT NULL,
        password_hash VARCHAR(255) NOT NULL,
        nickname VARCHAR(100),
        avatar_url VARCHAR(500),
        theme_color VARCHAR(50) DEFAULT '#6B46C1' COMMENT '主题颜色',
        chat_background VARCHAR(500) COMMENT '聊天背景图片URL',
        chat_background_opacity FLOAT DEFAULT 0.18 COMMENT '聊天背景透明度(0-1)',
        apns_device_token VARCHAR(255) NULL COMMENT 'iOS APNs 设备令牌',
        harmony_device_token TEXT NULL COMMENT 'HarmonyOS 推送令牌',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX idx_email (email)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    await ensureColumn('users', 'apns_device_token', 'apns_device_token VARCHAR(255) NULL COMMENT \'iOS APNs 设备令牌\'');
    await ensureColumn('users', 'apns_env', "apns_env ENUM('sandbox','production') NULL DEFAULT NULL COMMENT 'APNs 环境'");
    await ensureColumn('users', 'apns_bundle_id', 'apns_bundle_id VARCHAR(255) NULL COMMENT \'上报时的 Bundle ID\'');
    await ensureColumn('users', 'harmony_device_token', 'harmony_device_token TEXT NULL COMMENT \'HarmonyOS 推送令牌\'');
    await ensureColumn('users', 'harmony_device_token', 'harmony_device_token TEXT NULL COMMENT \'HarmonyOS 推送令牌\'');
    await ensureColumn('users', 'wechat_openid', 'wechat_openid VARCHAR(64) NULL COMMENT \'微信 openid\'');
    await ensureColumn('users', 'wechat_unionid', 'wechat_unionid VARCHAR(64) NULL COMMENT \'微信 unionid\'');
    try {
      await pool.execute('CREATE UNIQUE INDEX idx_users_wechat_openid ON users (wechat_openid)');
    } catch (e) {
      if (e.code !== 'ER_DUP_KEYNAME') throw e;
    }

    // 聊天会话表（含群聊 group_id）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS chat_sessions (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        chat_type ENUM('real', 'ai_continue', 'virtual', 'group') NOT NULL DEFAULT 'real',
        target_user_id INT,
        virtual_character_id INT,
        group_id INT,
        title VARCHAR(255),
        last_message_at TIMESTAMP,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id),
        INDEX idx_chat_type (chat_type),
        INDEX idx_group_id (group_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 群表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS \`groups\` (
        id INT AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(128) NOT NULL,
        avatar_url VARCHAR(500),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX idx_created_at (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 群成员表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS group_members (
        group_id INT NOT NULL,
        user_id INT NOT NULL,
        role ENUM('owner', 'admin', 'member') DEFAULT 'member',
        joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (group_id, user_id),
        FOREIGN KEY (group_id) REFERENCES \`groups\`(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 旧库迁移：chat_sessions 补 group 类型与 group_id 列（已存在则跳过）
    try {
      await pool.execute(`
        ALTER TABLE chat_sessions
        MODIFY COLUMN chat_type ENUM('real', 'ai_continue', 'virtual', 'group') NOT NULL DEFAULT 'real'
      `);
    } catch (e) {
      if (e.code !== 'ER_INVALID_USE_OF_NULL') { /* 已包含 group 时忽略 */ }
    }
    try {
      await pool.execute(`ALTER TABLE chat_sessions ADD COLUMN group_id INT NULL AFTER virtual_character_id`);
    } catch (e) {
      if (e.code !== 'ER_DUP_FIELDNAME') throw e;
    }
    try {
      await pool.execute(`ALTER TABLE chat_sessions ADD INDEX idx_group_id (group_id)`);
    } catch (e) {
      if (e.code !== 'ER_DUP_KEYNAME') throw e;
    }

    // 消息表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS messages (
        id INT AUTO_INCREMENT PRIMARY KEY,
        session_id INT NOT NULL,
        sender_id INT NOT NULL,
        receiver_id INT,
        content TEXT NOT NULL,
        message_type ENUM('text', 'image', 'video', 'file', 'audio', 'location', 'sticker') DEFAULT 'text',
        file_url VARCHAR(500),
        thumbnail_url VARCHAR(500),
        file_size INT,
        duration INT COMMENT '视频/音频时长（秒）',
        is_ai_generated BOOLEAN DEFAULT FALSE,
        is_recalled BOOLEAN DEFAULT FALSE COMMENT '是否已撤回',
        reply_to_message_id INT COMMENT '回复的消息ID',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE,
        FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (reply_to_message_id) REFERENCES messages(id) ON DELETE SET NULL,
        INDEX idx_session_id (session_id),
        INDEX idx_created_at (created_at),
        INDEX idx_reply_to (reply_to_message_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    try {
      await pool.execute(
        `ALTER TABLE messages MODIFY COLUMN message_type ENUM('text','image','video','file','audio','location','sticker') DEFAULT 'text'`
      );
    } catch (e) {
      console.warn('[DB] messages.message_type migrate:', e.message || e);
    }
    try {
      await pool.execute(`ALTER TABLE messages ADD FULLTEXT INDEX ft_messages_content (content)`);
    } catch (e) {
      if (e.code !== 'ER_DUP_KEYNAME' && e.code !== 'ER_PARSE_ERROR') {
        console.warn('[DB] messages FULLTEXT migrate:', e.message || e);
      }
    }

    // 表情包
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS sticker_packs (
        id INT AUTO_INCREMENT PRIMARY KEY,
        owner_user_id INT NULL COMMENT 'NULL=系统包',
        name VARCHAR(100) NOT NULL,
        cover_url VARCHAR(500),
        is_system TINYINT(1) NOT NULL DEFAULT 0,
        is_custom TINYINT(1) NOT NULL DEFAULT 0 COMMENT '微信式自定义表情收藏包',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_owner (owner_user_id),
        FOREIGN KEY (owner_user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    await ensureColumn(
      'sticker_packs',
      'is_custom',
      "is_custom TINYINT(1) NOT NULL DEFAULT 0 COMMENT '微信式自定义表情收藏包'"
    );
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS stickers (
        id INT AUTO_INCREMENT PRIMARY KEY,
        pack_id INT NOT NULL,
        image_url VARCHAR(500) NOT NULL,
        thumb_url VARCHAR(500),
        sort_order INT NOT NULL DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_pack (pack_id),
        FOREIGN KEY (pack_id) REFERENCES sticker_packs(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS user_sticker_packs (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        pack_id INT NOT NULL,
        sort_order INT NOT NULL DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uniq_user_pack (user_id, pack_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (pack_id) REFERENCES sticker_packs(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 虚拟角色表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS virtual_characters (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        name VARCHAR(100) NOT NULL,
        avatar_url VARCHAR(500),
        personality TEXT,
        background_story TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 验证码表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS verification_codes (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(255) NOT NULL COMMENT '邮箱或手机号',
        code VARCHAR(10) NOT NULL COMMENT '验证码',
        type ENUM('email', 'sms') NOT NULL DEFAULT 'email' COMMENT '类型：email或sms',
        used TINYINT(1) DEFAULT 0 COMMENT '是否已使用：0未使用，1已使用',
        expires_at TIMESTAMP NOT NULL COMMENT '过期时间',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_identifier_type (identifier, type),
        INDEX idx_expires_at (expires_at),
        INDEX idx_used (used)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 好友关系表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS friendships (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        friend_id INT NOT NULL,
        status ENUM('pending', 'accepted', 'blocked', 'deleted') DEFAULT 'pending' COMMENT 'pending:待确认, accepted:已接受, blocked:已拉黑, deleted:已删除',
        ai_comment_enabled BOOLEAN DEFAULT FALSE COMMENT '是否允许AI评论（朋友圈）',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (friend_id) REFERENCES users(id) ON DELETE CASCADE,
        UNIQUE KEY unique_friendship (user_id, friend_id),
        INDEX idx_user_id (user_id),
        INDEX idx_friend_id (friend_id),
        INDEX idx_status (status)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 朋友圈动态表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS moments (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        content TEXT,
        images TEXT COMMENT 'JSON数组，存储图片URL',
        video_url VARCHAR(500),
        video_thumbnail VARCHAR(500),
        location VARCHAR(255),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id),
        INDEX idx_created_at (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    await ensureColumn(
      'moments',
      'visibility',
      "visibility ENUM('public','friends','private','friends_except') NOT NULL DEFAULT 'friends' COMMENT 'public=所有人 friends=仅好友 private=仅自己 friends_except=好友但排除指定人'"
    );
    try {
      // 兼容旧库：扩展既有 ENUM
      await pool.execute(
        `ALTER TABLE moments
         MODIFY COLUMN visibility ENUM('public','friends','private','friends_except')
         NOT NULL DEFAULT 'friends'
         COMMENT 'public=所有人 friends=仅好友 private=仅自己 friends_except=好友但排除指定人'`
      );
    } catch (e) {
      // 已是新枚举或无关错误时忽略重复定义
      if (e.code !== 'ER_DUP_FIELDNAME') {
        const msg = String(e.message || '');
        if (!msg.includes('friends_except') && e.code !== 'ER_DUP_KEYNAME') {
          // 若列已包含目标枚举值，MySQL 仍可能成功；其余错误继续抛出
          if (!/Duplicate|same/i.test(msg)) {
            console.warn('[DB] moments.visibility enum migrate:', e.message || e);
          }
        }
      }
    }
    try {
      await pool.execute('CREATE INDEX idx_moments_visibility_created ON moments (visibility, created_at)');
    } catch (e) {
      if (e.code !== 'ER_DUP_KEYNAME') throw e;
    }
    try {
      await pool.execute('CREATE INDEX idx_moments_user_visibility_created ON moments (user_id, visibility, created_at)');
    } catch (e) {
      if (e.code !== 'ER_DUP_KEYNAME') throw e;
    }

    // 动态排除可见好友名单（friends_except）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS moment_audience_excludes (
        id INT AUTO_INCREMENT PRIMARY KEY,
        moment_id INT NOT NULL,
        user_id INT NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uniq_moment_exclude (moment_id, user_id),
        INDEX idx_exclude_user (user_id),
        FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 朋友圈点赞表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS moment_likes (
        id INT AUTO_INCREMENT PRIMARY KEY,
        moment_id INT NOT NULL,
        user_id INT NOT NULL,
        is_ai BOOLEAN DEFAULT FALSE COMMENT '是否是AI点赞（已删除好友）',
        ai_friend_id INT COMMENT '如果是AI，关联的好友ID',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        UNIQUE KEY unique_like (moment_id, user_id),
        INDEX idx_moment_id (moment_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 朋友圈评论表
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS moment_comments (
        id INT AUTO_INCREMENT PRIMARY KEY,
        moment_id INT NOT NULL,
        user_id INT NOT NULL,
        content TEXT NOT NULL,
        is_ai BOOLEAN DEFAULT FALSE COMMENT '是否是AI评论（已删除好友）',
        ai_friend_id INT COMMENT '如果是AI，关联的好友ID',
        reply_to_comment_id INT COMMENT '回复的评论ID',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (reply_to_comment_id) REFERENCES moment_comments(id) ON DELETE SET NULL,
        INDEX idx_moment_id (moment_id),
        INDEX idx_created_at (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 用户账号表（多账号支持）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS user_accounts (
        id INT AUTO_INCREMENT PRIMARY KEY,
        device_id VARCHAR(255) NOT NULL COMMENT '设备唯一标识',
        user_id INT NOT NULL,
        account_email VARCHAR(255) NOT NULL,
        last_login_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        INDEX idx_device_id (device_id),
        INDEX idx_user_id (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 用户聊天风格分析表（用于AI续聊）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS user_chat_styles (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL COMMENT '被分析的用户ID',
        analyzed_by_user_id INT NOT NULL COMMENT '分析者用户ID',
        session_id INT COMMENT '关联的会话ID',
        style_analysis TEXT COMMENT '风格分析结果（JSON）',
        tone VARCHAR(50) COMMENT '语气：formal/casual/cute/serious等',
        emotion_tendency VARCHAR(50) COMMENT '情感倾向：positive/negative/neutral',
        common_words TEXT COMMENT '常用词汇（JSON数组）',
        estimated_age INT,
        estimated_gender VARCHAR(20),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (analyzed_by_user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE,
        UNIQUE KEY unique_analysis (user_id, analyzed_by_user_id, session_id),
        INDEX idx_user_id (user_id),
        INDEX idx_analyzed_by (analyzed_by_user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 站内通知表（朋友圈点赞/评论等）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS notifications (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL COMMENT '接收者',
        type ENUM('moment_like', 'moment_comment', 'moment_comment_reply', 'moment_ai_comment', 'new_moment', 'friend_request', 'friend_request_accepted', 'friend_live') NOT NULL,
        actor_id INT NOT NULL COMMENT '触发者（点赞/评论/发动态的人）',
        moment_id INT,
        comment_id INT,
        live_id INT NULL,
        is_read BOOLEAN DEFAULT FALSE,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (actor_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (moment_id) REFERENCES moments(id) ON DELETE CASCADE,
        FOREIGN KEY (comment_id) REFERENCES moment_comments(id) ON DELETE CASCADE,
        INDEX idx_user_id (user_id),
        INDEX idx_is_read (is_read),
        INDEX idx_created_at (created_at)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    try {
      // 兼容旧库：扩展通知类型枚举
      await pool.execute(
        `ALTER TABLE notifications
         MODIFY COLUMN type ENUM('moment_like', 'moment_comment', 'moment_comment_reply', 'moment_ai_comment', 'new_moment', 'friend_request', 'friend_request_accepted', 'friend_live') NOT NULL`
      );
    } catch (e) {
      console.warn('[DB] notifications.type enum migrate:', e.message || e);
    }
    try {
      await pool.execute(`ALTER TABLE notifications ADD COLUMN live_id INT NULL`);
    } catch (e) {
      if (!String(e.message || '').includes('Duplicate')) {
        console.warn('[DB] notifications.live_id migrate:', e.message || e);
      }
    }

    // IAP 交易记录（用于校验幂等与发放 credits）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS iap_transactions (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        transaction_id VARCHAR(64) NOT NULL,
        original_transaction_id VARCHAR(64),
        product_id VARCHAR(255) NOT NULL,
        bundle_id VARCHAR(255),
        environment VARCHAR(32),
        purchase_date_ms BIGINT,
        signed_transaction TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uniq_transaction_id (transaction_id),
        INDEX idx_user_id (user_id),
        INDEX idx_product_id (product_id),
        INDEX idx_created_at (created_at),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // AI 充值额度（credits）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS user_ai_credits (
        user_id INT PRIMARY KEY,
        credits INT NOT NULL DEFAULT 0 COMMENT '剩余可用 AI 次数（付费）',
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // AI 每日免费额度使用计数
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS ai_usage_daily (
        user_id INT NOT NULL,
        day DATE NOT NULL,
        used INT NOT NULL DEFAULT 0 COMMENT '当日已使用的免费次数',
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (user_id, day),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    await pool.execute(`
      CREATE TABLE IF NOT EXISTS payment_orders (
        id INT AUTO_INCREMENT PRIMARY KEY,
        order_no VARCHAR(64) NOT NULL UNIQUE,
        user_id INT NOT NULL,
        channel ENUM('wechat','alipay') NOT NULL,
        platform ENUM('ios','android','h5','harmony') NOT NULL DEFAULT 'ios',
        product_id VARCHAR(64) NOT NULL,
        title VARCHAR(128) NOT NULL,
        amount_cny DECIMAL(10,2) NOT NULL,
        amount_fen INT NOT NULL,
        credits INT NOT NULL,
        status ENUM('pending','paid','failed','closed') NOT NULL DEFAULT 'pending',
        trade_no VARCHAR(128) NULL,
        prepay_id VARCHAR(128) NULL,
        notify_raw TEXT NULL,
        paid_at DATETIME NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        INDEX idx_payment_user (user_id),
        INDEX idx_payment_status (status),
        INDEX idx_payment_trade (trade_no),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    try {
      await pool.execute(`
        ALTER TABLE payment_orders
        MODIFY COLUMN platform ENUM('ios','android','h5','harmony') NOT NULL DEFAULT 'ios'
      `);
    } catch (e) {
      if (e.code !== 'ER_INVALID_USE_OF_NULL') { /* 已包含 harmony 时忽略 */ }
    }

    // 会话已读游标（支持群聊未读；单聊与 is_read 字段并存）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS session_reads (
        user_id INT NOT NULL,
        session_id INT NOT NULL,
        last_read_message_id INT NOT NULL DEFAULT 0,
        last_read_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (user_id, session_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 1 对 1 通话
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS call_sessions (
        id INT AUTO_INCREMENT PRIMARY KEY,
        session_id INT NOT NULL,
        caller_id INT NOT NULL,
        callee_id INT NOT NULL,
        media_type ENUM('audio','video') NOT NULL DEFAULT 'audio',
        channel_name VARCHAR(128) NOT NULL,
        status ENUM('ringing','active','ended','missed','rejected','cancelled') NOT NULL DEFAULT 'ringing',
        started_at TIMESTAMP NULL,
        ended_at TIMESTAMP NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_caller (caller_id),
        INDEX idx_callee (callee_id),
        INDEX idx_status (status),
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE,
        FOREIGN KEY (caller_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (callee_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 直播房间
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS live_rooms (
        id INT AUTO_INCREMENT PRIMARY KEY,
        host_user_id INT NOT NULL,
        title VARCHAR(100) NOT NULL,
        channel_name VARCHAR(128) NOT NULL,
        status ENUM('live','ended') NOT NULL DEFAULT 'live',
        cover_url VARCHAR(500) NULL,
        viewer_count INT NOT NULL DEFAULT 0,
        guest_user_id INT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        ended_at TIMESTAMP NULL,
        INDEX idx_host (host_user_id),
        INDEX idx_status (status),
        FOREIGN KEY (host_user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);
    try {
      await pool.execute(`ALTER TABLE live_rooms ADD COLUMN guest_user_id INT NULL`);
    } catch (e) {
      if (!String(e.message || '').includes('Duplicate')) {
        console.warn('[DB] live_rooms.guest_user_id migrate:', e.message || e);
      }
    }

    await pool.execute(`
      CREATE TABLE IF NOT EXISTS live_comments (
        id INT AUTO_INCREMENT PRIMARY KEY,
        live_id INT NOT NULL,
        user_id INT NOT NULL,
        content VARCHAR(500) NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_live_id (live_id),
        INDEX idx_created_at (created_at),
        FOREIGN KEY (live_id) REFERENCES live_rooms(id) ON DELETE CASCADE,
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 会话偏好（置顶 / 免打扰）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS session_preferences (
        user_id INT NOT NULL,
        session_id INT NOT NULL,
        is_pinned TINYINT(1) NOT NULL DEFAULT 0,
        is_muted TINYINT(1) NOT NULL DEFAULT 0,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (user_id, session_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 举报
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS reports (
        id INT AUTO_INCREMENT PRIMARY KEY,
        reporter_id INT NOT NULL,
        target_type ENUM('user', 'message', 'moment') NOT NULL,
        target_id INT NOT NULL,
        reason TEXT NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_reporter (reporter_id),
        INDEX idx_target (target_type, target_id),
        FOREIGN KEY (reporter_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // AI 角色长期记忆
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS ai_character_memories (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_id INT NOT NULL,
        character_id INT NOT NULL,
        content VARCHAR(500) NOT NULL,
        source_message_id INT NULL,
        importance INT NOT NULL DEFAULT 1,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_user_character (user_id, character_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (character_id) REFERENCES virtual_characters(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // AI 主动问候设置
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS ai_proactive_settings (
        user_id INT NOT NULL,
        character_id INT NOT NULL,
        enabled TINYINT(1) NOT NULL DEFAULT 0,
        morning_enabled TINYINT(1) NOT NULL DEFAULT 1,
        evening_enabled TINYINT(1) NOT NULL DEFAULT 1,
        last_sent_at DATETIME NULL,
        PRIMARY KEY (user_id, character_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (character_id) REFERENCES virtual_characters(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // AI 亲密度（按 user + session）
    await pool.execute(`
      CREATE TABLE IF NOT EXISTS ai_affinity (
        user_id INT NOT NULL,
        session_id INT NOT NULL,
        character_id INT NULL,
        score INT NOT NULL DEFAULT 0,
        level INT NOT NULL DEFAULT 1,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (user_id, session_id),
        INDEX idx_character (character_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // 群公告
    try {
      await pool.execute(`ALTER TABLE \`groups\` ADD COLUMN announcement TEXT NULL`);
    } catch (e) {
      if (e.code !== 'ER_DUP_FIELDNAME') {
        console.warn('[DB] groups.announcement migrate:', e.message || e);
      }
    }

    // 群成员禁言标记
    try {
      await pool.execute(`ALTER TABLE group_members ADD COLUMN is_muted TINYINT(1) NOT NULL DEFAULT 0`);
    } catch (e) {
      if (e.code !== 'ER_DUP_FIELDNAME') {
        console.warn('[DB] group_members.is_muted migrate:', e.message || e);
      }
    }

    console.log('✅ 数据库表初始化完成');
  } catch (error) {
    console.error('❌ 数据库初始化失败:', error);
    throw error;
  }
}

// 测试数据库连接
async function testConnection() {
  try {
    const [rows] = await pool.execute('SELECT 1 as test');
    console.log('✅ 数据库连接成功');
    return true;
  } catch (error) {
    console.error('❌ 数据库连接失败:', error);
    return false;
  }
}

module.exports = {
  pool,
  initDatabase,
  testConnection
};
