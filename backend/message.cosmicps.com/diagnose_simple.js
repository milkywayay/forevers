#!/usr/bin/env node

/**
 * 简单配置诊断脚本 - 直接读取 .env 文件
 * 不需要安装依赖
 */

const fs = require('fs');
const path = require('path');

const envPath = path.join(__dirname, '.env');

console.log('\n========== 邮件配置诊断 ==========\n');

if (!fs.existsSync(envPath)) {
    console.log('❌ .env 文件不存在！');
    console.log('请创建 .env 文件并配置必要的环境变量');
    process.exit(1);
}

console.log('✅ .env 文件存在\n');

// 读取 .env 文件
const envContent = fs.readFileSync(envPath, 'utf8');
const envVars = {};

envContent.split('\n').forEach(line => {
    line = line.trim();
    if (line && !line.startsWith('#')) {
        const match = line.match(/^([^=]+)=(.*)$/);
        if (match) {
            const key = match[1].trim();
            let value = match[2].trim();
            // 移除引号
            if ((value.startsWith('"') && value.endsWith('"')) || 
                (value.startsWith("'") && value.endsWith("'"))) {
                value = value.slice(1, -1);
            }
            envVars[key] = value;
        }
    }
});

console.log('--- 当前配置值 ---\n');

const config = {
    EMAIL_ENABLED: envVars.EMAIL_ENABLED,
    EMAIL_HOST: envVars.EMAIL_HOST,
    EMAIL_PORT: envVars.EMAIL_PORT,
    EMAIL_USER: envVars.EMAIL_USER,
    EMAIL_PASS: envVars.EMAIL_PASS,
    EMAIL_FROM: envVars.EMAIL_FROM,
    EMAIL_SUBJECT_REGISTER: envVars.EMAIL_SUBJECT_REGISTER
};

console.log('  EMAIL_ENABLED:', config.EMAIL_ENABLED || '❌ 未设置');
console.log('  EMAIL_HOST:', config.EMAIL_HOST || '❌ 未设置');
console.log('  EMAIL_PORT:', config.EMAIL_PORT || '❌ 未设置');
console.log('  EMAIL_USER:', config.EMAIL_USER || '❌ 未设置');
console.log('  EMAIL_PASS:', config.EMAIL_PASS ? `✅ 已设置 (${config.EMAIL_PASS.length} 字符)` : '❌ 未设置');
console.log('  EMAIL_FROM:', config.EMAIL_FROM || '未设置 (将使用 EMAIL_USER)');
console.log('  EMAIL_SUBJECT_REGISTER:', config.EMAIL_SUBJECT_REGISTER || '未设置 (将使用默认值)');

console.log('\n--- 配置检查结果 ---\n');

const issues = [];

// 检查 EMAIL_ENABLED
if (config.EMAIL_ENABLED !== 'true') {
    issues.push({
        item: 'EMAIL_ENABLED',
        status: '❌ 错误或缺失',
        current: config.EMAIL_ENABLED || '未设置',
        required: '必须设置为字符串 "true"',
        fix: 'EMAIL_ENABLED=true'
    });
} else {
    console.log('✅ EMAIL_ENABLED: 已正确设置为 "true"');
}

// 检查 EMAIL_HOST
if (!config.EMAIL_HOST) {
    issues.push({
        item: 'EMAIL_HOST',
        status: '❌ 缺失',
        current: '未设置',
        required: 'SMTP服务器地址',
        fix: 'EMAIL_HOST=smtp.163.com'
    });
} else {
    console.log(`✅ EMAIL_HOST: ${config.EMAIL_HOST}`);
}

// 检查 EMAIL_PORT
if (!config.EMAIL_PORT) {
    issues.push({
        item: 'EMAIL_PORT',
        status: '❌ 缺失',
        current: '未设置',
        required: 'SMTP端口号',
        fix: 'EMAIL_PORT=465'
    });
} else {
    console.log(`✅ EMAIL_PORT: ${config.EMAIL_PORT}`);
}

// 检查 EMAIL_USER
if (!config.EMAIL_USER) {
    issues.push({
        item: 'EMAIL_USER',
        status: '❌ 缺失',
        current: '未设置',
        required: '发件邮箱地址',
        fix: 'EMAIL_USER=t420747968@163.com'
    });
} else {
    console.log(`✅ EMAIL_USER: ${config.EMAIL_USER}`);
}

// 检查 EMAIL_PASS
if (!config.EMAIL_PASS) {
    issues.push({
        item: 'EMAIL_PASS',
        status: '❌ 缺失',
        current: '未设置',
        required: '邮箱授权码（不是登录密码！）',
        fix: 'EMAIL_PASS=你的163邮箱授权码'
    });
} else {
    console.log(`✅ EMAIL_PASS: 已设置 (${config.EMAIL_PASS.length} 字符)`);
}

console.log('\n--- 问题汇总 ---\n');

if (issues.length === 0) {
    console.log('✅ 所有必需配置都已正确设置！');
    console.log('\n如果仍然无法发送邮件，请检查:');
    console.log('  1. EMAIL_PASS 是否使用的是授权码（不是登录密码）');
    console.log('  2. 163邮箱是否开启了SMTP服务');
    console.log('  3. 授权码是否正确');
    console.log('  4. 服务器是否能访问 smtp.163.com');
    console.log('  5. 修改 .env 后是否重启了 Node.js 服务');
} else {
    console.log(`❌ 发现 ${issues.length} 个配置问题:\n`);
    issues.forEach((issue, index) => {
        console.log(`${index + 1}. ${issue.item}`);
        console.log(`   状态: ${issue.status}`);
        console.log(`   当前值: ${issue.current}`);
        console.log(`   要求: ${issue.required}`);
        console.log(`   修复: ${issue.fix}`);
        console.log('');
    });
    
    console.log('\n--- 完整的 .env 配置示例 (163邮箱) ---\n');
    console.log('EMAIL_ENABLED=true');
    console.log('EMAIL_HOST=smtp.163.com');
    console.log('EMAIL_PORT=465');
    console.log('EMAIL_USER=t420747968@163.com');
    console.log('EMAIL_PASS=你的163邮箱授权码');
    console.log('EMAIL_FROM=t420747968@163.com');
    console.log('EMAIL_SUBJECT_REGISTER=【AI Lovers】注册验证码');
}

console.log('\n==========================================\n');
