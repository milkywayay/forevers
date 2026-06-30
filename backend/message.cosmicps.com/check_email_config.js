#!/usr/bin/env node

/**
 * 检查邮件配置脚本
 * 运行: node check_email_config.js
 */

require('dotenv').config();

console.log('========== 邮件配置检查 ==========\n');

// 检查邮件配置
const emailConfig = {
  EMAIL_ENABLED: process.env.EMAIL_ENABLED,
  EMAIL_HOST: process.env.EMAIL_HOST,
  EMAIL_PORT: process.env.EMAIL_PORT,
  EMAIL_USER: process.env.EMAIL_USER,
  EMAIL_PASS: process.env.EMAIL_PASS,
  EMAIL_FROM: process.env.EMAIL_FROM,
  EMAIL_SUBJECT_REGISTER: process.env.EMAIL_SUBJECT_REGISTER
};

console.log('当前配置:');
Object.keys(emailConfig).forEach(key => {
  const value = emailConfig[key];
  if (key === 'EMAIL_PASS') {
    console.log(`  ${key}: ${value ? '已设置 (' + value.length + ' 字符)' : '❌ 未设置'}`);
  } else if (key === 'EMAIL_USER') {
    console.log(`  ${key}: ${value || '❌ 未设置'}`);
  } else {
    console.log(`  ${key}: ${value || '❌ 未设置'}`);
  }
});

console.log('\n配置检查结果:');

// 检查必需项
const required = [
  { key: 'EMAIL_ENABLED', value: emailConfig.EMAIL_ENABLED, check: () => emailConfig.EMAIL_ENABLED === 'true' },
  { key: 'EMAIL_HOST', value: emailConfig.EMAIL_HOST, check: () => !!emailConfig.EMAIL_HOST },
  { key: 'EMAIL_PORT', value: emailConfig.EMAIL_PORT, check: () => !!emailConfig.EMAIL_PORT },
  { key: 'EMAIL_USER', value: emailConfig.EMAIL_USER, check: () => !!emailConfig.EMAIL_USER },
  { key: 'EMAIL_PASS', value: emailConfig.EMAIL_PASS, check: () => !!emailConfig.EMAIL_PASS }
];

let allOk = true;
required.forEach(item => {
  const ok = item.check();
  if (!ok) {
    console.log(`  ❌ ${item.key}: 缺失或配置错误`);
    allOk = false;
  } else {
    console.log(`  ✅ ${item.key}: 已配置`);
  }
});

if (allOk) {
  console.log('\n✅ 所有必需配置都已设置！');
  console.log('\n如果仍然无法发送邮件，请检查:');
  console.log('  1. EMAIL_PASS 是否使用的是授权码（不是登录密码）');
  console.log('  2. 邮箱服务商是否开启了SMTP服务');
  console.log('  3. EMAIL_PORT 是否正确（163邮箱: 465或587）');
  console.log('  4. 服务器是否能访问SMTP服务器（网络连接）');
} else {
  console.log('\n❌ 缺少必需的配置项！');
  console.log('\n请在 .env 文件中添加以下配置:');
  console.log('  EMAIL_ENABLED=true');
  console.log('  EMAIL_HOST=smtp.163.com  # 163邮箱使用这个');
  console.log('  EMAIL_PORT=465  # 或 587');
  console.log('  EMAIL_USER=your-email@163.com');
  console.log('  EMAIL_PASS=your-auth-code  # 163邮箱授权码，不是密码！');
  console.log('  EMAIL_FROM=your-email@163.com  # 可选');
}

console.log('\n==========================================');
