#!/usr/bin/env bash
# Kiem thu khoi phuc an toan ban sao luu PostgreSQL vao CSDL tam nc_restore_test (TC06)
# Khong ghi de len CSDL production 'nextcloud', tu dong don dep sau khi xac minh xong.
set -euo pipefail

APP_DIR="${HOME}/nextcloud"
REMOTE_HOST="sv2324802010281@10.10.20.20"
SSH_KEY="${HOME}/.ssh/backup_ed25519"
TMP_DUMP="/tmp/restore-test.sql.gz"

cd "$APP_DIR"

LATEST=$(ssh -i "$SSH_KEY" "$REMOTE_HOST" "ls -t /srv/garage/backups/nc-db-*.sql.gz | head -n 1")
echo "Ban sao luu moi nhat tren data-2324802010281: $LATEST"

scp -q -i "$SSH_KEY" "${REMOTE_HOST}:${LATEST}" "$TMP_DUMP"
ls -lh "$TMP_DUMP"

docker compose exec -T db psql -U nextcloud -d postgres -c "DROP DATABASE IF EXISTS nc_restore_test;" > /dev/null
docker compose exec -T db psql -U nextcloud -d postgres -c "CREATE DATABASE nc_restore_test OWNER nextcloud;" > /dev/null

zcat "$TMP_DUMP" | docker compose exec -T db psql -q -U nextcloud -d nc_restore_test > /dev/null

docker compose exec -T db psql -U nextcloud -d nc_restore_test -c "SELECT count(*) AS total_tables FROM information_schema.tables WHERE table_schema = 'public';"
docker compose exec -T db psql -U nextcloud -d nc_restore_test -c "SELECT uid, displayname FROM oc_users ORDER BY uid;"

# Don dep CSDL kiem thu va tep tam
docker compose exec -T db psql -U nextcloud -d postgres -c "DROP DATABASE nc_restore_test;" > /dev/null
rm -f "$TMP_DUMP"
echo "RESTORE_VERIFY_OK (nc_restore_test da xoa sach)"
