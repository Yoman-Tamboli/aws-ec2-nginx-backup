#!/bin/bash

# Ensure cron can find aws (/usr/local/bin) and standard tools
export PATH="/usr/local/bin:/usr/bin:/bin"

# Always run relative to the script's directory (cron-safe)
cd "$(dirname "$(readlink -f "$0")")" || exit 1

# Load configuration
if [ ! -f ".env" ]; then
    echo "[ERROR] .env file not found."
    exit 1
fi
source .env

if [ -z "$S3_BUCKET" ]; then
    echo "[ERROR] S3_BUCKET is not set in .env."
    exit 1
fi

BACKUP_DIR="./backups"
mkdir -p "$BACKUP_DIR"

HOSTNAME=$(hostname)
TIMESTAMP=$(date '+%Y-%m-%d_%H-%M-%S')
DISPLAY_TIME=$(date '+%Y-%m-%d %H:%M:%S')
ARCHIVE_NAME="nginx-backup-${TIMESTAMP}.tar.gz"
ARCHIVE_PATH="${BACKUP_DIR}/${ARCHIVE_NAME}"
S3_DEST="s3://${S3_BUCKET}/backups/${ARCHIVE_NAME}"
MAX_LOCAL_BACKUPS=${MAX_LOCAL_BACKUPS:-5}

send_discord() {
    local message="$1"
    if [ -z "$DISCORD_WEBHOOK_URL" ]; then
        echo "[INFO] Discord webhook not set; skipping notification."
        return 0
    fi

    local payload
    payload="{\"content\": \"${message}\"}"

    if curl -fsS -H "Content-Type: application/json" -X POST -d "$payload" "$DISCORD_WEBHOOK_URL" > /dev/null; then
        echo "[OK] Discord notification sent."
    else
        echo "[ERROR] Failed to send Discord notification."
    fi
}

echo "===================================="
echo "Nginx S3 Backup - $HOSTNAME"
echo "Time: $DISPLAY_TIME"
echo "===================================="

# 1. Create compressed archive of web root + Nginx configs
# Using -C / avoids leading '/' warnings and allows clean restores
if tar -czf "$ARCHIVE_PATH" -C / var/www/html etc/nginx/nginx.conf etc/nginx/sites-available; then
    ARCHIVE_SIZE=$(du -h "$ARCHIVE_PATH" | cut -f1)
    echo "[OK] Archive created: $ARCHIVE_PATH ($ARCHIVE_SIZE)"
else
    echo "[ERROR] Failed to create tar archive."
    send_discord "**[BACKUP FAILED] ${HOSTNAME}** (${DISPLAY_TIME})\n\`\`\`\nStep: tar archive creation failed.\n\`\`\`"
    exit 1
fi

# 2. Upload archive to private S3 bucket (keyless via EC2 IAM Role)
if aws s3 cp "$ARCHIVE_PATH" "$S3_DEST" --only-show-errors; then
    echo "[OK] Uploaded to $S3_DEST"
else
    echo "[ERROR] S3 upload failed."
    send_discord "**[BACKUP FAILED] ${HOSTNAME}** (${DISPLAY_TIME})\n\`\`\`\nStep: S3 upload to ${S3_DEST} failed.\n\`\`\`"
    exit 1
fi

# 3. Rotate old local backups (keep only the latest MAX_LOCAL_BACKUPS)
DELETED_COUNT=$(ls -1t "${BACKUP_DIR}"/nginx-backup-*.tar.gz 2>/dev/null | tail -n +$((MAX_LOCAL_BACKUPS + 1)) | wc -l)
if [ "$DELETED_COUNT" -gt 0 ]; then
    ls -1t "${BACKUP_DIR}"/nginx-backup-*.tar.gz | tail -n +$((MAX_LOCAL_BACKUPS + 1)) | xargs -r rm -f
    echo "[OK] Rotated out $DELETED_COUNT old local backup(s)."
fi

# 4. Notify Discord on success
send_discord "**[BACKUP SUCCESS] ${HOSTNAME}** (${DISPLAY_TIME})\n\`\`\`\nArchive : ${ARCHIVE_NAME}\nSize    : ${ARCHIVE_SIZE}\nTarget  : ${S3_DEST}\n\`\`\`"
