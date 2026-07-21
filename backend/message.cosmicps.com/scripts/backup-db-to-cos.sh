#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="${ENV_FILE:-/www/wwwroot/message.cosmicps.com/.env}"
LOCAL_DIR="${LOCAL_DIR:-/www/backup/database/message}"
LOG_TAG="message-db-backup"
CONTAINER="${CONTAINER:-message-mysql}"
LOCAL_KEEP_DAYS="${LOCAL_KEEP_DAYS:-7}"

log() { echo "[$(date '+%F %T')] [$LOG_TAG] $*"; }

if [[ ! -f "$ENV_FILE" ]]; then
  log "ERROR: missing env: $ENV_FILE"
  exit 1
fi

# shellcheck disable=SC1090
source <(grep -E '^DB_' "$ENV_FILE" | sed 's/\r$//')

DB_USER="${DB_USER:-message}"
DB_PASSWORD="${DB_PASSWORD:-}"
DB_NAME="${DB_NAME:-message_db}"

mkdir -p "$LOCAL_DIR"

STAMP="$(date '+%F_%H%M%S')"
FILENAME="message_db_${STAMP}.sql.gz"
LOCAL_PATH="${LOCAL_DIR}/${FILENAME}"

log "start -> $LOCAL_PATH"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  log "ERROR: container not running: $CONTAINER"
  exit 1
fi

docker exec "$CONTAINER" mysqldump \
  -u"$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" \
  --single-transaction --routines --triggers --set-gtid-purged=OFF \
  2>/dev/null | gzip -9 > "$LOCAL_PATH"

if [[ ! -s "$LOCAL_PATH" ]]; then
  log "ERROR: backup file empty"
  exit 1
fi

log "dump ok ($(du -h "$LOCAL_PATH" | awk '{print $1}'))"

node "$SCRIPT_DIR/backup-upload-cos.js" "$LOCAL_PATH"
node "$SCRIPT_DIR/backup-cleanup.js"

find "$LOCAL_DIR" -name 'message_db_*.sql.gz' -mtime +"$LOCAL_KEEP_DAYS" -delete 2>/dev/null || true
log "local cleanup: keep ${LOCAL_KEEP_DAYS} days"
log "done"
