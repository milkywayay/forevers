const { pool } = require('../config/database');

/**
 * 验证码服务
 */
class VerificationCodeService {
  normalizeIdentifier(identifier) {
    return String(identifier || '').trim().toLowerCase();
  }

  /**
   * 生成6位数字验证码
   * @returns {string} - 验证码
   */
  generateCode() {
    return Math.floor(100000 + Math.random() * 900000).toString();
  }

  /**
   * 保存验证码到数据库（过期时间用 MySQL NOW()，避免 Node/DB 时区偏差）
   * @param {string} email - 邮箱或手机号
   * @param {string} code - 验证码
   * @param {string} type - 类型：'email' 或 'sms'
   * @param {number} expiresInMinutes - 过期时间（分钟），默认10分钟
   * @returns {Promise<boolean>} - 是否保存成功
   */
  async saveCode(email, code, type = 'email', expiresInMinutes = 10) {
    try {
      const identifier = this.normalizeIdentifier(email);
      const minutes = Math.max(1, Number(expiresInMinutes) || 10);

      // 先删除该邮箱/手机号的旧验证码
      await pool.execute(
        'DELETE FROM verification_codes WHERE identifier = ? AND type = ?',
        [identifier, type]
      );

      // 用数据库墙钟计算过期，避免 JS Date 与 TIMESTAMP 时区错位导致“刚发送就过期”
      await pool.execute(
        `INSERT INTO verification_codes (identifier, code, type, expires_at)
         VALUES (?, ?, ?, DATE_ADD(NOW(), INTERVAL ? MINUTE))`,
        [identifier, String(code).trim(), type, minutes]
      );

      return true;
    } catch (error) {
      console.error('[VerificationCode] Save code error:', error);
      return false;
    }
  }

  /**
   * @returns {Promise<{ok: boolean, reason?: string}>}
   * reason: missing | mismatch | expired | used
   */
  async verifyCodeDetailed(email, code, type = 'email') {
    try {
      const identifier = this.normalizeIdentifier(email);
      const normalizedCode = String(code || '').trim();
      if (!identifier || !normalizedCode) {
        return { ok: false, reason: 'missing' };
      }

      const [rows] = await pool.execute(
        `SELECT id, code, used,
                expires_at,
                (expires_at > NOW()) AS not_expired,
                TIMESTAMPDIFF(SECOND, NOW(), expires_at) AS secs_left
         FROM verification_codes
         WHERE identifier = ? AND type = ?
         ORDER BY id DESC
         LIMIT 1`,
        [identifier, type]
      );

      if (!rows.length) {
        console.warn('[VerificationCode] no code row', { identifier, type });
        return { ok: false, reason: 'missing' };
      }

      const row = rows[0];
      const notExpired = row.not_expired === 1 || row.not_expired === true || Number(row.secs_left) > 0;
      if (Number(row.used) === 1) {
        console.warn('[VerificationCode] already used', { identifier, id: row.id });
        return { ok: false, reason: 'used' };
      }
      if (!notExpired) {
        console.warn('[VerificationCode] expired', {
          identifier,
          id: row.id,
          secs_left: row.secs_left,
          expires_at: row.expires_at,
        });
        return { ok: false, reason: 'expired' };
      }
      if (String(row.code) !== normalizedCode) {
        console.warn('[VerificationCode] mismatch', {
          identifier,
          id: row.id,
          expect: row.code,
          got: normalizedCode,
        });
        return { ok: false, reason: 'mismatch' };
      }

      await pool.execute(
        'UPDATE verification_codes SET used = 1 WHERE id = ? AND used = 0',
        [row.id]
      );

      return { ok: true };
    } catch (error) {
      console.error('[VerificationCode] Verify code error:', error);
      return { ok: false, reason: 'missing' };
    }
  }

  /**
   * 验证验证码
   * @returns {Promise<boolean>}
   */
  async verifyCode(email, code, type = 'email') {
    const result = await this.verifyCodeDetailed(email, code, type);
    return result.ok;
  }

  verifyFailureMessage(reason, lang = 'zh') {
    const en = String(lang || '').toLowerCase().startsWith('en');
    switch (reason) {
      case 'expired':
        return en
          ? 'Verification code expired. Please request a new one.'
          : '验证码已过期，请重新获取';
      case 'used':
        return en
          ? 'Verification code already used. Please request a new one.'
          : '验证码已使用，请重新获取';
      case 'mismatch':
        return en
          ? 'Incorrect verification code. Please use the latest email.'
          : '验证码不正确，请填写最新一封邮件中的验证码';
      default:
        return en
          ? 'Verification code invalid or expired. Please request a new one.'
          : '验证码错误或已过期，请重新获取';
    }
  }

  /**
   * 清理过期验证码
   */
  async cleanExpiredCodes() {
    try {
      await pool.execute(
        'DELETE FROM verification_codes WHERE expires_at < NOW() OR used = 1'
      );
    } catch (error) {
      console.error('[VerificationCode] Clean expired codes error:', error);
    }
  }
}

module.exports = new VerificationCodeService();
