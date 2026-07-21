#!/usr/bin/env bash
# Start (or create) a HarmonyOS Phone emulator using the DevEco emulator CLI.
# Timeout-guarded, never downloads large system images automatically.
#
# Usage:
#   ./scripts/install-emulator.sh              # detect + start phone emulator if an image is already downloaded
#   INSTANCE=AI_Lovers_Phone ./scripts/install-emulator.sh
set -uo pipefail

EMU="/Applications/DevEco-Studio.app/Contents/tools/emulator/Emulator"
HDC="$HOME/Library/Huawei/Sdk/openharmony/toolchains/hdc"
INSTANCE="${INSTANCE:-AI_Lovers_Phone}"
DEVICE_TYPE="${DEVICE_TYPE:-phone}"

# perl-based timeout so the script never hangs the shell (macOS has no `timeout`).
tmo() { local t="$1"; shift; perl -e 'my $t=shift; alarm $t; exec @ARGV;' "$t" "$@"; }

if [[ ! -x "$EMU" ]]; then
  echo "Emulator CLI not found at: $EMU"
  echo "Install DevEco Studio first."
  exit 1
fi

echo "== Existing emulator instances =="
tmo 15 "$EMU" -list -details 2>&1 || true

echo "== Downloaded ${DEVICE_TYPE} images =="
IMG_OUT="$(tmo 15 "$EMU" -imageList -deviceType "$DEVICE_TYPE" -downloaded true 2>&1)"
echo "$IMG_OUT"

if echo "$IMG_OUT" | grep -qi "No images"; then
  cat <<'MSG'

No emulator system image is downloaded. This script will NOT download it (large package).
To install a Phone image manually (one time), either:
  * DevEco Studio -> Device Manager -> Local Emulator -> New Emulator -> download a Phone image, or
  * run:  /Applications/DevEco-Studio.app/Contents/tools/emulator/Emulator -install -deviceType phone -osVersion <version>
Then re-run: ./scripts/install-emulator.sh
MSG
  exit 2
fi

# Pick an osVersion from the downloaded image list (first version-looking token).
OSVER="$(echo "$IMG_OUT" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)"

# Create the instance if it does not already exist.
if ! tmo 15 "$EMU" -list 2>&1 | grep -q "$INSTANCE"; then
  echo "== Creating emulator instance '$INSTANCE' (osVersion=${OSVER:-auto}) =="
  tmo 60 "$EMU" -create "$INSTANCE" -deviceType "$DEVICE_TYPE" ${OSVER:+-osVersion "$OSVER"} 2>&1 || {
    echo "Failed to create instance."; exit 3; }
fi

echo "== Starting emulator instance '$INSTANCE' =="
# -start launches a GUI window; run detached so this script returns.
nohup "$EMU" -start "$INSTANCE" >/tmp/ailovers-emulator.log 2>&1 &
echo "Emulator launching (log: /tmp/ailovers-emulator.log). Waiting for hdc target..."

for i in $(seq 1 30); do
  sleep 4
  T="$(tmo 8 "$HDC" list targets 2>&1)"
  if [[ -n "$T" && "$T" != *"Empty"* ]]; then
    echo "Target online:"; echo "$T"; exit 0
  fi
  echo "  ...waiting ($i/30)"
done
echo "Emulator did not report an hdc target in time. Check /tmp/ailovers-emulator.log"
exit 4
