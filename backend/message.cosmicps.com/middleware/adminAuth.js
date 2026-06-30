const jwt = require('jsonwebtoken');

/**
 * 管理后台认证：接受以下两种方式之一
 * 1. Authorization: Bearer <ADMIN_SECRET>
 * 2. Authorization: Bearer <JWT>（邮箱+验证码登录后签发的 JWT，payload 含 admin: true）
 */
function adminAuth(req, res, next) {
  const authHeader = req.headers.authorization;
  const token = authHeader && authHeader.startsWith('Bearer ') ? authHeader.slice(7) : (req.query.admin_secret || '');
  if (!token) {
    return res.status(401).json({ error: '未授权' });
  }

  const secret = process.env.ADMIN_SECRET;
  if (secret && token === secret) {
    return next();
  }

  const jwtSecret = process.env.JWT_SECRET || 'your-secret-key';
  try {
    const decoded = jwt.verify(token, jwtSecret);
    if (decoded && decoded.admin === true) {
      return next();
    }
  } catch (_) {
    // 非有效 JWT 或过期
  }
  return res.status(401).json({ error: '未授权' });
}

module.exports = { adminAuth };
