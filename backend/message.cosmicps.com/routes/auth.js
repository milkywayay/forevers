const express = require('express');
const router = express.Router();
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const validator = require('validator');
const { pool } = require('../config/database');
const { ensureDefaultVirtualCharacters } = require('../utils/defaultVirtualCharacters');
const rateLimit = require('express-rate-limit');
const notifyService = require('../services/notifyService');
const verificationCodeService = require('../services/verificationCodeService');
const wechatAuth = require('../services/wechatAuth');

// 限流说明：
// - 之前 15min/5 次过于严格，会导致 App 自动 verify / 多次点击登录直接被 429
// - 这里拆分为 login / verify / register 的不同策略，并按 “IP + email” 更精细化
function normalizeEmailForRateLimit(req) {
  const email = (req.body?.email ?? req.query?.email ?? '').toString().trim().toLowerCase();
  return email || 'unknown';
}

/** 优先 body.lang，其次 Accept-Language */
function resolveRequestLang(req) {
  const bodyLang = (req.body?.lang ?? req.query?.lang ?? '').toString().trim();
  if (bodyLang) return bodyLang;
  return (req.get('Accept-Language') || '').toString();
}

// 登录限流：每分钟 10 次（按 IP+email）
const loginLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 10,
  standardHeaders: true,
  legacyHeaders: false,
  message: '请求过于频繁，请稍后再试',
  keyGenerator: (req) => `${req.ip}|login|${normalizeEmailForRateLimit(req)}`
});

// Token 校验限流：每分钟 120 次（按 IP）
// 说明：App 可能在启动/切换前后台频繁调用 verify，这里放宽避免误伤
const verifyLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 120,
  standardHeaders: true,
  legacyHeaders: false,
  message: '请求过于频繁，请稍后再试',
  keyGenerator: (req) => `${req.ip}|verify`
});

// 注册限流：每 15 分钟 5 次（按 IP+email）
const registerLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 5,
  standardHeaders: true,
  legacyHeaders: false,
  message: '请求过于频繁，请稍后再试',
  keyGenerator: (req) => `${req.ip}|register|${normalizeEmailForRateLimit(req)}`
});

// 发送验证码限流（更严格）
const codeLimiter = rateLimit({
  windowMs: 60 * 1000, // 1分钟
  max: 1, // 1分钟内最多1次
  standardHeaders: true,
  legacyHeaders: false,
  message: '发送验证码过于频繁，请稍后再试'
});

// 仅校验验证码限流（供浮生寰代等调用）
const verifyCodeLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 20,
  standardHeaders: true,
  legacyHeaders: false,
  message: '请求过于频繁，请稍后再试',
  keyGenerator: (req) => `${req.ip}|verify-code|${normalizeEmailForRateLimit(req)}`
});

// 配置诊断接口（用于检查配置状态）
router.get('/config-check', (req, res) => {
  const config = {
    email: {
      enabled: process.env.EMAIL_ENABLED === 'true',
      host: process.env.EMAIL_HOST || null,
      port: process.env.EMAIL_PORT || null,
      user: process.env.EMAIL_USER ? '已设置' : null,
      pass: process.env.EMAIL_PASS ? '已设置' : null,
      from: process.env.EMAIL_FROM || null,
      subject: process.env.EMAIL_SUBJECT_REGISTER || null,
      transporterInitialized: notifyService.mailTransporter ? true : false
    },
    sms: {
      enabled: process.env.SMS_ENABLED === 'true',
      secretId: process.env.SMS_SECRET_ID ? '已设置' : null,
      secretKey: process.env.SMS_SECRET_KEY ? '已设置' : null,
      sdkAppId: process.env.SMS_SDK_APP_ID || null,
      signName: process.env.SMS_SIGN_NAME || null,
      templateId: process.env.SMS_TEMPLATE_ID_REGISTER || null,
      region: process.env.SMS_REGION || null,
      clientInitialized: notifyService.smsClient ? true : false
    }
  };

  // 检查邮件配置完整性
  const emailConfigComplete = config.email.enabled && 
    config.email.host && 
    config.email.port && 
    config.email.user && 
    config.email.pass;

  // 检查短信配置完整性
  const smsConfigComplete = config.sms.enabled && 
    config.sms.secretId && 
    config.sms.secretKey && 
    config.sms.sdkAppId && 
    config.sms.signName && 
    config.sms.templateId;

  res.json({
    email: {
      ...config.email,
      configComplete: emailConfigComplete,
      transporterInitialized: config.email.transporterInitialized,
      ready: emailConfigComplete && config.email.transporterInitialized
    },
    sms: {
      ...config.sms,
      configComplete: smsConfigComplete,
      clientInitialized: config.sms.clientInitialized,
      ready: smsConfigComplete && config.sms.clientInitialized
    },
    summary: {
      emailReady: emailConfigComplete && config.email.transporterInitialized,
      smsReady: smsConfigComplete && config.sms.clientInitialized,
      canSendEmail: emailConfigComplete && config.email.transporterInitialized,
      canSendSms: smsConfigComplete && config.sms.clientInitialized
    }
  });
});

// 发送验证码
router.post('/send-code', codeLimiter, async (req, res) => {
  try {
    const { email, phone, type = 'email' } = req.body;
    const lang = resolveRequestLang(req);

    // 打印配置信息（用于调试）
    console.log('========== 验证码发送配置检查 ==========');
    console.log('请求类型:', type);
    console.log('邮箱:', email);
    console.log('手机号:', phone);
    
    // 检查邮件配置
    console.log('\n--- 邮件配置 ---');
    console.log('EMAIL_ENABLED:', process.env.EMAIL_ENABLED, '(需要设置为 "true")');
    console.log('EMAIL_HOST:', process.env.EMAIL_HOST || '未设置');
    console.log('EMAIL_PORT:', process.env.EMAIL_PORT || '未设置');
    console.log('EMAIL_USER:', process.env.EMAIL_USER ? '已设置 (' + process.env.EMAIL_USER + ')' : '未设置 ❌');
    console.log('EMAIL_PASS:', process.env.EMAIL_PASS ? '已设置' : '未设置 ❌');
    console.log('EMAIL_FROM:', process.env.EMAIL_FROM || '未设置');
    console.log('EMAIL_SUBJECT_REGISTER:', process.env.EMAIL_SUBJECT_REGISTER || '未设置');
    
    // 检查短信配置
    console.log('\n--- 短信配置 ---');
    console.log('SMS_ENABLED:', process.env.SMS_ENABLED, '(需要设置为 "true")');
    console.log('SMS_SECRET_ID:', process.env.SMS_SECRET_ID ? '已设置' : '未设置 ❌');
    console.log('SMS_SECRET_KEY:', process.env.SMS_SECRET_KEY ? '已设置' : '未设置 ❌');
    console.log('SMS_SDK_APP_ID:', process.env.SMS_SDK_APP_ID || '未设置 ❌');
    console.log('SMS_SIGN_NAME:', process.env.SMS_SIGN_NAME || '未设置 ❌');
    console.log('SMS_TEMPLATE_ID_REGISTER:', process.env.SMS_TEMPLATE_ID_REGISTER || '未设置 ❌');
    console.log('SMS_REGION:', process.env.SMS_REGION || '未设置');
    
    console.log('========================================\n');

    // 验证输入
    if (type === 'email') {
      if (!email) {
        return res.status(400).json({ error: '邮箱不能为空' });
      }
      if (!validator.isEmail(email)) {
        return res.status(400).json({ error: '邮箱格式不正确' });
      }
    } else if (type === 'sms') {
      if (!phone) {
        return res.status(400).json({ error: '手机号不能为空' });
      }
      // 简单的手机号验证（11位数字）
      if (!/^1[3-9]\d{9}$/.test(phone)) {
        return res.status(400).json({ error: '手机号格式不正确' });
      }
    } else {
      return res.status(400).json({ error: '类型参数错误，必须是email或sms' });
    }

    // 生成并发送验证码
    const code = verificationCodeService.generateCode();
    console.log('生成的验证码:', code);

    let sent = false;
    if (type === 'email') {
      const normalizedEmail = String(email).trim().toLowerCase();
      console.log('\n开始发送邮件验证码...');
      const saved = await verificationCodeService.saveCode(normalizedEmail, code, type, 10);
      if (!saved) {
        console.error('验证码保存失败');
        return res.status(500).json({ error: '验证码保存失败，请稍后重试' });
      }
      console.log('验证码已保存到数据库');
      sent = await notifyService.sendRegisterEmailCode(normalizedEmail, code, lang);
      console.log('邮件发送结果:', sent ? '✅ 成功' : '❌ 失败');
    } else {
      const normalizedPhone = String(phone).trim();
      console.log('\n开始发送短信验证码...');
      const saved = await verificationCodeService.saveCode(normalizedPhone, code, type, 10);
      if (!saved) {
        console.error('验证码保存失败');
        return res.status(500).json({ error: '验证码保存失败，请稍后重试' });
      }
      console.log('验证码已保存到数据库');
      sent = await notifyService.sendRegisterSmsCode(normalizedPhone, code);
      console.log('短信发送结果:', sent ? '✅ 成功' : '❌ 失败');
    }

    if (!sent) {
      console.error('\n❌ 验证码发送失败');
      console.error('请检查服务器日志中的配置信息，确保所有必要的环境变量都已正确设置');
      return res.status(500).json({ error: '验证码发送失败，请检查配置。请查看服务器日志了解详情。' });
    }

    res.json({
      message: '验证码已发送',
      type,
      // 开发环境可以返回验证码，生产环境应该注释掉
      ...(process.env.NODE_ENV !== 'production' && { code })
    });
  } catch (error) {
    console.error('发送验证码错误:', error);
    res.status(500).json({ error: '发送验证码失败，请稍后重试' });
  }
});

// 仅校验验证码（供浮生寰代等外部服务调用，校验成功会标记为已使用）
router.post('/verify-code', verifyCodeLimiter, async (req, res) => {
  try {
    const { email, code } = req.body;
    if (!email || !code) {
      return res.status(400).json({ valid: false, error: '邮箱和验证码不能为空' });
    }
    if (!validator.isEmail(email)) {
      return res.status(400).json({ valid: false, error: '邮箱格式不正确' });
    }
    const normalizedEmail = email.trim().toLowerCase();
    const result = await verificationCodeService.verifyCodeDetailed(
      normalizedEmail,
      String(code).trim(),
      'email'
    );
    if (!result.ok) {
      return res.status(400).json({
        valid: false,
        error: verificationCodeService.verifyFailureMessage(result.reason, resolveRequestLang(req)),
      });
    }
    res.json({ valid: true });
  } catch (error) {
    console.error('校验验证码错误:', error);
    res.status(500).json({ valid: false, error: '校验失败，请稍后重试' });
  }
});

// 注册
router.post('/register', registerLimiter, async (req, res) => {
  try {
    const { email, password, nickname, code, phone, verifyType = 'email' } = req.body;

    // 验证输入
    if (!email || !password) {
      return res.status(400).json({ error: '邮箱和密码不能为空' });
    }

    if (!validator.isEmail(email)) {
      return res.status(400).json({ error: '邮箱格式不正确' });
    }

    if (password.length < 6) {
      return res.status(400).json({ error: '密码长度至少6位' });
    }

    // 注册验证码：默认必须校验（防批量注册/撞库）。
    // 仅当显式设置 ALLOW_REGISTER_WITHOUT_CODE=true 时允许不传验证码（仅限本地/自动化，切勿用于生产）。
    const allowRegisterWithoutCode = process.env.ALLOW_REGISTER_WITHOUT_CODE === 'true';
    const normalizedEmail = email.trim().toLowerCase();
    if (!allowRegisterWithoutCode) {
      if (!code || String(code).trim().length < 6) {
        return res.status(400).json({ error: '请填写邮箱收到的 6 位验证码' });
      }
      const useSms = verifyType === 'sms' && phone;
      const identifier = useSms ? String(phone).trim() : normalizedEmail;
      const vType = useSms ? 'sms' : 'email';
      const result = await verificationCodeService.verifyCodeDetailed(identifier, String(code).trim(), vType);
      if (!result.ok) {
        return res.status(400).json({
          error: verificationCodeService.verifyFailureMessage(result.reason, resolveRequestLang(req)),
        });
      }
    } else if (code && String(code).trim().length > 0) {
      const useSms = verifyType === 'sms' && phone;
      const identifier = useSms ? String(phone).trim() : normalizedEmail;
      const vType = useSms ? 'sms' : 'email';
      const result = await verificationCodeService.verifyCodeDetailed(identifier, String(code).trim(), vType);
      if (!result.ok) {
        return res.status(400).json({
          error: verificationCodeService.verifyFailureMessage(result.reason, resolveRequestLang(req)),
        });
      }
    }

    // 检查邮箱是否已存在
    const [existingUsers] = await pool.execute(
      'SELECT id FROM users WHERE email = ?',
      [normalizedEmail]
    );

    if (existingUsers.length > 0) {
      return res.status(409).json({ error: '该邮箱已被注册' });
    }

    // 加密密码
    const passwordHash = await bcrypt.hash(password, 10);

    // 创建用户
    const [result] = await pool.execute(
      'INSERT INTO users (email, password_hash, nickname) VALUES (?, ?, ?)',
      [normalizedEmail, passwordHash, nickname || email.split('@')[0]]
    );

    // 新用户发放默认推荐 AI
    try {
      await ensureDefaultVirtualCharacters(result.insertId);
    } catch (e) {
      console.warn('[Auth] 发放默认 AI 角色失败（不影响注册）:', e.message);
    }

    // 生成JWT token
    const token = jwt.sign(
      { userId: result.insertId },
      process.env.JWT_SECRET || 'your-secret-key',
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    res.status(201).json({
      message: '注册成功',
      token,
      user: {
        id: result.insertId,
        email: normalizedEmail,
        nickname: nickname || email.split('@')[0],
        avatar_url: null,
        created_at: null
      }
    });
  } catch (error) {
    console.error('注册错误:', error);
    res.status(500).json({ error: '注册失败，请稍后重试' });
  }
});

// 登录
router.post('/login', loginLimiter, async (req, res) => {
  try {
    const { email, password } = req.body;

    console.log('🔐 [Auth] ========== 收到登录请求 ==========');
    console.log('🔐 [Auth] 时间:', new Date().toISOString());
    console.log('🔐 [Auth] 邮箱:', email);
    console.log('🔐 [Auth] 密码长度:', password ? password.length : 0);

    // 验证输入
    if (!email || !password) {
      console.log('🔐 [Auth] ❌ 邮箱或密码为空');
      return res.status(400).json({ error: '邮箱和密码不能为空' });
    }

    const normalizedEmail = email.toLowerCase();
    console.log('🔐 [Auth] 规范化邮箱:', normalizedEmail);

    // 查找用户（含主题/背景，避免登录后资料残缺）
    const [users] = await pool.execute(
      `SELECT id, email, password_hash, nickname, avatar_url,
              theme_color, chat_background, chat_background_opacity, created_at
       FROM users WHERE email = ?`,
      [normalizedEmail]
    );

    console.log('🔐 [Auth] 查询结果:', users.length > 0 ? '找到用户' : '未找到用户');
    
    if (users.length === 0) {
      console.log('🔐 [Auth] ❌ 用户不存在');
      return res.status(401).json({ error: '邮箱或密码错误' });
    }

    const user = users[0];
    console.log('🔐 [Auth] 用户ID:', user.id);
    console.log('🔐 [Auth] 用户昵称:', user.nickname);
    console.log('🔐 [Auth] 密码哈希长度:', user.password_hash ? user.password_hash.length : 0);
    console.log('🔐 [Auth] 密码哈希前10个字符:', user.password_hash ? user.password_hash.substring(0, 10) : 'null');

    // 验证密码
    console.log('🔐 [Auth] 开始验证密码...');
    const isPasswordValid = await bcrypt.compare(password, user.password_hash);
    console.log('🔐 [Auth] 密码验证结果:', isPasswordValid ? '✅ 正确' : '❌ 错误');

    if (!isPasswordValid) {
      console.log('🔐 [Auth] ❌ 密码验证失败');
      return res.status(401).json({ error: '邮箱或密码错误' });
    }
    
    console.log('🔐 [Auth] ✅ 密码验证成功');

    // 生成JWT token
    const token = jwt.sign(
      { userId: user.id },
      process.env.JWT_SECRET || 'your-secret-key',
      { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
    );

    // 如果avatar_url是相对路径，转换为完整URL
    let avatarUrl = user.avatar_url;
    if (avatarUrl && avatarUrl.startsWith('/')) {
      const protocol = req.protocol;
      const host = req.get('host');
      avatarUrl = `${protocol}://${host}${avatarUrl}`;
    }

    console.log('🔐 [Auth] ✅ 登录成功，生成Token');
    console.log('🔐 [Auth] ==========================================');
    
    res.json({
      message: '登录成功',
      token,
      user: {
        id: user.id,
        email: user.email,
        nickname: user.nickname,
        avatar_url: avatarUrl
      }
    });
  } catch (error) {
    console.error('🔐 [Auth] ❌ 登录错误:', error);
    console.error('🔐 [Auth] 错误详情:', error.message);
    console.error('🔐 [Auth] 错误堆栈:', error.stack);
    res.status(500).json({ error: '登录失败，请稍后重试' });
  }
});

// 发送重置密码验证码
router.post('/forgot-password/send-code', codeLimiter, async (req, res) => {
  try {
    const { email } = req.body;
    const lang = resolveRequestLang(req);

    if (!email) {
      return res.status(400).json({ error: '邮箱不能为空' });
    }

    if (!validator.isEmail(email)) {
      return res.status(400).json({ error: '邮箱格式不正确' });
    }

    // 检查用户是否存在
    const normalizedEmail = String(email).trim().toLowerCase();
    const [users] = await pool.execute(
      'SELECT id FROM users WHERE email = ?',
      [normalizedEmail]
    );

    if (users.length === 0) {
      // 为了安全，不透露用户是否存在，统一返回成功
      return res.json({ message: '如果该邮箱已注册，验证码已发送' });
    }

    // 生成验证码
    const code = verificationCodeService.generateCode();
    console.log('🔐 [ForgotPassword] 生成的验证码:', code);

    // 保存验证码（使用 'reset_password' 类型以区分注册验证码）
    const saved = await verificationCodeService.saveCode(normalizedEmail, code, 'email', 10);
    if (!saved) {
      console.error('🔐 [ForgotPassword] ❌ 验证码保存失败');
      return res.status(500).json({ error: '验证码保存失败，请稍后重试' });
    }

    // 发送验证码
    console.log('🔐 [ForgotPassword] 开始发送邮件验证码...');
    const sent = await notifyService.sendResetPasswordEmailCode(normalizedEmail, code, lang);
    console.log('🔐 [ForgotPassword] 邮件发送结果:', sent ? '✅ 成功' : '❌ 失败');

    if (!sent) {
      return res.status(500).json({ error: '验证码发送失败，请检查配置' });
    }

    res.json({
      message: '验证码已发送',
      // 开发环境可以返回验证码
      ...(process.env.NODE_ENV !== 'production' && { code })
    });
  } catch (error) {
    console.error('🔐 [ForgotPassword] ❌ 发送验证码错误:', error);
    res.status(500).json({ error: '发送验证码失败，请稍后重试' });
  }
});

// 重置密码
router.post('/forgot-password/reset', async (req, res) => {
  try {
    const { email, code, newPassword } = req.body;

    if (!email || !code || !newPassword) {
      return res.status(400).json({ error: '邮箱、验证码和新密码不能为空' });
    }

    if (!validator.isEmail(email)) {
      return res.status(400).json({ error: '邮箱格式不正确' });
    }

    if (newPassword.length < 6) {
      return res.status(400).json({ error: '密码长度至少6位' });
    }

    const normalizedEmail = String(email).trim().toLowerCase();

    // 验证验证码
    const result = await verificationCodeService.verifyCodeDetailed(normalizedEmail, code, 'email');
    if (!result.ok) {
      return res.status(400).json({
        error: verificationCodeService.verifyFailureMessage(result.reason, resolveRequestLang(req)),
      });
    }

    // 检查用户是否存在
    const [users] = await pool.execute(
      'SELECT id FROM users WHERE email = ?',
      [normalizedEmail]
    );

    if (users.length === 0) {
      return res.status(404).json({ error: '用户不存在' });
    }

    // 加密新密码
    const passwordHash = await bcrypt.hash(newPassword, 10);

    // 更新密码
    await pool.execute(
      'UPDATE users SET password_hash = ? WHERE email = ?',
      [passwordHash, normalizedEmail]
    );

    // 删除已使用的验证码
    await pool.execute(
      'DELETE FROM verification_codes WHERE identifier = ? AND type = ?',
      [normalizedEmail, 'email']
    );

    console.log('🔐 [ForgotPassword] ✅ 密码重置成功:', normalizedEmail);

    res.json({ message: '密码重置成功，请使用新密码登录' });
  } catch (error) {
    console.error('🔐 [ForgotPassword] ❌ 重置密码错误:', error);
    res.status(500).json({ error: '重置密码失败，请稍后重试' });
  }
});

// 验证token
router.get('/verify', verifyLimiter, async (req, res) => {
  try {
    const authHeader = req.headers.authorization;
    
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ error: '未提供认证令牌' });
    }

    const token = authHeader.substring(7);
    const decoded = jwt.verify(token, process.env.JWT_SECRET || 'your-secret-key');

    const [users] = await pool.execute(
      `SELECT id, email, nickname, avatar_url,
              theme_color, chat_background, chat_background_opacity, created_at
       FROM users WHERE id = ?`,
      [decoded.userId]
    );

    if (users.length === 0) {
      return res.status(401).json({ error: '用户不存在' });
    }

    const user = users[0];
    user.avatar_url = resolveAvatarUrl(req, user.avatar_url);
    if (user.chat_background) {
      user.chat_background = resolveAvatarUrl(req, user.chat_background);
    }
    if (user.chat_background_opacity != null) {
      user.chat_background_opacity = Number(user.chat_background_opacity);
    }

    res.json({
      valid: true,
      user
    });
  } catch (error) {
    res.status(401).json({ error: '无效的认证令牌' });
  }
});

function issueAuthToken(userId) {
  return jwt.sign(
    { userId },
    process.env.JWT_SECRET || 'your-secret-key',
    { expiresIn: process.env.JWT_EXPIRES_IN || '7d' }
  );
}

function resolveAvatarUrl(req, avatarUrl) {
  if (avatarUrl && avatarUrl.startsWith('/')) {
    return `${req.protocol}://${req.get('host')}${avatarUrl}`;
  }
  return avatarUrl;
}

function buildAuthUserPayload(user, req) {
  return {
    id: user.id,
    email: user.email,
    nickname: user.nickname,
    avatar_url: resolveAvatarUrl(req, user.avatar_url),
    theme_color: user.theme_color || '#07C160',
    chat_background: user.chat_background
      ? resolveAvatarUrl(req, user.chat_background)
      : (user.chat_background ?? null),
    chat_background_opacity:
      user.chat_background_opacity != null ? Number(user.chat_background_opacity) : 0.18,
    created_at: user.created_at || null,
  };
}

// 微信登录配置（客户端用于判断是否展示按钮）
router.get('/wechat/config', (req, res) => {
  res.json({
    enabled: wechatAuth.isConfigured(),
    app_id: wechatAuth.appId() || null
  });
});

// 微信 OAuth 登录：客户端用 code 换 JWT
router.post('/wechat', loginLimiter, async (req, res) => {
  try {
    const { code } = req.body || {};
    if (!code || typeof code !== 'string') {
      return res.status(400).json({ error: '缺少微信授权码' });
    }
    if (!wechatAuth.isConfigured()) {
      return res.status(503).json({ error: '微信登录未配置，请联系管理员' });
    }

    const tokenData = await wechatAuth.exchangeCode(code);
    const { openid, unionid, access_token: wxAccessToken } = tokenData;

    let wxProfile = null;
    try {
      wxProfile = await wechatAuth.fetchUserInfo(wxAccessToken, openid);
    } catch (profileErr) {
      console.warn('[Auth] 微信用户信息获取失败，将使用默认昵称:', profileErr.message);
    }

    let user = null;
    const [byOpenid] = await pool.execute(
      'SELECT id, email, nickname, avatar_url, theme_color, chat_background, chat_background_opacity, created_at FROM users WHERE wechat_openid = ?',
      [openid]
    );
    if (byOpenid.length > 0) {
      user = byOpenid[0];
    } else if (unionid) {
      const [byUnionid] = await pool.execute(
        'SELECT id, email, nickname, avatar_url, theme_color, chat_background, chat_background_opacity, created_at FROM users WHERE wechat_unionid = ?',
        [unionid]
      );
      if (byUnionid.length > 0) {
        user = byUnionid[0];
        await pool.execute(
          'UPDATE users SET wechat_openid = ?, wechat_unionid = COALESCE(wechat_unionid, ?) WHERE id = ?',
          [openid, unionid, user.id]
        );
      }
    }

    const nickname = wxProfile?.nickname || `微信用户${String(openid).slice(-6)}`;
    const avatarUrl = wxProfile?.headimgurl || null;

    if (!user) {
      const email = `wx_${openid}@wechat.local`;
      const passwordHash = await bcrypt.hash(crypto.randomBytes(32).toString('hex'), 10);
      const [result] = await pool.execute(
        `INSERT INTO users (email, password_hash, nickname, avatar_url, theme_color, wechat_openid, wechat_unionid)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [email, passwordHash, nickname, avatarUrl, '#07C160', openid, unionid || null]
      );
      user = {
        id: result.insertId,
        email,
        nickname,
        avatar_url: avatarUrl,
        theme_color: '#07C160'
      };
      try {
        await ensureDefaultVirtualCharacters(result.insertId);
      } catch (e) {
        console.warn('[Auth] 微信新用户发放默认 AI 失败:', e.message);
      }
    } else {
      const updates = [];
      const params = [];
      if (wxProfile?.nickname && (!user.nickname || user.nickname.startsWith('微信用户'))) {
        updates.push('nickname = ?');
        params.push(wxProfile.nickname);
        user.nickname = wxProfile.nickname;
      }
      if (avatarUrl && !user.avatar_url) {
        updates.push('avatar_url = ?');
        params.push(avatarUrl);
        user.avatar_url = avatarUrl;
      }
      if (unionid) {
        updates.push('wechat_unionid = COALESCE(wechat_unionid, ?)');
        params.push(unionid);
      }
      if (updates.length > 0) {
        params.push(user.id);
        await pool.execute(`UPDATE users SET ${updates.join(', ')} WHERE id = ?`, params);
      }
    }

    const token = issueAuthToken(user.id);
    res.json({
      message: '微信登录成功',
      token,
      user: buildAuthUserPayload(user, req)
    });
  } catch (error) {
    console.error('[Auth] 微信登录失败:', error);
    const status = error.status || 500;
    res.status(status).json({ error: error.message || '微信登录失败，请稍后重试' });
  }
});

module.exports = router;
