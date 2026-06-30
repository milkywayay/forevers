/**
 * SSH连接配置模块
 * 统一管理SSH连接相关的配置
 */

const path = require('path');
const fs = require('fs');

// SSH服务器配置
const SSH_CONFIG = {
  // SSH服务器信息
  host: process.env.SSH_HOST || '101.42.255.122',
  user: process.env.SSH_USER || 'root',
  port: parseInt(process.env.SSH_PORT || '22', 10),
  path: process.env.SSH_PATH || '/www/wwwroot/message.cosmicps.com',
  
  // SSH密钥配置
  keyPath: process.env.SSH_KEY_PATH || path.join(process.env.HOME || process.env.USERPROFILE || '', '.ssh', 'id_ed25519'),
  keyType: process.env.SSH_KEY_TYPE || 'ed25519',
  
  // SSH连接选项
  strictHostKeyChecking: process.env.SSH_STRICT_HOST_KEY_CHECKING !== 'false',
  connectTimeout: parseInt(process.env.SSH_CONNECT_TIMEOUT || '30', 10),
  
  // 服务器信息（用于API响应）
  serverInfo: {
    host: process.env.SSH_HOST || '101.42.255.122',
    domain: 'message.cosmicps.com',
    apiBaseURL: 'https://message.cosmicps.com/api',
    socketURL: 'https://message.cosmicps.com'
  }
};

/**
 * 构建SSH命令
 * @param {string} command - 要在远程服务器上执行的命令
 * @returns {string} SSH命令字符串
 */
function buildSSHCommand(command = '') {
  let cmd = 'ssh';
  
  // 添加端口
  if (SSH_CONFIG.port !== 22) {
    cmd += ` -p ${SSH_CONFIG.port}`;
  }
  
  // 添加密钥
  if (fs.existsSync(SSH_CONFIG.keyPath)) {
    cmd += ` -i ${SSH_CONFIG.keyPath}`;
  }
  
  // 添加StrictHostKeyChecking选项
  if (!SSH_CONFIG.strictHostKeyChecking) {
    cmd += ' -o StrictHostKeyChecking=no';
  }
  
  // 添加超时
  if (SSH_CONFIG.connectTimeout > 0) {
    cmd += ` -o ConnectTimeout=${SSH_CONFIG.connectTimeout}`;
  }
  
  // 添加服务器地址
  cmd += ` ${SSH_CONFIG.user}@${SSH_CONFIG.host}`;
  
  // 添加要执行的命令
  if (command) {
    cmd += ` "${command.replace(/"/g, '\\"')}"`;
  }
  
  return cmd;
}

/**
 * 构建SCP命令
 * @param {string} source - 源文件路径
 * @param {string} destination - 目标文件路径
 * @returns {string} SCP命令字符串
 */
function buildSCPCommand(source, destination) {
  let cmd = 'scp';
  
  // 添加端口
  if (SSH_CONFIG.port !== 22) {
    cmd += ` -P ${SSH_CONFIG.port}`;
  }
  
  // 添加密钥
  if (fs.existsSync(SSH_CONFIG.keyPath)) {
    cmd += ` -i ${SSH_CONFIG.keyPath}`;
  }
  
  // 添加StrictHostKeyChecking选项
  if (!SSH_CONFIG.strictHostKeyChecking) {
    cmd += ' -o StrictHostKeyChecking=no';
  }
  
  // 添加超时
  if (SSH_CONFIG.connectTimeout > 0) {
    cmd += ` -o ConnectTimeout=${SSH_CONFIG.connectTimeout}`;
  }
  
  // 添加文件路径
  cmd += ` ${source} ${SSH_CONFIG.user}@${SSH_CONFIG.host}:${destination}`;
  
  return cmd;
}

/**
 * 构建SSH隧道命令
 * @param {number} localPort - 本地端口
 * @param {string} remoteHost - 远程主机（通常是127.0.0.1）
 * @param {number} remotePort - 远程端口
 * @returns {string} SSH隧道命令字符串
 */
function buildSSHTunnelCommand(localPort = 3000, remoteHost = '127.0.0.1', remotePort = 3001) {
  let cmd = buildSSHCommand();
  // 移除命令部分，添加隧道选项
  cmd = cmd.replace(/ "[^"]*"$/, '');
  cmd += ` -L ${localPort}:${remoteHost}:${remotePort} -N`;
  return cmd;
}

/**
 * 获取SSH配置信息（用于API响应）
 */
function getSSHConfig() {
  return {
    host: SSH_CONFIG.host,
    user: SSH_CONFIG.user,
    port: SSH_CONFIG.port,
    path: SSH_CONFIG.path,
    serverInfo: SSH_CONFIG.serverInfo
  };
}

module.exports = {
  SSH_CONFIG,
  buildSSHCommand,
  buildSCPCommand,
  buildSSHTunnelCommand,
  getSSHConfig
};
