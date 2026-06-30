#!/bin/bash
# 把 SocketIO 从 Xcode DerivedData 复制到项目内固定位置，供本地包引用使用。
# 只需在「第一次」或「清理过 DerivedData 后」运行一次；之后工程会稳定使用本地包，不再走网络。

set -e
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET_DIR="$REPO_ROOT/socket.io-client-swift"

# 优先从当前工程常用的 DerivedData 路径找
DERIVED_DATA="$HOME/Library/Developer/Xcode/DerivedData"
CHECKOUT="SourcePackages/checkouts/socket.io-client-swift"

if [ -d "$TARGET_DIR" ]; then
  echo "已存在: $TARGET_DIR"
  echo "如需更新，请先删除该目录再运行此脚本。"
  exit 0
fi

# 查找 AI-lovers 相关的 DerivedData 下的 checkout
FOUND=""
for name in "$DERIVED_DATA"/AI-lovers-*/$CHECKOUT; do
  if [ -d "$name" ]; then
    FOUND="$name"
    break
  fi
done

if [ -n "$FOUND" ]; then
  echo "复制: $FOUND -> $TARGET_DIR"
  cp -R "$FOUND" "$TARGET_DIR"
else
  echo "未在 DerivedData 中找到，改为从 Git 克隆到项目内..."
  (cd "$REPO_ROOT" && git clone --depth 1 https://github.com/socketio/socket.io-client-swift.git)
fi

echo "完成。本地包路径: $TARGET_DIR"
echo "工程已配置为使用该路径（相对路径 ../socket.io-client-swift），无需网络即可编译。"
