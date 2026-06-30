const jwt = require('jsonwebtoken');
const { pool } = require('../config/database');

// 验证JWT token
const authenticate = async (req, res, next) => {
  try {
    const authHeader = req.headers.authorization;
    
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      if (req.path === '/device-token') console.log('[Auth] PUT /device-token 认证失败: 未提供 Authorization 头');
      return res.status(401).json({ error: '未提供认证令牌' });
    }

    const token = authHeader.substring(7);
    const decoded = jwt.verify(token, process.env.JWT_SECRET || 'your-secret-key');

    // 验证用户是否存在
    const [users] = await pool.execute(
      'SELECT id, email, nickname, avatar_url FROM users WHERE id = ?',
      [decoded.userId]
    );

    if (users.length === 0) {
      if (req.path === '/device-token') console.log('[Auth] PUT /device-token 认证失败: 用户不存在, userId=', decoded.userId);
      return res.status(401).json({ error: '用户不存在' });
    }

    req.user = users[0];
    next();
  } catch (error) {
    if (req.path === '/device-token') {
      if (error.name === 'JsonWebTokenError') console.log('[Auth] PUT /device-token 认证失败: 无效的 JWT');
      else if (error.name === 'TokenExpiredError') console.log('[Auth] PUT /device-token 认证失败: JWT 已过期');
      else console.log('[Auth] PUT /device-token 认证失败:', error.message);
    }
    if (error.name === 'JsonWebTokenError') {
      return res.status(401).json({ error: '无效的认证令牌' });
    }
    if (error.name === 'TokenExpiredError') {
      return res.status(401).json({ error: '认证令牌已过期' });
    }
    return res.status(500).json({ error: '认证失败' });
  }
};

module.exports = { authenticate };
