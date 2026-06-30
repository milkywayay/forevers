#!/bin/bash
# 先停止本目录下的旧进程再启动，避免误杀 mem 等其他 node server.js
cd "$(dirname "$0")"
MY_CWD="$(pwd)"

echo "🛑 停止旧进程..."
for pid in $(pgrep -f 'node server.js' 2>/dev/null); do
  [ -d "/proc/$pid" ] && [ "$(readlink /proc/$pid/cwd 2>/dev/null)" = "$MY_CWD" ] && kill "$pid" 2>/dev/null
done
sleep 2

for pid in $(pgrep -f 'node server.js' 2>/dev/null); do
  [ -d "/proc/$pid" ] && [ "$(readlink /proc/$pid/cwd 2>/dev/null)" = "$MY_CWD" ] && kill -9 "$pid" 2>/dev/null
done
sleep 1

echo "🚀 启动服务..."
nohup node server.js >> nohup.out 2>&1 &
sleep 2

for pid in $(pgrep -f 'node server.js' 2>/dev/null); do
  [ -d "/proc/$pid" ] && [ "$(readlink /proc/$pid/cwd 2>/dev/null)" = "$MY_CWD" ] && { echo "✅ 服务已启动"; exit 0; }
done
echo "❌ 启动失败，查看 nohup.out"
tail -20 nohup.out
exit 1
