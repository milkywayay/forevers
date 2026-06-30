#!/usr/bin/env bash
# 部署浮生寰语后端到 82.156.87.57（支持密码登录）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REMOTE_HOST="${DEPLOY_SSH_HOST:-82.156.87.57}"
REMOTE_USER="${DEPLOY_SSH_USER:-root}"
REMOTE_DIR="/www/wwwroot/message.cosmicps.com"
DEPLOY_SSH_PASS="${DEPLOY_SSH_PASS:-}"

ssh_cmd() {
  if [[ -n "$DEPLOY_SSH_PASS" ]] && command -v sshpass >/dev/null 2>&1; then
    sshpass -p "$DEPLOY_SSH_PASS" ssh -o StrictHostKeyChecking=no "${REMOTE_USER}@${REMOTE_HOST}" "$@"
  else
    ssh -o StrictHostKeyChecking=no "${REMOTE_USER}@${REMOTE_HOST}" "$@"
  fi
}

rsync_cmd() {
  local rsync_ssh="ssh -o StrictHostKeyChecking=no"
  if [[ -n "$DEPLOY_SSH_PASS" ]] && command -v sshpass >/dev/null 2>&1; then
    rsync_ssh="sshpass -p '${DEPLOY_SSH_PASS}' ssh -o StrictHostKeyChecking=no"
  fi
  local excludes=(--exclude ".git" --exclude "node_modules")
  if [[ ! -f "${SCRIPT_DIR}/.env" ]]; then
    excludes+=(--exclude ".env")
  else
    echo "📎 将同步本地 .env（含邮件等密钥，勿提交 git）"
  fi
  rsync -avz --progress -e "$rsync_ssh" \
    "${excludes[@]}" \
    "${SCRIPT_DIR}/" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_DIR}/"
}

echo "📦 部署浮生寰语到 ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_DIR}"
ssh_cmd "mkdir -p ${REMOTE_DIR}"
rsync_cmd
ssh_cmd "cd ${REMOTE_DIR} && npm install --production"
ssh_cmd "cd ${REMOTE_DIR} && bash start.sh"
ssh_cmd "PORT=\$(grep -E '^PORT=' ${REMOTE_DIR}/.env 2>/dev/null | cut -d= -f2 | tr -d ' '); PORT=\${PORT:-3015}; curl -sf http://127.0.0.1:\${PORT}/health && echo ' ✓ 健康检查通过' || echo ' ⚠ 服务未响应，请检查 .env 与 MySQL'"

echo "✅ 部署完成"
