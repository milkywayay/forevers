#!/usr/bin/env python3
# -*- coding: utf-8 -*-

import subprocess
import sys
import getpass
import os

SERVER_USER = "root"
SERVER_HOST = "101.42.255.122"
SERVER_PATHS = [
    "/www/wwwroot/message.cosmicps.com",
    "/var/www/html",
    "/home/www/message.cosmicps.com",
    "/usr/share/nginx/html"
]
LOCAL_FILE = "test.html"

def sync_file(password=None):
    """同步文件到服务器"""
    if not os.path.exists(LOCAL_FILE):
        print(f"❌ 错误: 找不到文件 {LOCAL_FILE}")
        return False
    
    if password is None:
        password = getpass.getpass("请输入服务器密码: ")
    
    print(f"正在同步 {LOCAL_FILE} 到服务器...")
    
    for path in SERVER_PATHS:
        print(f"尝试路径: {path}")
        try:
            # 使用sshpass或expect
            cmd = f'sshpass -p "{password}" scp -o StrictHostKeyChecking=no {LOCAL_FILE} {SERVER_USER}@{SERVER_HOST}:{path}/'
            result = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=30)
            
            if result.returncode == 0:
                print(f"✅ 同步成功到路径: {path}")
                print(f"访问测试: http://message.cosmicps.com/test.html")
                return True
            else:
                # 如果sshpass不可用，尝试使用expect
                expect_script = f'''
spawn scp -o StrictHostKeyChecking=no {LOCAL_FILE} {SERVER_USER}@{SERVER_HOST}:{path}/
expect {{
    "password:" {{
        send "{password}\\r"
        expect eof
    }}
    "yes/no" {{
        send "yes\\r"
        exp_continue
    }}
    eof
}}
'''
                with open('/tmp/sync_expect.exp', 'w') as f:
                    f.write(expect_script)
                
                result = subprocess.run(['expect', '/tmp/sync_expect.exp'], 
                                      capture_output=True, text=True, timeout=30)
                if result.returncode == 0:
                    print(f"✅ 同步成功到路径: {path}")
                    print(f"访问测试: http://message.cosmicps.com/test.html")
                    os.remove('/tmp/sync_expect.exp')
                    return True
        except Exception as e:
            continue
    
    print("❌ 所有路径尝试失败")
    return False

if __name__ == "__main__":
    password = sys.argv[1] if len(sys.argv) > 1 else None
    sync_file(password)
