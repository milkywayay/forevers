#!/bin/bash

# 加载配置
source ./sync_config.sh

# 输出颜色
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}开始部署后端代码...${NC}"

# 检查配置
if [ "$SYNC_METHOD" != "rsync" ] && [ "$SYNC_METHOD" != "scp" ]; then
    echo -e "${RED}错误: 不支持的同步方法 $SYNC_METHOD${NC}"
    echo -e "${YELLOW}目前只支持 rsync 和 scp 方法${NC}"
    exit 1
fi

if [ -z "$SERVER_HOST" ] || [ -z "$SERVER_USER" ] || [ -z "$SERVER_PATH" ]; then
    echo -e "${RED}错误: 服务器配置不完整${NC}"
    exit 1
fi

# 加载统一的SSH配置
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/ssh_config.sh" ]; then
    source "$SCRIPT_DIR/ssh_config.sh"
    # 使用统一配置构建SSH命令
    SSH_CMD=$(build_ssh_command)
else
    # 如果ssh_config.sh不存在，使用传统方式
    SSH_CMD="ssh -p $SERVER_PORT"
    if [ ! -z "$SSH_KEY_PATH" ]; then
        SSH_CMD="$SSH_CMD -i $SSH_KEY_PATH"
    fi
    SSH_CMD="$SSH_CMD $SERVER_USER@$SERVER_HOST"
fi

# 准备SCP/RSYNC命令
if [ "$SYNC_METHOD" = "rsync" ]; then
    SYNC_CMD="rsync -avz --delete --exclude 'node_modules' --exclude '.git' --exclude '.env'"
    if [ ! -z "$SSH_KEY_PATH" ]; then
        SYNC_CMD="$SYNC_CMD -e 'ssh -p $SERVER_PORT -i $SSH_KEY_PATH'"
    else
        SYNC_CMD="$SYNC_CMD -e 'ssh -p $SERVER_PORT'"
    fi
else # scp
    SCP_CMD="scp -P $SERVER_PORT"
    if [ ! -z "$SSH_KEY_PATH" ]; then
        SCP_CMD="$SCP_CMD -i $SSH_KEY_PATH"
    fi
fi

# 检查SSH连接（使用自动连接）
echo -e "${YELLOW}测试SSH连接...${NC}"
if auto_ssh_connect "echo '连接成功'" > /dev/null 2>&1; then
    echo -e "${GREEN}SSH连接成功${NC}"
    # 更新SSH_CMD为自动连接方式
    SSH_CMD="auto_ssh_connect"
else
    echo -e "${RED}SSH连接失败，请检查配置${NC}"
    echo -e "${YELLOW}提示: 如果密钥有密码短语，请设置: export SSH_KEY_PASSPHRASE='your_passphrase'${NC}"
    exit 1
fi

# 同步文件
echo -e "${YELLOW}同步文件到服务器...${NC}"
if [ "$SYNC_METHOD" = "rsync" ]; then
    # 使用rsync同步
    $SYNC_CMD ./ $SERVER_USER@$SERVER_HOST:$SERVER_PATH/
    if [ $? -ne 0 ]; then
        echo -e "${RED}文件同步失败${NC}"
        exit 1
    fi
else
    # 使用scp同步
    # 创建临时压缩包
    echo -e "${YELLOW}创建临时压缩包...${NC}"
    tar --exclude='node_modules' --exclude='.git' --exclude='.env' --exclude='.user.ini' -czf /tmp/backend_deploy.tar.gz .
    
    # 上传压缩包
    echo -e "${YELLOW}上传压缩包...${NC}"
    $SCP_CMD /tmp/backend_deploy.tar.gz $SERVER_USER@$SERVER_HOST:$SERVER_PATH/backend_deploy.tar.gz
    if [ $? -ne 0 ]; then
        echo -e "${RED}文件上传失败${NC}"
        rm -f /tmp/backend_deploy.tar.gz
        exit 1
    fi
    
    # 解压缩
    echo -e "${YELLOW}解压缩文件...${NC}"
    auto_ssh_connect "cd $SERVER_PATH && tar -xzf backend_deploy.tar.gz || true && rm -f backend_deploy.tar.gz"
    # 忽略解压缩警告，继续执行
    
    # 清理临时文件
    rm -f /tmp/backend_deploy.tar.gz
fi

echo -e "${GREEN}文件同步完成${NC}"

# 安装依赖
echo -e "${YELLOW}安装依赖...${NC}"
auto_ssh_connect "cd $SERVER_PATH && npm install"
if [ $? -ne 0 ]; then
    echo -e "${RED}依赖安装失败${NC}"
    exit 1
fi
echo -e "${GREEN}依赖安装完成${NC}"

# 确保 APNs 使用生产环境（App Store 包收推送必须为 true）
echo -e "${YELLOW}配置 APNS_PRODUCTION=true...${NC}"
auto_ssh_connect "cd $SERVER_PATH && if [ -f .env ]; then if grep -q '^APNS_PRODUCTION=' .env; then sed -i.bak 's/^APNS_PRODUCTION=.*/APNS_PRODUCTION=true/' .env; else echo 'APNS_PRODUCTION=true' >> .env; fi; grep APNS_PRODUCTION .env; else echo 'no .env'; fi"

# 重启服务
echo -e "${YELLOW}重启服务...${NC}"
auto_ssh_connect "cd $SERVER_PATH && if command -v pm2 >/dev/null 2>&1; then pm2 restart server.js || pm2 start server.js; else (pkill -f '^node server\\\\.js' || true); sleep 1; setsid -f node server.js > nohup.out 2>&1; echo 'started'; fi"
if [ $? -ne 0 ]; then
    echo -e "${RED}服务重启失败${NC}"
    exit 1
fi
echo -e "${GREEN}服务已启动（pm2 或 setsid）${NC}"

# 检查服务状态
echo -e "${YELLOW}检查服务状态...${NC}"
auto_ssh_connect "cd $SERVER_PATH && PORT_FROM_ENV=\$(grep -E '^PORT=' .env 2>/dev/null | head -n 1 | cut -d= -f2 | tr -d '\r' | tr -d ' ') && if [ -z \"\$PORT_FROM_ENV\" ]; then PORT_FROM_ENV=3001; fi; ok=0; for i in 1 2 3 4 5 6 7 8 9 10; do if curl -s -m 2 http://127.0.0.1:\$PORT_FROM_ENV/health >/dev/null 2>&1; then ok=1; break; fi; sleep 1; done; if [ \"\$ok\" = \"1\" ]; then curl -s http://127.0.0.1:\$PORT_FROM_ENV/health; else echo '服务未响应'; fi"

echo -e "${GREEN}部署完成！${NC}"