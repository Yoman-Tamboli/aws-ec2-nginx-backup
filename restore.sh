#!/bin/bash
export PATH="/usr/local/bin:/usr/bin:/bin"
cd "$(dirname "$(readlink -f "$0")")" || exit 1

if [ ! -f ".env" ]; then
    echo "[ERROR] .env file not found."
    exit 1
fi
source .env

LATEST_BACKUP=$(aws s3 ls "s3://${S3_BUCKET}/backups/" | sort | tail -n 1 | awk '{print $4}')
if [ -z "$LATEST_BACKUP" ]; then
    echo "[ERROR] No backups found in s3://${S3_BUCKET}/backups/"
    exit 1
fi

echo "Downloading latest backup: $LATEST_BACKUP"
aws s3 cp "s3://${S3_BUCKET}/backups/${LATEST_BACKUP}" "/tmp/${LATEST_BACKUP}" --only-show-errors || exit 1

sudo tar -xzf "/tmp/${LATEST_BACKUP}" -C /
sudo chown -R www-data:www-data /var/www/html
sudo nginx -t && sudo systemctl reload nginx
rm -f "/tmp/${LATEST_BACKUP}"
echo "[OK] Restore complete from $LATEST_BACKUP"
