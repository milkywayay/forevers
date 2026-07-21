#!/usr/bin/env bash
# Build a debug HAP for AI-lovers-harmony and (optionally) install+launch on a
# connected HarmonyOS target. Timeout-guarded hdc calls; macOS has no `timeout`.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HVIGORW="/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw"
OHPM="/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin/ohpm"
HDC="$HOME/Library/Huawei/Sdk/openharmony/toolchains/hdc"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH"
export DEVECO_SDK_HOME="$HOME/Library/Huawei/Sdk"

BUNDLE="com.milkyway.forevers.harmony"
ABILITY="EntryAbility"

tmo() { local t="$1"; shift; perl -e 'my $t=shift; alarm $t; exec @ARGV;' "$t" "$@"; }

cd "$ROOT"

# Best-effort: merge local debug signing if materials are configured (never fails the build).
if [[ -x scripts/apply-local-signing.sh ]]; then
  scripts/apply-local-signing.sh || echo "(signing not configured -> building unsigned HAP)"
fi

if [[ ! -d oh_modules ]]; then
  "$OHPM" install
fi

"$HVIGORW" --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon

echo "HAP output under entry/build/"
HAP="$(find entry/build -name '*-signed.hap' 2>/dev/null | head -n1)"
[[ -z "$HAP" ]] && HAP="$(find entry/build -name '*.hap' 2>/dev/null | head -n1)"
echo "HAP: ${HAP:-<none>}"
[[ -z "${HAP:-}" ]] && exit 0

# Install + launch only if a target is connected.
TARGETS="$(tmo 8 "$HDC" list targets 2>&1 || true)"
if [[ -z "$TARGETS" || "$TARGETS" == *"Empty"* ]]; then
  echo "No hdc target connected. Skipping install."
  echo "Start an emulator with: ./scripts/install-emulator.sh"
  exit 0
fi
echo "Target(s):"; echo "$TARGETS"

case "$HAP" in
  *unsigned*) echo "WARNING: only an UNSIGNED HAP is available; install will likely be rejected (HarmonyOS requires a valid signature).";;
esac

echo "== Installing HAP =="
tmo 120 "$HDC" install -r "$HAP" || { echo "Install failed."; exit 1; }

echo "== Launching $BUNDLE/$ABILITY =="
tmo 20 "$HDC" shell aa start -a "$ABILITY" -b "$BUNDLE" || { echo "Launch failed."; exit 1; }
echo "Launched. Check the device screen."
