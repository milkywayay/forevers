#!/bin/bash
# 在云服务器上运行： chmod +x deploy.sh && ./deploy.sh
set -e
cd "$(dirname "$0")"
echo "=== 1. 安装信令服务依赖 ==="
npm install
echo ""
echo "=== 2. 信令服务已就绪 ==="
echo "  启动: node server.js"
echo "  或:   npx pm2 start server.js --name video-signaling"
echo "  端口: 9090 (请放行防火墙/安全组)"
echo ""
EXTERNAL_IP=$(curl -s --connect-timeout 2 ifconfig.me 2>/dev/null || true)
if [ -n "$EXTERNAL_IP" ]; then
  echo "=== 3. 检测到公网 IP: $EXTERNAL_IP ==="
  echo "  TURN 配置时请设置: external-ip=$EXTERNAL_IP"
else
  echo "=== 3. 请到云控制台查看本机公网 IP，用于 TURN 的 external-ip ==="
fi
echo ""
echo "=== 4. 安装 TURN (Ubuntu/Debian) ==="
echo "  sudo apt install -y coturn"
echo "  sudo cp coturn.conf.example /etc/turnserver.conf"
echo "  编辑 /etc/turnserver.conf 填写 external-ip 和 user=webrtc:密码"
echo "  sudo systemctl enable coturn && sudo systemctl start coturn"
echo ""
echo "详细步骤见项目根目录 DEPLOY_VIDEO_CALL.md"
