#!/bin/bash
set -e
cd /www/wwwroot/message.cosmicps.com
if [ ! -f .env ]; then
  echo "ERROR: .env not found"
  exit 1
fi
if grep -q '^APNS_PRODUCTION=' .env; then
  sed -i.bak 's/^APNS_PRODUCTION=.*/APNS_PRODUCTION=true/' .env
else
  echo 'APNS_PRODUCTION=true' >> .env
fi
echo "APNS_PRODUCTION in .env:"
grep APNS_PRODUCTION .env
echo "Restarting service..."
bash start.sh 2>/dev/null || true
echo "Done."
