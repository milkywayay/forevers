#!/bin/zsh

# ============================================
# SSH自动连接配置 - Zsh版本
# ============================================
# 此脚本实现自动SSH连接功能，包括：
# 1. 自动启动ssh-agent
# 2. 自动检测并添加SSH密钥
# 3. 支持从环境变量或缓存文件获取passphrase

# SSH密钥路径
SSH_KEY_PATH="${HOME}/.ssh/id_ed25519"
SSH_PASSPHRASE_CACHE="${HOME}/.ssh/.passphrase_cache"
SSH_PASSPHRASE_ENV="SSH_KEY_PASSPHRASE"

# 颜色输出
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# 检查密钥是否已在ssh-agent中
check_ssh_agent() {
    if command -v ssh-add >/dev/null 2>&1; then
        if ssh-add -l 2>/dev/null | grep -q "id_ed25519"; then
            return 0
        fi
    fi
    return 1
}

# 从环境变量获取passphrase
get_passphrase_from_env() {
    if [ ! -z "${(P)SSH_PASSPHRASE_ENV}" ]; then
        echo "${(P)SSH_PASSPHRASE_ENV}"
        return 0
    fi
    return 1
}

# 从缓存文件获取passphrase
get_passphrase_from_cache() {
    if [ -f "$SSH_PASSPHRASE_CACHE" ] && [ -r "$SSH_PASSPHRASE_CACHE" ]; then
        cat "$SSH_PASSPHRASE_CACHE" | base64 -d 2>/dev/null
        return 0
    fi
    return 1
}

# 使用expect自动添加密钥到ssh-agent
auto_add_key_with_expect() {
    local passphrase="$1"
    
    if [ -z "$passphrase" ]; then
        return 1
    fi
    
    # 检查expect是否可用
    if ! command -v expect >/dev/null 2>&1; then
        echo -e "${YELLOW}⚠️  expect未安装，无法自动输入passphrase${NC}"
        return 1
    fi
    
    expect << EOF > /dev/null 2>&1
set timeout 10
spawn ssh-add "$SSH_KEY_PATH"
expect {
    "Enter passphrase for key" {
        send "$passphrase\r"
        expect {
            "Identity added" {
                exit 0
            }
            "Bad passphrase" {
                exit 1
            }
            eof
        }
    }
    "Identity added" {
        exit 0
    }
    eof {
        exit 0
    }
    timeout {
        exit 1
    }
}
EOF
    
    return $?
}

# 主函数：自动SSH连接设置
auto_ssh_setup() {
    # 1. 启动ssh-agent（如果未启动）
    if [ -z "$SSH_AUTH_SOCK" ]; then
        eval "$(ssh-agent -s)" > /dev/null 2>&1
        if [ $? -eq 0 ]; then
            echo -e "${GREEN}✅ ssh-agent已启动${NC}"
        fi
    fi
    
    # 2. 检查密钥是否已加载
    if check_ssh_agent; then
        echo -e "${GREEN}✅ SSH密钥已在ssh-agent中${NC}"
        return 0
    fi
    
    # 3. 检查密钥文件是否存在
    if [ ! -f "$SSH_KEY_PATH" ]; then
        echo -e "${RED}❌ SSH密钥文件不存在: $SSH_KEY_PATH${NC}"
        return 1
    fi
    
    # 4. 尝试获取passphrase并自动添加
    local passphrase=""
    
    # 从环境变量获取
    passphrase=$(get_passphrase_from_env)
    if [ $? -eq 0 ] && [ ! -z "$passphrase" ]; then
        echo -e "${YELLOW}从环境变量获取passphrase...${NC}"
    else
        # 从缓存文件获取
        passphrase=$(get_passphrase_from_cache)
        if [ $? -eq 0 ] && [ ! -z "$passphrase" ]; then
            echo -e "${YELLOW}从缓存文件获取passphrase...${NC}"
        fi
    fi
    
    # 5. 如果有passphrase，尝试自动添加
    if [ ! -z "$passphrase" ]; then
        if auto_add_key_with_expect "$passphrase"; then
            echo -e "${GREEN}✅ SSH密钥已自动添加到ssh-agent${NC}"
            return 0
        else
            echo -e "${RED}❌ 自动添加密钥失败（passphrase可能错误）${NC}"
        fi
    fi
    
    # 6. 如果没有passphrase或自动添加失败，提示用户
    echo -e "${YELLOW}⚠️  无法自动添加SSH密钥${NC}"
    echo ""
    echo "请选择以下方式之一："
    echo "1. 手动添加: ssh-add $SSH_KEY_PATH"
    echo "2. 设置环境变量: export SSH_KEY_PASSPHRASE='your_passphrase'"
    echo "3. 创建缓存文件: echo 'your_passphrase' | base64 > $SSH_PASSPHRASE_CACHE && chmod 600 $SSH_PASSPHRASE_CACHE"
    echo ""
    
    return 1
}

# 静默模式：不输出信息，只执行
auto_ssh_setup_quiet() {
    # 启动ssh-agent
    if [ -z "$SSH_AUTH_SOCK" ]; then
        eval "$(ssh-agent -s)" > /dev/null 2>&1
    fi
    
    # 检查密钥是否已加载
    if check_ssh_agent; then
        return 0
    fi
    
    # 尝试自动添加
    local passphrase=""
    passphrase=$(get_passphrase_from_env) || passphrase=$(get_passphrase_from_cache)
    
    if [ ! -z "$passphrase" ]; then
        auto_add_key_with_expect "$passphrase" > /dev/null 2>&1
        return $?
    fi
    
    return 1
}

# 根据是否在交互式shell中决定是否自动执行
if [[ -o interactive ]]; then
    # 交互式shell：可以选择是否自动执行
    # 取消注释下面这行以启用自动连接
    # auto_ssh_setup
else
    # 非交互式shell：静默执行
    auto_ssh_setup_quiet
fi
