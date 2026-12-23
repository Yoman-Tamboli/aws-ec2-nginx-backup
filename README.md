# AWS EC2 + Nginx & Keyless S3 Backup Pipeline

Automated Nginx deployment and disaster recovery pipeline on Ubuntu EC2 (`ap-south-1`), using a least-privilege IAM Role for keyless S3 backups, local archive rotation, and Discord webhook alerts.

## Architecture
- **Compute:** AWS EC2 (`t3.micro`, Ubuntu 26.04 LTS) running Nginx on Port 80.
- **Security:** SSH restricted to admin IP; keyless S3 access via `EC2-Nginx-Backup-Role` (`ListBucket`, `GetObject`, `PutObject`, `DeleteObject` scoped to one private bucket).
- **Automation:** Cron-safe `backup.sh` compresses `/var/www/html` and `/etc/nginx`, rotates local archives, uploads to S3, and alerts Discord via `curl -fsS`.
- **Disaster Recovery:** Verified `restore.sh` pulls the latest S3 archive, extracts to `/`, validates with `nginx -t`, and reloads Nginx.

## Quick Start
1. Attach an IAM Role with scoped S3 permissions to your EC2 instance and install AWS CLI v2.
2. Copy `.env.example` to `.env`, set `S3_BUCKET` and `DISCORD_WEBHOOK_URL`, and run `chmod 600 .env`.
3. Run `./backup.sh` to create and upload a backup, or `./restore.sh` to restore the latest S3 archive.
