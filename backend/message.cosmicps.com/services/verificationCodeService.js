const crypto = require('crypto');
const { pool } = require('../config/database');

/**
 * 验证码服务
 */
class VerificationCodeService {
  /**
   * 生成6位数字验证码
   * @returns {string} - 验证码
   */
  generateCode() {
    return Math.floor(100000 + Math.random() * 900000).toString();
  }

  /**
   * 保存验证码到数据库
   * @param {string} email - 邮箱或手机号
   * @param {string} code - 验证码
   * @param {string} type - 类型：'email' 或 'sms'
   * @param {number} expiresInMinutes - 过期时间（分钟），默认10分钟
   * @returns {Promise<boolean>} - 是否保存成功
   */
  async saveCode(email, code, type = 'email', expiresInMinutes = 10) {
    try {
      const expiresAt = new Date(Date.now() + expiresInMinutes * 60 * 1000);
      
      // 先删除该邮箱/手机号的旧验证码
      await pool.execute(
        'DELETE FROM verification_codes WHERE identifier = ? AND type = ?',
        [email.toLowerCase(), type]
      );

      // 插入新验证码
      await pool.execute(
        'INSERT INTO verification_codes (identifier, code, type, expires_at) VALUES (?, ?, ?, ?)',
        [email.toLowerCase(), code, type, expiresAt]
      );

      return true;
    } catch (error) {
      console.error('[VerificationCode] Save code error:', error);
      return false;
    }
  }

  /**
   * 验证验证码
   * @param {string} email - 邮箱或手机号
   * @param {string} code - 验证码
   * @param {string} type - 类型：'email' 或 'sms'
   * @returns {Promise<boolean>} - 是否验证成功
   */
  async verifyCode(email, code, type = 'email') {
    try {
      const [rows] = await pool.execute(
        'SELECT * FROM verification_codes WHERE identifier = ? AND code = ? AND type = ? AND expires_at > NOW() AND used = 0',
        [email.toLowerCase(), code, type]
      );

      if (rows.length === 0) {
        return false;
      }

      // 标记验证码为已使用
      await pool.execute(
        'UPDATE verification_codes SET used = 1 WHERE id = ?',
        [rows[0].id]
      );

      return true;
    } catch (error) {
      console.error('[VerificationCode] Verify code error:', error);
      return false;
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
