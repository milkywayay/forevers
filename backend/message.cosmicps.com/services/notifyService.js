const nodemailer = require('nodemailer');
const tencentcloud = require('tencentcloud-sdk-nodejs');

/**
 * 通知服务 - 支持邮件和短信验证码发送
 */
class NotifyService {
  constructor() {
    // 邮件配置
    // 支持多种格式：'true', true, '1', 1
    const emailEnabled = process.env.EMAIL_ENABLED;
    this.emailEnabled = emailEnabled === 'true' || emailEnabled === true || emailEnabled === '1' || emailEnabled === 1;
    this.emailFrom = process.env.EMAIL_FROM || '';
    this.emailFromName = process.env.EMAIL_FROM_NAME || '浮生寰语';
    this.emailHost = process.env.EMAIL_HOST || 'smtp.qq.com';
    this.emailPort = parseInt(process.env.EMAIL_PORT || '587');
    this.emailUser = process.env.EMAIL_USER || '';
    this.emailPass = process.env.EMAIL_PASS || '';
    this.emailSubjectRegister = process.env.EMAIL_SUBJECT_REGISTER || '浮生系列验证码';
    this.emailSubjectResetPassword = process.env.EMAIL_SUBJECT_RESET_PASSWORD || '浮生系列 · 重置密码验证码';

    // 短信配置（腾讯云）
    this.smsEnabled = process.env.SMS_ENABLED === 'true';
    this.smsSecretId = process.env.SMS_SECRET_ID || '';
    this.smsSecretKey = process.env.SMS_SECRET_KEY || '';
    this.smsSdkAppId = process.env.SMS_SDK_APP_ID || '';
    this.smsSignName = process.env.SMS_SIGN_NAME || '';
    this.smsTemplateIdRegister = process.env.SMS_TEMPLATE_ID_REGISTER || '';
    this.smsRegion = process.env.SMS_REGION || 'ap-guangzhou';

    // 打印配置信息
    console.log('========== NotifyService 配置检查 ==========');
    console.log('\n--- 邮件配置 ---');
    console.log('EMAIL_ENABLED:', this.emailEnabled, '(需要设置为 "true")');
    console.log('EMAIL_HOST:', this.emailHost || '未设置');
    console.log('EMAIL_PORT:', this.emailPort);
    console.log('EMAIL_USER:', this.emailUser ? '已设置 (' + this.emailUser + ')' : '未设置 ❌');
    console.log('EMAIL_PASS:', this.emailPass ? '已设置' : '未设置 ❌');
    console.log('EMAIL_FROM:', this.emailFrom || '未设置');
    console.log('EMAIL_SUBJECT_REGISTER:', this.emailSubjectRegister);
    
    console.log('\n--- 短信配置 ---');
    console.log('SMS_ENABLED:', this.smsEnabled, '(需要设置为 "true")');
    console.log('SMS_SECRET_ID:', this.smsSecretId ? '已设置' : '未设置 ❌');
    console.log('SMS_SECRET_KEY:', this.smsSecretKey ? '已设置' : '未设置 ❌');
    console.log('SMS_SDK_APP_ID:', this.smsSdkAppId || '未设置 ❌');
    console.log('SMS_SIGN_NAME:', this.smsSignName || '未设置 ❌');
    console.log('SMS_TEMPLATE_ID_REGISTER:', this.smsTemplateIdRegister || '未设置 ❌');
    console.log('SMS_REGION:', this.smsRegion);
    console.log('==========================================\n');

    // 初始化邮件传输器
    if (this.emailEnabled && this.emailUser && this.emailPass) {
      try {
        this.mailTransporter = nodemailer.createTransport({
          host: this.emailHost,
          port: this.emailPort,
          secure: this.emailPort === 465, // true for 465, false for other ports
          auth: {
            user: this.emailUser,
            pass: this.emailPass
          }
        });
        console.log('[Notify] 邮件传输器已创建');
        
        // 验证连接
        this.mailTransporter.verify((error, success) => {
          if (error) {
            console.error('[Notify] ❌ 邮件服务器连接验证失败:', error.message);
            console.error('[Notify] 错误代码:', error.code);
          } else {
            console.log('[Notify] ✅ 邮件服务器连接验证成功');
          }
        });
      } catch (error) {
        console.error('[Notify] ❌ 创建邮件传输器失败:', error.message);
        this.mailTransporter = null;
      }
    } else {
      console.log('[Notify] ⚠️  邮件配置不完整，邮件传输器未创建');
      console.log('[Notify] 缺失的配置:', {
        enabled: !this.emailEnabled,
        user: !this.emailUser,
        pass: !this.emailPass
      });
    }

    // 初始化腾讯云短信客户端
    if (this.smsEnabled && this.smsSecretId && this.smsSecretKey) {
      try {
        const SmsClient = tencentcloud.sms.v20210111.Client;
        this.smsClient = new SmsClient({
          credential: {
            secretId: this.smsSecretId,
            secretKey: this.smsSecretKey
          },
          region: this.smsRegion
        });
      } catch (error) {
        console.error('[Notify] SMS client initialization error:', error);
      }
    }
  }

  /**
   * 发送注册邮件验证码
   * @param {string} email - 收件人邮箱
   * @param {string} code - 验证码
   * @returns {Promise<boolean>} - 是否发送成功
   */
  async sendRegisterEmailCode(email, code, lang = 'zh') {
    console.log('\n========== 发送邮件验证码 ==========');
    console.log('收件人:', email);
    console.log('验证码:', code);
    console.log('语言:', this.resolveEmailLang(lang));
    console.log('EMAIL_ENABLED:', this.emailEnabled);
    console.log('EMAIL_HOST:', this.emailHost);
    console.log('EMAIL_PORT:', this.emailPort);
    console.log('EMAIL_USER:', this.emailUser ? '已设置' : '未设置 ❌');
    console.log('EMAIL_PASS:', this.emailPass ? '已设置' : '未设置 ❌');
    console.log('EMAIL_FROM:', this.emailFrom || this.emailUser);
    console.log('mailTransporter:', this.mailTransporter ? '已初始化 ✅' : '未初始化 ❌');
    
    if (!this.emailEnabled) {
      console.log(`[Notify] ❌ 邮件功能已禁用，跳过发送`);
      return false;
    }

    if (!email || !email.trim()) {
      console.log('[Notify] ❌ 邮箱为空，跳过发送');
      return false;
    }

    if (!this.mailTransporter) {
      console.error('[Notify] ❌ 邮件传输器未初始化');
      console.error('[Notify] 请检查以下配置:');
      console.error('  - EMAIL_ENABLED 必须为 "true"');
      console.error('  - EMAIL_USER 必须设置');
      console.error('  - EMAIL_PASS 必须设置');
      return false;
    }

    try {
      const mailOptions = this.buildRegisterMailOptions(email, code, lang);

      console.log('[Notify] 开始发送邮件...');
      console.log('[Notify] 发件人:', mailOptions.from);
      console.log('[Notify] 收件人:', mailOptions.to);
      console.log('[Notify] 主题:', mailOptions.subject);
      
      await this.mailTransporter.sendMail(mailOptions);
      console.log(`[Notify] ✅ 邮件发送成功: ${email}`);
      return true;
    } catch (error) {
      console.error(`[Notify] ❌ 邮件发送失败: ${email}`);
      console.error('[Notify] 错误信息:', error.message);
      if (error.code) {
        console.error('[Notify] 错误代码:', error.code);
      }
      if (error.response) {
        console.error('[Notify] 服务器响应:', error.response);
      }
      if (error.responseCode) {
        console.error('[Notify] 响应代码:', error.responseCode);
      }
      console.error('[Notify] 完整错误:', error);
      return false;
    }
  }

  /**
   * 发送注册短信验证码
   * @param {string} phone - 手机号
   * @param {string} code - 验证码
   * @returns {Promise<boolean>} - 是否发送成功
   */
  async sendRegisterSmsCode(phone, code) {
    console.log('\n========== 发送短信验证码 ==========');
    console.log('手机号:', phone);
    console.log('验证码:', code);
    console.log('SMS_ENABLED:', this.smsEnabled);
    console.log('SMS_SECRET_ID:', this.smsSecretId ? '已设置' : '未设置 ❌');
    console.log('SMS_SECRET_KEY:', this.smsSecretKey ? '已设置' : '未设置 ❌');
    console.log('SMS_SDK_APP_ID:', this.smsSdkAppId || '未设置 ❌');
    console.log('SMS_SIGN_NAME:', this.smsSignName || '未设置 ❌');
    console.log('SMS_TEMPLATE_ID_REGISTER:', this.smsTemplateIdRegister || '未设置 ❌');
    console.log('smsClient:', this.smsClient ? '已初始化 ✅' : '未初始化 ❌');
    
    if (!this.smsEnabled) {
      console.log(`[Notify] ❌ 短信功能已禁用，跳过发送`);
      return false;
    }

    if (!phone || !phone.trim()) {
      console.log('[Notify] ❌ 手机号为空，跳过发送');
      return false;
    }

    if (!this.smsClient) {
      console.error('[Notify] ❌ 短信客户端未初始化');
      console.error('[Notify] 请检查以下配置:');
      console.error('  - SMS_ENABLED 必须为 "true"');
      console.error('  - SMS_SECRET_ID 必须设置');
      console.error('  - SMS_SECRET_KEY 必须设置');
      return false;
    }

    try {
      // 腾讯云短信要求手机号带国家码，例如：中国 +86
      const phoneNumber = phone.startsWith('+') ? phone : `+86${phone}`;

      const params = {
        PhoneNumberSet: [phoneNumber],
        SmsSdkAppId: this.smsSdkAppId,
        SignName: this.smsSignName,
        TemplateId: this.smsTemplateIdRegister,
        TemplateParamSet: [code] // 模板参数，例如模板内容是：您的验证码是{1}，10分钟内有效
      };

      const response = await this.smsClient.SendSms(params);
      console.log(`[Notify] SMS sent to ${phone}, response:`, JSON.stringify(response, null, 2));
      
      // 检查响应（腾讯云SDK v2021版本）
      if (response.SendStatusSet && response.SendStatusSet.length > 0) {
        const status = response.SendStatusSet[0];
        if (status.Code === 'Ok') {
          return true;
        } else {
          console.error('[Notify] SMS send failed:', status.Message);
          return false;
        }
      } else {
        console.error('[Notify] SMS send failed: invalid response', response);
        return false;
      }
    } catch (error) {
      console.error(`[Notify] SMS send error to ${phone}:`, error.message);
      return false;
    }
  }

  /**
   * 发送重置密码邮件验证码
   * @param {string} email - 收件人邮箱
   * @param {string} code - 验证码
   * @returns {Promise<boolean>} - 是否发送成功
   */
  async sendResetPasswordEmailCode(email, code, lang = 'zh') {
    console.log('\n========== 发送重置密码邮件验证码 ==========');
    console.log('收件人:', email);
    console.log('验证码:', code);
    console.log('语言:', this.resolveEmailLang(lang));
    
    if (!this.emailEnabled) {
      console.log(`[Notify] ❌ 邮件功能已禁用，跳过发送`);
      return false;
    }

    if (!email || !email.trim()) {
      console.log('[Notify] ❌ 邮箱为空，跳过发送');
      return false;
    }

    if (!this.mailTransporter) {
      console.error('[Notify] ❌ 邮件传输器未初始化');
      return false;
    }

    try {
      const mailOptions = this.buildResetPasswordMailOptions(email, code, lang);

      console.log('[Notify] 开始发送重置密码邮件...');
      await this.mailTransporter.sendMail(mailOptions);
      console.log(`[Notify] ✅ 重置密码邮件发送成功: ${email}`);
      return true;
    } catch (error) {
      console.error(`[Notify] ❌ 重置密码邮件发送失败: ${email}`);
      console.error('[Notify] 错误信息:', error.message);
      return false;
    }
  }

  resolveEmailLang(lang) {
    const v = String(lang || '').toLowerCase().trim();
    if (!v) return 'zh';
    // Accept-Language: en-US,en;q=0.9,zh-CN;q=0.8
    const primary = v.split(',')[0].trim().split(';')[0].trim();
    if (primary === 'en' || primary.startsWith('en-') || primary === 'english') return 'en';
    if (v === 'en' || v.startsWith('en-') || v === 'english' || /(^|,)\s*en([-_]|$|;)/.test(v)) return 'en';
    return 'zh';
  }

  /** 中文：浮生寰语；英文：VanishWord（可用环境变量覆盖） */
  brandName(lang) {
    const l = this.resolveEmailLang(lang);
    if (l === 'en') {
      return process.env.EMAIL_FROM_NAME_EN || 'VanishWord';
    }
    return this.emailFromName || process.env.EMAIL_FROM_NAME_ZH || '浮生寰语';
  }

  getEmailCopy(lang, kind = 'register') {
    const l = this.resolveEmailLang(lang);
    const brand = this.brandName(l);
    if (l === 'en') {
      if (kind === 'reset') {
        return {
          lang: l,
          brand,
          subject: process.env.EMAIL_SUBJECT_RESET_PASSWORD_EN || `${brand} Password Reset Code`,
          registerTitle: null,
          resetTitle: `Use the code below to reset your ${brand} password:`,
          validity: 'This code expires in 10 minutes.',
          registerFooter: null,
          resetFooter: 'If you did not request this, please secure your account immediately.',
          autoReply: 'This is an automated message. Please do not reply.',
          textRegisterIntro: null,
          textResetIntro: 'You are resetting your password. Your verification code is:',
        };
      }
      return {
        lang: l,
        brand,
        subject: process.env.EMAIL_SUBJECT_REGISTER_EN || `${brand} Verification Code`,
        registerTitle: `Use the code below to complete your ${brand} registration:`,
        resetTitle: null,
        validity: 'This code expires in 10 minutes.',
        registerFooter: 'If you did not request this, you can ignore this email.',
        resetFooter: null,
        autoReply: 'This is an automated message. Please do not reply.',
        textRegisterIntro: 'You are signing up. Your verification code is:',
        textResetIntro: null,
      };
    }

    if (kind === 'reset') {
      return {
        lang: l,
        brand,
        subject: this.emailSubjectResetPassword,
        registerTitle: null,
        resetTitle: `您正在重置${brand}账号密码，请使用以下验证码：`,
        validity: '验证码 10 分钟内有效。',
        registerFooter: null,
        resetFooter: '如非本人操作，请立即修改密码。',
        autoReply: '此邮件由系统自动发送，请勿直接回复。',
        textRegisterIntro: null,
        textResetIntro: '您正在重置密码，验证码为：',
      };
    }
    return {
      lang: l,
      brand,
      subject: this.emailSubjectRegister,
      registerTitle: `您正在注册${brand}账号，请使用以下验证码完成验证：`,
      resetTitle: null,
      validity: '验证码 10 分钟内有效。',
      registerFooter: '如非本人操作，请忽略本邮件。',
      resetFooter: null,
      autoReply: '此邮件由系统自动发送，请勿直接回复。',
      textRegisterIntro: '您正在注册账号，验证码为：',
      textResetIntro: null,
    };
  }

  buildFromAddress(lang) {
    const address = this.emailFrom || this.emailUser;
    if (!address) return '';
    const copy = this.getEmailCopy(lang);
    const displayName = copy.brand;
    if (displayName && displayName.trim()) {
      return `"${displayName.trim()}" <${address}>`;
    }
    return address;
  }

  buildRegisterMailOptions(email, code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'register');
    const text = this.buildRegisterEmailContent(code, lang);
    return {
      from: this.buildFromAddress(lang),
      to: email,
      replyTo: this.emailFrom || this.emailUser,
      subject: copy.subject,
      text,
      html: this.buildRegisterEmailHtml(code, lang),
      headers: {
        'X-Priority': '3',
        'X-MSMail-Priority': 'Normal',
        Importance: 'normal',
        'Auto-Submitted': 'auto-generated',
      },
    };
  }

  buildResetPasswordMailOptions(email, code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'reset');
    const text = this.buildResetPasswordEmailContent(code, lang);
    return {
      from: this.buildFromAddress(lang),
      to: email,
      replyTo: this.emailFrom || this.emailUser,
      subject: copy.subject,
      text,
      html: this.buildResetPasswordEmailHtml(code, lang),
      headers: {
        'X-Priority': '3',
        'X-MSMail-Priority': 'Normal',
        Importance: 'normal',
        'Auto-Submitted': 'auto-generated',
      },
    };
  }

  buildVerificationEmailHtml({ copy, title, code, footerNote }) {
    const brand = copy.brand;
    const htmlLang = copy.lang === 'en' ? 'en' : 'zh-CN';
    return `<!DOCTYPE html>
<html lang="${htmlLang}">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:24px;background:#f5f5f7;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,'PingFang SC','Microsoft YaHei',sans-serif;color:#1d1d1f;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:560px;margin:0 auto;background:#ffffff;border-radius:12px;padding:32px;">
    <tr><td style="font-size:20px;font-weight:600;padding-bottom:8px;">${brand}</td></tr>
    <tr><td style="font-size:15px;line-height:1.6;padding-bottom:20px;">${title}</td></tr>
    <tr><td style="font-size:32px;font-weight:700;letter-spacing:6px;color:#111827;padding:16px 0;">${code}</td></tr>
    <tr><td style="font-size:13px;line-height:1.6;color:#6b7280;">${copy.validity} ${footerNote}</td></tr>
    <tr><td style="font-size:12px;line-height:1.6;color:#9ca3af;padding-top:24px;">${copy.autoReply}<br>message.cosmicps.com</td></tr>
  </table>
</body>
</html>`;
  }

  buildRegisterEmailHtml(code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'register');
    return this.buildVerificationEmailHtml({
      copy,
      title: copy.registerTitle,
      code,
      footerNote: copy.registerFooter,
    });
  }

  buildResetPasswordEmailHtml(code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'reset');
    return this.buildVerificationEmailHtml({
      copy,
      title: copy.resetTitle,
      code,
      footerNote: copy.resetFooter,
    });
  }

  buildRegisterEmailContent(code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'register');
    return `${copy.brand}

${copy.textRegisterIntro} ${code}
${copy.validity}

${copy.registerFooter}

—— ${copy.brand}
message.cosmicps.com`;
  }

  buildResetPasswordEmailContent(code, lang = 'zh') {
    const copy = this.getEmailCopy(lang, 'reset');
    return `${copy.brand}

${copy.textResetIntro} ${code}
${copy.validity}

${copy.resetFooter}

—— ${copy.brand}
message.cosmicps.com`;
  }
}

// 导出单例和类（用于诊断）
const notifyServiceInstance = new NotifyService();
module.exports = notifyServiceInstance;
module.exports.NotifyService = NotifyService;
