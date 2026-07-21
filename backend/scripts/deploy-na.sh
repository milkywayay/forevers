#!/usr/bin/env bash
# 将国内 message 后端同步到硅谷机 43.162.95.109
# 前提：已能用 SSH 公钥登录 NA（密码登录当前被服务器关闭）。
#
# 在腾讯云控制台 → 该实例 → 重置密钥 / 登录 → 写入本机公钥：
#   ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICtYBrHvkuolrWlnxtxW/ANR03apWf7zt/Cx/K9WHDei milkyway@101
#
# 用法：
#   ./scripts/deploy-na.sh
#   NA_HOST=43.162.95.109 NA_PATH=/www/wwwroot/message.cosmicps.com ./scripts/deploy-na.sh

set -euo pipefail

NA_HOST="${NA_HOST:-43.162.95.109}"
NA_USER="${NA_USER:-root}"
NA_PATH="${NA_PATH:-/www/wwwroot/message.cosmicps.com}"
CN_PATH="${CN_PATH:-/www/wwwroot/message.cosmicps.com}"
LOCAL_BACKEND="$(cd "$(dirname "$0")/../message.cosmicps.com" && pwd)"
SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)

echo "==> 检查 SSH ${NA_USER}@${NA_HOST}"
if ! ssh "${SSH_OPTS[@]}" "${NA_USER}@${NA_HOST}" 'echo ok'; then
  echo "ERROR: 无法 SSH 登录硅谷机。请在云控制台加入公钥后重试。"
  echo "本机公钥："
  cat "${HOME}/.ssh/id_ed25519.pub" 2>/dev/null || true
  exit 1
fi

echo "==> rsync 后端到 ${NA_HOST}:${NA_PATH}"
ssh "${SSH_OPTS[@]}" "${NA_USER}@${NA_HOST}" "mkdir -p '${NA_PATH}'"
rsync -az --delete \
  --exclude node_modules \
  --exclude .git \
  --exclude uploads \
  --exclude nohup.out \
  --exclude '.env' \
  -e "ssh ${SSH_OPTS[*]}" \
  "${LOCAL_BACKEND}/" "${NA_USER}@${NA_HOST}:${NA_PATH}/"

echo "==> 若远程无 .env，请手动从国内机拷贝并改 DB/域名相关配置"
echo "    然后在远程: cd ${NA_PATH} && npm ci --omit=dev && 配置 nginx 反代 /api 与 /socket.io 到 127.0.0.1:3015"
echo "    启动: nohup /usr/bin/node server.js >> nohup.out 2>&1 &"
echo "DONE (文件已同步；服务启动与 nginx 需在机器上确认)"
