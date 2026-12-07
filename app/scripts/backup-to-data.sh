#!/usr/bin/env bash
set -euo pipefail

DATE=$(date +%F_%H%M)
LOCAL_DIR="$HOME/backups-local"
REMOTE="sv2324802010281@10.10.20.20:/srv/garage/backups"
SSH_KEY="$HOME/.ssh/backup_ed25519"

mkdir -p "$LOCAL_DIR"

# 1. Dump cơ sở dữ liệu PostgreSQL của Nextcloud và nén gzip
cd "$HOME/nextcloud"
docker compose exec -T db pg_dump -U nextcloud nextcloud | gzip > "$LOCAL_DIR/nc-db-${DATE}.sql.gz"

# 2. Đóng gói cấu hình chính (compose.yaml + config.php)
sudo tar -czf "$LOCAL_DIR/nc-cfg-${DATE}.tar.gz" -C /home/ubuntu/nextcloud compose.yaml html/config/config.php
sudo chown "$USER:$USER" "$LOCAL_DIR/nc-cfg-${DATE}.tar.gz"

# 3. Đẩy toàn bộ bản backup sang máy dữ liệu (10.10.20.20) qua vùng mạng riêng DataNet
rsync -avz -e "ssh -i $SSH_KEY -o StrictHostKeyChecking=accept-new" "$LOCAL_DIR/" "$REMOTE/"

# 4. Dọn bản backup cục bộ quá 7 ngày để không đầy đĩa
find "$LOCAL_DIR" -type f -mtime +7 -delete
echo "[$(date)] Backup sang data-2324802010281 thanh cong!"
