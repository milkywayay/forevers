#!/usr/bin/env bash
# 生成 Android 上架用签名密钥（仅需执行一次，请妥善保管密码和 .jks 文件）
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SECRET_DIR="$ROOT/SECRET/android"
ANDROID_DIR="$ROOT/AI-lovers-android"
mkdir -p "$SECRET_DIR"

KEYSTORE="$SECRET_DIR/ailovers-release.jks"
ALIAS="ailovers"

if [[ -f "$KEYSTORE" ]]; then
  echo "已存在 $KEYSTORE，如需重新生成请先手动删除。"
  exit 1
fi

echo "将创建发布密钥: $KEYSTORE"
echo "请按提示填写信息（组织名建议填公司全称）。"
echo ""

keytool -genkeypair -v \
  -keystore "$KEYSTORE" \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000

cat > "$SECRET_DIR/keystore.properties" <<EOF
storeFile=../SECRET/android/ailovers-release.jks
storePassword=请改为你的密钥库密码
keyAlias=$ALIAS
keyPassword=请改为你的密钥密码
EOF

echo ""
echo "✅ 已生成 $KEYSTORE"
echo "请编辑 SECRET/android/keystore.properties 填入真实密码，然后执行:"
echo "  cd AI-lovers-android && ./gradlew :app:bundleRelease"
