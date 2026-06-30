#!/bin/bash
set -euo pipefail

REMOTE_HOST="${DEPLOY_SSH_HOST:-82.156.87.57}"
REMOTE_USER="${DEPLOY_SSH_USER:-root}"
REMOTE_DIR="/www/wwwroot/message.cosmicps.com"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

RSYNC_SSH="ssh -o StrictHostKeyChecking=no"
if [[ -n "${DEPLOY_SSH_PASS:-}" ]] && command -v sshpass >/dev/null 2>&1; then
  RSYNC_SSH="sshpass -p '${DEPLOY_SSH_PASS}' ssh -o StrictHostKeyChecking=no"
fi

rsync -avz --progress \
  -e "${RSYNC_SSH}" \
  --exclude ".git" \
  --exclude "node_modules" \
  --exclude "dist" \
  --exclude "build" \
  --exclude ".env" \
  "${SCRIPT_DIR}/message.cosmicps.com/" \
  "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_DIR}/"

echo "✅ deployed to message.cosmicps.com on ${REMOTE_HOST}"
