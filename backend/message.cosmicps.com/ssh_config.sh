#!/bin/bash

# ============================================
# SSH连接统一配置文件
# ============================================
# 此文件包含所有SSH连接相关的配置
# 前后端代码和部署脚本都应引用此配置

# SSH服务器配置
export SSH_SERVER_HOST="${DEPLOY_SSH_HOST:-82.156.87.57}"
export DEPLOY_SSH_PASS="${DEPLOY_SSH_PASS:-}"
export SSH_SERVER_USER="root"
export SSH_SERVER_PORT="22"
export SSH_SERVER_PATH="/www/wwwroot/message.cosmicps.com"

# SSH密钥配置
# 优先使用无密码短语的密钥
if [ -f "$HOME/.ssh/id_ed25519_no_passphrase" ] && ssh-keygen -y -f "$HOME/.ssh/id_ed25519_no_passphrase" >/dev/null 2>&1; then
    export SSH_KEY_PATH="${SSH_KEY_PATH:-$HOME/.ssh/id_ed25519_no_passphrase}"
elif [ -f "$HOME/.ssh/id_rsa" ] && ssh-keygen -y -f "$HOME/.ssh/id_rsa" >/dev/null 2>&1; then
    export SSH_KEY_PATH="${SSH_KEY_PATH:-$HOME/.ssh/id_rsa}"
else
    export SSH_KEY_PATH="${SSH_KEY_PATH:-$HOME/.ssh/id_ed25519}"
fi
export SSH_KEY_TYPE="ed25519"  # 可选: ed25519, rsa

# SSH连接选项
export SSH_STRICT_HOST_KEY_CHECKING="no"  # 开发环境可设为no，生产环境建议设为yes
export SSH_CONNECT_TIMEOUT="30"

# 构建SSH命令
# 优先使用系统SSH和~/.ssh/config中的别名
build_ssh_command() {
    # 检查是否有SSH config别名
    if [ -f ~/.ssh/config ] && grep -q "^Host tencent101" ~/.ssh/config; then
        # 使用系统SSH和别名
        echo "/usr/bin/ssh tencent101"
        return 0
    fi
    
    # 回退到原有逻辑
    local cmd="ssh"
    
    # 添加端口
    if [ ! -z "$SSH_SERVER_PORT" ] && [ "$SSH_SERVER_PORT" != "22" ]; then
        cmd="$cmd -p $SSH_SERVER_PORT"
    fi
    
    # 检查密钥是否在ssh-agent中
    local key_in_agent=false
    if command -v ssh-add >/dev/null 2>&1; then
        if ssh-add -l 2>/dev/null | grep -q "id_ed25519\|$SSH_KEY_PATH"; then
            key_in_agent=true
        fi
    fi
    
    # 如果密钥不在agent中，且密钥文件存在，则使用密钥文件
    if [ "$key_in_agent" = false ] && [ ! -z "$SSH_KEY_PATH" ] && [ -f "$SSH_KEY_PATH" ]; then
        cmd="$cmd -i $SSH_KEY_PATH"
    fi
    
    # 添加StrictHostKeyChecking选项
    if [ "$SSH_STRICT_HOST_KEY_CHECKING" = "no" ]; then
        cmd="$cmd -o StrictHostKeyChecking=no"
    fi
    
    # 添加超时
    if [ ! -z "$SSH_CONNECT_TIMEOUT" ]; then
        cmd="$cmd -o ConnectTimeout=$SSH_CONNECT_TIMEOUT"
    fi
    
    # 添加服务器地址
    cmd="$cmd $SSH_SERVER_USER@$SSH_SERVER_HOST"
    
    echo "$cmd"
}

# 构建SCP命令
build_scp_command() {
    local cmd="scp"
    
    # 添加端口
    if [ ! -z "$SSH_SERVER_PORT" ] && [ "$SSH_SERVER_PORT" != "22" ]; then
        cmd="$cmd -P $SSH_SERVER_PORT"
    fi
    
    # 添加密钥
    if [ ! -z "$SSH_KEY_PATH" ] && [ -f "$SSH_KEY_PATH" ]; then
        cmd="$cmd -i $SSH_KEY_PATH"
    fi
    
    # 添加StrictHostKeyChecking选项
    if [ "$SSH_STRICT_HOST_KEY_CHECKING" = "no" ]; then
        cmd="$cmd -o StrictHostKeyChecking=no"
    fi
    
    # 添加超时
    if [ ! -z "$SSH_CONNECT_TIMEOUT" ]; then
        cmd="$cmd -o ConnectTimeout=$SSH_CONNECT_TIMEOUT"
    fi
    
    echo "$cmd"
}

# 自动尝试连接（智能检测所有可用方法）
auto_ssh_connect() {
    local command="${1:-}"
    
    # 方法1: 优先使用SSH config别名（如果存在）
    if [ -f ~/.ssh/config ] && grep -q "^Host tencent101" ~/.ssh/config; then
        local ssh_cmd="/usr/bin/ssh tencent101"
        if [ -z "$command" ]; then
            eval "$ssh_cmd"
        else
            eval "$ssh_cmd \"$command\""
        fi
        return $?
    fi
    
    # 方法2: 检查ssh-agent
    if ssh-add -l 2>/dev/null | grep -q "id_ed25519"; then
        local ssh_cmd=$(build_ssh_command)
        ssh_cmd=$(echo "$ssh_cmd" | sed 's/-i [^ ]* //')
        if [ -z "$command" ]; then
            eval "$ssh_cmd"
        else
            eval "$ssh_cmd \"$command\""
        fi
        return $?
    fi
    
    # 方法2: 尝试使用无密码短语的密钥
    # 检查是否有无密码短语的密钥
    local no_passphrase_keys=(
        "$HOME/.ssh/id_ed25519_no_passphrase"
        "$HOME/.ssh/id_rsa"
        "$HOME/.ssh/id_ed25519_cursor_tencent"
    )
    
    for key in "${no_passphrase_keys[@]}"; do
        if [ -f "$key" ]; then
            # 测试密钥是否无密码短语
            if ssh-keygen -y -f "$key" >/dev/null 2>&1; then
                # 测试这个密钥是否可以连接
                if ssh -i "$key" -o StrictHostKeyChecking=no -o ConnectTimeout=5 $SSH_SERVER_USER@$SSH_SERVER_HOST "echo 'test'" >/dev/null 2>&1; then
                    # 使用这个无密码短语的密钥
                    if [ -z "$command" ]; then
                        ssh -i "$key" -o StrictHostKeyChecking=no -o ConnectTimeout=10 $SSH_SERVER_USER@$SSH_SERVER_HOST
                    else
                        ssh -i "$key" -o StrictHostKeyChecking=no -o ConnectTimeout=10 $SSH_SERVER_USER@$SSH_SERVER_HOST "$command"
                    fi
                    return $?
                fi
            fi
        fi
    done
    
    # 方法3: 尝试使用expect自动处理（如果密钥文件存在）
    if [ -f "$SSH_KEY_PATH" ]; then
        # 尝试从环境变量获取passphrase
        local passphrase="${SSH_KEY_PASSPHRASE:-}"
        
        # 如果环境变量没有，尝试从缓存文件获取
        if [ -z "$passphrase" ] && [ -f ~/.ssh/.passphrase_cache ]; then
            passphrase=$(cat ~/.ssh/.passphrase_cache | base64 -d 2>/dev/null)
        fi
        
        # 如果有passphrase，使用expect自动连接
        if [ ! -z "$passphrase" ]; then
            expect << EOF > /dev/null 2>&1
set timeout 30
if {[string length "$command"] > 0} {
    spawn ssh -i $SSH_KEY_PATH -o StrictHostKeyChecking=no -o ConnectTimeout=10 $SSH_SERVER_USER@$SSH_SERVER_HOST "$command"
} else {
    spawn ssh -i $SSH_KEY_PATH -o StrictHostKeyChecking=no -o ConnectTimeout=10 $SSH_SERVER_USER@$SSH_SERVER_HOST
}
expect {
    "Enter passphrase for key" {
        send "$passphrase\r"
        expect {
            eof { exit 0 }
            timeout { exit 1 }
        }
    }
    eof { exit 0 }
    timeout { exit 1 }
}
EOF
            return $?
        fi
    fi
    
    # 方法4: 直接尝试（可能失败，但让系统处理）
    local ssh_cmd=$(build_ssh_command)
    if [ -z "$command" ]; then
        eval "$ssh_cmd"
    else
        eval "$ssh_cmd \"$command\""
    fi
    return $?
}

# 测试SSH连接
test_ssh_connection() {
    auto_ssh_connect "echo 'SSH连接成功'" > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        echo "✅ SSH连接成功"
        return 0
    else
        echo "❌ SSH连接失败"
        echo "提示: 如果密钥有密码短语，请设置环境变量: export SSH_KEY_PASSPHRASE='your_passphrase'"
        return 1
    fi
}

# 自动连接函数（尝试自动加载密钥）
auto_connect() {
    # 检查是否已在agent中
    if check_ssh_agent 2>/dev/null; then
        return 0
    fi
    
    # 尝试使用自动连接脚本
    if [ -f "$(dirname "$0")/ssh_auto_connect.sh" ]; then
        "$(dirname "$0")/ssh_auto_connect.sh" "$@" 2>/dev/null
        return $?
    fi
    
    return 1
}

# 检查ssh-agent中的密钥
check_ssh_agent() {
    if command -v ssh-add >/dev/null 2>&1; then
        if ssh-add -l 2>/dev/null | grep -q "id_ed25519\|$SSH_KEY_PATH"; then
            return 0
        fi
    fi
    return 1
}

# 自动SSH连接设置（用于zsh/bash启动时自动执行）
# 功能：自动启动ssh-agent并添加密钥
auto_ssh_setup() {
    # 1. 启动ssh-agent（如果未启动）
    if [ -z "$SSH_AUTH_SOCK" ]; then
        eval "$(ssh-agent -s)" > /dev/null 2>&1
    fi
    
    # 2. 检查密钥是否已加载
    if check_ssh_agent; then
        return 0
    fi
    
    # 3. 检查密钥文件是否存在
    if [ ! -f "$SSH_KEY_PATH" ]; then
        return 1
    fi
    
    # 4. 尝试获取passphrase并自动添加
    local passphrase="${SSH_KEY_PASSPHRASE:-}"
    
    # 从缓存文件获取
    if [ -z "$passphrase" ] && [ -f ~/.ssh/.passphrase_cache ]; then
        passphrase=$(cat ~/.ssh/.passphrase_cache | base64 -d 2>/dev/null)
    fi
    
    # 5. 如果有passphrase，尝试自动添加
    if [ ! -z "$passphrase" ] && command -v expect >/dev/null 2>&1; then
        expect << EOF > /dev/null 2>&1
set timeout 10
spawn ssh-add "$SSH_KEY_PATH"
expect {
    "Enter passphrase for key" {
        send "$passphrase\r"
        expect {
            "Identity added" { exit 0 }
            "Bad passphrase" { exit 1 }
            eof
        }
    }
    "Identity added" { exit 0 }
    eof { exit 0 }
    timeout { exit 1 }
}
EOF
        return $?
    fi
    
    # 6. 如果没有passphrase，尝试静默添加（可能失败，但不报错）
    ssh-add -q "$SSH_KEY_PATH" 2>/dev/null
    return $?
}

# 导出函数供其他脚本使用
export -f build_ssh_command
export -f build_scp_command
export -f test_ssh_connection
export -f auto_ssh_connect
export -f check_ssh_agent
export -f auto_ssh_setup
