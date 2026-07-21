#!/usr/bin/env bash
# Merge local HarmonyOS debug signing into build-profile.json5 from env / .signing/signing.env.
# Does not print password values.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/.signing/signing.env"
PROFILE="$ROOT/build-profile.json5"
BACKUP="$ROOT/build-profile.json5.bak-local"

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a
  source "$ENV_FILE"
  set +a
fi

need=(HARMONY_STORE_FILE HARMONY_CERT_PATH HARMONY_PROFILE HARMONY_KEY_ALIAS HARMONY_STORE_PASSWORD HARMONY_KEY_PASSWORD)
missing=0
for k in "${need[@]}"; do
  if [[ -z "${!k:-}" ]]; then
    echo "Missing $k (set in environment or .signing/signing.env)"
    missing=1
  fi
done
if [[ "$missing" -ne 0 ]]; then
  echo "Signing materials incomplete — leaving build-profile signingConfigs empty."
  echo "Generate via DevEco: File > Project Structure > Signing Configs > Automatically generate signature"
  exit 2
fi

NAME="${HARMONY_SIGN_NAME:-default}"
TYPE="${HARMONY_SIGN_TYPE:-HarmonyOS}"
ALG="${HARMONY_SIGN_ALG:-SHA256withECDSA}"

# Resolve relative paths from project root
resolve() {
  local p="$1"
  if [[ "$p" = /* ]]; then echo "$p"; else echo "$ROOT/$p"; fi
}
STORE="$(resolve "$HARMONY_STORE_FILE")"
CERT="$(resolve "$HARMONY_CERT_PATH")"
PROF="$(resolve "$HARMONY_PROFILE")"

for f in "$STORE" "$CERT" "$PROF"; do
  if [[ ! -f "$f" ]]; then
    echo "Material file not found: $f"
    exit 3
  fi
done

cp "$PROFILE" "$BACKUP"
python3 - "$PROFILE" "$NAME" "$TYPE" "$STORE" "$CERT" "$PROF" "$HARMONY_KEY_ALIAS" "$ALG" <<'PY'
import json, re, sys
from pathlib import Path

path, name, typ, store, cert, prof, alias, alg = sys.argv[1:9]
# store/key passwords from env inside python without echoing
import os
store_pwd = os.environ["HARMONY_STORE_PASSWORD"]
key_pwd = os.environ["HARMONY_KEY_PASSWORD"]

text = Path(path).read_text(encoding="utf-8")
# Strip // comments carefully for json5-lite
def strip_comments(s):
    out=[]
    i=0
    n=len(s)
    while i<n:
        if s[i:i+2]=='//':
            while i<n and s[i]!='\n': i+=1
            continue
        if s[i:i+2]=='/*':
            j=s.find('*/', i+2)
            i = n if j<0 else j+2
            continue
        out.append(s[i]); i+=1
    return ''.join(out)

# Allow trailing commas
raw = strip_comments(text)
raw = re.sub(r',\s*([}\]])', r'\1', raw)
data = json.loads(raw)

app = data.setdefault("app", {})
app["signingConfigs"] = [{
    "name": name,
    "type": typ,
    "material": {
        "storeFile": store,
        "certpath": cert,
        "profile": prof,
        "keyAlias": alias,
        "signAlg": alg,
        "storePassword": store_pwd,
        "keyPassword": key_pwd,
    }
}]
for p in app.get("products", []):
    if p.get("name") == "default":
        p["signingConfig"] = name

Path(path).write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"Updated {path}")
print(f"  signingConfig={name}")
print(f"  storeFile={store}")
print(f"  certpath={cert}")
print(f"  profile={prof}")
print(f"  keyAlias={alias}")
print("  passwords: (set, not printed)")
print(f"Backup: {path}.bak-local -> use bak if you need to revert: mv build-profile.json5.bak-local build-profile.json5")
PY

echo "Done. Run ./scripts/build-debug.sh to produce a signed HAP."
